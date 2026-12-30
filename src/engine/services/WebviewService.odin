package services
// wire:service

import "core:fmt"
import "core:mem"
import "core:encoding/json"
import "core:net"
import "core:strings"
import "core:sync"
import "core:thread"
import "core:time"


import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import tracy "../util/odin-tracy"
import vm "../vm"

WebviewService_Class := classes.Class_Info {
	name   = "WebviewService",
	parent = &Service_Class,
}


WEBVIEW_CREATE_TIMEOUT :: 15 * time.Second
WEBVIEW_OAUTH_BINDING_NAME :: "__kine_webview_report_location"

WEBVIEW_OAUTH_DETECTION_SCRIPT :: `(() => {
  "use strict";
  const bindingName = "__kine_webview_report_location";
  let lastHref = "";

  const reportLocation = (url) => {
    const href = String(url || window.location.href || "");
    if (!href || href === lastHref) return;
    const report = window[bindingName];
    if (typeof report !== "function") return;
    lastHref = href;
    try {
      const pending = report(href);
      if (pending && typeof pending.catch === "function") pending.catch(() => {});
    } catch (_) {}
  };

  const reportCurrentLocation = () => reportLocation(window.location.href);
  window.addEventListener("pageshow", reportCurrentLocation, true);
  window.addEventListener("load", reportCurrentLocation, true);
  window.addEventListener("popstate", reportCurrentLocation, true);
  window.addEventListener("hashchange", reportCurrentLocation, true);
  window.addEventListener("beforeunload", reportCurrentLocation, true);

  ["pushState", "replaceState"].forEach((method) => {
    const original = window.history[method];
    if (typeof original !== "function") return;
    window.history[method] = function () {
      const result = original.apply(this, arguments);
      reportCurrentLocation();
      return result;
    };
  });

  window.addEventListener("click", (event) => {
    const target = event.target;
    const anchor = target && target.closest ? target.closest("a[href]") : null;
    if (anchor) reportLocation(anchor.href);
  }, true);

  reportCurrentLocation();
})();`

Webview_OAuth_Result :: struct {
  url:               string,
  code:              string,
  state:             string,
  error:              string,
  error_description: string,
  issuer:             string,
}

WebviewService :: struct {
	using service: Service,
	call_count:    i64,
	mutex:         sync.Mutex,
	windows:       [dynamic]^WebviewWindow,
	next_id:       i64,
}


// GTK and WebKitGTK only work on one thread per process, so on Linux every window
// lives on a single UI thread. Other platforms give each window its own thread.
WEBVIEW_SHARED_UI_THREAD :: ODIN_OS == .Linux && !#config(KINE_ANDROID, false)

WebviewWindow :: struct {
	service:        ^WebviewService,
	native_window:  rawptr,
	destroy_signal: u64,
	closed:         sync.Sema,
	id:             i64,
	mutex:          sync.Mutex,
	webview:        kineffi.Webview,
	thread:         ^thread.Thread,
	alive:          bool,
	finished:       bool,
	stop_requested: bool,
	created:                 sync.Sema,
	url:                     string,
	title:                   string,
	oauth_allocator:         mem.Allocator,
	oauth_result:            Webview_OAuth_Result,
	oauth_result_available:  bool,
}

Webview_Command :: enum u8 {
	Navigate,
	Set_Title,
	Set_Html,
	Eval,
	Terminate,
}


Webview_Command_Request :: struct {
	command:   Webview_Command,
	allocator: mem.Allocator,
	payload:   cstring,
}

webview_oauth_result_destroy :: proc(result: ^Webview_OAuth_Result, allocator: mem.Allocator) {
	if result.url != "" {delete(result.url, allocator)}
	if result.code != "" {delete(result.code, allocator)}
	if result.state != "" {delete(result.state, allocator)}
	if result.error != "" {delete(result.error, allocator)}
	if result.error_description != "" {delete(result.error_description, allocator)}
	if result.issuer != "" {delete(result.issuer, allocator)}
	result^ = Webview_OAuth_Result{}
}

