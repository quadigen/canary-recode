mod gpu;

use std::cell::{Cell, RefCell};
use std::collections::HashMap;
use std::ffi::{CStr, c_char, c_void};
use std::path::PathBuf;
use std::rc::Rc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, OnceLock, RwLock};
use std::time::{Duration, Instant};

use dpi::PhysicalSize;
use euclid::{Point2D, Scale};
use servo::protocol_handler::{
    DoneChannel, FetchContext, HttpStatus, NetworkError, ProtocolHandler, ProtocolRegistry,
    Request, ResourceFetchTiming, Response, ResponseBody,
};
use servo::{
    Code, DeviceIntRect, EventLoopWaker, ImeEvent, InputEvent, JSValue, Key, KeyState,
    KeyboardEvent, Location, Modifiers, MouseButton, MouseButtonAction, MouseButtonEvent,
    MouseMoveEvent, NamedKey, Preferences, RenderingContext, Servo, ServoBuilder,
    SoftwareRenderingContext, UserContentManager, UserScript, WebView, WebViewBuilder,
    WebViewDelegate, WebViewPoint, WheelDelta, WheelEvent, WheelMode,
};
use url::Url;

const RASTER_SCALE: u32 = 2;
const SCHEME: &str = "kine";
const SCROLL_PIXELS_PER_UNIT: f32 = 19.0;
const LOCAL_LOAD_TIMEOUT: Duration = Duration::from_secs(5);
const COMPAT_SCRIPT: &str = include_str!("compat.js");
const EVALUATE_TIMEOUT: Duration = Duration::from_secs(2);

type FileMap = Arc<RwLock<HashMap<String, Arc<Vec<u8>>>>>;

fn files() -> &'static FileMap {
    static FILES: OnceLock<FileMap> = OnceLock::new();
    FILES.get_or_init(Default::default)
}

fn asset_root() -> &'static RwLock<Option<PathBuf>> {
    static ROOT: OnceLock<RwLock<Option<PathBuf>>> = OnceLock::new();
    ROOT.get_or_init(|| RwLock::new(None))
}

fn normalize_path(input: &str) -> String {
    let path = input
        .strip_prefix("file://")
        .or_else(|| input.strip_prefix("kine://app"))
        .unwrap_or(input);
    let path = path.split(['?', '#']).next().unwrap_or("");
    path.replace('\\', "/").trim_start_matches('/').to_string()
}

fn percent_decode(input: &str) -> String {
    let bytes = input.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut index = 0;
    while index < bytes.len() {
        if bytes[index] == b'%' && index + 2 < bytes.len() {
            if let Ok(value) = u8::from_str_radix(&input[index + 1..index + 3], 16) {
                out.push(value);
                index += 3;
                continue;
            }
        }
        out.push(bytes[index]);
        index += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

fn resolve_file(normalized: &str) -> Option<Arc<Vec<u8>>> {
    if let Some(bytes) = files().read().ok()?.get(normalized) {
        return Some(bytes.clone());
    }
    let mut candidates = Vec::new();
    if let Some(root) = asset_root().read().ok()?.as_ref() {
        candidates.push(root.join(normalized));
    }
    candidates.push(PathBuf::from(normalized));
    candidates.push(PathBuf::from(format!("/{normalized}")));
    candidates
        .into_iter()
        .find(|candidate| candidate.is_file())
        .and_then(|candidate| std::fs::read(candidate).ok())
        .map(Arc::new)
}

fn mime_for_path(path: &str) -> &'static str {
    let extension = path.rsplit('.').next().unwrap_or("").to_ascii_lowercase();
    match extension.as_str() {
        "js" | "mjs" => "text/javascript",
        "css" => "text/css",
        "html" | "htm" => "text/html; charset=utf-8",
        "json" | "map" => "application/json",
        "png" => "image/png",
        "jpg" | "jpeg" => "image/jpeg",
        "gif" => "image/gif",
        "svg" => "image/svg+xml",
        "ico" => "image/x-icon",
        "woff" => "font/woff",
        "woff2" => "font/woff2",
        "ttf" => "font/ttf",
        "otf" => "font/otf",
        "txt" | "md" => "text/plain",
        "wasm" => "application/wasm",
        _ => "application/octet-stream",
    }
}

struct KineProtocol;

impl ProtocolHandler for KineProtocol {
    fn load<'a>(
        &'a self,
        request: &'a mut Request,
        _done_chan: &mut DoneChannel,
        _context: &FetchContext,
    ) -> std::pin::Pin<Box<dyn std::future::Future<Output = Response> + Send + 'a>> {
        let url = request.current_url();
        let normalized = percent_decode(&normalize_path(url.path()));
        if debug_enabled() {
            eprintln!("[kine_servo] fetch {url} -> {normalized}");
        }
        let response = match resolve_file(&normalized) {
            Some(bytes) => {
                let mut response =
                    Response::new(url, ResourceFetchTiming::new(request.timing_type()));
                *response.body.lock() = ResponseBody::Done(bytes.as_ref().clone());
                if let Ok(value) = http::HeaderValue::from_str(mime_for_path(&normalized)) {
                    response.headers.insert(http::header::CONTENT_TYPE, value);
                }
                response.status = HttpStatus::default();
                response
            },
            None => Response::network_error(NetworkError::ResourceLoadError(format!(
                "kine: {normalized} not found"
            ))),
        };
        Box::pin(std::future::ready(response))
    }

    fn is_fetchable(&self) -> bool {
        true
    }

    fn is_secure(&self) -> bool {
        true
    }
}

