use std::ffi::{CString, c_char};
use std::path::PathBuf;
use std::time::{Duration, Instant};

use kine_servo::*;

struct Probe {
    view: u64,
    failures: Vec<String>,
}

fn c(value: &str) -> CString {
    CString::new(value).expect("nul")
}

impl Probe {
    fn eval(&self, script: &str) -> String {
        let mut buffer = vec![0 as c_char; 1 << 20];
        let script = c(script);
        Kine_Html_Evaluate(self.view, script.as_ptr(), buffer.as_mut_ptr(), buffer.len() as u64);
        unsafe { std::ffi::CStr::from_ptr(buffer.as_ptr()) }.to_string_lossy().into_owned()
    }

    fn text(&self) -> String {
        let mut buffer = vec![0 as c_char; 1 << 20];
        Kine_Html_Get_Text(self.view, buffer.as_mut_ptr(), buffer.len() as u64);
        unsafe { std::ffi::CStr::from_ptr(buffer.as_ptr()) }.to_string_lossy().into_owned()
    }

    fn pump(&self, frames: u32) {
        for _ in 0..frames {
            Kine_Html_Render_View(self.view);
            std::thread::sleep(Duration::from_millis(16));
        }
    }

    fn key(&self, scancode: i32, modifiers: u32) {
        Kine_Html_Key(self.view, 0, scancode, modifiers);
        Kine_Html_Key(self.view, 1, scancode, modifiers);
        self.pump(2);
    }

    fn type_text(&self, text: &str) {
        for ch in text.chars() {
            if ch == '\n' {
                self.key(40, 0);
                continue;
            }
            let value = c(&ch.to_string());
            Kine_Html_Text(self.view, value.as_ptr());
            self.pump(1);
        }
        self.pump(3);
    }

    fn click(&self, x: i32, y: i32) {
        Kine_Html_Mouse(self.view, 0, x, y, 0);
        Kine_Html_Mouse(self.view, 1, x, y, 0);
        Kine_Html_Mouse(self.view, 2, x, y, 0);
        self.pump(3);
    }

    fn set_text(&self, text: &str) {
        let value = c(text);
        Kine_Html_Set_Text(self.view, value.as_ptr());
        self.pump(4);
    }

    fn check(&mut self, name: &str, ok: bool, detail: impl AsRef<str>) {
        println!("[{}] {name}: {}", if ok { "PASS" } else { "FAIL" }, detail.as_ref());
        if !ok {
            self.failures.push(name.to_string());
        }
    }

    fn screenshot(&self, path: &str) {
        let (mut width, mut height, mut row) = (0i32, 0i32, 0u32);
        let pixels = Kine_Html_Get_Pixels(self.view, &mut width, &mut height, &mut row);
        if pixels.is_null() || width <= 0 || height <= 0 {
            println!("no pixels for screenshot");
            return;
        }
        let bytes = unsafe { std::slice::from_raw_parts(pixels, (row as usize) * height as usize) };
        let mut out = format!("P6\n{width} {height}\n255\n").into_bytes();
        for y in 0..height as usize {
            for x in 0..width as usize {
                let index = y * row as usize + x * 4;
                out.extend_from_slice(&bytes[index..index + 3]);
            }
        }
        let _ = std::fs::write(path, out);
        println!("screenshot {width}x{height} -> {path}");
    }
}

fn monaco_html(repo: &PathBuf) -> String {
    let source = std::fs::read_to_string(repo.join("src/engine/classes/TextBox.odin")).expect("TextBox.odin");
    let start = source.find("TEXTBOX_MONACO_HTML :: `").expect("html start") + "TEXTBOX_MONACO_HTML :: `".len();
    let end = source[start..].find('`').expect("html end") + start;
    source[start..end].to_string()
}