webview_oauth_query_value :: proc(
	query, wanted_key: string,
	allocator := context.temp_allocator,
) -> (value: string, found: bool) {
	remaining := query
	for len(remaining) > 0 {
		separator := strings.index_byte(remaining, '&')
		pair := remaining
		if separator >= 0 {
			pair = remaining[:separator]
			remaining = remaining[separator + 1:]
		} else {
			remaining = ""
		}
		if pair == "" {continue}

		equals := strings.index_byte(pair, '=')
		raw_key := pair
		raw_value := ""
		if equals >= 0 {
			raw_key = pair[:equals]
			raw_value = pair[equals + 1:]
		}
		decoded_key, key_ok := net.percent_decode(raw_key, allocator)
		if !key_ok {continue}
		matches := decoded_key == wanted_key
		delete(decoded_key, allocator)
		if !matches {continue}
		return net.percent_decode(raw_value, allocator)
	}
	return "", false
}

webview_oauth_url_value :: proc(
	raw_url, wanted_key: string,
	allocator := context.temp_allocator,
) -> (value: string, found: bool) {
	query := ""
	fragment := ""
	query_start := strings.index_byte(raw_url, '?')
	fragment_start := strings.index_byte(raw_url, '#')

	if query_start >= 0 {
		query_end := len(raw_url)
		if fragment_start > query_start {query_end = fragment_start}
		query = raw_url[query_start + 1:query_end]
	}
	if fragment_start >= 0 {
		fragment = raw_url[fragment_start + 1:]
		if fragment_query := strings.index_byte(fragment, '?'); fragment_query >= 0 {
			fragment = fragment[fragment_query + 1:]
		}
	}

	if value, found = webview_oauth_query_value(query, wanted_key, allocator); found {
		return value, true
	}
	return webview_oauth_query_value(fragment, wanted_key, allocator)
}

webview_oauth_parse_response_url :: proc(
	raw_url: string,
	allocator := context.temp_allocator,
) -> (result: Webview_OAuth_Result, detected: bool) {
	code, _ := webview_oauth_url_value(raw_url, "code", allocator)
	state, _ := webview_oauth_url_value(raw_url, "state", allocator)
	oauth_error, _ := webview_oauth_url_value(raw_url, "error", allocator)
	has_code_response := code != "" && oauth_error == ""
	has_error_response := code == "" && oauth_error != ""
	if state == "" || (!has_code_response && !has_error_response) {
		if code != "" {delete(code, allocator)}
		if state != "" {delete(state, allocator)}
		if oauth_error != "" {delete(oauth_error, allocator)}
		return result, false
	}

	result.url = strings.clone(raw_url, allocator)
	result.code = code
	result.state = state
	result.error = oauth_error
	result.error_description, _ = webview_oauth_url_value(
		raw_url,
		"error_description",
		allocator,
	)
	result.issuer, _ = webview_oauth_url_value(raw_url, "iss", allocator)
	return result, true
}

webview_oauth_binding_callback :: proc "c" (seq, req: cstring, arg: rawptr) {
	context = tracy.DefaultContext()

	window := cast(^WebviewWindow)arg
	if window == nil {return}

	if req != nil {
		parsed, parse_error := json.parse_string(
			string(req),
			allocator = context.temp_allocator,
		)
		if parse_error == nil {
			if args, is_array := parsed.(json.Array); is_array && len(args) > 0 {
				if raw_url, is_string := args[0].(json.String); is_string {
					result, detected := webview_oauth_parse_response_url(
						string(raw_url),
						window.oauth_allocator,
					)
					if detected {
						sync.mutex_lock(&window.mutex)
						webview_oauth_result_destroy(
							&window.oauth_result,
							window.oauth_allocator,
						)
						window.oauth_result = result
						window.oauth_result_available = true
						sync.mutex_unlock(&window.mutex)
					}
				}
			}
			json.destroy_value(parsed, context.temp_allocator)
		}
	}

	sync.mutex_lock(&window.mutex)
	webview := window.webview
	sync.mutex_unlock(&window.mutex)
	if webview != nil {
		kineffi.ret(webview, seq, 0, "")
	}
}