struct KineResources;

impl embedder_traits::resources::ResourceReaderMethods for KineResources {
    fn read(&self, resource: embedder_traits::resources::Resource) -> embedder_traits::resources::ResourceBytes {
        let fallback: &dyn embedder_traits::resources::ResourceReaderMethods =
            &servo_default_resources::DefaultResourceReader;
        std::hint::black_box(fallback).read(resource)
    }

    fn sandbox_access_files(&self) -> Vec<PathBuf> {
        Vec::new()
    }

    fn sandbox_access_files_dirs(&self) -> Vec<PathBuf> {
        Vec::new()
    }
}

embedder_traits::submit_resource_reader!(&KineResources);

#[derive(Clone)]
struct Waker(Arc<AtomicBool>);

impl EventLoopWaker for Waker {
    fn clone_box(&self) -> Box<dyn EventLoopWaker> {
        Box::new(self.clone())
    }

    fn wake(&self) {
        self.0.store(true, Ordering::Relaxed);
    }
}

#[derive(Default)]
struct ViewDelegate {
    frame_ready: Cell<bool>,
    state: RefCell<HashMap<String, String>>,
}

impl ViewDelegate {
    fn state(&self, key: &str) -> Option<String> {
        self.state.borrow().get(key).cloned()
    }
}

const STATE_MARK: &str = "\u{1}kine:";

impl WebViewDelegate for ViewDelegate {
    fn notify_new_frame_ready(&self, _webview: WebView) {
        self.frame_ready.set(true);
    }

    fn notify_url_changed(&self, _webview: WebView, url: Url) {
        self.state.borrow_mut().clear();
        if debug_enabled() {
            eprintln!("[kine_servo] url {url}");
        }
    }

    fn notify_load_status_changed(&self, _webview: WebView, status: servo::LoadStatus) {
        if debug_enabled() {
            eprintln!("[kine_servo] load {status:?}");
        }
    }

    fn notify_crashed(&self, _webview: WebView, reason: String, _backtrace: Option<String>) {
        eprintln!("[kine_servo] crashed {reason}");
    }

    fn show_console_message(&self, _webview: WebView, level: servo::ConsoleLogLevel, message: String) {
        if let Some(rest) = message.strip_prefix(STATE_MARK) {
            if let Some((key, value)) = rest.split_once('\u{1}') {
                self.state.borrow_mut().insert(key.to_string(), value.to_string());
            }
            return;
        }
        if debug_enabled() {
            eprintln!("[kine_servo] console {level:?} {message}");
        }
    }
}

fn debug_enabled() -> bool {
    static DEBUG: OnceLock<bool> = OnceLock::new();
    *DEBUG.get_or_init(|| std::env::var_os("KINE_SERVO_DEBUG").is_some())
}

struct ViewState {
    webview: WebView,
    context: Rc<dyn RenderingContext>,
    gpu: Option<Rc<gpu::GpuContext>>,
    shared: Vec<gpu::SharedSlot>,
    latest_slot: Option<usize>,
    delegate: Rc<ViewDelegate>,
    width: u32,
    height: u32,
    rgba: Vec<u8>,
    pixel_width: u32,
    pixel_height: u32,
    pending_text: Option<String>,
    pending_url: Option<Url>,
    mouse: (f32, f32),
}

impl ViewState {
    fn navigate(&mut self, url: Url) {
        let ready = matches!(
            self.webview.load_status(),
            servo::LoadStatus::Complete
        ) && self.webview.url().is_some();
        if ready {
            self.webview.load(url);
            self.pending_url = None;
        } else {
            self.pending_url = Some(url);
        }
    }

