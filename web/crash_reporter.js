                               
  
                                                                        
                                                                          
                                                                              
                                                                              
                                                                            
            
  
                                                                              
                                                                             
                                                                 
(() => {
  "use strict";

  const MAX_REPORTS_PER_SESSION = 5;
  let config = null;
  let sent = 0;
  const pending = [];
  const seen = new Set();

  function parseDsn(dsn) {
                                                                  
    const match = /^(https?):\/\/([^:@\/]+)(?::[^@\/]*)?@([^\/]+)\/(.*?)\/?$/.exec(String(dsn || "").trim());
    if (!match) return null;
    const [, scheme, key, host, path] = match;
    const slash = path.lastIndexOf("/");
    const project = path.slice(slash + 1);
    const prefix = slash >= 0 ? path.slice(0, slash + 1) : "";
    if (!/^\d+$/.test(project)) return null;
    return `${scheme}://${host}/${prefix}api/${project}/envelope/?sentry_key=${encodeURIComponent(key)}&sentry_version=7&sentry_client=kinemium-web%2F1.0`;
  }

                                                                                
                                                                             
                                               
  function hardware() {
    const info = { tags: {}, contexts: {} };
    try {
      const canvas = document.createElement("canvas");
      const gl = canvas.getContext("webgl2") || canvas.getContext("webgl");
      if (gl) {
        const debug = gl.getExtension("WEBGL_debug_renderer_info");
        const name = String(gl.getParameter(debug ? debug.UNMASKED_RENDERER_WEBGL : gl.RENDERER) || "");
        const vendor = String(gl.getParameter(debug ? debug.UNMASKED_VENDOR_WEBGL : gl.VENDOR) || "");
        gl.getExtension("WEBGL_lose_context")?.loseContext();
        if (name) {
          info.tags.gpu = name.slice(0, 200);
          info.contexts.gpu = { name, vendor_name: vendor, api_type: "WebGL" };
        }
      }
    } catch {                          }
    const device = {};
    if (navigator.hardwareConcurrency) {
      info.tags.cpu_cores = String(navigator.hardwareConcurrency);
      device.processor_count = navigator.hardwareConcurrency;
    }
    if (navigator.deviceMemory) {
      info.tags.ram = `${navigator.deviceMemory} GB (approx.)`;
      device.memory_size = Math.round(navigator.deviceMemory * 1024 ** 3);
    }
    if (Object.keys(device).length) info.contexts.device = device;
    return info;
  }

                                                                 
                                        
                                                                              
  function parseStack(stack) {
    const frames = [];
    for (const raw of String(stack || "").split("\n")) {
      const line = raw.trim();
      let match = /^at (?:(.+?) \()?(.+?)\)?$/.exec(line);
      let fn, location;
      if (match && line.startsWith("at ")) {
        fn = match[1]; location = match[2];
      } else if ((match = /^(.*?)@(.+)$/.exec(line))) {
        fn = match[1]; location = match[2];
      } else continue;
      const frame = { function: fn || "?", in_app: true };
      const wasm = /wasm-function\[(\d+)\]:(0x[0-9a-f]+)/i.exec(location);
      if (wasm) {
        frame.filename = "kinemium_engine.wasm";
        frame.instruction_addr = wasm[2];
                                                                           
        frame.function = fn ? fn.replace(/^[\w.-]+\.wasm\./, "") : `wasm-function[${wasm[1]}]`;
      } else {
        const position = /^(.*?):(\d+):(\d+)$/.exec(location);
                                                                    
        const file = (position ? position[1] : location).split(/[\/?#]/).filter(Boolean).pop() || "?";
        frame.filename = file;
        if (position) { frame.lineno = Number(position[2]); frame.colno = Number(position[3]); }
        frame.in_app = /^(app|webgl_bridge|odin|crash_reporter)\.js$/.test(file);
      }
      frames.push(frame);
    }
    return frames.reverse();                                            
  }

  function uuid() {
    if (crypto.randomUUID) return crypto.randomUUID().replace(/-/g, "");
    return Array.from(crypto.getRandomValues(new Uint8Array(16)), b => b.toString(16).padStart(2, "0")).join("");
  }

  function buildEvent(error, source) {
    const isError = error && typeof error === "object" && "message" in error;
    const type = isError ? (error.name || error.constructor?.name || "Error") : "Error";
    const value = isError ? String(error.message) : String(error);
    const frames = parseStack(isError ? error.stack : "");
    const machine = hardware();
    return {
      event_id: uuid(),
      timestamp: Date.now() / 1000,
      platform: "javascript",
      level: "fatal",
      release: config.release,
      environment: config.environment,
      tags: { ...machine.tags, build_target: config.build_target, source },
      contexts: machine.contexts,
      exception: {
        values: [{
          type,
          value: value.slice(0, 1000),
          stacktrace: frames.length ? { frames } : undefined,
          mechanism: { type: source, handled: false },
        }],
      },
    };
  }

  function send(error, source) {
    if (!config || !config.url || sent >= MAX_REPORTS_PER_SESSION) return;
    const message = error && typeof error === "object" ? `${error.name}:${error.message}` : String(error);
    const key = `${source}|${message}|${String(error?.stack || "").split("\n")[1] || ""}`;
    if (seen.has(key)) return;
    seen.add(key);
    sent += 1;
    let event;
    try { event = buildEvent(error, source); } catch (failure) { console.warn("Crash report skipped", failure); return; }
    const body = [
      JSON.stringify({ event_id: event.event_id, sent_at: new Date().toISOString() }),
      JSON.stringify({ type: "event" }),
      JSON.stringify(event),
    ].join("\n");
                                                                          
    fetch(config.url, { method: "POST", body, keepalive: true })
      .catch(failure => console.warn("Crash report upload failed", failure));
  }

  function report(error, source = "manual") {
    if (!config) {
      if (pending.length < MAX_REPORTS_PER_SESSION) pending.push([error, source]);
      return;
    }
    send(error, source);
  }

  function configure(options) {
    const url = options && parseDsn(options.dsn);
    config = {
      url,
      release: options?.release || undefined,
      environment: options?.environment || undefined,
      build_target: options?.build_target || undefined,
    };
    document.documentElement.dataset.crashReporting = url ? "enabled" : "local-only";
    for (const [error, source] of pending.splice(0)) send(error, source);
  }

  addEventListener("error", event => report(event.error || event.message, "onerror"));
  addEventListener("unhandledrejection", event => report(event.reason, "unhandledrejection"));

  globalThis.KinemiumCrash = { configure, report, parseDsn, parseStack };
})();