WebviewService_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(WebviewService)
	service.service = Service_Init(&WebviewService_Class, "WebviewService", data_model)

	return &service.object
}

WebviewService_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^WebviewService)object
	webview_service_close_all(service)
	classes.Object_Destroy(object)
	free(service)
}

webview_service_open :: proc(
	service: ^WebviewService,
	url, title: string,
) -> (
	^WebviewWindow,
	bool,
) {
	sync.mutex_lock(&service.mutex)
	service.next_id += 1
	id := service.next_id
	sync.mutex_unlock(&service.mutex)

	window := new(WebviewWindow)
	window.service = service
	window.id = id
	window.url = strings.clone(url)
	window.title = strings.clone(title)
	window.oauth_allocator = context.allocator

	when WEBVIEW_SHARED_UI_THREAD {
		if !webview_ui_thread_start() {
			delete(window.url)
			delete(window.title)
			free(window)
			return nil, false
		}
	} else {
		window.thread = thread.create(webview_window_thread_main)
		if window.thread == nil {
			delete(window.url)
			delete(window.title)
			free(window)
			return nil, false
		}
		window.thread.data = window
	}

	sync.mutex_lock(&service.mutex)
	append(&service.windows, window)
	sync.mutex_unlock(&service.mutex)

	when WEBVIEW_SHARED_UI_THREAD {
		kineffi.g_idle_add(webview_ui_open, window)
	} else {
		thread.start(window.thread)
	}


	if !sync.wait_with_timeout(&window.created, WEBVIEW_CREATE_TIMEOUT) {
		sync.mutex_lock(&window.mutex)
		window.stop_requested = true
		sync.mutex_unlock(&window.mutex)
		webview_window_close(window)
		webview_window_remove(service, window)
		return nil, false
	}

	sync.mutex_lock(&window.mutex)
	ok := window.webview != nil && !window.finished
	sync.mutex_unlock(&window.mutex)

	if !ok {
		webview_window_close(window)
		webview_window_remove(service, window)
		return nil, false
	}
	return window, true
}

webview_window_thread_main :: proc(t: ^thread.Thread) {
	when tracy.TRACY_ENABLE {
		context.allocator = tracy.DefaultContext().allocator
	}
	window := cast(^WebviewWindow)t.data
	if window == nil {return}

	webview := kineffi.create(true)

	sync.mutex_lock(&window.mutex)
	window.webview = webview
	stop := window.stop_requested
	if webview != nil {window.alive = true}
	sync.mutex_unlock(&window.mutex)


	sync.sema_post(&window.created)

	if webview == nil {
		fmt.eprintln("[WebviewService] webview_create failed (is the WebView2 runtime installed?)")
		sync.mutex_lock(&window.mutex)
		window.finished = true
		sync.mutex_unlock(&window.mutex)
		return
	}

	if stop {
		kineffi.destroy(webview)
		sync.mutex_lock(&window.mutex)
		window.webview = nil
		window.alive = false
		window.finished = true
		sync.mutex_unlock(&window.mutex)
		return
	}

	webview_window_setup(window, webview)

	kineffi.run(webview)

	sync.mutex_lock(&window.mutex)
	window.webview = nil
	window.alive = false
	window.finished = true
	sync.mutex_unlock(&window.mutex)

	kineffi.destroy(webview)
}

webview_window_setup :: proc(window: ^WebviewWindow, webview: kineffi.Webview) {
	binding_name := strings.clone_to_cstring(WEBVIEW_OAUTH_BINDING_NAME)
	bind_error := kineffi.bind(
		webview,
		binding_name,
		webview_oauth_binding_callback,
		window,
	)
	delete(binding_name)
	if bind_error != .Ok {
		fmt.eprintln("[WebviewService] OAuth navigation binding could not be installed")
	}
	detection_script := strings.clone_to_cstring(WEBVIEW_OAUTH_DETECTION_SCRIPT)
	init_error := kineffi.init(webview, detection_script)
	delete(detection_script)
	if init_error != .Ok {
		fmt.eprintln("[WebviewService] OAuth navigation detection script could not be installed")
	}

	if len(window.title) > 0 {
		title := strings.clone_to_cstring(window.title)
		kineffi.set_title(webview, title)
		delete(title)
	}
	if len(window.url) > 0 {
		url := strings.clone_to_cstring(window.url)
		kineffi.navigate(webview, url)
		delete(url)
	}
}