    fn navigate_and_wait(&mut self, servo: &Servo, url: Url) {
        let local = url.scheme() == SCHEME || url.scheme() == "data";
        self.navigate(url.clone());
        if !local {
            return;
        }
        let deadline = Instant::now() + LOCAL_LOAD_TIMEOUT;
        while Instant::now() < deadline {
            servo.spin_event_loop();
            self.flush_navigation();
            let loaded = self.pending_url.is_none()
                && self.webview.url().as_ref() == Some(&url)
                && matches!(self.webview.load_status(), servo::LoadStatus::Complete);
            if loaded {
                break;
            }
            std::thread::sleep(Duration::from_micros(500));
        }
    }

    fn release_shared(&mut self) {
        if let Some(gpu) = &self.gpu {
            for slot in self.shared.drain(..) {
                gpu.release_slot(slot);
            }
        }
        self.shared.clear();
        self.latest_slot = None;
        if let Some(gpu) = &self.gpu {
            gpu.use_target(None);
        }
    }

    fn paint(&mut self) {
        if self.context.make_current().is_err() {
            return;
        }
        match (&self.gpu, self.shared.is_empty()) {
            (Some(gpu), false) => {
                let index = self.latest_slot.map(|i| (i + 1) % self.shared.len()).unwrap_or(0);
                let slot = &mut self.shared[index];
                gpu.begin_slot(slot);
                self.webview.paint();
                gpu.finish_slot(slot);
                self.latest_slot = Some(index);
            },
            _ => {
                if let Some(gpu) = &self.gpu {
                    gpu.use_target(None);
                }
                self.webview.paint();
                let size = self.context.size2d().to_i32();
                if let Some(image) = self.context.read_to_image(DeviceIntRect::from_size(size)) {
                    self.pixel_width = image.width();
                    self.pixel_height = image.height();
                    self.rgba = image.into_raw();
                }
            },
        }
    }

    fn has_frame(&self) -> bool {
        if self.shared.is_empty() { !self.rgba.is_empty() } else { self.latest_slot.is_some() }
    }

    fn flush_navigation(&mut self) {
        if let Some(url) = self.pending_url.take() {
            self.navigate(url);
        }
    }
}

struct Engine {
    servo: Servo,
    content: Rc<UserContentManager>,
    views: HashMap<u64, ViewState>,
    next_handle: u64,
}

thread_local! {
    static ENGINE: RefCell<Option<Engine>> = const { RefCell::new(None) };
}

fn with_engine<R>(f: impl FnOnce(&mut Engine) -> R) -> Option<R> {
    ENGINE.with(|engine| engine.borrow_mut().as_mut().map(f))
}

fn with_view<R>(handle: u64, f: impl FnOnce(&Servo, &mut ViewState) -> R) -> Option<R> {
    with_engine(|engine| {
        let Engine { servo, views, .. } = engine;
        views.get_mut(&handle).map(|view| f(servo, view))
    })
    .flatten()
}

fn initialize() -> bool {
    ENGINE.with(|engine| {
        if engine.borrow().is_some() {
            return true;
        }
        let _ = rustls::crypto::aws_lc_rs::default_provider().install_default();
        let mut registry = ProtocolRegistry::default();
        if registry.register(SCHEME, KineProtocol).is_err() {
            return false;
        }
        let mut preferences = Preferences::default();
        preferences.network_http_proxy_uri = String::new();
        preferences.network_https_proxy_uri = String::new();
        preferences.shell_background_color_rgba = [0.0, 0.0, 0.0, 0.0];
        let built = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
            ServoBuilder::default()
                .preferences(preferences)
                .protocol_registry(registry)
                .event_loop_waker(Box::new(Waker(Arc::new(AtomicBool::new(false)))))
                .build()
        }));
        let Ok(servo) = built else { return false };
        let content = Rc::new(UserContentManager::new(&servo));
        content.add_script(Rc::new(UserScript::new(COMPAT_SCRIPT.to_string(), None)));
        *engine.borrow_mut() = Some(Engine {
            servo,
            content,
            views: HashMap::new(),
            next_handle: 1,
        });
        true
    })
}

fn cstr<'a>(value: *const c_char) -> Option<&'a str> {
    if value.is_null() {
        return None;
    }
    unsafe { CStr::from_ptr(value) }.to_str().ok()
}