fn main() {
    let repo = PathBuf::from(std::env::args().nth(1).unwrap_or_else(|| ".".into()));
    let out_dir = PathBuf::from(std::env::args().nth(2).unwrap_or_else(|| ".".into()));
    let assets = repo.join("src/engine/assets");
    let root = c(assets.to_str().unwrap());

    let started = Instant::now();
    assert!(Kine_Html_Initialize(root.as_ptr()), "initialize failed");
    println!("initialize: {:?}", started.elapsed());

    let view = Kine_Html_Create_View(900, 600);
    assert!(view != 0, "create view failed");
    let mut probe = Probe { view, failures: Vec::new() };

    if let Ok(url) = std::env::var("KINE_PROBE_URL") {
        let url = c(&url);
        Kine_Html_Load_URL(view, url.as_ptr());
        probe.pump(120);
        println!("probe url: {}", probe.eval("location.href + ' body=' + document.body.innerHTML.length"));
        if let Ok(expression) = std::env::var("KINE_PROBE_EVAL") {
            println!("probe eval: {}", probe.eval(&expression));
        }
        let (mut w, mut h, mut row) = (0i32, 0i32, 0u32);
        let pixels = Kine_Html_Get_Pixels(view, &mut w, &mut h, &mut row);
        if !pixels.is_null() {
            let bytes = unsafe { std::slice::from_raw_parts(pixels, (row as usize) * h as usize) };
            let at = |x: usize, y: usize| { let i = y * row as usize + x * 4; [bytes[i], bytes[i + 1], bytes[i + 2], bytes[i + 3]] };
            println!("pixel top-left {:?} center {:?} size {w}x{h}", at(4, 4), at(w as usize / 2, h as usize / 2));
        }
        std::process::exit(0);
    }
    let script = std::fs::read(assets.join("monaco-kinemium.js")).expect("monaco-kinemium.js");
    let name = c("kinemium-monaco.js");
    assert!(Kine_Html_Register_Embedded_File(name.as_ptr(), script.as_ptr() as *const _, script.len() as u64));
    let html = c(&monaco_html(&repo));
    let base = c("file:///__kine_monaco.html");
    assert!(Kine_Html_Load_HTML(view, html.as_ptr(), base.as_ptr()));

    let load_started = Instant::now();
    let mut ready = false;
    while load_started.elapsed() < Duration::from_secs(60) {
        probe.pump(1);
        if probe.eval("window.__kineEditorReady === true ? '1' : '0'") == "1" {
            ready = true;
            break;
        }
    }
    let load_time = load_started.elapsed();
    probe.check("editor ready", ready, format!("{load_time:?}"));
    if !ready {
        println!("monaco global: {}", probe.eval("typeof monaco + ' require=' + typeof require + ' body=' + document.body.innerHTML.length"));
        probe.screenshot(out_dir.join("servo_monaco_fail.ppm").to_str().unwrap());
        std::process::exit(1);
    }

    probe.eval("window.__kineSetLanguage&&window.__kineSetLanguage('kinemium')");
    probe.pump(5);
    let compat = probe.eval("[window.__kineRangeShim,window.__kineClipboardShim,window.__kineCanvasShim].join(',')");
    probe.check("compat shims loaded", compat == "true,true,true", &compat);
    if std::env::var_os("KINE_PROBE_BENCH").is_some() {
        bench(&probe, view, &monaco_html(&repo));
        Kine_Html_Destroy_View(view);
        Kine_Html_Shutdown();
        return;
    }
    probe.pump(30);
    let icons = probe.eval("(function(){function w(f){var s=document.createElement('span');s.style.cssText='position:absolute;white-space:pre;font:16px '+f;s.textContent=String.fromCharCode(0xEA60,0xEB51,0xEA76);document.body.appendChild(s);var r=s.getBoundingClientRect().width;s.remove();return r}return w('codicon')+' vs '+w('serif')})()");
    let icon_widths: Vec<f64> = icons.split(" vs ").filter_map(|v| v.parse().ok()).collect();
    probe.check("codicon font applied", icon_widths.len() == 2 && icon_widths[0] != icon_widths[1], &icons);

    probe.eval("window.__probeRaf=0;(function f(){window.__probeRaf++;if(window.__probeRaf<100000)requestAnimationFrame(f)})();''");
    probe.pump(60);
    let raf = probe.eval("String(window.__probeRaf)");
    probe.check("animation frames tick", raf.parse::<u32>().unwrap_or(0) >= 20, format!("{raf} frames in 60 pumps"));
    probe.set_text("local x = 1\n");
    probe.check("set/get text", probe.text() == "local x = 1\n", format!("{:?}", probe.text()));

    Kine_Html_Focus(view, true);
    probe.click(300, 60);
    probe.eval("window.__kineEditor.focus(); window.__kineEditor.setPosition({lineNumber:2,column:1}); ''");
    probe.pump(3);
    probe.check(
        "editor focused",
        probe.eval("window.__kineEditor.hasTextFocus() ? '1' : '0'") == "1",
        probe.eval("document.activeElement ? document.activeElement.tagName + '.' + document.activeElement.className : 'none'"),
    );

    probe.type_text("print(\"hi\")");
    let text = probe.text();
    probe.check("typing", text.contains("print(\"hi\")"), format!("{text:?}"));

    probe.set_text("");
    probe.eval("window.__kineEditor.focus(); ''");
    probe.type_text("local function f()");
    probe.key(40, 0);
    probe.type_text("return 1");
    let text = probe.text();
    probe.check("enter indents inside function", text.contains("local function f()\n\treturn 1") || text.contains("local function f()\n    return 1"), format!("{text:?}"));

    probe.key(42, 0);
    probe.key(42, 0);
    let text = probe.text();
    probe.check("backspace", text.ends_with("return"), format!("{text:?}"));

    probe.key(4, 2);
    probe.type_text("z");
    let text = probe.text();
    probe.check("ctrl+a then type", text == "z", format!("{text:?}"));

    probe.set_text("abc");
    probe.eval("window.__kineEditor.focus(); window.__kineEditor.setPosition({lineNumber:1,column:4}); ''");
    probe.key(80, 0);
    probe.key(80, 0);
    probe.type_text("X");
    let text = probe.text();
    probe.check("arrow keys", text == "aXbc", format!("{text:?}"));

    probe.set_text("");
    probe.eval("window.__kineEditor.focus(); ''");
    probe.type_text("game.");
    probe.pump(30);
    let suggest = probe.eval("(function(){var w=document.querySelector('.suggest-widget');return w?(w.classList.contains('visible')?'visible ':'hidden ')+w.querySelectorAll('.monaco-list-row').length:'none';})()");
    let placed = probe.eval("(function(){var w=document.querySelector('.suggest-widget');if(!w)return 'none';var r=w.getBoundingClientRect();return getComputedStyle(w).visibility+' '+Math.round(r.top)+'/'+innerHeight})()");
    probe.check("completion popup", suggest.starts_with("visible") && placed.starts_with("visible "), format!("{suggest} {placed}"));
    if !suggest.starts_with("visible") {
        println!("  language: {}", probe.eval("window.__kineEditor.getModel().getLanguageId()"));
        println!("  kinemium registered: {}", probe.eval("String(monaco.languages.getLanguages().some(function(l){return l.id==='kinemium'}))"));
        println!("  kine globals: {}", probe.eval("Object.keys(window).filter(function(k){return /kine|Kine/.test(k)}).join(',')"));
        probe.eval("window.__kineErrors=[];window.addEventListener('error',function(e){window.__kineErrors.push(String(e.message))});''");
        probe.eval("window.__kineEditor.focus();window.__kineEditor.trigger('probe','editor.action.triggerSuggest',{});''");
        probe.pump(40);
        println!("  after triggerSuggest: {}", probe.eval("(function(){var w=document.querySelector('.suggest-widget');return w?w.className+' rows='+w.querySelectorAll('.monaco-list-row').length:'none';})()"));
        println!("  errors: {}", probe.eval("window.__kineErrors.join(' | ')"));
        println!("  quickSuggestions: {}", probe.eval("JSON.stringify(window.__kineEditor.getOption(monaco.editor.EditorOption.quickSuggestions))"));
    }
    probe.key(41, 0);

    probe.set_text("local Players = 1\nlocal car = 2\n");
    probe.pump(10);
    let points = probe.eval("(function(){var e=window.__kineEditor,d=e.getDomNode().getBoundingClientRect();function p(l,c){var v=e.getScrolledVisiblePosition({lineNumber:l,column:c});return Math.round(d.left+v.left)+','+Math.round(d.top+v.top+v.height/2)}return p(1,7)+','+p(2,10)})()");
    let coords: Vec<i32> = points.split(',').filter_map(|v| v.parse().ok()).collect();
    if coords.len() == 4 {
        Kine_Html_Mouse(view, 0, coords[0], coords[1], 0);
        Kine_Html_Mouse(view, 1, coords[0], coords[1], 0);
        probe.pump(2);
        for step in 1..=6 {
            let x = coords[0] + (coords[2] - coords[0]) * step / 6;
            let y = coords[1] + (coords[3] - coords[1]) * step / 6;
            Kine_Html_Mouse(view, 0, x, y, 0);
            probe.pump(1);
        }
        Kine_Html_Mouse(view, 2, coords[2], coords[3], 0);
        probe.pump(3);
    }
    let selected = probe.eval("window.__kineEditor.getModel().getValueInRange(window.__kineEditor.getSelection())");
    probe.check("mouse drag selects", selected == "Players = 1\nlocal car", format!("{points} -> {selected:?}"));
    probe.key(6, 2);
    probe.key(77, 2);
    probe.key(25, 2);
    probe.pump(5);
    let pasted = probe.text();
    probe.check("copy paste plain text", pasted.ends_with("= 2\nPlayers = 1\nlocal car") && !pasted.contains("\"version\""), format!("{pasted:?}"));

    probe.set_text("local c = Color3.fromRGB(255, 0, 0)\n");
    let mut colors = String::new();
    for _ in 0..18 {
        probe.pump(10);
        colors = probe.eval("String(document.querySelectorAll('.colorpicker-color-decoration').length)");
        if colors != "0" && !colors.is_empty() {
            break;
        }
    }
    probe.check("color decorator", colors != "0" && !colors.is_empty(), &colors);
    if colors == "0" {
        println!("  colorDecorators: {}", probe.eval("String(window.__kineEditor.getOption(monaco.editor.EditorOption.colorDecorators))"));
        println!("  decoration classes: {}", probe.eval("Array.from(new Set(window.__kineEditor.getModel().getAllDecorations().map(function(d){return d.options.className||d.options.inlineClassName||d.options.beforeContentClassName||''}))).join(',')"));
    }
    let swatch = probe.eval("(function(){var d=document.querySelector('.colorpicker-color-decoration');if(!d)return '';var r=d.getBoundingClientRect();return Math.round(r.left+r.width/2)+','+Math.round(r.top+r.height/2)})()");
    if let Some((x, y)) = swatch.split_once(',') {
        probe.click(x.parse().unwrap_or(0), y.parse().unwrap_or(0));
        probe.pump(30);
        let picker = probe.eval("String(!!document.querySelector('.colorpicker-widget'))");
        probe.eval("window.__probeRaf=0;(function f(){window.__probeRaf++;if(window.__probeRaf<100000)requestAnimationFrame(f)})();''");
        probe.pump(60);
        let raf = probe.eval("String(window.__probeRaf)");
        probe.check("animation frames tick with colour picker open", picker == "true" && raf.parse::<u32>().unwrap_or(0) >= 20, format!("picker={picker} {raf} frames in 60 pumps"));
        probe.key(41, 0);
        probe.pump(10);
    }

    let minimap = probe.eval("String(document.querySelectorAll('.minimap canvas').length)");
    probe.check("minimap", minimap != "0" && !minimap.is_empty(), &minimap);

    let long: String = (0..300).map(|i| format!("local v{i} = {i}\n")).collect();
    probe.set_text(&long);
    probe.pump(10);
    Kine_Html_Mouse(view, 0, 300, 300, -1);
    for _ in 0..10 {
        Kine_Html_Scroll(view, 0.0, -60.0);
        probe.pump(2);
    }
    probe.pump(10);
    let scroll_down = probe.eval("String(window.__kineEditor.getScrollTop())");
    if scroll_down == "0" {
        probe.eval("window.__wheel=[];document.addEventListener('wheel',function(e){window.__wheel.push(e.deltaY+'@'+e.clientX+','+e.clientY+' '+(e.target&&e.target.className))},true);''");
        Kine_Html_Scroll(view, 0.0, -60.0);
        probe.pump(10);
        println!("  wheel events: {}", probe.eval("window.__wheel.join(' | ')"));
    }
    probe.check("wheel scroll (negative delta scrolls down)", scroll_down.parse::<f64>().unwrap_or(0.0) > 0.0, &scroll_down);

    probe.eval("window.__kineEditor.setScrollTop(0); window.__kineZoom && window.__kineZoom(0); ''");
    probe.set_text(&monaco_html(&repo)[..2000.min(monaco_html(&repo).len())]);
    probe.pump(20);

    let mut samples = Vec::new();
    for i in 0..120 {
        if i % 4 == 0 {
            let value = c("a");
            Kine_Html_Text(view, value.as_ptr());
        }
        let frame = Instant::now();
        Kine_Html_Render_View(view);
        samples.push(frame.elapsed());
        std::thread::sleep(Duration::from_millis(16));
    }
    samples.sort();
    let average = samples.iter().sum::<Duration>() / samples.len() as u32;
    println!("render_view avg {:?} p50 {:?} p95 {:?} max {:?}", average, samples[60], samples[114], samples[119]);

    probe.pump(10);
    probe.screenshot(out_dir.join("servo_monaco.ppm").to_str().unwrap());

    let samples_by_language = [
        ("json", "{\n  \"name\": \"value\",\n  \"count\": 3\n}\n"),
        ("cpp", "#include <vector>\nint main() {\n    return 0;\n}\n"),
        ("csharp", "using System;\nclass Program {\n    static void Main() { }\n}\n"),
        ("plaintext", "plain words only\n"),
    ];
    for (language, sample) in samples_by_language {
        probe.eval(&format!("window.__kineSetLanguage('{language}'); ''"));
        probe.set_text(sample);
        probe.eval("window.__kineEditor.focus(); window.__kineEditor.setPosition({lineNumber:1,column:1}); ''");
        probe.type_text("x");
        probe.key(44, 2);
        probe.pump(60);
        probe.key(41, 0);
        let id = probe.eval("window.__kineEditor.getModel().getLanguageId()");
        let colours = probe.eval("String(new Set(Array.from(document.querySelectorAll('.view-lines span[class*=mtk]')).map(function(e){return e.className})).size)");
        let coloured = colours.parse::<u32>().unwrap_or(0);
        let ok = id == language && (language == "plaintext" || coloured >= 2);
        probe.check(&format!("language {language}"), ok, format!("id={id} token classes={colours}"));
    }
    probe.set_text("local x = 1\n");
    probe.eval("window.__kineSetLanguage('kinemium'); ''");
    probe.pump(10);

    Kine_Html_Destroy_View(view);
    Kine_Html_Shutdown();
    if probe.failures.is_empty() {
        println!("KINE_SERVO_PROBE_PASSED");
    } else {
        println!("KINE_SERVO_PROBE_FAILED: {:?}", probe.failures);
        std::process::exit(1);
    }
}