when WEBVIEW_SHARED_UI_THREAD {
	webview_ui_thread: ^thread.Thread
	webview_ui_mutex: sync.Mutex

	// The thread stays for the life of the process: WebKitGTK can't move to a new
	// thread once the first window has been opened.
	webview_ui_thread_start :: proc() -> bool {
		sync.mutex_lock(&webview_ui_mutex)
		defer sync.mutex_unlock(&webview_ui_mutex)
		if webview_ui_thread == nil {
			webview_ui_thread = thread.create(proc(_: ^thread.Thread) {
				for {kineffi.g_main_context_iteration(nil, true)}
			})
			if webview_ui_thread != nil {thread.start(webview_ui_thread)}
		}
		return webview_ui_thread != nil
	}

	webview_ui_open :: proc "c" (data: rawptr) -> b32 {
		context = tracy.DefaultContext()
		window := cast(^WebviewWindow)data
		webview := kineffi.create(true)
		if webview == nil {
			fmt.eprintln("[WebviewService] webview_create failed (is a display available?)")
		} else {
			window.native_window = kineffi.get_native_handle(webview, .UI_Window)
			window.destroy_signal = u64(
				kineffi.g_signal_connect_data(
					window.native_window,
					"destroy",
					rawptr(webview_ui_window_destroyed),
					window,
					nil,
					0,
				),
			)
			webview_window_setup(window, webview)
		}
		sync.mutex_lock(&window.mutex)
		window.webview = webview
		window.alive = webview != nil
		window.finished = webview == nil
		sync.mutex_unlock(&window.mutex)
		sync.sema_post(&window.created)
		return false
	}

	// The person closed the window. The webview itself is freed by webview_ui_close.
	webview_ui_window_destroyed :: proc "c" (_: rawptr, data: rawptr) {
		context = tracy.DefaultContext()
		window := cast(^WebviewWindow)data
		sync.mutex_lock(&window.mutex)
		window.native_window = nil
		window.alive = false
		window.finished = true
		sync.mutex_unlock(&window.mutex)
	}

	webview_ui_close :: proc "c" (data: rawptr) -> b32 {
		context = tracy.DefaultContext()
		window := cast(^WebviewWindow)data
		if window.native_window != nil {
			kineffi.g_signal_handler_disconnect(
				window.native_window,
				auto_cast window.destroy_signal,
			)
		}
		sync.mutex_lock(&window.mutex)
		webview := window.webview
		window.webview = nil
		window.alive = false
		window.finished = true
		sync.mutex_unlock(&window.mutex)
		if webview != nil {kineffi.destroy(webview)}
		sync.sema_post(&window.closed)
		return false
	}
}

webview_command_callback :: proc "c" (w: kineffi.Webview, arg: rawptr) {
	context = tracy.DefaultContext()

	req := cast(^Webview_Command_Request)arg
	if req == nil {return}

	switch req.command {
	case .Navigate:
		kineffi.navigate(w, req.payload)
	case .Set_Title:
		kineffi.set_title(w, req.payload)
	case .Set_Html:
		kineffi.set_html(w, req.payload)
	case .Eval:
		kineffi.eval(w, req.payload)
	case .Terminate:
		kineffi.terminate(w)
	}

	if req.payload != nil {
		free(cast(rawptr)req.payload, req.allocator)
	}
	free(req, req.allocator)
}