fn js_string(input: &str) -> String {
    let mut out = String::with_capacity(input.len() + 2);
    out.push('"');
    for ch in input.chars() {
        match ch {
            '\\' => out.push_str("\\\\"),
            '"' => out.push_str("\\\""),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            '\u{2028}' => out.push_str("\\u2028"),
            '\u{2029}' => out.push_str("\\u2029"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\u{:04x}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

fn js_value_to_string(value: &JSValue) -> String {
    match value {
        JSValue::Undefined => "undefined".into(),
        JSValue::Null => "null".into(),
        JSValue::Boolean(value) => value.to_string(),
        JSValue::Number(value) => {
            if value.fract() == 0.0 && value.abs() < 1e15 {
                format!("{}", *value as i64)
            } else {
                value.to_string()
            }
        },
        JSValue::String(value) => value.clone(),
        JSValue::Array(items) => items.iter().map(js_value_to_string).collect::<Vec<_>>().join(","),
        _ => String::new(),
    }
}

fn evaluate(servo: &Servo, webview: &WebView, script: &str) -> Option<String> {
    let result: Rc<RefCell<Option<Option<String>>>> = Rc::new(RefCell::new(None));
    let sink = result.clone();
    webview.evaluate_javascript(script, move |value| {
        *sink.borrow_mut() = Some(value.ok().map(|value| js_value_to_string(&value)));
    });
    let deadline = Instant::now() + EVALUATE_TIMEOUT;
    while result.borrow().is_none() && Instant::now() < deadline {
        servo.spin_event_loop();
        if result.borrow().is_none() {
            std::thread::sleep(Duration::from_micros(200));
        }
    }
    result.borrow_mut().take().flatten()
}

fn copy_result(value: &str, destination: *mut c_char, capacity: u64) {
    if destination.is_null() || capacity == 0 {
        return;
    }
    let bytes = value.as_bytes();
    let count = bytes.len().min(capacity as usize - 1);
    unsafe {
        std::ptr::copy_nonoverlapping(bytes.as_ptr(), destination as *mut u8, count);
        *destination.add(count) = 0;
    }
}

fn kine_url_for(base: &str) -> Option<Url> {
    if base.starts_with("file://") {
        Url::parse(&format!("{SCHEME}://app/{}", normalize_path(base))).ok()
    } else {
        Url::parse(base).ok()
    }
}

fn html_with_base(html: &str, base_url: &str) -> String {
    if base_url.is_empty() || html.to_ascii_lowercase().contains("<base") {
        return html.to_string();
    }
    let base = kine_url_for(base_url).map(|url| url.to_string()).unwrap_or_default();
    let tag = format!("<base href=\"{}\">", base.replace('"', ""));
    let lower = html.to_ascii_lowercase();
    if let Some(head) = lower.find("<head") {
        if let Some(close) = html[head..].find('>') {
            let mut out = html.to_string();
            out.insert_str(head + close + 1, &tag);
            return out;
        }
    }
    format!("{tag}{html}")
}

fn modifiers_from(bits: u32) -> Modifiers {
    let mut modifiers = Modifiers::empty();
    if bits & 1 != 0 {
        modifiers |= Modifiers::ALT;
    }
    if bits & 2 != 0 {
        modifiers |= Modifiers::CONTROL;
    }
    if bits & 4 != 0 {
        modifiers |= Modifiers::SHIFT;
    }
    if bits & 8 != 0 {
        modifiers |= Modifiers::META;
    }
    modifiers
}

fn printable(scancode: u32, shift: bool) -> Option<(Code, char)> {
    const LETTERS: [Code; 26] = [
        Code::KeyA, Code::KeyB, Code::KeyC, Code::KeyD, Code::KeyE, Code::KeyF, Code::KeyG,
        Code::KeyH, Code::KeyI, Code::KeyJ, Code::KeyK, Code::KeyL, Code::KeyM, Code::KeyN,
        Code::KeyO, Code::KeyP, Code::KeyQ, Code::KeyR, Code::KeyS, Code::KeyT, Code::KeyU,
        Code::KeyV, Code::KeyW, Code::KeyX, Code::KeyY, Code::KeyZ,
    ];
    const DIGITS: [Code; 10] = [
        Code::Digit1, Code::Digit2, Code::Digit3, Code::Digit4, Code::Digit5, Code::Digit6,
        Code::Digit7, Code::Digit8, Code::Digit9, Code::Digit0,
    ];
    if (4..=29).contains(&scancode) {
        let base = (b'a' + (scancode - 4) as u8) as char;
        let ch = if shift { base.to_ascii_uppercase() } else { base };
        return Some((LETTERS[(scancode - 4) as usize], ch));
    }
    if (30..=39).contains(&scancode) {
        let plain = b"1234567890"[(scancode - 30) as usize] as char;
        let shifted = b"!@#$%^&*()"[(scancode - 30) as usize] as char;
        return Some((DIGITS[(scancode - 30) as usize], if shift { shifted } else { plain }));
    }
    let (code, plain, shifted) = match scancode {
        44 => (Code::Space, ' ', ' '),
        45 => (Code::Minus, '-', '_'),
        46 => (Code::Equal, '=', '+'),
        47 => (Code::BracketLeft, '[', '{'),
        48 => (Code::BracketRight, ']', '}'),
        49 => (Code::Backslash, '\\', '|'),
        51 => (Code::Semicolon, ';', ':'),
        52 => (Code::Quote, '\'', '"'),
        53 => (Code::Backquote, '`', '~'),
        54 => (Code::Comma, ',', '<'),
        55 => (Code::Period, '.', '>'),
        56 => (Code::Slash, '/', '?'),
        84 => (Code::NumpadDivide, '/', '/'),
        85 => (Code::NumpadMultiply, '*', '*'),
        86 => (Code::NumpadSubtract, '-', '-'),
        87 => (Code::NumpadAdd, '+', '+'),
        98 => (Code::Numpad0, '0', '0'),
        _ => return None,
    };
    Some((code, if shift { shifted } else { plain }))
}

fn named(scancode: u32) -> Option<(Code, NamedKey, Location)> {
    const FUNCTION: [(Code, NamedKey); 12] = [
        (Code::F1, NamedKey::F1), (Code::F2, NamedKey::F2), (Code::F3, NamedKey::F3),
        (Code::F4, NamedKey::F4), (Code::F5, NamedKey::F5), (Code::F6, NamedKey::F6),
        (Code::F7, NamedKey::F7), (Code::F8, NamedKey::F8), (Code::F9, NamedKey::F9),
        (Code::F10, NamedKey::F10), (Code::F11, NamedKey::F11), (Code::F12, NamedKey::F12),
    ];
    if (58..=69).contains(&scancode) {
        let (code, key) = FUNCTION[(scancode - 58) as usize];
        return Some((code, key, Location::Standard));
    }
    let entry = match scancode {
        40 => (Code::Enter, NamedKey::Enter, Location::Standard),
        88 => (Code::NumpadEnter, NamedKey::Enter, Location::Numpad),
        104 => (Code::NumpadEnter, NamedKey::Enter, Location::Numpad),
        41 => (Code::Escape, NamedKey::Escape, Location::Standard),
        42 => (Code::Backspace, NamedKey::Backspace, Location::Standard),
        43 => (Code::Tab, NamedKey::Tab, Location::Standard),
        73 => (Code::Insert, NamedKey::Insert, Location::Standard),
        74 => (Code::Home, NamedKey::Home, Location::Standard),
        75 => (Code::PageUp, NamedKey::PageUp, Location::Standard),
        76 => (Code::Delete, NamedKey::Delete, Location::Standard),
        77 => (Code::End, NamedKey::End, Location::Standard),
        78 => (Code::PageDown, NamedKey::PageDown, Location::Standard),
        79 => (Code::ArrowRight, NamedKey::ArrowRight, Location::Standard),
        80 => (Code::ArrowLeft, NamedKey::ArrowLeft, Location::Standard),
        81 => (Code::ArrowDown, NamedKey::ArrowDown, Location::Standard),
        82 => (Code::ArrowUp, NamedKey::ArrowUp, Location::Standard),
        224 => (Code::ControlLeft, NamedKey::Control, Location::Left),
        225 => (Code::ShiftLeft, NamedKey::Shift, Location::Left),
        226 => (Code::AltLeft, NamedKey::Alt, Location::Left),
        227 => (Code::MetaLeft, NamedKey::Meta, Location::Left),
        228 => (Code::ControlRight, NamedKey::Control, Location::Right),
        229 => (Code::ShiftRight, NamedKey::Shift, Location::Right),
        230 => (Code::AltRight, NamedKey::Alt, Location::Right),
        231 => (Code::MetaRight, NamedKey::Meta, Location::Right),
        _ => return None,
    };
    Some(entry)
}

fn keyboard(state: KeyState, key: Key, code: Code, location: Location, modifiers: Modifiers) -> InputEvent {
    InputEvent::Keyboard(KeyboardEvent::new(keyboard_types::KeyboardEvent {
        state,
        key,
        code,
        location,
        modifiers,
        repeat: false,
        is_composing: false,
    }))
}

fn char_code(ch: char) -> Code {
    match ch.to_ascii_lowercase() {
        c @ 'a'..='z' => printable(4 + (c as u32 - 'a' as u32), false).map(|p| p.0).unwrap_or(Code::Unidentified),
        ' ' => Code::Space,
        _ => Code::Unidentified,
    }
}

fn create_context(size: PhysicalSize<u32>) -> Option<(Rc<dyn RenderingContext>, Option<Rc<gpu::GpuContext>>)> {
    if std::env::var_os("KINE_SERVO_SOFTWARE").is_none() {
        match gpu::GpuContext::new(size) {
            Ok(context) => {
                if debug_enabled() {
                    eprintln!("[kine_servo] gpu context: {} interop={}", context.renderer_name(), context.supports_interop());
                }
                let context = Rc::new(context);
                return Some((context.clone() as Rc<dyn RenderingContext>, Some(context)));
            },
            Err(error) => eprintln!("[kine_servo] GPU context unavailable ({error:?}); using software rendering"),
        }
    }
    let context = SoftwareRenderingContext::new(size).ok()?;
    Some((Rc::new(context) as Rc<dyn RenderingContext>, None))
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Is_GPU(handle: u64) -> bool {
    with_view(handle, |_, view| view.gpu.is_some()).unwrap_or(false)
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Get_Raster_Size(handle: u64, width: *mut u32, height: *mut u32) -> bool {
    with_view(handle, |_, view| {
        let size = view.context.size();
        unsafe {
            if !width.is_null() {
                *width = size.width;
            }
            if !height.is_null() {
                *height = size.height;
            }
        }
        true
    })
    .unwrap_or(false)
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Attach_Shared_Image(
    handle: u64,
    width: u32,
    height: u32,
    memory_fd: i32,
    allocation_size: u64,
    semaphore_fd: i32,
    device_uuid: *const u8,
    driver_uuid: *const u8,
) -> bool {
    let close = gpu::close_fd;
    if device_uuid.is_null() || driver_uuid.is_null() {
        close(memory_fd);
        close(semaphore_fd);
        return false;
    }
    let device = unsafe { *(device_uuid as *const [u8; 16]) };
    let driver = unsafe { *(driver_uuid as *const [u8; 16]) };
    let outcome = with_view(handle, |_, view| {
        let Some(gpu) = view.gpu.clone() else { return (false, false) };
        let size = view.context.size();
        if size.width != width || size.height != height || view.shared.len() >= 3 {
            return (false, false);
        }
        if view.context.make_current().is_err() || !gpu.matches_device(&device, &driver) {
            if debug_enabled() {
                eprintln!("[kine_servo] shared image rejected: GL and Vulkan devices differ");
            }
            return (false, false);
        }
        match gpu.import_slot(width, height, memory_fd, allocation_size, semaphore_fd) {
            Some(slot) => {
                view.shared.push(slot);
                view.latest_slot = None;
                view.delegate.frame_ready.set(true);
                (true, true)
            },
            None => {
                if debug_enabled() {
                    eprintln!("[kine_servo] shared image import failed");
                }
                (false, true)
            },
        }
    });
    let (attached, consumed) = outcome.unwrap_or((false, false));
    if !consumed {
        close(memory_fd);
        close(semaphore_fd);
    }
    attached
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Detach_Shared_Images(handle: u64) {
    with_view(handle, |_, view| {
        view.release_shared();
        view.rgba.clear();
        view.delegate.frame_ready.set(true);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Get_Shared_Frame(handle: u64, slot: *mut i32, needs_wait: *mut bool) -> bool {
    with_view(handle, |_, view| {
        let Some(index) = view.latest_slot else { return false };
        let wait = gpu::GpuContext::consume_signal(&mut view.shared[index]);
        unsafe {
            if !slot.is_null() {
                *slot = index as i32;
            }
            if !needs_wait.is_null() {
                *needs_wait = wait;
            }
        }
        true
    })
    .unwrap_or(false)
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Available() -> bool {
    true
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Register_Embedded_File(
    path: *const c_char,
    data: *const c_void,
    size: u64,
) -> bool {
    let Some(path) = cstr(path) else { return false };
    if path.is_empty() || data.is_null() || size == 0 {
        return false;
    }
    let bytes = unsafe { std::slice::from_raw_parts(data as *const u8, size as usize) }.to_vec();
    let key = normalize_path(path);
    match files().write() {
        Ok(mut map) => {
            map.insert(key, Arc::new(bytes));
            true
        },
        Err(_) => false,
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Initialize(root: *const c_char) -> bool {
    if let (Some(root), Ok(mut slot)) = (cstr(root), asset_root().write()) {
        if !root.is_empty() {
            *slot = Some(PathBuf::from(root));
        }
    }
    initialize()
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Shutdown() {
    let views = with_engine(|engine| std::mem::take(&mut engine.views));
    drop(views);
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Create_View(width: u32, height: u32) -> u64 {
    if width == 0 || height == 0 || width > u32::MAX / RASTER_SCALE || height > u32::MAX / RASTER_SCALE {
        return 0;
    }
    if !initialize() {
        return 0;
    }
    with_engine(|engine| {
        let size = PhysicalSize::new(width * RASTER_SCALE, height * RASTER_SCALE);
        let (context, gpu) = match create_context(size) {
            Some(pair) => pair,
            None => return 0,
        };
        if context.make_current().is_err() {
            return 0;
        }
        let delegate = Rc::new(ViewDelegate::default());
        let webview = WebViewBuilder::new(&engine.servo, context.clone())
            .hidpi_scale_factor(Scale::new(RASTER_SCALE as f32))
            .delegate(delegate.clone())
            .user_content_manager(engine.content.clone())
            .build();
        webview.show();
        let handle = engine.next_handle;
        engine.next_handle += 1;
        engine.views.insert(
            handle,
            ViewState {
                webview,
                context,
                gpu,
                shared: Vec::new(),
                latest_slot: None,
                delegate,
                width,
                height,
                rgba: Vec::new(),
                pixel_width: 0,
                pixel_height: 0,
                pending_text: None,
                pending_url: None,
                mouse: (0.0, 0.0),
            },
        );
        handle
    })
    .unwrap_or(0)
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Destroy_View(handle: u64) {
    let view = with_engine(|engine| engine.views.remove(&handle)).flatten();
    if let Some(mut view) = view {
        view.release_shared();
        let _ = view.context.make_current();
        drop(view);
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Resize_View(handle: u64, width: u32, height: u32) -> bool {
    if width == 0 || height == 0 || width > u32::MAX / RASTER_SCALE || height > u32::MAX / RASTER_SCALE {
        return false;
    }
    with_view(handle, |_, view| {
        let size = PhysicalSize::new(width * RASTER_SCALE, height * RASTER_SCALE);
        view.release_shared();
        let _ = view.context.make_current();
        view.webview.resize(size);
        view.width = width;
        view.height = height;
        view.rgba.clear();
        view.pixel_width = 0;
        view.pixel_height = 0;
        true
    })
    .unwrap_or(false)
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Load_HTML(
    handle: u64,
    html: *const c_char,
    base_url: *const c_char,
) -> bool {
    let Some(html) = cstr(html) else { return false };
    let base = cstr(base_url).unwrap_or("");
    with_view(handle, |servo, view| {
        if base.starts_with("file://") {
            let key = normalize_path(base);
            if !key.is_empty() {
                if let Ok(mut map) = files().write() {
                    map.insert(key, Arc::new(html.as_bytes().to_vec()));
                }
                if let Some(url) = kine_url_for(base) {
                    view.navigate_and_wait(servo, url);
                    return true;
                }
            }
        }
        let document = html_with_base(html, base);
        let key = format!("__kine_inline_{handle}.html");
        if let Ok(mut map) = files().write() {
            map.insert(key.clone(), Arc::new(document.into_bytes()));
        }
        match Url::parse(&format!("{SCHEME}://app/{key}")) {
            Ok(url) => {
                view.navigate_and_wait(servo, url);
                true
            },
            Err(_) => false,
        }
    })
    .unwrap_or(false)
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Load_URL(handle: u64, url: *const c_char) -> bool {
    let Some(url) = cstr(url).and_then(kine_url_for) else { return false };
    with_view(handle, |servo, view| {
        view.navigate_and_wait(servo, url);
        true
    })
    .unwrap_or(false)
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Set_Text(handle: u64, text: *const c_char) -> bool {
    let text = cstr(text).unwrap_or("").to_string();
    with_view(handle, |_, view| {
        if view.delegate.state("ready").is_some() {
            view.delegate.state.borrow_mut().insert("text".into(), text.clone());
        }
        view.pending_text = Some(text);
        true
    })
    .unwrap_or(false)
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Get_State(handle: u64, key: *const c_char, destination: *mut c_char, capacity: u64) -> bool {
    let Some(key) = cstr(key) else {
        copy_result("", destination, capacity);
        return false;
    };
    let value = with_view(handle, |_, view| view.delegate.state(key)).flatten();
    copy_result(value.as_deref().unwrap_or(""), destination, capacity);
    value.is_some()
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Get_Text(handle: u64, destination: *mut c_char, capacity: u64) -> u64 {
    let value = with_view(handle, |servo, view| {
        if let Some(text) = view.delegate.state("text") {
            return Some(text);
        }
        evaluate(servo, &view.webview, "window.__kineGetText ? window.__kineGetText() : ''")
    })
    .flatten()
    .unwrap_or_default();
    copy_result(&value, destination, capacity);
    value.len() as u64
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Evaluate(
    handle: u64,
    script: *const c_char,
    destination: *mut c_char,
    capacity: u64,
) -> bool {
    let Some(script) = cstr(script) else {
        copy_result("", destination, capacity);
        return false;
    };
    if destination.is_null() || capacity == 0 {
        return with_view(handle, |_, view| view.webview.evaluate_javascript(script, |_| {})).is_some();
    }
    match with_view(handle, |servo, view| evaluate(servo, &view.webview, script)) {
        Some(value) => {
            copy_result(&value.unwrap_or_default(), destination, capacity);
            true
        },
        None => {
            copy_result("", destination, capacity);
            false
        },
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Render_View(handle: u64) -> bool {
    with_view(handle, |servo, view| {
        servo.spin_event_loop();
        view.flush_navigation();
        if let Some(text) = view.pending_text.clone() {
            let ready = view.delegate.state("ready").is_some()
                || evaluate(servo, &view.webview, "typeof window.__kineSetText === 'function' ? '1' : '0'").as_deref() == Some("1");
            if ready {
                let script = format!("window.__kineSetText({});", js_string(&text));
                view.webview.evaluate_javascript(&script, |_| {});
                view.pending_text = None;
            }
        }
        if view.delegate.frame_ready.replace(false) || !view.has_frame() {
            view.paint();
        }
        view.has_frame()
    })
    .unwrap_or(false)
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Get_Pixels(
    handle: u64,
    width: *mut i32,
    height: *mut i32,
    row_bytes: *mut u32,
) -> *const u8 {
    with_view(handle, |_, view| {
        if view.rgba.is_empty() {
            return std::ptr::null();
        }
        unsafe {
            if !width.is_null() {
                *width = view.pixel_width as i32;
            }
            if !height.is_null() {
                *height = view.pixel_height as i32;
            }
            if !row_bytes.is_null() {
                *row_bytes = view.pixel_width * 4;
            }
        }
        view.rgba.as_ptr()
    })
    .unwrap_or(std::ptr::null())
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Focus(handle: u64, focused: bool) {
    with_view(handle, |_, view| view.webview.set_focused(focused));
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Mouse(handle: u64, event_type: i32, x: i32, y: i32, button: i32) {
    with_view(handle, |_, view| {
        view.mouse = (x as f32, y as f32);
        let point = WebViewPoint::Page(Point2D::new(x as f32, y as f32));
        let button = match button {
            0 => MouseButton::Primary,
            1 => MouseButton::Secondary,
            2 => MouseButton::Auxiliary,
            _ => MouseButton::Primary,
        };
        let event = match event_type {
            1 => InputEvent::MouseButton(MouseButtonEvent::new(MouseButtonAction::Down, button, point)),
            2 => InputEvent::MouseButton(MouseButtonEvent::new(MouseButtonAction::Up, button, point)),
            _ => InputEvent::MouseMove(MouseMoveEvent::new(point)),
        };
        view.webview.notify_input_event(event);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Scroll(handle: u64, delta_x: f32, delta_y: f32) {
    with_view(handle, |_, view| {
        if delta_x == 0.0 && delta_y == 0.0 {
            return;
        }
        let point = WebViewPoint::Page(Point2D::new(view.mouse.0, view.mouse.1));
        let delta = WheelDelta {
            x: (delta_x * SCROLL_PIXELS_PER_UNIT) as f64,
            y: (delta_y * SCROLL_PIXELS_PER_UNIT) as f64,
            z: 0.0,
            mode: WheelMode::DeltaPixel,
        };
        view.webview
            .notify_input_event(InputEvent::Wheel(WheelEvent::new(delta, point, Modifiers::empty())));
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Key(handle: u64, event_type: i32, scancode: i32, modifiers: u32) {
    let modifiers = modifiers_from(modifiers);
    let state = if event_type == 1 { KeyState::Up } else { KeyState::Down };
    let scancode = scancode.max(0) as u32;
    let shortcut = modifiers.intersects(Modifiers::CONTROL | Modifiers::ALT | Modifiers::META);
    let event = if let Some((code, key, location)) = named(scancode) {
        keyboard(state, Key::Named(key), code, location, modifiers)
    } else if let Some((code, ch)) = printable(scancode, modifiers.contains(Modifiers::SHIFT)) {
        if !shortcut {
            return;
        }
        keyboard(state, Key::Character(ch.to_string()), code, Location::Standard, modifiers)
    } else {
        return;
    };
    with_view(handle, |_, view| {
        view.webview.notify_input_event(event);
    });
}

#[unsafe(no_mangle)]
pub extern "C" fn Kine_Html_Text(handle: u64, utf8_text: *const c_char) {
    let Some(text) = cstr(utf8_text) else { return };
    if text.is_empty() {
        return;
    }
    with_view(handle, |_, view| {
        let simple = text.chars().count() == 1 && text.chars().all(|ch| ch.is_ascii() && !ch.is_ascii_control());
        if simple {
            let ch = text.chars().next().unwrap_or(' ');
            let code = char_code(ch);
            let modifiers = if ch.is_ascii_uppercase() { Modifiers::SHIFT } else { Modifiers::empty() };
            for state in [KeyState::Down, KeyState::Up] {
                view.webview.notify_input_event(keyboard(
                    state,
                    Key::Character(text.to_string()),
                    code,
                    Location::Standard,
                    modifiers,
                ));
            }
        } else {
            view.webview
                .notify_input_event(InputEvent::Ime(ImeEvent::Commit(text.to_string())));
        }
    });
}