fn bench(probe: &Probe, view: u64, source: &str) {
    let long: String = source.lines().cycle().take(1500).map(|l| format!("{l}\n")).collect();
    probe.set_text(&long);
    probe.pump(30);
    probe.eval("window.__kineEditor.focus(); window.__kineEditor.setPosition({lineNumber:700,column:1}); ''");
    probe.pump(10);
    let typed = "local value = game:GetService(\"Players\") ";
    let mut frames = Vec::new();
    let mut render = Vec::new();
    let mut sync = Vec::new();
    let mut input = Vec::new();
    let mut chars = typed.chars().cycle();
    let started = Instant::now();
    let mut last_sync = Instant::now();
    for frame in 0..360 {
        let frame_start = Instant::now();
        if frame % 3 == 0 {
            let t = Instant::now();
            let value = c(&chars.next().unwrap().to_string());
            Kine_Html_Text(view, value.as_ptr());
            input.push(t.elapsed());
        }
        let t = Instant::now();
        Kine_Html_Render_View(view);
        render.push(t.elapsed());
        if last_sync.elapsed() >= Duration::from_millis(120) {
            last_sync = Instant::now();
            let t = Instant::now();
            let mut small = vec![0 as c_char; 96];
            let key = c("ready");
            Kine_Html_Get_State(view, key.as_ptr(), small.as_mut_ptr(), small.len() as u64);
            let _ = probe.text();
            let key = c("selection");
            Kine_Html_Get_State(view, key.as_ptr(), small.as_mut_ptr(), small.len() as u64);
            sync.push(t.elapsed());
        }
        let spent = frame_start.elapsed();
        frames.push(spent);
        if spent < Duration::from_millis(16) {
            std::thread::sleep(Duration::from_millis(16) - spent);
        }
    }
    fn stats(name: &str, v: &mut Vec<Duration>) {
        v.sort();
        let n = v.len();
        if n == 0 { return; }
        let avg = v.iter().sum::<Duration>() / n as u32;
        println!("bench {name}: n={n} avg={avg:?} p50={:?} p95={:?} max={:?}", v[n / 2], v[n * 95 / 100], v[n - 1]);
    }
    println!("bench wall {:?}", started.elapsed());
    stats("frame", &mut frames);
    stats("render_view", &mut render);
    stats("sync", &mut sync);
    stats("text input", &mut input);
    let over = frames.iter().filter(|d| **d > Duration::from_millis(16)).count();
    println!("bench frames over 16ms: {over}/{}", frames.len());
    let mut buffer = vec![0 as c_char; 96];
    let key = c("selection");
    Kine_Html_Get_State(view, key.as_ptr(), buffer.as_mut_ptr(), buffer.len() as u64);
    let cached = unsafe { std::ffi::CStr::from_ptr(buffer.as_ptr()) }.to_string_lossy().into_owned();
    let live = probe.eval("(()=>{const e=window.__kineEditor,m=e.getModel(),s=e.getSelection();return m.getOffsetAt(e.getPosition())+','+m.getOffsetAt(s.getStartPosition())+','+m.getOffsetAt(s.getEndPosition());})()");
    let cached_text = probe.text();
    let live_text = probe.eval("window.__kineEditor.getValue()");
    if let Ok(pre) = std::env::var("KINE_PROBE_BENCH_PRE") {
        probe.eval(&pre);
    }
    let mut latencies = Vec::new();
    let digest = || {
        let (mut w, mut h, mut row) = (0i32, 0i32, 0u32);
        let pixels = Kine_Html_Get_Pixels(view, &mut w, &mut h, &mut row);
        if pixels.is_null() { return 0u64; }
        let bytes = unsafe { std::slice::from_raw_parts(pixels, (row as usize) * h as usize) };
        bytes.iter().step_by(7).fold(1469598103934665603u64, |acc, b| (acc ^ *b as u64).wrapping_mul(1099511628211))
    };
    let mut frame_counts = Vec::new();
    probe.eval("window.__kineEditor.updateOptions({cursorBlinking:'solid'});''");
    probe.pump(20);
    for _sample in 0..30 {
        for _ in 0..3 {
            Kine_Html_Render_View(view);
            std::thread::sleep(Duration::from_micros(16667));
        }
        let before = digest();
        let value = c("x");
        let t = Instant::now();
        Kine_Html_Text(view, value.as_ptr());
        let mut frames = 0u32;
        while frames < 30 {
            let frame_start = Instant::now();
            Kine_Html_Render_View(view);
            frames += 1;
            if digest() != before { break; }
            let spent = frame_start.elapsed();
            if spent < Duration::from_micros(16667) {
                std::thread::sleep(Duration::from_micros(16667) - spent);
            }
        }
        latencies.push(t.elapsed());
        frame_counts.push(frames);
    }
    stats("keystroke to pixels (60Hz engine cadence)", &mut latencies);
    frame_counts.sort();
    println!("bench keystroke frames: {:?}", frame_counts);
    probe.eval("window.__lat=[];var ta=document.querySelector('textarea.inputarea');var t0=0;ta.addEventListener('keydown',function(){t0=performance.now()},true);ta.addEventListener('input',function(){var ti=performance.now();if(!t0)t0=ti;window.__latInput=ti},true);window.__kineEditor.onDidChangeModelContent(function(){var tm=performance.now();requestAnimationFrame(function(){var tr=performance.now();setTimeout(function(){window.__lat.push([(window.__latInput-t0).toFixed(1),(tm-window.__latInput).toFixed(1),(tr-tm).toFixed(1),(performance.now()-tr).toFixed(1)].join('/'));t0=0},0)})});''");
    for _ in 0..8 {
        let value = c("y");
        Kine_Html_Text(view, value.as_ptr());
        probe.pump(15);
    }
    println!("bench page timeline keydown->input/input->model/model->raf/raf->task (ms): {}", probe.eval("window.__lat.join(' ')"));
    println!("bench state cache: selection {} text {}", if cached == live { "matches" } else { "STALE" }, if cached_text == live_text { "matches" } else { "STALE" });
}