webview_window_dispatch :: proc(
	window: ^WebviewWindow,
	command: Webview_Command,
	payload: string,
) -> bool {
	sync.mutex_lock(&window.mutex)
	webview := window.webview
	alive := window.alive
	sync.mutex_unlock(&window.mutex)
	if webview == nil || !alive {
		return false
	}


	allocator := context.allocator
	req := new(Webview_Command_Request, allocator)
	req.command = command
	req.allocator = allocator
	req.payload = nil
	if len(payload) > 0 {
		req.payload = strings.clone_to_cstring(payload, allocator)
	}

	if kineffi.dispatch(webview, webview_command_callback, req) != .Ok {
		if req.payload != nil {
			free(cast(rawptr)req.payload, allocator)
		}
		free(req, allocator)
		return false
	}
	return true
}


webview_window_close :: proc(window: ^WebviewWindow) {
	if window == nil {return}

	when WEBVIEW_SHARED_UI_THREAD {
		// Idle callbacks run in order, so this also waits for a window that is still opening.
		kineffi.g_idle_add(webview_ui_close, window)
		sync.sema_wait(&window.closed)
		return
	}

	sync.mutex_lock(&window.mutex)
	webview := window.webview
	worker := window.thread


	if webview == nil {
		window.stop_requested = true
	}
	sync.mutex_unlock(&window.mutex)


	if webview != nil {
		webview_window_dispatch(window, .Terminate, "")
	}

	if worker != nil {
		thread.join(worker)
		thread.destroy(worker)
		window.thread = nil
	}
}

webview_window_remove :: proc(service: ^WebviewService, window: ^WebviewWindow) {
	sync.mutex_lock(&service.mutex)
	for w, i in service.windows {
		if w == window {
			unordered_remove(&service.windows, i)
			break
		}
	}
	sync.mutex_unlock(&service.mutex)

	delete(window.url)
	delete(window.title)
	webview_oauth_result_destroy(&window.oauth_result, window.oauth_allocator)
	free(window)
}

webview_service_find_window :: proc(service: ^WebviewService, id: i64) -> ^WebviewWindow {
	sync.mutex_lock(&service.mutex)
	defer sync.mutex_unlock(&service.mutex)
	for w in service.windows {
		if w.id == id {
			return w
		}
	}
	return nil
}


webview_service_reap :: proc(service: ^WebviewService) {
	if service == nil {return}

	dead := make([dynamic]^WebviewWindow, 0, 8)
	sync.mutex_lock(&service.mutex)
	for w in service.windows {
		sync.mutex_lock(&w.mutex)
		done := w.finished
		sync.mutex_unlock(&w.mutex)
		if done {
			append(&dead, w)
		}
	}
	sync.mutex_unlock(&service.mutex)

	for w in dead {
		webview_window_close(w)
		webview_window_remove(service, w)
	}
	delete(dead)
}


webview_service_close_all :: proc(service: ^WebviewService) -> int {
	if service == nil {return 0}

	sync.mutex_lock(&service.mutex)
	windows := service.windows
	service.windows = nil
	sync.mutex_unlock(&service.mutex)

	for w in windows {
		webview_window_close(w)
		delete(w.url)
		delete(w.title)
		webview_oauth_result_destroy(&w.oauth_result, w.oauth_allocator)
		free(w)
	}
	closed := len(windows)
	delete(windows)
	return closed
}

webview_service_issue :: proc(
	L: ^vm.State,
	service: ^WebviewService,
	command: Webview_Command,
) -> (
	i32,
	bool,
) {
	id := i64(vm.ArgNumber(L, 2))
	payload := vm.ArgOptionalString(L, 3)

	window := webview_service_find_window(service, id)
	if window == nil {
		vm.PushBoolean(L, false)
		return 1, true
	}

	vm.PushBoolean(L, webview_window_dispatch(window, command, payload))
	return 1, true
}

WebviewService_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^WebviewService)object
	switch key {
	case "CallCount":
		vm.PushNumber(L, f64(service.call_count))
	case "Add",
	     "Echo",
	     "MakeColor",
	     "GetService",
	     "Open",
	     "Close",
	     "Destroy",
	     "Navigate",
	     "SetTitle",
	     "SetHtml",
	     "Eval",
	     "PollOAuthResult",
	     "IsOAuthCallback":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

WebviewService_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^WebviewService)object
	switch method {
	case "Add":
		service.call_count += 1
		vm.PushNumber(L, vm.ArgNumber(L, 2) + vm.ArgNumber(L, 3))
		return 1, true
	case "Echo":
		service.call_count += 1
		vm.PushValue(L, 2)
		return 1, true
	case "MakeColor":
		service.call_count += 1
		if datatype_registry == nil {return 0, false}
		datatypes.Push_Color3(
			L,
			datatype_registry,
			datatypes.Color3 {
				f32(vm.ArgNumber(L, 2)),
				f32(vm.ArgNumber(L, 3)),
				f32(vm.ArgNumber(L, 4)),
			},
		)
		return 1, true
	case "GetService":
		classes.Push_Object(
			L,
			Service_Get_Service_Accessible(L, &service.service, vm.ArgString(L, 2)),
		)
		return 1, true
	case "Open":
		when #config(KINE_ANDROID, false) {
			return vm.RaiseError(
					L,
					"WebviewService: desktop webview windows are unavailable on Android",
				),
				true
		}
		webview_service_reap(service)
		url := vm.ArgString(L, 2)
		title := vm.ArgOptionalString(L, 3)
		window, ok := webview_service_open(service, url, title)
		if !ok {
			return vm.RaiseError(L, "WebviewService: failed to open a webview window"), true
		}
		service.call_count += 1
		vm.PushNumber(L, f64(window.id))
		return 1, true
	case "Close", "Destroy":
		vm.PushNumber(L, f64(webview_service_close(service, L)))
		return 1, true
	case "Navigate":
		return webview_service_issue(L, service, .Navigate)
	case "SetTitle":
		return webview_service_issue(L, service, .Set_Title)
	case "SetHtml":
		return webview_service_issue(L, service, .Set_Html)
	case "Eval":
		return webview_service_issue(L, service, .Eval)
	case "IsOAuthCallback":
		result, detected := webview_oauth_parse_response_url(
			vm.ArgString(L, 2),
			context.temp_allocator,
		)
		webview_oauth_result_destroy(&result, context.temp_allocator)
		vm.PushBoolean(L, detected)
		return 1, true
	case "PollOAuthResult":
		window := webview_service_find_window(service, i64(vm.ArgNumber(L, 2)))
		if window == nil {
			vm.PushNil(L)
			return 1, true
		}

		sync.mutex_lock(&window.mutex)
		result_available := window.oauth_result_available
		result := window.oauth_result
		if result_available {
			window.oauth_result = Webview_OAuth_Result{}
			window.oauth_result_available = false
		}
		sync.mutex_unlock(&window.mutex)

		if !result_available {
			vm.PushNil(L)
			return 1, true
		}
		vm.NewTable(L, 0, 6)
		if result.url != "" {vm.PushString(L, result.url); vm.SetField(L, -2, "url")}
		if result.code != "" {vm.PushString(L, result.code); vm.SetField(L, -2, "code")}
		if result.state != "" {vm.PushString(L, result.state); vm.SetField(L, -2, "state")}
		if result.error != "" {vm.PushString(L, result.error); vm.SetField(L, -2, "error")}
		if result.error_description != "" {
			vm.PushString(L, result.error_description)
			vm.SetField(L, -2, "errorDescription")
		}
		if result.issuer != "" {vm.PushString(L, result.issuer); vm.SetField(L, -2, "issuer")}
		webview_oauth_result_destroy(&result, window.oauth_allocator)
		return 1, true
	}
	return 0, false
}


webview_service_close :: proc(service: ^WebviewService, L: ^vm.State) -> int {
	if vm.IsNoneOrNil(L, 2) {
		return webview_service_close_all(service)
	}

	window := webview_service_find_window(service, i64(vm.ArgNumber(L, 2)))
	if window == nil {
		return 0
	}
	webview_window_close(window)
	webview_window_remove(service, window)
	return 1
}

Register_WebviewService_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&WebviewService_Class,
		WebviewService_construct,
		WebviewService_destroy,
		creatable = false,
		get = WebviewService_get,
		namecall = WebviewService_namecall,
	)
}
