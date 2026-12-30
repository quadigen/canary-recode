(() => {
  "use strict";

  const baseEl = document.getElementById("skia-base");
  const overlayEl = document.getElementById("skia-overlay");
  const worldEl = document.getElementById("world-canvas");
  const statusEl = document.getElementById("startup-status");
  const encoder = new TextEncoder();
  const decoder = new TextDecoder();
  const events = [];
  const keys = new Set();
  const mouse = { x: 0, y: 0, dx: 0, dy: 0, buttons: 0, focused: true };
  let currentEvent = {};
  let wasm = null;
  let memory = null;
  let table = null;
  let CanvasKit = null;
  let defaultTypeface = null;
  const stats = window.__kinemiumStats = { surfaces: 0, draws2d: 0, meshes: 0, frames: 0, materials: 0 };

  const dpr = () => Math.min(window.devicePixelRatio || 1, 2);
  const width = () => Math.max(1, Math.round(innerWidth * dpr()));
  const height = () => Math.max(1, Math.round(innerHeight * dpr()));
  const heap8 = () => new Uint8Array(memory.buffer);
  const heap32 = () => new DataView(memory.buffer);
  const cstr = (ptr) => {
    if (!ptr) return "";
    const bytes = heap8();
    let end = ptr;
    while (end < bytes.length && bytes[end]) end++;
    return decoder.decode(bytes.subarray(ptr, end));
  };
  const copyString = (value, ptr, capacity) => {
    if (!ptr || capacity <= 0) return 0;
    const bytes = encoder.encode(value || "");
    const count = Math.min(bytes.length, capacity - 1);
    heap8().set(bytes.subarray(0, count), ptr);
    heap8()[ptr + count] = 0;
    return count;
  };
  const bootStart = performance.now();
  stats.startup = {};
  const report = text => { statusEl.textContent = text; };
  const showFailure = error => {
    report(error.message);
    statusEl.style.color = "#ff7088";
    delete document.documentElement.dataset.engineReady;
    document.documentElement.dataset.engineError = "true";
  };
  const phase = async text => {
    stats.startup[text] = Math.round(performance.now() - bootStart);
    document.documentElement.dataset.enginePhase = text;
    report(text);
    console.info("[Kinemium startup]", text, stats.startup[text] + "ms");
    await new Promise(resolve => setTimeout(resolve, 0));
  };

  const scanCodes = {
    KeyA: 4, KeyB: 5, KeyC: 6, KeyD: 7, KeyE: 8, KeyF: 9, KeyG: 10, KeyH: 11, KeyI: 12, KeyJ: 13, KeyK: 14, KeyL: 15, KeyM: 16,
    KeyN: 17, KeyO: 18, KeyP: 19, KeyQ: 20, KeyR: 21, KeyS: 22, KeyT: 23, KeyU: 24, KeyV: 25, KeyW: 26, KeyX: 27, KeyY: 28, KeyZ: 29,
    Digit1: 30, Digit2: 31, Digit3: 32, Digit4: 33, Digit5: 34, Digit6: 35, Digit7: 36, Digit8: 37, Digit9: 38, Digit0: 39,
    Enter: 40, Escape: 41, Backspace: 42, Tab: 43, Space: 44, Minus: 45, Equal: 46, BracketLeft: 47, BracketRight: 48, Backslash: 49,
    Semicolon: 51, Quote: 52, Backquote: 53, Comma: 54, Period: 55, Slash: 56, CapsLock: 57, F1: 58, F2: 59, F3: 60, F4: 61, F5: 62, F6: 63,
    F7: 64, F8: 65, F9: 66, F10: 67, F11: 68, F12: 69, Insert: 73, Home: 74, PageUp: 75, Delete: 76, End: 77, PageDown: 78,
    ArrowRight: 79, ArrowLeft: 80, ArrowDown: 81, ArrowUp: 82, ControlLeft: 224, ShiftLeft: 225, AltLeft: 226, MetaLeft: 227,
    ControlRight: 228, ShiftRight: 229, AltRight: 230, MetaRight: 231
  };
  const mods = e => (e.shiftKey ? 1 : 0) | (e.ctrlKey ? 64 : 0) | (e.altKey ? 256 : 0) | (e.metaKey ? 1024 : 0);
  const point = e => ({ x: e.clientX * dpr(), y: e.clientY * dpr() });
  addEventListener("keydown", e => { const scancode = scanCodes[e.code] || 0; keys.add(scancode); events.push({ type: 8, scancode, mods: mods(e), repeat: e.repeat }); });
  addEventListener("keyup", e => { const scancode = scanCodes[e.code] || 0; keys.delete(scancode); events.push({ type: 9, scancode, mods: mods(e) }); });
  addEventListener("keypress", e => { if (e.key.length === 1) events.push({ type: 10, text: e.key }); });
                                                                         
                                                                      
  const pointerButtons = new Map();
  const lastClicks = new Map();
  const mouseButton = button => [1, 2, 3, 4, 5][button] || 0;
  const updatePointer = e => {
    const p = point(e);
    mouse.x = p.x; mouse.y = p.y;
    return p;
  };
  const releasePointer = (e, cancelled = false) => {
    const pressed = pointerButtons.get(e.pointerId);
    if (!pressed) return;
    const p = cancelled ? {x: mouse.x, y: mouse.y} : updatePointer(e);
    const button = mouseButton(e.button);
    const release = cancelled ? [...pressed.keys()] : [button];
    for (const b of release) {
      if (!pressed.has(b)) continue;
      const clicks = pressed.get(b);
      pressed.delete(b);
      mouse.buttons &= ~(1 << (b - 1));
                                                                                 
      events.push({type:13, ...(cancelled ? {x:-1,y:-1} : p), button:b, clicks});
    }
    if (!pressed.size) pointerButtons.delete(e.pointerId);
  };
  addEventListener("pointermove", e => {
    if (!e.isPrimary) return;
    const p=updatePointer(e), dx=(e.movementX || 0)*dpr(), dy=(e.movementY || 0)*dpr();
    mouse.dx += dx; mouse.dy += dy;
                                                                         
                                                                 
    if (e.pointerType === "mouse" && e.button >= 0 && e.button <= 4) {
      const b=mouseButton(e.button), mask=[1,4,2,8,16][e.button];
      const isDown=!!(e.buttons & mask), wasDown=pointerButtons.get(e.pointerId)?.has(b);
      if (isDown && !wasDown) pressPointer(e);
      else if (!isDown && wasDown) releasePointer(e);
    }
    events.push({type:11,...p,dx,dy,buttons:mouse.buttons});
  }, true);
  addEventListener("pointerout", e => {
    if (e.isPrimary && !e.relatedTarget) events.push({type:19});
  }, true);
  function pressPointer(e) {
    if (!e.isPrimary) return;
    const p=updatePointer(e), button=mouseButton(e.button);
    if (!button) return;
    let pressed=pointerButtons.get(e.pointerId);
    if (!pressed) pointerButtons.set(e.pointerId,pressed=new Map());
    if (pressed.has(button)) return;
    const now=performance.now(), last=lastClicks.get(button);
    const clicks=last && now-last.time<=500 && Math.hypot(p.x-last.x,p.y-last.y)<=5*dpr() ? Math.min(last.clicks+1,255) : 1;
    lastClicks.set(button,{...p,time:now,clicks});
    pressed.set(button,clicks);
    mouse.buttons |= 1 << (button-1);
    events.push({type:12,...p,button,clicks});
  }
  addEventListener("pointerdown", pressPointer, true);
  addEventListener("pointerup", e => releasePointer(e), true);
  addEventListener("pointercancel", e => releasePointer(e,true), true);
  addEventListener("lostpointercapture", e => {
    if(!e.buttons) releasePointer(e,true);
  }, true);
  addEventListener("wheel", e => { const p = point(e); events.push({ type: 14, ...p, dx: -Math.sign(e.deltaX), dy: -Math.sign(e.deltaY) }); e.preventDefault(); }, { passive: false });
  addEventListener("contextmenu", e => e.preventDefault());
  addEventListener("focus", () => { mouse.focused = true; events.push({ type: 6 }); });
  addEventListener("blur", () => {
    mouse.focused = false; keys.clear();
    for(const pointerId of [...pointerButtons.keys()]) releasePointer({pointerId},true);
    mouse.buttons=0; mouse.dx=mouse.dy=0; lastClicks.clear();
    events.push({type:19}, {type:5});
  });
  addEventListener("resize", () => events.push({ type: 7 }));

  let cursorVisible = true, cursorShape = "default";
  const applyCursor = () => { document.body.style.cursor = cursorVisible ? cursorShape : "none"; };
  const platform = {
    host_width: width, host_height: height, host_dpi_scale: dpr,
    host_mouse_x: () => mouse.x, host_mouse_y: () => mouse.y,
    host_mouse_dx: () => { const v = mouse.dx; mouse.dx = 0; return v; }, host_mouse_dy: () => { const v = mouse.dy; mouse.dy = 0; return v; },
    host_mouse_buttons: () => mouse.buttons, host_modifiers: () => 0, host_focused: () => mouse.focused ? 1 : 0,
    host_now_ns: () => BigInt(Math.round(performance.now() * 1e6)),
    host_key_down: sc => keys.has(sc) ? 1 : 0,
    host_poll_event: () => {
      currentEvent = events.shift() || {};
      if(currentEvent.type===12)stats.pointerDowns=(stats.pointerDowns||0)+1;
      if(currentEvent.type===13)stats.pointerUps=(stats.pointerUps||0)+1;
      return currentEvent.type || 0;
    },
    host_event_scancode: () => currentEvent.scancode || 0, host_event_modifiers: () => currentEvent.mods || 0,
    host_event_repeat: () => currentEvent.repeat ? 1 : 0, host_event_button: () => currentEvent.button || 0,
    host_event_clicks: () => currentEvent.clicks || 0, host_event_x: () => currentEvent.x || 0, host_event_y: () => currentEvent.y || 0,
    host_event_dx: () => currentEvent.dx || 0, host_event_dy: () => currentEvent.dy || 0,
    host_copy_event_text: (ptr, cap) => copyString(currentEvent.text || "", ptr, cap),
    host_system_theme: () => matchMedia("(prefers-color-scheme: dark)").matches ? 2 : 1,
    host_set_relative: on => { if (on) worldEl.requestPointerLock?.(); else document.exitPointerLock?.(); },
    host_show_cursor: visible => { cursorVisible = !!visible; applyCursor(); },
    host_warp_mouse: () => { }, host_text_input: () => { },
    host_set_cursor: kind => { cursorShape = ["default", "text", "wait", "crosshair", "progress", "nwse-resize", "nesw-resize", "ew-resize", "ns-resize", "move", "not-allowed", "pointer"][kind] || "default"; applyCursor(); },
    host_set_clipboard: ptr => { navigator.clipboard?.writeText(cstr(ptr)); return 1; },
    host_copy_clipboard: () => 0
    , host_debug_phase: code => {stats.startup["native-"+code]=Math.round(performance.now()-bootStart);console.info("[Kinemium native]",code);}
  };

                                                                             
                                                                                  
  const pcmSounds = new Map();
  let nextPcmId = 1;
  // Browsers refuse to play sound until the player clicks or presses a key, so a refused sound waits for that.
  const heldSounds = new Set();
  const startSound = element => element.play().catch(error => { if (error.name === "NotAllowedError") heldSounds.add(element); });
  const stopSound = element => { if (element) { heldSounds.delete(element); element.pause(); } };
  for (const event of ["pointerdown", "keydown", "touchend"]) addEventListener(event, () => {
    const waiting = [...heldSounds];
    heldSounds.clear();
    waiting.forEach(startSound);
  }, true);
  const audio = {
    host_play_sound: ptr => { try { const a = new Audio(cstr(ptr)); a.play?.().catch?.(() => { }); } catch { } },
    host_pcm_load: (ptr, frames, rate, channels) => {
      try {
        const bytes = frames * channels * 4;
        const wave = new ArrayBuffer(44 + bytes), view = new DataView(wave);
        const tag = (offset, value) => { for (let i = 0; i < 4; i++) view.setUint8(offset+i, value.charCodeAt(i)); };
        tag(0, "RIFF"); view.setUint32(4, 36 + bytes, true); tag(8, "WAVE");
        tag(12, "fmt "); view.setUint32(16, 16, true);
        view.setUint16(20, 3, true); view.setUint16(22, channels, true);
        view.setUint32(24, rate, true); view.setUint32(28, rate*channels*4, true);
        view.setUint16(32, channels*4, true); view.setUint16(34, 32, true);
        tag(36, "data"); view.setUint32(40, bytes, true);
        new Uint8Array(wave, 44).set(new Uint8Array(memory.buffer, ptr, bytes));
        const url = URL.createObjectURL(new Blob([wave], {type:"audio/wav"}));
        const element = new Audio(url);
        element.preservesPitch = false;
        const id = nextPcmId++;
        pcmSounds.set(id, {element, url});
        return id;
      } catch { return 0; }
    },
    host_sound_load: (ptr, size) => {
      try {
        const bytes = new Uint8Array(memory.buffer, ptr, size).slice();
        const magic = String.fromCharCode(...bytes.subarray(0, 4));
        const type = { OggS: "audio/ogg", RIFF: "audio/wav", fLaC: "audio/flac" }[magic] || "audio/mpeg";
        const url = URL.createObjectURL(new Blob([bytes], {type}));
        const element = new Audio(url);
        element.preload = "auto";
        element.preservesPitch = false;
        const id = nextPcmId++;
        pcmSounds.set(id, {element, url});
        return id;
      } catch { return 0; }
    },
    host_sound_length: id => { const seconds = pcmSounds.get(id)?.element.duration; return Number.isFinite(seconds) ? seconds : 0; },
    host_pcm_destroy: id => { const s = pcmSounds.get(id); if (!s) return; stopSound(s.element); s.element.removeAttribute("src"); s.element.load(); URL.revokeObjectURL(s.url); pcmSounds.delete(id); },
    host_pcm_play: id => { const a = pcmSounds.get(id)?.element; if (!a) return 0; try { startSound(a); return 1; } catch { return 0; } },
    host_pcm_pause: id => stopSound(pcmSounds.get(id)?.element),
    host_pcm_playing: id => { const a = pcmSounds.get(id)?.element; return a && (heldSounds.has(a) || (!a.paused && !a.ended)) ? 1 : 0; },
    host_pcm_ended: id => pcmSounds.get(id)?.element.ended ? 1 : 0,
    host_pcm_volume: (id,v) => {const a=pcmSounds.get(id)?.element; if(a) a.volume=Math.max(0,Math.min(1,v));},
    host_pcm_pitch: (id,v) => {const a=pcmSounds.get(id)?.element; if(a) {try {a.playbackRate=v;} catch {}}},
    host_pcm_loop: (id,v) => {const a=pcmSounds.get(id)?.element; if(a) a.loop=!!v;},
    host_pcm_cursor: id => pcmSounds.get(id)?.element.currentTime || 0,
    host_pcm_seek: (id,v) => {const a=pcmSounds.get(id)?.element; if(a) {try {a.currentTime=v;} catch {}}},
  };

                                                                          
                                                                         
                                                                              
  const WEB_PROJECTS_KEY = "kinemium.web.projects";
  const WEB_PROJECTS_PREFIX = "kinemium://projects";
  const WEB_STORAGE_DB = "kinemium-web-filesystem";
  const WEB_TEXT_FILE_LIMIT = 16 * 1024 * 1024;
  const WEB_IMPORT_ENTRY_LIMIT = 30000;
  const WEB_IMPORT_TEXT_LIMIT = 128 * 1024 * 1024;
  const WEB_BINARY_FILE_LIMIT = 64 * 1024 * 1024;
  const WEB_IMPORT_BINARY_LIMIT = 256 * 1024 * 1024;
  const storageCache = new Map();
  let storageDb = null;
  let binaryFiles = new Map();
  let syncedBinaryFiles = new Map();
  let linkedProjectDirectory = null;
  let linkedProjectPath = "";
  let linkedManagedEntries = new Set();
  let syncedTextFiles = new Map();
  let mirrorTimer = null;
  let pendingMirrorStore = null;
  let mirrorQueue = Promise.resolve();
  const folderButton = document.getElementById("browser-folder-button");
  const folderButtonLabel = document.getElementById("browser-folder-label");
  const folderRefreshButton = document.getElementById("browser-folder-refresh");
  const folderStatus = document.getElementById("browser-folder-status");
  const storageRequest = request => new Promise((resolve, reject) => {
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error || Error("IndexedDB request failed"));
  });
  const openWebStorage = () => new Promise((resolve, reject) => {
    if (!("indexedDB" in window)) return reject(Error("IndexedDB is unavailable"));
    const request = indexedDB.open(WEB_STORAGE_DB, 2);
    request.onupgradeneeded = () => {
      const db = request.result;
      if (!db.objectStoreNames.contains("values")) db.createObjectStore("values");
      if (!db.objectStoreNames.contains("handles")) db.createObjectStore("handles");
      if (!db.objectStoreNames.contains("blobs")) db.createObjectStore("blobs");
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error || Error("Could not open browser storage"));
  });
  const dbGet = async (store, key) => {
    if (!storageDb) return undefined;
    return storageRequest(storageDb.transaction(store, "readonly").objectStore(store).get(key));
  };
  const dbSet = async (store, key, value) => {
    if (!storageDb) throw Error("IndexedDB is unavailable");
    const tx = storageDb.transaction(store, "readwrite");
    tx.objectStore(store).put(value, key);
    await new Promise((resolve, reject) => {
      tx.oncomplete = resolve;
      tx.onerror = () => reject(tx.error || Error("IndexedDB write failed"));
      tx.onabort = () => reject(tx.error || Error("IndexedDB write aborted"));
    });
  };
  const dbDelete = async (store, key) => {
    if (!storageDb) return;
    const tx = storageDb.transaction(store, "readwrite");
    tx.objectStore(store).delete(key);
    await new Promise((resolve, reject) => {
      tx.oncomplete = resolve;
      tx.onerror = () => reject(tx.error || Error("IndexedDB delete failed"));
      tx.onabort = () => reject(tx.error || Error("IndexedDB delete aborted"));
    });
  };
  const showFolderStatus = message => {
    if (!folderStatus) return;
    folderStatus.textContent = message || "";
    folderStatus.classList.toggle("visible", !!message);
  };
  const setFolderButton = (label, disabled = false) => {
    if (folderButtonLabel) folderButtonLabel.textContent = label;
    if (folderButton) folderButton.disabled = disabled;
    if (folderRefreshButton) folderRefreshButton.disabled = disabled || !linkedProjectDirectory;
  };
  const web_projectPathIsActive = path => {
    if (!linkedProjectPath) return path.startsWith(WEB_PROJECTS_PREFIX + "/");
    return path === linkedProjectPath || path.startsWith(linkedProjectPath + "/");
  };
  const readCachedProjectStore = () => {
    const value = storageCache.get(WEB_PROJECTS_KEY);
    if (!value) return { active: "", projects: [], files: [] };
    try {
      const parsed = JSON.parse(value);
      if (!parsed || typeof parsed !== "object") throw Error("Invalid project store");
      parsed.projects = Array.isArray(parsed.projects) ? parsed.projects : [];
      parsed.files = Array.isArray(parsed.files) ? parsed.files : [];
      parsed.active = typeof parsed.active === "string" ? parsed.active : "";
      return parsed;
    } catch {
      return { active: "", projects: [], files: [] };
    }
  };
  const persistProjectStore = async store => {
    const serialized = JSON.stringify(store);
    storageCache.set(WEB_PROJECTS_KEY, serialized);
    try { await dbSet("values", WEB_PROJECTS_KEY, serialized); }
    catch (error) {
      try { localStorage.setItem(WEB_PROJECTS_KEY, serialized); }
      catch (fallbackError) {
        showFolderStatus("Browser storage is full. Link a project folder and retry.");
        console.warn("Project storage", error, fallbackError);
        return false;
      }
    }
    return true;
  };
  const safeRelativePath = path => {
    if (typeof path !== "string" || !path || path.includes("\\") || path.startsWith("/")) return false;
    const parts = path.split("/");
    return parts.every(part => part && part !== "." && part !== ".." && !part.includes(":"));
  };
  const directoryAtPath = async (root, relativePath, create = true) => {
    let directory = root;
    if (!relativePath) return directory;
    for (const part of relativePath.split("/")) {
      if (!part || part === "." || part === "..") throw Error("Unsafe project path");
      directory = await directory.getDirectoryHandle(part, { create });
    }
    return directory;
  };
  const scanProjectDirectory = async (root, projectPath) => {
    const entries = [];
    const managed = new Set([projectPath]);
    const textContents = new Map();
    const binaryContents = new Map();
    let count = 0, totalTextBytes = 0, totalBinaryBytes = 0;
    const visit = async (directory, relative = "") => {
      for await (const [name, handle] of directory.entries()) {
        if (!safeRelativePath(name)) continue;
        const relativePath = relative ? relative + "/" + name : name;
        const virtualPath = projectPath + "/" + relativePath;
        if (++count > WEB_IMPORT_ENTRY_LIMIT) throw Error("This folder contains too many entries to import safely.");
        managed.add(virtualPath);
        if (handle.kind === "directory") {
          entries.push({ path: virtualPath, type: "Directory", content: "", preserve: false });
          await visit(handle, relativePath);
          continue;
        }
        if (handle.kind !== "file") continue;
        const file = await handle.getFile();
        let content = "", preserve = true;
        if (file.size <= WEB_BINARY_FILE_LIMIT) {
          const bytes = new Uint8Array(await file.arrayBuffer());
          try {
            content = new TextDecoder("utf-8", { fatal: true }).decode(bytes);
            if (!content.includes("\0") && totalTextBytes + file.size <= WEB_IMPORT_TEXT_LIMIT) {
              preserve = false;
              totalTextBytes += file.size;
              textContents.set(virtualPath, content);
            } else {
              content = "";
              if (totalBinaryBytes + file.size <= WEB_IMPORT_BINARY_LIMIT) {
                binaryContents.set(virtualPath, bytes);
                totalBinaryBytes += file.size;
              }
            }
          } catch {
            content = "";
            if (totalBinaryBytes + file.size <= WEB_IMPORT_BINARY_LIMIT) {
              binaryContents.set(virtualPath, bytes);
              totalBinaryBytes += file.size;
            }
          }
        }
        entries.push({ path: virtualPath, type: "File", content, preserve });
      }
    };
    await visit(root);
    return { entries, managed, textContents, binaryContents };
  };
  const importLinkedDirectory = async (directory, requestedPath = "") => {
    const name = directory.name || "Project";
    const projectPath = requestedPath || WEB_PROJECTS_PREFIX + "/" + name;
    const imported = await scanProjectDirectory(directory, projectPath);
    const store = readCachedProjectStore();
    store.projects = store.projects.filter(project => project.path !== projectPath);
    store.projects.push({
      name,
      engine_version: "1.19.0-dev",
      icon: "builtin://global-icons/project.png",
      path: projectPath,
      description: "Linked local project folder"
    });
    store.files = store.files.filter(file =>
      file.path !== projectPath && !file.path.startsWith(projectPath + "/")
    );
    store.files.push({ path: projectPath, type: "Directory", content: "", preserve: false }, ...imported.entries);
    store.active = projectPath;
    await persistProjectStore(store);
    linkedProjectDirectory = directory;
    linkedProjectPath = projectPath;
    linkedManagedEntries = imported.managed;
    syncedTextFiles = imported.textContents;
    binaryFiles = imported.binaryContents;
    syncedBinaryFiles = new Map([...binaryFiles].map(([path, bytes]) => [path, bytes.slice()]));
    for (const [path, bytes] of binaryFiles) await dbSet("blobs", path, bytes);
    return projectPath;
  };
  const mirrorLinkedProject = async serialized => {
    if (!linkedProjectDirectory || !linkedProjectPath) return;
    const permission = await linkedProjectDirectory.queryPermission({ mode: "readwrite" });
    if (permission !== "granted") {
      setFolderButton("Reconnect project folder");
      showFolderStatus("The folder permission expired. Reconnect it to resume disk syncing.");
      return;
    }
    const store = JSON.parse(serialized);
    const files = (Array.isArray(store.files) ? store.files : []).filter(file =>
      file.path === linkedProjectPath || file.path.startsWith(linkedProjectPath + "/")
    );
    const desired = new Set(files.map(file => file.path));
    const directories = files.filter(file => file.type === "Directory")
      .sort((a, b) => a.path.length - b.path.length);
    for (const entry of directories) {
      const relative = entry.path === linkedProjectPath ? "" : entry.path.slice(linkedProjectPath.length + 1);
      if (relative && safeRelativePath(relative)) await directoryAtPath(linkedProjectDirectory, relative, true);
    }
    for (const entry of files) {
      if (entry.type !== "File") continue;
      if (entry.preserve === true) {
        const bytes = binaryFiles.get(entry.path);
        if (!bytes) continue;
        const previousBytes = syncedBinaryFiles.get(entry.path);
        if (previousBytes && previousBytes.length === bytes.length &&
            previousBytes.every((value, index) => value === bytes[index])) continue;
        const binaryRelative = entry.path.slice(linkedProjectPath.length + 1);
        if (!safeRelativePath(binaryRelative)) continue;
        const binaryParts = binaryRelative.split("/");
        const binaryName = binaryParts.pop();
        const binaryParent = await directoryAtPath(linkedProjectDirectory, binaryParts.join("/"), true);
        const binaryHandle = await binaryParent.getFileHandle(binaryName, { create: true });
        const binaryWritable = await binaryHandle.createWritable();
        try { await binaryWritable.write(bytes); }
        finally { await binaryWritable.close(); }
        syncedBinaryFiles.set(entry.path, bytes.slice());
        await dbSet("blobs", entry.path, bytes);
        continue;
      }
      const relative = entry.path.slice(linkedProjectPath.length + 1);
      if (!safeRelativePath(relative)) continue;
      const previous = syncedTextFiles.get(entry.path);
      const content = typeof entry.content === "string" ? entry.content : "";
      if (previous === content) continue;
      const parts = relative.split("/");
      const filename = parts.pop();
      const parent = await directoryAtPath(linkedProjectDirectory, parts.join("/"), true);
      const fileHandle = await parent.getFileHandle(filename, { create: true });
      const writable = await fileHandle.createWritable();
      try { await writable.write(content); }
      finally { await writable.close(); }
      syncedTextFiles.set(entry.path, content);
    }
    const removed = [...linkedManagedEntries].filter(path => !desired.has(path))
      .sort((a, b) => b.length - a.length);
    for (const path of removed) {
      if (path === linkedProjectPath) continue;
      const relative = path.slice(linkedProjectPath.length + 1);
      if (!safeRelativePath(relative)) continue;
      const parts = relative.split("/");
      const name = parts.pop();
      try {
        const parent = await directoryAtPath(linkedProjectDirectory, parts.join("/"), false);
        await parent.removeEntry(name, { recursive: false });
      } catch {                                                            }
      syncedTextFiles.delete(path);
      syncedBinaryFiles.delete(path);
      binaryFiles.delete(path);
      void dbDelete("blobs", path).catch(() => {});
    }
    linkedManagedEntries = desired;
    setFolderButton("Folder linked · change");
    showFolderStatus("Project files synced to " + linkedProjectDirectory.name + ".");
  };
  const scheduleFolderMirror = serialized => {
    if (!linkedProjectDirectory) return;
    pendingMirrorStore = serialized;
    if (mirrorTimer !== null) clearTimeout(mirrorTimer);
    mirrorTimer = setTimeout(() => {
      mirrorTimer = null;
      const latest = pendingMirrorStore;
      mirrorQueue = mirrorQueue.then(() => mirrorLinkedProject(latest))
        .catch(error => {
          console.warn("Project folder sync failed", error);
          setFolderButton("Reconnect project folder");
          showFolderStatus("Could not sync project files: " + error.message);
        });
    }, 180);
  };
  const initializeBrowserFilesystem = async () => {
    try {
      storageDb = await openWebStorage();
      const saved = await dbGet("values", WEB_PROJECTS_KEY);
      if (typeof saved === "string") {
        storageCache.set(WEB_PROJECTS_KEY, saved);
      } else {
        try {
          const legacy = localStorage.getItem(WEB_PROJECTS_KEY);
          if (legacy !== null) {
            storageCache.set(WEB_PROJECTS_KEY, legacy);
            await dbSet("values", WEB_PROJECTS_KEY, legacy);
          }
        } catch { }
      }
      const record = await dbGet("handles", "linked-project");
      const cachedStore = readCachedProjectStore();
      for (const file of cachedStore.files) {
        if (file.type !== "File" || file.preserve !== true) continue;
        const cachedBytes = await dbGet("blobs", file.path);
        if (cachedBytes instanceof Uint8Array) binaryFiles.set(file.path, cachedBytes);
        else if (cachedBytes instanceof ArrayBuffer) binaryFiles.set(file.path, new Uint8Array(cachedBytes));
      }
      if (record?.directory && record?.projectPath) {
        linkedProjectDirectory = record.directory;
        linkedProjectPath = record.projectPath;
        const permission = await linkedProjectDirectory.queryPermission({ mode: "readwrite" });
        if (permission === "granted") {
          await importLinkedDirectory(linkedProjectDirectory, linkedProjectPath);
          setFolderButton("Folder linked · change");
          showFolderStatus("Linked to " + linkedProjectDirectory.name + ".");
        } else {
          setFolderButton("Reconnect project folder");
          showFolderStatus("Reconnect " + linkedProjectDirectory.name + " to sync project files.");
        }
      } else {
        setFolderButton("Link project folder");
      }
    } catch (error) {
      console.warn("IndexedDB project storage unavailable; using localStorage", error);
      try {
        const saved = localStorage.getItem(WEB_PROJECTS_KEY);
        if (saved !== null) storageCache.set(WEB_PROJECTS_KEY, saved);
      } catch { }
      setFolderButton("Link project folder");
    }
    if (!storageDb) {
      setFolderButton("Folder access unavailable", true);
      showFolderStatus("IndexedDB is required to persist a folder permission and project cache.");
    } else if (typeof window.showDirectoryPicker !== "function" || !window.isSecureContext) {
      setFolderButton("Folder access unavailable", true);
      showFolderStatus("Direct folder access requires a supported browser on HTTPS or localhost.");
    }
  };
  const connectProjectFolder = async () => {
    if (typeof window.showDirectoryPicker !== "function" || !window.isSecureContext) {
      showFolderStatus("Use a Chromium-based browser on HTTPS or localhost to link a project folder.");
      return;
    }
    try {
      let directory = null;
      let reconnecting = false;
      if (linkedProjectDirectory) {
        const permission = await linkedProjectDirectory.queryPermission({ mode: "readwrite" });
        if (permission !== "granted" && permission !== "denied") {
          const requested = await linkedProjectDirectory.requestPermission({ mode: "readwrite" });
          if (requested === "granted") {
            directory = linkedProjectDirectory;
            reconnecting = true;
          }
        }
      }
      if (!directory) directory = await window.showDirectoryPicker({ mode: "readwrite" });
      const permission = await directory.requestPermission({ mode: "readwrite" });
      if (permission !== "granted") throw Error("Write permission was not granted for this folder.");
      setFolderButton("Syncing folder…", true);
      if (reconnecting && linkedProjectPath) {
        showFolderStatus("Restoring cached project edits to " + directory.name + "…");
        const scanned = await scanProjectDirectory(directory, linkedProjectPath);
        linkedManagedEntries = scanned.managed;
        syncedTextFiles = scanned.textContents;
        binaryFiles = scanned.binaryContents;
        syncedBinaryFiles = new Map([...binaryFiles].map(([path, bytes]) => [path, bytes.slice()]));
        for (const [path, bytes] of binaryFiles) await dbSet("blobs", path, bytes);
        await dbSet("handles", "linked-project", { directory, projectPath: linkedProjectPath });
        const cached = storageCache.get(WEB_PROJECTS_KEY);
        if (cached) await mirrorLinkedProject(cached);
        setFolderButton("Folder linked · refresh/change");
        showFolderStatus("Project folder reconnected. Cached edits were synced to " + directory.name + ".");
        return;
      }
      showFolderStatus("Reading project files from " + directory.name + "…");
      const path = WEB_PROJECTS_PREFIX + "/" + directory.name;
      await importLinkedDirectory(directory, path);
      await dbSet("handles", "linked-project", { directory, projectPath: path });
      setFolderButton("Folder linked · reloading", true);
      showFolderStatus("Project imported. Reloading the editor with disk-backed files…");
      location.reload();
    } catch (error) {
      if (error?.name === "AbortError") return;
      console.error("Link project folder", error);
      setFolderButton(linkedProjectDirectory ? "Reconnect project folder" : "Link project folder");
      showFolderStatus("Could not link folder: " + (error?.message || String(error)));
    } finally {
      if (folderButton && folderButton.disabled && !document.documentElement.dataset.engineReady) {
        setFolderButton(linkedProjectDirectory ? "Reconnect project folder" : "Link project folder");
      }
    }
  };
  const refreshLinkedProjectFromDisk = async () => {
    if (!linkedProjectDirectory || !linkedProjectPath) {
      showFolderStatus("Link a project folder before syncing from disk.");
      return;
    }
    try {
      folderRefreshButton.disabled = true;
      const permission = await linkedProjectDirectory.queryPermission({ mode: "readwrite" });
      if (permission !== "granted") {
        const requested = await linkedProjectDirectory.requestPermission({ mode: "readwrite" });
        if (requested !== "granted") throw Error("Folder write permission is required to sync safely.");
      }
      if (mirrorTimer !== null) {
        clearTimeout(mirrorTimer);
        mirrorTimer = null;
        const latest = pendingMirrorStore;
        pendingMirrorStore = null;
        if (latest) mirrorQueue = mirrorQueue.then(() => mirrorLinkedProject(latest));
      }
      await mirrorQueue;
      const current = readCachedProjectStore();
      const currentFiles = current.files.filter(file =>
        file.path === linkedProjectPath || file.path.startsWith(linkedProjectPath + "/")
      );
      const dirtyText = currentFiles.filter(file => {
        if (file.type !== "File" || file.preserve === true) return false;
        return !syncedTextFiles.has(file.path) || syncedTextFiles.get(file.path) !== file.content;
      });
      const dirtyBinary = currentFiles.filter(file => {
        if (file.type !== "File" || file.preserve !== true || !binaryFiles.has(file.path)) return false;
        const bytes = binaryFiles.get(file.path), previous = syncedBinaryFiles.get(file.path);
        return !previous || previous.length !== bytes.length ||
          !previous.every((value, index) => value === bytes[index]);
      });
      if (dirtyText.length || dirtyBinary.length) {
        throw Error("There are editor changes not yet mirrored to disk. Wait for the folder sync to finish, then retry.");
      }
      showFolderStatus("Checking disk changes in " + linkedProjectDirectory.name + "…");
      const importedPath = await importLinkedDirectory(linkedProjectDirectory, linkedProjectPath);
      await dbSet("handles", "linked-project", { directory: linkedProjectDirectory, projectPath: importedPath });
      setFolderButton("Folder linked · change");
      showFolderStatus("Disk changes imported. Reloading the editor…");
      location.reload();
    } catch (error) {
      if (error?.name !== "AbortError") {
        console.error("Refresh project from disk", error);
        showFolderStatus("Could not sync from disk: " + (error?.message || String(error)));
      }
    } finally {
      if (folderRefreshButton) folderRefreshButton.disabled = !linkedProjectDirectory;
    }
  };
  folderButton?.addEventListener("click", () => { void connectProjectFolder(); });
  folderRefreshButton?.addEventListener("click", () => { void refreshLinkedProjectFromDisk(); });
  window.addEventListener("pagehide", () => {
    if (pendingMirrorStore) void mirrorLinkedProject(pendingMirrorStore).catch(() => {});
  });

  const storage = {
    host_random_guid: (ptr, cap) => copyString(crypto.randomUUID(), ptr, cap),
    host_project_read_file: (pathPtr, outPtr, cap) => {
      const path = cstr(pathPtr), bytes = binaryFiles.get(path);
      if (!bytes) return -1;
      if (outPtr && cap > 0) heap8().set(bytes.subarray(0, Math.min(bytes.length, cap)), outPtr);
      return bytes.length;
    },
    host_project_write_file: (pathPtr, dataPtr, length) => {
      const path = cstr(pathPtr);
      if (!path || !safeRelativePath(path.replace(WEB_PROJECTS_PREFIX + "/", "")) ||
          length < 0 || length > WEB_BINARY_FILE_LIMIT || !web_projectPathIsActive(path)) return 0;
      const bytes = heap8().slice(dataPtr, dataPtr + length);
      try {
        const text = new TextDecoder("utf-8", { fatal: true }).decode(bytes);
        if (!text.includes("\0")) {
          binaryFiles.delete(path);
          syncedBinaryFiles.delete(path);
          void dbDelete("blobs", path).catch(() => {});
          return 2;
        }
      } catch { }
      binaryFiles.set(path, bytes);
      void dbSet("blobs", path, bytes).catch(error => {
        console.warn("Project binary cache", error);
        showFolderStatus("Could not persist binary file in browser storage: " + error.message);
      });
      return 1;
    },
    host_project_move_file: (sourcePtr, destinationPtr) => {
      const source = cstr(sourcePtr), destination = cstr(destinationPtr);
      const matches = [...binaryFiles].filter(([path]) => path === source || path.startsWith(source + "/"));
      const expected = readCachedProjectStore().files.filter(file =>
        file.type === "File" && file.preserve === true &&
        (file.path === source || file.path.startsWith(source + "/"))
      ).length;
      if (!matches.length || matches.length !== expected) return 0;
      for (const [path, bytes] of matches) {
        const next = destination + path.slice(source.length);
        binaryFiles.set(next, bytes);
        syncedBinaryFiles.delete(next);
        void dbSet("blobs", next, bytes).catch(error => console.warn("Moved project file cache", error));
        binaryFiles.delete(path);
        syncedBinaryFiles.delete(path);
        void dbDelete("blobs", path).catch(() => {});
      }
      return 1;
    },
    host_project_copy_file: (sourcePtr, destinationPtr) => {
      const source = cstr(sourcePtr), destination = cstr(destinationPtr);
      const matches = [...binaryFiles].filter(([path]) => path === source || path.startsWith(source + "/"));
      const expected = readCachedProjectStore().files.filter(file =>
        file.type === "File" && file.preserve === true &&
        (file.path === source || file.path.startsWith(source + "/"))
      ).length;
      if (!matches.length || matches.length !== expected) return 0;
      for (const [path, bytes] of matches) {
        const next = destination + path.slice(source.length);
        const copy = bytes.slice();
        binaryFiles.set(next, copy);
        syncedBinaryFiles.delete(next);
        void dbSet("blobs", next, copy).catch(error => console.warn("Copied project file cache", error));
      }
      return 1;
    },
    host_download_file: (namePtr, dataPtr, length) => {
      try {
        const name = cstr(namePtr) || "KinemiumExport.kine";
        if (length < 0 || length > 512 * 1024 * 1024) return 0;
        const bytes = heap8().slice(dataPtr, dataPtr + length);
        const url = URL.createObjectURL(new Blob([bytes], { type: "application/octet-stream" }));
        const link = document.createElement("a");
        link.href = url;
        link.download = name.replace(/[\\/\\0]/g, "_");
        link.style.display = "none";
        document.body.appendChild(link);
        link.click();
        link.remove();
        setTimeout(() => URL.revokeObjectURL(url), 30000);
        stats.fileDownloads = (stats.fileDownloads || 0) + 1;
        return 1;
      } catch (error) {
        console.error("Browser file download", error);
        return 0;
      }
    },
    host_storage_get: (keyPtr, outPtr, cap) => {
      const key = cstr(keyPtr);
      let value = storageCache.get(key);
      if (value === undefined) {
        try { value = localStorage.getItem(key); } catch { value = null; }
      }
      if (value === null || value === undefined) return -1;
      const bytes = encoder.encode(value);
      if (outPtr && cap > 0) heap8().set(bytes.subarray(0, Math.min(bytes.length, cap)), outPtr);
      return bytes.length;
    },
    host_storage_set: (keyPtr, valPtr, len) => {
      try {
        const key = cstr(keyPtr);
        const value = decoder.decode(heap8().subarray(valPtr, valPtr + len));
        storageCache.set(key, value);
        if (storageDb) void dbSet("values", key, value).catch(error => {
          console.warn("IndexedDB project persistence", error);
          try { localStorage.setItem(key, value); } catch { }
        });
        else {
          try { localStorage.setItem(key, value); } catch { return 0; }
        }
        if (key === WEB_PROJECTS_KEY) scheduleFolderMirror(value);
        return 1;
      } catch { return 0; }
    },
    host_storage_remove: keyPtr => {
      const key = cstr(keyPtr);
      storageCache.delete(key);
      void dbDelete("values", key).catch(() => {});
      try { localStorage.removeItem(key); } catch { }
      return 1;
    }
  };

                                                                              
                                                                           
                                                                                 
                                                                               
                               
  const sockets = new Map();
  let nextSocketId = 1;
  const net = {
    host_net_connect: urlPtr => {
                                                                       
                                                                              
                                                                                
                                                   
      let url = cstr(urlPtr);
      try {
        const query = new URLSearchParams(location.search);
        const addr = query.get("address") || "", port = query.get("port") || "";
        if (addr) {
          if (/^wss?:\/\//i.test(addr)) url = addr;
          else if (/^https:\/\//i.test(addr)) url = "wss://" + addr.slice(8);
          else if (/^http:\/\//i.test(addr)) url = "ws://" + addr.slice(7);
          else url = (location.protocol === "https:" ? "wss://" : "ws://") + addr + (port ? ":" + port : "");
        }
        if (location.protocol === "https:" && /^ws:\/\//i.test(url)) url = "wss://" + url.slice(5);
        const ws = new WebSocket(url);
        ws.binaryType = "arraybuffer";
        const id = nextSocketId++;
        const conn = { ws, state: 0, queue: [] };
        ws.onopen = () => { conn.state = 1; };
        ws.onclose = () => { conn.state = 2; };
        ws.onerror = () => { conn.state = 2; };
        ws.onmessage = ev => { conn.queue.push(new Uint8Array(ev.data)); };
        sockets.set(id, conn);
        return id;
      } catch (e) { console.error("[net] could not open WebSocket to", url, e); return -1; }
    },
    host_net_state: id => { const c = sockets.get(id); return c ? c.state : 2; },
    host_net_send: (id, ptr, len, disposable = 0, unreliable = 0) => {
      const c = sockets.get(id);
      if (!c || c.state !== 1) return 0;
      const bytes = heap8().subarray(ptr, ptr + len).slice();
      if (unreliable && c.dc && c.dc.readyState === "open" && c.dc.bufferedAmount <= 256 * 1024) {
        try { c.dc.send(bytes); return 1; } catch { }
      }
      if (disposable && c.ws.bufferedAmount > 16 * 1024) return 0;
      try { c.ws.send(bytes); return 1; } catch { return 0; }
    },
    host_net_rtc_begin: (id, icePtr) => {
      const c = sockets.get(id);
      if (!c || c.pc || typeof RTCPeerConnection === "undefined") return 0;
      const iceServers = cstr(icePtr).split(/[,;\n]/).map(entry => entry.trim()).filter(Boolean).map(entry => {
        const match = /^(turns?):([^:@]*)(?::([^@]*))?@(.+)$/i.exec(entry);
        return match ? { urls: match[1] + ":" + match[4], username: match[2], credential: match[3] || "" } : { urls: entry };
      });
      try {
        const pc = new RTCPeerConnection({ iceServers });
        const dc = pc.createDataChannel("kinemium-unreliable", { ordered: false, maxRetransmits: 0 });
        dc.binaryType = "arraybuffer";
        dc.onmessage = ev => { if (ev.data instanceof ArrayBuffer) c.queue.push(new Uint8Array(ev.data)); };
        c.pc = pc;
        c.dc = dc;
        const publish = () => { if (!c.offer && pc.localDescription) c.offer = encoder.encode(pc.localDescription.sdp); };
        pc.onicegatheringstatechange = () => { if (pc.iceGatheringState === "complete") publish(); };
        pc.createOffer().then(offer => pc.setLocalDescription(offer)).then(() => {
          if (pc.iceGatheringState === "complete") publish();
          setTimeout(publish, 2500);
        }).catch(e => console.warn("[net] WebRTC offer failed", e));
        return 1;
      } catch (e) { console.warn("[net] WebRTC is unavailable", e); return 0; }
    },
    host_net_rtc_offer: (id, outPtr, cap) => {
      const c = sockets.get(id);
      if (!c || !c.offer || c.offerTaken) return 0;
      if (!outPtr || cap < c.offer.length) return c.offer.length;
      heap8().set(c.offer, outPtr);
      c.offerTaken = true;
      return c.offer.length;
    },
    host_net_rtc_answer: (id, sdpPtr) => {
      const c = sockets.get(id);
      if (!c || !c.pc) return 0;
      c.pc.setRemoteDescription({ type: "answer", sdp: cstr(sdpPtr) }).catch(e => console.warn("[net] WebRTC answer rejected", e));
      return 1;
    },
    host_net_rtc_open: id => { const c = sockets.get(id); return c && c.dc && c.dc.readyState === "open" ? 1 : 0; },
    host_net_message_size: id => { const c = sockets.get(id); return (c && c.queue.length) ? c.queue[0].length : 0; },
    host_net_receive: (id, outPtr, cap) => {
      const c = sockets.get(id);
      if (!c || !c.queue.length) return -1;
      const msg = c.queue[0];
      if (msg.length > cap) return -2;
      heap8().set(msg, outPtr);
      c.queue.shift();
      return msg.length;
    },
    host_net_close: id => { const c = sockets.get(id); if (c) { try { c.ws.close(); } catch { } try { if (c.pc) c.pc.close(); } catch { } sockets.delete(id); } },
    host_net_now_ms: () => performance.now(),
    host_net_param: (namePtr, outPtr, cap) => {
      try {
        const value = new URLSearchParams(location.search).get(cstr(namePtr)) || "";
        const bytes = encoder.encode(value);
        if (outPtr && cap > 0) heap8().set(bytes.subarray(0, Math.min(bytes.length, cap)), outPtr);
        return bytes.length;
      } catch { return -1; }
    }
  };

                                                                                
                                                                           
                                                                             
                                                                 
  const withStubs = module => new Proxy(module, {
    get: (target, key) => (key in target ? target[key] : (..._args) => 0)
  });

  const surfaces = new Map(), images = new Map(), vectors = new Map(), animations = new Map(), tiles = new Map(), shaders = new Map(), typefaces = new Map();
  let nextHandle = 1;
  const handle = (map, value) => { const id = nextHandle++; map.set(id, value); return id; };
  const builtinFontHandles = new Map(), pinnedFaces = new Set();
  const fallbackTypefaces = [];
  const pendingFontNotifications = new Set();
  const clearFontCaches = id => {
    const prefix = id + "|";
    for (const [k,f] of fontCache) if (k.startsWith(prefix)) {f.delete();fontCache.delete(k);}
    for (const k of widthCache.keys()) if (k.startsWith(prefix)) widthCache.delete(k);
  };
  const getBuiltinFont = name => {
    if (!/^[a-zA-Z0-9_. -]+$/.test(name)) return 0;
    if (builtinFontHandles.has(name)) return builtinFontHandles.get(name);
    const id = handle(typefaces, defaultTypeface);
    builtinFontHandles.set(name,id);pinnedFaces.add(id);
    fetch("fonts/"+encodeURIComponent(name)).then(r=>{if(!r.ok)throw Error(r.status);return r.arrayBuffer();}).then(bytes=>{
      const face=CanvasKit.Typeface.MakeFreeTypeFaceFromData(bytes);
      if(face){clearFontCaches(id);typefaces.set(id,face);pendingFontNotifications.add(id);}
    }).catch(error=>console.warn("Builtin font fallback:",name,error));
    return id;
  };
  const preloadFont = async name => {
    const r=await fetch("fonts/"+encodeURIComponent(name));
    if(!r.ok)throw Error("Font "+name+" "+r.status);
    const face=CanvasKit.Typeface.MakeFreeTypeFaceFromData(await r.arrayBuffer());
    if(face){const id=handle(typefaces,face);builtinFontHandles.set(name,id);pinnedFaces.add(id);}
  };
  const measure = (font, text) => { if (!font || !text) return 0; const glyphs = font.getGlyphIDs(text); if (!glyphs || !glyphs.length) return 0; const widths = font.getGlyphWidths(glyphs); let w = 0; for (let i = 0; i < widths.length; i++) w += widths[i]; return w; };
                                                                                
                                                                           
                                                                            
  const fontCache = new Map(), widthCache = new Map();
  const fontFor = (face, id, size) => { const k = id + "|" + size; let f = fontCache.get(k); if (!f) { f = new CanvasKit.Font(face, size); f.setEdging(CanvasKit.FontEdging.AntiAlias); f.setSubpixel(true); f.setLinearMetrics(true); f.setHinting(CanvasKit.FontHinting.Slight); fontCache.set(k, f); } return f; };
  const measureCached = (face, id, size, str) => { const k = id + "|" + size + "|" + str; let w = widthCache.get(k); if (w === undefined) { w = measure(fontFor(face, id, size), str); if (widthCache.size > 20000) widthCache.clear(); widthCache.set(k, w); } return w; };
  const faceHasGlyph = (face, id, size, glyph) => {
    const ids = fontFor(face, id, size).getGlyphIDs(glyph);
    if (!ids || !ids.length) return false;
    for (let i = 0; i < ids.length; i++) if (ids[i] === 0) return false;
    return true;
  };
  const selectTextFace = (glyph, primary, primaryId, size) => {
    if (faceHasGlyph(primary, primaryId, size, glyph)) return { face: primary, id: primaryId };
    for (const fallbackId of fallbackTypefaces) {
      const face = typefaces.get(fallbackId);
      if (!face || face === primary || face === defaultTypeface) continue;
      if (faceHasGlyph(face, fallbackId, size, glyph)) return { face, id: fallbackId };
    }
    return { face: primary, id: primaryId };
  };
  const measureWithFallback = (primary, primaryId, size, text) => {
    let width = 0, active = null, run = "";
    const flush = () => {
      if (!run || !active) return;
      width += measureCached(active.face, active.id, size, run);
      run = "";
    };
    for (const glyph of Array.from(text)) {
      const selected = selectTextFace(glyph, primary, primaryId, size);
      if (!active || selected.face !== active.face || selected.id !== active.id) {
        flush();
        active = selected;
      }
      run += glyph;
    }
    flush();
    return width;
  };
  const drawWithFallback = (canvas, text, x, y, paint, primary, primaryId, size) => {
    let penX = x, active = null, run = "";
    const flush = () => {
      if (!run || !active) return;
      const font = fontFor(active.face, active.id, size);
      canvas.drawText(run, penX, y, paint, font);
      penX += measureCached(active.face, active.id, size, run);
      run = "";
    };
    for (const glyph of Array.from(text)) {
      const selected = selectTextFace(glyph, primary, primaryId, size);
      if (!active || selected.face !== active.face || selected.id !== active.id) {
        flush();
        active = selected;
      }
      run += glyph;
    }
    flush();
    return penX - x;
  };
  const paint = (r, g, b, a, stroke = 0) => { const p = new CanvasKit.Paint(); p.setAntiAlias(true); p.setColor(CanvasKit.Color(r, g, b, a)); if (stroke > 0) { p.setStyle(CanvasKit.PaintStyle.Stroke); p.setStrokeWidth(stroke); } return p; };
                                                                             
                                                                            
                                                                              
                                                                              
                                                                             
                                                                             
                      
  const paintCache = new Map();
  const getPaint = (r, g, b, a, stroke) => { const k = r + "|" + g + "|" + b + "|" + a + "|" + stroke; let p = paintCache.get(k); if (!p) { p = paint(r, g, b, a, stroke); paintCache.set(k, p); } return p; };
  const withPaint = (rgba, stroke, fn) => fn(getPaint(rgba[0], rgba[1], rgba[2], rgba[3], stroke));
  const surf = id => surfaces.get(id);
  const color = (r, g, b, a) => [r & 255, g & 255, b & 255, (a & 255) / 255];
  const rect = (x, y, w, h) => CanvasKit.XYWHRect(x, y, w, h);
  const snapScale = id => {
    const s = surf(id);
    if (!s || s.pixelSnap === false) return null;
    const m = s.canvas.getTotalMatrix();
    return m[1] === 0 && m[3] === 0 && m[6] === 0 && m[7] === 0 && m[0] > 0 && m[4] > 0 ? m : null;
  };
  const snapAxis = (position, size, scale, translate) => {
    const start = position * scale + translate, end = (position + size) * scale + translate;
    const snappedStart = Math.floor(start + .5);
    let snappedEnd = Math.floor(end + .5);
    if (snappedEnd <= snappedStart) {
      if (end - start < .5) return [position, size];
      snappedEnd = snappedStart + 1;
    }
    return [(snappedStart - translate) / scale, (snappedEnd - snappedStart) / scale];
  };
  const snapRect = (id, x, y, w, h) => {
    const m = snapScale(id);
    if (!m) return [x, y, w, h];
    const [sx, sw] = snapAxis(x, w, m[0], m[2]), [sy, sh] = snapAxis(y, h, m[4], m[5]);
    return [sx, sy, sw, sh];
  };
  const snapBox = (id, x, y, w, h, stroke) => {
    [x, y, w, h] = snapRect(id, x, y, w, h);
    const m = snapScale(id);
    if (!(stroke > 0) || !m || Math.abs(m[0] - m[4]) > .0001) return [x, y, w, h, stroke, 0];
    const pixels = Math.max(1, Math.floor(stroke * m[0] + .001)), inset = .5 / m[0];
    if (pixels % 2 === 0 || w <= inset * 2 || h <= inset * 2) return [x, y, w, h, pixels / m[0], 0];
    return [x + inset, y + inset, w - inset * 2, h - inset * 2, pixels / m[0], inset];
  };
  const snapLine = (id, x0, y0, x1, y1, stroke) => {
    const m = snapScale(id);
    if (!m || (x0 === x1) === (y0 === y1)) return [x0, y0, x1, y1, stroke];
    const vertical = x0 === x1, scale = vertical ? m[0] : m[4], translate = vertical ? m[2] : m[5];
    const pixels = Math.max(1, Math.floor(stroke * scale + .001));
    const center = (Math.floor((vertical ? x0 : y0) * scale + translate - pixels / 2 + .5) + pixels / 2 - translate) / scale;
    return vertical ? [center, y0, center, y1, pixels / scale] : [x0, center, x1, center, pixels / scale];
  };
  const roundRect = (x, y, w, h, rx, ry) => CanvasKit.RRectXY(rect(x, y, w, h), rx, ry);
  const polygonPath = (points, closed) => new CanvasKit.PathBuilder().addPolygon(points, closed).detachAndDelete();
  const squircleCornersPath = (x, y, width, height, radiusTL, radiusTR, radiusBR, radiusBL, exponent) => {
    const w = Math.max(0, width), h = Math.max(0, height), cap = Math.min(w, h) / 2;
    const [tl, tr, br, bl] = [radiusTL, radiusTR, radiusBR, radiusBL].map(radius => Math.min(Math.max(radius, 0), cap));
    const power = 2 / (exponent > 0 ? Math.max(2, exponent) : 4), segments = 24, points = [];
    const corner = (cx, cy, radius, start) => {
      if (radius <= 0) { points.push(cx, cy); return; }
      for (let i = 0; i <= segments; i++) {
        const angle = start + Math.PI / 2 * i / segments, cos = Math.cos(angle), sin = Math.sin(angle);
        points.push(cx + Math.sign(cos) * Math.abs(cos) ** power * radius, cy + Math.sign(sin) * Math.abs(sin) ** power * radius);
      }
    };
    corner(x + w - tr, y + tr, tr, -Math.PI / 2);
    corner(x + w - br, y + h - br, br, 0);
    corner(x + bl, y + h - bl, bl, Math.PI / 2);
    corner(x + tl, y + tl, tl, Math.PI);
    return polygonPath(points, true);
  };
  const tintFilter = (r, g, b, brightness) => {
    const gain = Number.isFinite(brightness) ? brightness : 1, scales = [r * gain, g * gain, b * gain];
    if (scales.every(scale => Math.abs(scale - 1) <= .0001)) return null;
    return CanvasKit.ColorFilter.MakeMatrix([scales[0], 0, 0, 0, 0, 0, scales[1], 0, 0, 0, 0, 0, scales[2], 0, 0, 0, 0, 0, 1, 0]);
  };
  const blendModeNames = ["Clear", "Src", "Dst", "SrcOver", "DstOver", "SrcIn", "DstIn", "SrcOut", "DstOut", "SrcATop", "DstATop", "Xor", "Plus", "Modulate", "Screen", "Overlay", "Darken", "Lighten", "ColorDodge", "ColorBurn", "HardLight", "SoftLight", "Difference", "Exclusion", "Multiply", "Hue", "Saturation", "Color", "Luminosity"];
  const setBlendMode = (p, mode) => { const value = CanvasKit.BlendMode[blendModeNames[mode]]; if (value) p.setBlendMode(value); };

                                                                                 
                                                                              
                                                                              
                                                                            
                                                                             
                                                                             
                                       
  // CanvasKit keeps decoded pixels with separate alpha. Filtering those mixes in
  // the black of transparent pixels, which puts dark edges on a sprite.
  const premultiplied = image => {
    if (!image) return null;
    const { width, height, alphaType } = image.getImageInfo();
    if (alphaType !== CanvasKit.AlphaType.Unpremul) return image;
    const info = { width, height, colorType: CanvasKit.ColorType.RGBA_8888, alphaType: CanvasKit.AlphaType.Premul, colorSpace: CanvasKit.ColorSpace.SRGB };
    const pixels = image.readPixels(0, 0, info), copy = pixels && CanvasKit.MakeImage(info, pixels, width * 4);
    if (!copy) return image;
    image.delete();
    return copy;
  };
  const imageFromSource = source => premultiplied(CanvasKit.MakeImageFromCanvasImageSource(source));
  const looksLikeSvg = bytes => {
    const limit = Math.min(bytes.length, 1024);
    for (let i = 0; i + 3 < limit; i++) {
      if (bytes[i] === 0x3c && (bytes[i + 1] | 0x20) === 0x73 && (bytes[i + 2] | 0x20) === 0x76 && (bytes[i + 3] | 0x20) === 0x67) return true;
    }
    return false;
  };
  const decodeSvgAsync = (bytes, resolve) => {
    const settle = image => {
      if (image) stats.svgLoaded = (stats.svgLoaded || 0) + 1; else stats.svgFailed = (stats.svgFailed || 0) + 1;
      resolve(image);
    };
    const blob = new Blob([bytes], { type: "image/svg+xml" });
    const toImage = source => { try { return imageFromSource(source); } catch { return null; } };
                                                                               
                                                                            
                                                                
    const viaElement = () => {
      const url = URL.createObjectURL(blob);
      const image = new Image();
      image.onload = () => { settle(toImage(image)); URL.revokeObjectURL(url); };
      image.onerror = () => { settle(null); URL.revokeObjectURL(url); };
      image.src = url;
    };
    if (typeof createImageBitmap !== "function") { viaElement(); return; }
    createImageBitmap(blob).then(bitmap => {
      if (bitmap.width && bitmap.height) { settle(toImage(bitmap)); return; }
      createImageBitmap(blob, { resizeWidth: 256, resizeHeight: 256, resizeQuality: "high" })
        .then(scaled => settle(toImage(scaled)))
        .catch(viaElement);
    }).catch(viaElement);
  };
  // The engine's own decoder reads the formats that CanvasKit cannot (tga, dds, qoi, psd, exr and more).
  let nativeImageDecode = 0, nativeImageRelease = 0;
  const decodeNativeImage = (ptr, size) => {
    if (!nativeImageDecode) return null;
    const dimensions = wasm.kine_web_gl_alloc(8);
    const pixels = table.get(nativeImageDecode)(ptr, size, dimensions, dimensions + 4);
    const width = heap32().getInt32(dimensions, true), height = heap32().getInt32(dimensions + 4, true);
    wasm.kine_web_gl_free(dimensions);
    if (!pixels) return null;
    const image = CanvasKit.MakeImage({ width, height, colorType: CanvasKit.ColorType.RGBA_8888, alphaType: CanvasKit.AlphaType.Unpremul, colorSpace: CanvasKit.ColorSpace.SRGB }, heap8().slice(pixels, pixels + width * height * 4), width * 4);
    table.get(nativeImageRelease)(pixels);
    return image;
  };
  const loadImageFromMemory = (ptr, size) => {
    const bytes = heap8().slice(ptr, ptr + size);
    if (looksLikeSvg(bytes)) {
      const id = handle(images, null);
      decodeSvgAsync(bytes, image => {
        if (!images.has(id)) { image?.delete?.(); return; }
        if (!image) return;
        images.set(id, image);
        vectors.set(id, { blob: new Blob([bytes], { type: "image/svg+xml" }), width: image.width(), height: image.height(), ratio: 1 });
      });
      return id;
    }
    const isGif = bytes[0] === 0x47 && bytes[1] === 0x49 && bytes[2] === 0x46;
    const animation = isGif ? CanvasKit.MakeAnimatedImageFromEncoded(bytes) : null;
    if (animation && animation.getFrameCount() > 1) {
      const id = handle(images, premultiplied(animation.makeImageAtCurrentFrame()));
      animations.set(id, { source: animation, due: 0 });
      return id;
    }
    animation?.delete();
    const image = premultiplied(CanvasKit.MakeImageFromEncoded(bytes) || decodeNativeImage(ptr, size));
    if (image) { stats.rasterLoaded = (stats.rasterLoaded || 0) + 1; return handle(images, image); }
    stats.rasterFailed = (stats.rasterFailed || 0) + 1;
    return 0;
  };
  const imageFromSourceAsync = (source, id) => {
    const settle = image => {
      if (!images.has(id)) { image?.delete?.(); return; }
      if (image) {
        images.set(id, image);
        stats.remoteImagesLoaded = (stats.remoteImagesLoaded || 0) + 1;
      } else {
        stats.remoteImageErrors = (stats.remoteImageErrors || 0) + 1;
      }
    };
    const toImage = source => {
      try { return imageFromSource(source); }
      catch (error) { console.warn("Image decode", error); return null; }
    };
    const loadUrl = url => {
      const image = new Image();
      image.crossOrigin = "anonymous";
      image.onload = () => { settle(toImage(image)); };
      image.onerror = () => { settle(null); };
      image.src = url;
    };
    if (/^rbxassetid:\/\//i.test(source)) {
      const assetId = source.slice(source.indexOf("://") + 3).match(/^\d+/)?.[0];
      if (!assetId) { settle(null); return; }
      const endpoint = "https://thumbnails.roblox.com/v1/assets?assetIds=" +
        encodeURIComponent(assetId) + "&size=420x420&format=Png&isCircular=false";
      fetch(endpoint).then(response => {
        if (!response.ok) throw Error("Roblox thumbnail lookup: " + response.status);
        return response.json();
      }).then(result => {
        const url = result?.data?.[0]?.imageUrl;
        if (!url) throw Error("Roblox did not return a thumbnail for asset " + assetId);
        loadUrl(url);
      }).catch(error => { stats.remoteImageErrors = (stats.remoteImageErrors || 0) + 1; console.warn("Roblox image", source, error); settle(null); });
      return;
    }
    if (/^https?:\/\//i.test(source) || /^data:image\//i.test(source) || source.startsWith("blob:")) {
      loadUrl(source);
      return;
    }
    const url = new URL(source, location.href).href;
    fetch(url).then(response => {
      if (!response.ok) throw Error("Image request: " + response.status);
      return response.blob();
    }).then(blob => {
      if (typeof createImageBitmap === "function") return createImageBitmap(blob);
      return new Promise((resolve, reject) => {
        const image = new Image(), objectUrl = URL.createObjectURL(blob);
        image.onload = () => { URL.revokeObjectURL(objectUrl); resolve(image); };
        image.onerror = () => { URL.revokeObjectURL(objectUrl); reject(Error("Image decode failed")); };
        image.src = objectUrl;
      });
    }).then(sourceImage => settle(toImage(sourceImage))).catch(error => {
      const url = new URL(source, location.href).href;
      const image = new Image();
      image.crossOrigin = "anonymous";
      image.onload = () => settle(toImage(image));
      image.onerror = () => {
        stats.remoteImageErrors = (stats.remoteImageErrors || 0) + 1;
        console.warn("Image file", source, error);
        settle(null);
      };
      image.src = url;
    });
  };
  const loadImageFromFile = ptr => {
    const source = cstr(ptr);
    if (!source) return 0;
    const id = handle(images, null);
    imageFromSourceAsync(source, id);
    return id;
  };

                                                                                   
                                                                        
  const imageWidth = id => vectors.get(id)?.width ?? images.get(id)?.width() ?? 0;
  const imageHeight = id => vectors.get(id)?.height ?? images.get(id)?.height() ?? 0;
  const releaseImage = id => {
    images.get(id)?.delete();
    animations.get(id)?.source.delete();
    tiles.get(id)?.picture.delete();
    images.delete(id); vectors.delete(id); animations.delete(id); tiles.delete(id);
  };
  const advanceAnimation = (id, animation) => {
    const now = performance.now(), wait = duration => Math.max(10, duration);
    if (!animation.due) { animation.due = now + wait(animation.source.currentFrameDuration()); return; }
    if (now < animation.due) return;
    for (let step = 0; step < 120 && now >= animation.due; step++) {
      const duration = animation.source.decodeNextFrame();
      animation.due = duration < 0 ? Infinity : animation.due + wait(duration);
    }
    if (now >= animation.due) animation.due = now;
    const frame = premultiplied(animation.source.makeImageAtCurrentFrame());
    if (!frame) return;
    images.get(id)?.delete();
    images.set(id, frame);
  };
  // An SVG is kept as pixels, so one that is drawn larger is turned into pixels
  // again at the new size. The previous pixels stay in use until that is done.
  const MAX_VECTOR_PIXELS = 2048;
  const sharpenVector = (id, vector, ratio) => {
    vector.busy = true;
    const render = () => {
      vector.busy = false;
      if (vectors.get(id) !== vector) return;
      const canvas = document.createElement("canvas");
      canvas.width = Math.ceil(vector.width * ratio); canvas.height = Math.ceil(vector.height * ratio);
      canvas.getContext("2d").drawImage(vector.element, 0, 0, canvas.width, canvas.height);
      const image = imageFromSource(canvas);
      vector.ratio = ratio;
      if (!image) return;
      images.get(id)?.delete();
      images.set(id, image);
    };
    if (vector.element) { setTimeout(render); return; }
    const element = new Image(), url = URL.createObjectURL(vector.blob);
    element.onload = () => { vector.element = element; render(); URL.revokeObjectURL(url); };
    element.onerror = () => { URL.revokeObjectURL(url); };
    element.src = url;
  };
  // artwork gives the pixels to draw for an image, and how many of them make one
  // unit of its own size. scale is how much larger than that size it is drawn.
  const artwork = (id, canvas, scale) => {
    const animation = animations.get(id);
    if (animation) advanceAnimation(id, animation);
    const image = images.get(id), vector = vectors.get(id);
    if (!image) return null;
    if (!vector) return { image, kx: 1, ky: 1 };
    const m = canvas.getTotalMatrix();
    const wanted = Math.max(Math.hypot(m[0], m[3]), Math.hypot(m[1], m[4])) * scale;
    const ratio = Math.min(2 ** (Math.ceil(Math.log2(wanted) * 2) / 2), MAX_VECTOR_PIXELS / Math.max(vector.width, vector.height));
    if (!vector.busy && ratio > vector.ratio * 1.01) sharpenVector(id, vector, ratio);
    return { image, kx: image.width() / vector.width, ky: image.height() / vector.height };
  };
  const imagePaint = alpha => {
    const p = new CanvasKit.Paint();
    p.setAntiAlias(true);
    if ((alpha & 255) < 255) p.setAlphaf((alpha & 255) / 255);
    return p;
  };
  const drawArt = (canvas, art, sx, sy, sw, sh, dx, dy, dw, dh, p, filter = CanvasKit.FilterMode.Linear, mip = CanvasKit.MipmapMode.Nearest) =>
    canvas.drawImageRectOptions(art.image, rect(sx * art.kx, sy * art.ky, sw * art.kx, sh * art.ky), rect(dx, dy, dw, dh), filter, mip, p);
  // Tiles are one repeating fill. Separate tiles show gaps between them when the
  // camera turns or stops between two pixels, and a large floor has thousands.
  const tileShader = (id, art, tile, filter, mip, x, y) => {
    const key = [...tile, filter.value].join();
    let kept = tiles.get(id);
    if (kept?.image !== art.image || kept.key !== key) {
      const [sx, sy, sw, sh, w, h] = tile;
      const recorder = new CanvasKit.PictureRecorder(), p = imagePaint(255);
      drawArt(recorder.beginRecording(rect(0, 0, w, h)), art, sx, sy, sw, sh, 0, 0, w, h, p, filter, mip);
      kept?.picture.delete();
      kept = { key, image: art.image, picture: recorder.finishRecordingAsPicture() };
      tiles.set(id, kept);
      recorder.delete(); p.delete();
    }
    return kept.picture.makeShader(CanvasKit.TileMode.Repeat, CanvasKit.TileMode.Repeat, CanvasKit.FilterMode.Linear, [1, 0, x, 0, 1, y, 0, 0, 1], rect(0, 0, tile[4], tile[5]));
  };
  const drawWholeImage = (canvas, id, x, y, w, h, p) => {
    const iw = imageWidth(id), ih = imageHeight(id), art = artwork(id, canvas, Math.max(w / iw, h / ih));
    if (art) drawArt(canvas, art, 0, 0, iw, ih, x, y, w, h, p);
  };
  const particleScale = (values, count) => {
    let scale = 0;
    for (let at = 0; at < count * 16; at += 16) scale = Math.max(scale, values[at + 6] * 2 * Math.max(Math.abs(values[at + 7]), Math.abs(values[at + 8])) / Math.min(values[at + 2], values[at + 3]));
    return Number.isFinite(scale) && scale > 0 ? scale : 1;
  };
  let shaderError = "", shaderErrorPointer = 0;
  let bloomEffect = null, vignetteEffect = null;
  const BLOOM_SOURCE = `
uniform shader image;
uniform float2 levels;
half4 main(float2 p) {
	half4 c = image.eval(p);
	half3 glow = saturate((c.rgb - half(levels.x) * c.a) * half(levels.y));
	return half4(glow, max(glow.r, max(glow.g, glow.b)));
}
`;
  const VIGNETTE_SOURCE = `
uniform float4 bounds;
uniform float4 shape;
uniform float4 color;
half4 main(float2 p) {
	float2 d = abs((p - bounds.xy) / bounds.zw - 0.5) * shape.x;
	d.x *= shape.z;
	d = pow(saturate(d), float2(shape.y));
	float amount = 1.0 - pow(saturate(1.0 - dot(d, d)), shape.w);
	float alpha = amount * color.a;
	return half4(half3(color.rgb * alpha), half(alpha));
}
`;
  const shaderText = value => {
    const text = encoder.encode(value);
    if (shaderErrorPointer) wasm.kine_web_gl_free(shaderErrorPointer);
    shaderErrorPointer = wasm.kine_web_gl_alloc(text.length + 1);
    heap8().set(text, shaderErrorPointer);
    heap8()[shaderErrorPointer + text.length] = 0;
    return shaderErrorPointer;
  };
  const beginOffscreen = (id, slot) => {
    const s = surf(id);
    if (!s || s[slot]) return 0;
    const bounds = s.canvas.getDeviceClipBounds();
    if (!(bounds[2] > bounds[0] && bounds[3] > bounds[1])) return 0;
    const target = s.surface.makeSurface({ width: s.w, height: s.h, alphaType: CanvasKit.AlphaType.Premul,
      colorType: CanvasKit.ColorType.RGBA_8888, colorSpace: CanvasKit.ColorSpace.SRGB });
    if (!target) return 0;
    const matrix = s.canvas.getTotalMatrix(), canvas = target.getCanvas();
    canvas.clear(CanvasKit.Color(0, 0, 0, 0));
    canvas.clipRect(CanvasKit.LTRBRect(...bounds), CanvasKit.ClipOp.Intersect, false);
    canvas.concat(matrix);
    s[slot] = { surface: s.surface, canvas: s.canvas, bounds: [...bounds] };
    s.surface = target; s.canvas = canvas;
    return 1;
  };
  const captureShaderPassScene = s => {
    const passes = s.shaderPasses;
    if (!passes.images.length) {
      s.surface.flush();
      const image = s.surface.makeImageSnapshot(passes.bounds);
      if (!image) return false;
      passes.images.push(image);
    }
    return true;
  };
  const shaderNumbers = (shader, name, values) => {
    const uniform = shader.uniforms.get(name);
    if (!uniform || (uniform.columns * uniform.rows !== values.length && uniform.extent !== values.length)) return 0;
    if (uniform.isInteger && values.some(value => !(Math.abs(value) <= 0x7fffffff))) return 0;
    shader.values.set(uniform.isInteger ? values.map(Math.trunc) : values, uniform.slot);
    return 1;
  };
  const safeDelete = obj => { try { obj?.delete?.(); } catch {} };
  const readSurfacePixels = (s, x, y, w, h) => {
    const info = { width: w, height: h, colorType: CanvasKit.ColorType.RGBA_8888,
      alphaType: CanvasKit.AlphaType.Premul, colorSpace: CanvasKit.ColorSpace.SRGB };
    try {
      if (typeof s.canvas?.readPixels === "function") return s.canvas.readPixels(x, y, info);
      if (typeof s.surface?.readPixels === "function") return s.surface.readPixels(info, null, x, y);
    } catch (error) { console.warn("Surface readPixels", error); }
    return null;
  };
  const captureBackdrop = s => {
    if (s.backdrop || s.backdropSource == null) return s.backdrop;
    const source = surf(s.backdropSource);
    s.backdropSource = null;
    let temporarySurface = null, worldImage = null, sourceImage = null;
    try {
      temporarySurface = s.surface.makeSurface({ width: s.w, height: s.h, alphaType: CanvasKit.AlphaType.Premul,
        colorType: CanvasKit.ColorType.RGBA_8888, colorSpace: CanvasKit.ColorSpace.SRGB }) || CanvasKit.MakeSurface(s.w, s.h);
      if (!temporarySurface) return null;
      const c = temporarySurface.getCanvas();
      c.clear(CanvasKit.Color(0, 0, 0, 0));
      try { worldImage = CanvasKit.MakeLazyImageFromTextureSource(worldEl); }
      catch { try { worldImage = CanvasKit.MakeImageFromCanvasImageSource(worldEl); } catch (error) { console.warn("Backdrop world snapshot", error); } }
      if (worldImage) {
        c.drawImageRectOptions(worldImage, rect(0, 0, worldImage.width(), worldImage.height()), rect(0, 0, s.w, s.h), CanvasKit.FilterMode.Linear, CanvasKit.MipmapMode.None);
      }
      sourceImage = source?.surface.makeImageSnapshot();
      if (sourceImage) c.drawImageRectOptions(sourceImage, rect(0, 0, source.w, source.h), rect(0, 0, s.w, s.h), CanvasKit.FilterMode.Linear, CanvasKit.MipmapMode.None);
      temporarySurface.flush();
      s.backdrop = temporarySurface.makeImageSnapshot();
    } catch (error) {
      console.warn("Backdrop capture", error);
    } finally {
      safeDelete(worldImage);
      safeDelete(sourceImage);
      safeDelete(temporarySurface);
    }
    return s.backdrop;
  };
  const skia = {
                                                                             
                                                                             
                                                                          
                                                                                 
    Kine_Skia_Surface_CreateWindow: (w, h, layer) => { const el = layer === 0 ? baseEl : overlayEl; el.width = w; el.height = h;
                                                                                        
      if (layer === 0 && (worldEl.width !== w || worldEl.height !== h)) { worldEl.width = w; worldEl.height = h; }
      const s = CanvasKit.MakeWebGLCanvasSurface(el) || CanvasKit.MakeSWCanvasSurface(el); stats.surfaces++; return handle(surfaces, { surface: s, canvas: s.getCanvas(), el, w, h }); },
                                                                    
    Kine_Skia_Surface_Create: (w, h) => { const s = CanvasKit.MakeSurface(Math.max(1, w), Math.max(1, h)); if (!s) return 0;
      stats.surfaces++; return handle(surfaces, { surface: s, canvas: s.getCanvas(), el: null, w, h }); },
    Kine_Skia_Surface_Destroy: id => { const s = surf(id); if (s) { const backdrop = s.backdrop; s.backdrop = null; safeDelete(backdrop); safeDelete(s.surface); if (s.pixels) wasm.kine_heap_free?.(s.pixels); surfaces.delete(id); } },
    Kine_Skia_Surface_GetWidth: id => surf(id)?.w || 0, Kine_Skia_Surface_GetHeight: id => surf(id)?.h || 0,
                                                                              
                                                                             
                                                                                 
    Kine_Skia_Surface_SetBackdropFromSurface: (id, sourceId) => {
      const s = surf(id);
      if (!s) return;
      const backdrop = s.backdrop;
      s.backdrop = null;
      safeDelete(backdrop);
      s.backdropSource = sourceId;
    },
    Kine_Skia_Surface_ClearBackdrop: id => {
      const s = surf(id);
      if (s) { const backdrop = s.backdrop; s.backdrop = null; safeDelete(backdrop); s.backdropSource = null; }
    },
                                                                              
                                                                            
                                                                           
    Kine_Skia_Surface_GetRowBytes: id => (surf(id)?.w || 0) * 4,
    Kine_Skia_Surface_GetPixels: id => {
      const s = surf(id);
      if (!s || !wasm?.kine_heap_alloc) return 0;
      const size = s.w * s.h * 4;
      if (!s.pixels) { s.pixels = wasm.kine_heap_alloc(size, 16); s.pixelsStale = true; }
      if (!s.pixels) return 0;
      if (s.pixelsStale) {
        const data = readSurfacePixels(s, 0, 0, s.w, s.h);
        if (!data) return 0;
        heap8().set(data.subarray(0, size), s.pixels);
        s.pixelsStale = false;
      }
      return s.pixels;
    },
    Kine_Skia_Surface_Flush: id => { const t = performance.now(); const s = surf(id); s?.surface.flush(); if (s) s.pixelsStale = true; stats.flushMs = performance.now() - t; },
    Kine_Skia_Surface_Clear: (id, r, g, b, a) => { const t = performance.now(); surf(id)?.canvas.clear(CanvasKit.Color(r, g, b, a)); stats.clearMs = performance.now() - t; },
    Kine_Skia_Surface_DrawRect: (id, x, y, w, h, r, g, b, a, sw) => { [x, y, w, h, sw] = snapBox(id, x, y, w, h, sw); stats.draws2d++; withPaint(color(r, g, b, a), sw, p => surf(id)?.canvas.drawRect(rect(x, y, w, h), p)); },
    Kine_Skia_Surface_DrawRoundRect: (id, x, y, w, h, rx, ry, r, g, b, a, sw) => { let inset; [x, y, w, h, sw, inset] = snapBox(id, x, y, w, h, sw); withPaint(color(r, g, b, a), sw, p => surf(id)?.canvas.drawRRect(roundRect(x, y, w, h, Math.max(0, rx - inset), Math.max(0, ry - inset)), p)); },
    Kine_Skia_Surface_DrawRotatedRect: (id, cx, cy, w, h, degrees, r, g, b, a, sw) => { const c = surf(id)?.canvas; if (!c) return; c.save(); c.rotate(degrees, cx, cy); withPaint(color(r, g, b, a), sw, p => c.drawRect(rect(cx - w / 2, cy - h / 2, w, h), p)); c.restore(); },
    Kine_Skia_Surface_DrawCircle: (id, cx, cy, rad, r, g, b, a, sw) => withPaint(color(r, g, b, a), sw, p => surf(id)?.canvas.drawCircle(cx, cy, rad, p)),
    Kine_Skia_Surface_DrawOval: (id, x, y, w, h, r, g, b, a, sw) => { [x, y, w, h, sw] = snapBox(id, x, y, w, h, sw); withPaint(color(r, g, b, a), sw, p => surf(id)?.canvas.drawOval(rect(x, y, w, h), p)); },
    Kine_Skia_Surface_DrawLine: (id, x0, y0, x1, y1, sw, r, g, b, a) => { [x0, y0, x1, y1, sw] = snapLine(id, x0, y0, x1, y1, sw); withPaint(color(r, g, b, a), Math.max(sw, .01), p => surf(id)?.canvas.drawLine(x0, y0, x1, y1, p)); },
    Kine_Skia_Surface_DrawArc: (id, x, y, w, h, start, sweep, useCenter, r, g, b, a, sw) => withPaint(color(r, g, b, a), sw, p => surf(id)?.canvas.drawArc(rect(x, y, w, h), start, sweep, !!useCenter, p)),
    Kine_Skia_Surface_DrawPolygon: (id, ptr, count, closed, r, g, b, a, sw) => {
      const c = surf(id)?.canvas;
      if (!c || count < 2) return;
      const path = polygonPath(new Float32Array(memory.buffer, ptr, count * 2), !!closed);
      withPaint(color(r, g, b, a), sw, p => c.drawPath(path, p));
      path.delete();
    },
    Kine_Skia_Surface_SetPixelSnap: (id, enabled) => {
      const s = surf(id);
      if (!s) return false;
      const previous = s.pixelSnap !== false;
      s.pixelSnap = !!enabled;
      return previous;
    },
    Kine_Skia_Surface_Save: id => surf(id)?.canvas.save(), Kine_Skia_Surface_Restore: id => surf(id)?.canvas.restore(),
    Kine_Skia_Surface_SaveLayerAlpha: (id, alpha) => {
      const c = surf(id)?.canvas;
      if (!c) return;
      const p = new CanvasKit.Paint();
      p.setAlphaf(alpha); c.saveLayer(p); p.delete();
    },
    Kine_Skia_Surface_Translate: (id, x, y) => surf(id)?.canvas.translate(x, y), Kine_Skia_Surface_Rotate: (id, d) => surf(id)?.canvas.rotate(d, 0, 0), Kine_Skia_Surface_Scale: (id, x, y) => surf(id)?.canvas.scale(x, y),
    Kine_Skia_Surface_ClipRect: (id, x, y, w, h) => surf(id)?.canvas.clipRect(rect(...snapRect(id, x, y, w, h)), CanvasKit.ClipOp.Intersect, true),
    Kine_Skia_Surface_ClipRoundRect: (id, x, y, w, h, rx, ry) => surf(id)?.canvas.clipRRect(roundRect(...snapRect(id, x, y, w, h), rx, ry), CanvasKit.ClipOp.Intersect, true),
    Kine_Skia_Surface_ClipSquircle: (id, x, y, w, h, rad) => surf(id)?.canvas.clipRRect(roundRect(...snapRect(id, x, y, w, h), rad, rad), CanvasKit.ClipOp.Intersect, true),
    Kine_Skia_Surface_DrawSquircle: (id, x, y, w, h, rad, exp, r, g, b, a, sw) => skia.Kine_Skia_Surface_DrawRoundRect(id, x, y, w, h, rad, rad, r, g, b, a, sw),
    Kine_Skia_Surface_DrawSquircleCorners: (id, x, y, w, h, tl, tr, br, bl, exp, r, g, b, a, sw) => {
      const c = surf(id)?.canvas;
      if (!c || w <= 0 || h <= 0) return;
      let inset;
      [x, y, w, h, sw, inset] = snapBox(id, x, y, w, h, sw);
      const path = squircleCornersPath(x, y, w, h, ...[tl, tr, br, bl].map(radius => Math.max(0, radius - inset)), exp);
      withPaint(color(r, g, b, a), sw, p => c.drawPath(path, p));
      path.delete();
    },
    Kine_Skia_Surface_ClipSquircleCorners: (id, x, y, w, h, tl, tr, br, bl, exp) => {
      const c = surf(id)?.canvas;
      if (!c || w <= 0 || h <= 0) return;
      const path = squircleCornersPath(...snapRect(id, x, y, w, h), tl, tr, br, bl, exp);
      c.clipPath(path, CanvasKit.ClipOp.Intersect, true);
      path.delete();
    },
    Kine_Skia_Surface_DrawUIShadow: (id, x, y, w, h, rad, exp, ox, oy, blur, spread, r, g, b, a) => { [x, y, w, h] = snapRect(id, x, y, w, h); const p = paint(r, g, b, a / 255); p.setMaskFilter(CanvasKit.MaskFilter.MakeBlur(CanvasKit.BlurStyle.Normal, blur, true)); surf(id)?.canvas.drawRRect(roundRect(x + ox - spread, y + oy - spread, w + spread * 2, h + spread * 2, rad, rad), p); p.delete(); },
    Kine_Skia_Surface_DrawBackdropBlurRect: (id, x, y, w, h, rx, ry, blur, alpha, r, g, b, a) => {
      const s = surf(id), c = s?.canvas;
      if (!s || !c) return;
      let ownedSnapshot = false;
      try {
        const snapshot = captureBackdrop(s) || (ownedSnapshot = true, s.surface.makeImageSnapshot());
        if (!snapshot) throw Error("Backdrop snapshot unavailable");
        const filter = CanvasKit.ImageFilter.MakeBlur(Math.max(0, blur), Math.max(0, blur), CanvasKit.TileMode.Decal, null);
        const p = new CanvasKit.Paint();
        p.setImageFilter(filter);
        c.save();
        c.clipRRect(roundRect(x, y, w, h, rx, ry), CanvasKit.ClipOp.Intersect, true);
        c.drawImageRectOptions(snapshot, rect(0, 0, snapshot.width(), snapshot.height()), rect(0, 0, s.w, s.h), CanvasKit.FilterMode.Linear, CanvasKit.MipmapMode.None, p);
        c.restore();
        p.delete(); filter.delete();
        if (ownedSnapshot) snapshot.delete();
      } catch (error) {
        console.warn("Backdrop blur fallback", error);
      }
      skia.Kine_Skia_Surface_DrawRoundRect(id, x, y, w, h, rx, ry, r, g, b, Math.round(a * alpha / 255), 0);
    },
    Kine_Skia_Surface_DrawBackdropBlurSquircle: (id, x, y, w, h, rad, exp, blur, alpha, r, g, b, a) => {
      skia.Kine_Skia_Surface_DrawBackdropBlurRect(id, x, y, w, h, rad, rad, blur, alpha, r, g, b, a);
    },
    Kine_Skia_Surface_DrawBackdropRect: (id, x, y, w, h, rx, ry, exponent, ox, oy, blur, brightness, contrast, saturation, hue, morphology, displacement, pixelate, zoom, alpha, r, g, b, a) => {
      const s = surf(id), c = s?.canvas;
      if (!s || !c) return;
      const z = Math.max(1, Number.isFinite(zoom) && zoom > 0 ? zoom : 1);
      let ownedSnapshot = false;
      try {
        const snapshot = captureBackdrop(s) || (ownedSnapshot = true, s.surface.makeImageSnapshot());
        if (snapshot) {
          const filter = blur > 0 ? CanvasKit.ImageFilter.MakeBlur(blur, blur, CanvasKit.TileMode.Decal, null) : null;
          const p = new CanvasKit.Paint();
          if (filter) p.setImageFilter(filter);
          const source = rect((s.w - s.w / z) / 2 - ox, (s.h - s.h / z) / 2 - oy, s.w / z, s.h / z);
          c.save();
          c.clipRRect(roundRect(x, y, w, h, rx, ry), CanvasKit.ClipOp.Intersect, true);
          c.drawImageRectOptions(snapshot, source, rect(x, y, w, h), CanvasKit.FilterMode.Linear, CanvasKit.MipmapMode.None, p);
          c.restore();
          p.delete(); filter?.delete();
          if (ownedSnapshot) snapshot.delete();
        }
      } catch (error) { console.warn("Backdrop effect", error); }
      skia.Kine_Skia_Surface_DrawRoundRect(id, x, y, w, h, rx, ry, r, g, b, Math.round(a * alpha / 255), 0);
    },
    Kine_Skia_Surface_DrawMagnifierRect: (id, x, y, w, h, zoom, inset, alpha) => {
      const s = surf(id), c = s?.canvas;
      if (!s || !c) return;
      let ownedSnapshot = false;
      try {
        const snapshot = captureBackdrop(s) || (ownedSnapshot = true, s.surface.makeImageSnapshot());
        if (!snapshot) return;
        const z = Math.max(1, Number.isFinite(zoom) ? zoom : 1);
        const sourceW = w / z, sourceH = h / z;
        const source = rect((s.w - sourceW) / 2 + inset, (s.h - sourceH) / 2 + inset, Math.max(1, sourceW - inset * 2), Math.max(1, sourceH - inset * 2));
        const p = new CanvasKit.Paint();
        p.setAlphaf(Math.max(0, Math.min(255, alpha)) / 255);
        c.save();
        c.clipRRect(roundRect(x, y, w, h, 8, 8), CanvasKit.ClipOp.Intersect, true);
        c.drawImageRectOptions(snapshot, source, rect(x, y, w, h), CanvasKit.FilterMode.Linear, CanvasKit.MipmapMode.None, p);
        c.restore();
        p.delete();
        if (ownedSnapshot) snapshot.delete();
      } catch (error) { console.warn("Magnifier", error); }
    },
    Kine_Skia_Surface_DrawText: (id, text, x, y, size, font, r, g, b, a) => { const c = surf(id)?.canvas; if (!c || !defaultTypeface) return; withPaint(color(r, g, b, a), 0, p => drawWithFallback(c, cstr(text), x, y, p, defaultTypeface, 0, size)); },
    Kine_Skia_Surface_DrawTextShadow: (id, text, x, y, size, font, ox, oy, blur, spread, r, g, b, a) => {
      const c = surf(id)?.canvas;
      if (!c || !defaultTypeface) return;
      const p = paint(r, g, b, a);
      if (blur > 0) p.setMaskFilter(CanvasKit.MaskFilter.MakeBlur(CanvasKit.BlurStyle.Normal, blur, true));
      drawWithFallback(c, cstr(text), x + ox, y + oy, p, defaultTypeface, 0, size); p.delete();
    },
    Kine_Skia_Surface_DrawTextBlurred: (id, text, x, y, size, font, blur, r, g, b, a) => {
      const c = surf(id)?.canvas;
      if (!c || !defaultTypeface) return;
      const p = paint(r, g, b, a);
      if (blur > 0) p.setMaskFilter(CanvasKit.MaskFilter.MakeBlur(CanvasKit.BlurStyle.Normal, blur, true));
      drawWithFallback(c, cstr(text), x, y, p, defaultTypeface, 0, size); p.delete();
    },
    Kine_Skia_Surface_MeasureText: (text, size) => measureWithFallback(defaultTypeface, 0, size, cstr(text)),
    Kine_Skia_Surface_GetFontAscent: size => -size * .8, Kine_Skia_Surface_GetFontLineHeight: size => size * 1.2,
    Kine_Skia_Typeface_LoadFromMemory: (ptr, size) => { const bytes = heap8().slice(ptr, ptr + size); const tf = CanvasKit.Typeface.MakeFreeTypeFaceFromData(bytes.buffer); return tf ? handle(typefaces, tf) : 0; },
    Kine_Skia_Typeface_LoadFromMemoryWithVariation: (ptr, size) => { const bytes = heap8().slice(ptr, ptr + size); const tf = CanvasKit.Typeface.MakeFreeTypeFaceFromData(bytes.buffer); return tf ? handle(typefaces, tf) : 0; },
    Kine_Skia_Typeface_SetFallback: id => { fallbackTypefaces.length = 0; if (id) fallbackTypefaces.push(id); },
    Kine_Skia_Typeface_AddFallback: id => { if (id && !fallbackTypefaces.includes(id)) fallbackTypefaces.push(id); },
    Kine_Skia_Typeface_LoadFromFile: ptr => {const path=cstr(ptr);return path.startsWith("builtin://fonts/")?getBuiltinFont(path.slice(16)):0;},
    Kine_Skia_Typeface_Destroy: id => { if(pinnedFaces.has(id))return;clearFontCaches(id);typefaces.get(id)?.delete();typefaces.delete(id); },
    Kine_Skia_Typeface_MeasureText: (tf, text, size) => { const face = typefaces.get(tf) || defaultTypeface; if (!face) return 0; return measureWithFallback(face, tf, size, cstr(text)); },
    Kine_Skia_Typeface_GetLineHeight: (tf, size) => size * 1.2, Kine_Skia_Typeface_GetAscent: (tf, size) => -size * .8,
    Kine_Skia_Surface_DrawTextTypeface: (id, text, x, y, size, tf, r, g, b, a) => { const c = surf(id)?.canvas, face = typefaces.get(tf) || defaultTypeface; if (!c || !face) return; stats.draws2d++; withPaint(color(r, g, b, a), 0, p => drawWithFallback(c, cstr(text), x, y, p, face, tf, size)); },
    Kine_Skia_Surface_DrawTextShadowTypeface: (id, text, x, y, size, tf, ox, oy, blur, spread, r, g, b, a) => {
      const c = surf(id)?.canvas, face = typefaces.get(tf) || defaultTypeface;
      if (!c || !face) return;
      const p = paint(r, g, b, a);
      if (blur > 0) p.setMaskFilter(CanvasKit.MaskFilter.MakeBlur(CanvasKit.BlurStyle.Normal, blur, true));
      drawWithFallback(c, cstr(text), x + ox, y + oy, p, face, tf, size); p.delete();
    },
    Kine_Skia_Surface_DrawTextBlurredTypeface: (id, text, x, y, size, tf, blur, r, g, b, a) => { const c = surf(id)?.canvas, face = typefaces.get(tf) || defaultTypeface; if (!c || !face) return; const p = paint(r, g, b, a); if (blur > 0) p.setMaskFilter(CanvasKit.MaskFilter.MakeBlur(CanvasKit.BlurStyle.Normal, blur, true)); drawWithFallback(c, cstr(text), x, y, p, face, tf, size); p.delete(); },
    Kine_Skia_Image_LoadFromFile: loadImageFromFile,
    Kine_Skia_Image_LoadFromMemory: loadImageFromMemory,
    Kine_Skia_Image_SetDecoder: (decode, release) => { nativeImageDecode = decode; nativeImageRelease = release; },
    Kine_Skia_Image_Destroy: releaseImage, Kine_Skia_Image_GetWidth: imageWidth, Kine_Skia_Image_GetHeight: imageHeight,
    Kine_Skia_Image_IsAnimating: id => animations.has(id) ? 1 : 0,
    Kine_Skia_Surface_DrawImage: (id, img, x, y, alpha) => skia.Kine_Skia_Surface_DrawImageSized(id, img, x, y, imageWidth(img), imageHeight(img), alpha),
    Kine_Skia_Surface_DrawImageSized: (id, img, x, y, w, h, alpha = 255) => {
      const c = surf(id)?.canvas;
      if (!c || !images.get(img) || !(w > 0) || !(h > 0)) return;
      const p = imagePaint(alpha);
      drawWholeImage(c, img, ...snapRect(id, x, y, w, h), p);
      p.delete();
    },
    Kine_Skia_Surface_DrawImageBlurredSized: (id, img, x, y, w, h, blur, alpha) => {
      const c = surf(id)?.canvas;
      if (!c || !images.get(img) || w <= 0 || h <= 0) return;
      const p = imagePaint(Math.max(0, Math.min(255, alpha)));
      const filter = blur > 0 ? CanvasKit.ImageFilter.MakeBlur(blur, blur, CanvasKit.TileMode.Decal, null) : null;
      if (filter) p.setImageFilter(filter);
      drawWholeImage(c, img, x, y, w, h, p);
      filter?.delete(); p.delete();
    },
    Kine_Skia_Surface_DrawImageRect: (id, img, sx, sy, sw, sh, dx, dy, dw, dh, alpha = 255) => {
      const c = surf(id)?.canvas;
      if (!c || !(sw > 0) || !(sh > 0) || !(dw > 0) || !(dh > 0)) return;
      const art = artwork(img, c, Math.max(dw / sw, dh / sh));
      if (!art) return;
      const p = imagePaint(alpha);
      drawArt(c, art, sx, sy, sw, sh, ...snapRect(id, dx, dy, dw, dh), p);
      p.delete();
    },
    Kine_Skia_Surface_DrawImageScaled: (id, img, srcX, srcY, srcWidth, srcHeight, dstX, dstY, dstWidth, dstHeight, tileSizeX, tileSizeY, scaleType, resample, r, g, b, colorA, alpha, blendMode = 3, brightness = 1, tileOffsetX = 0, tileOffsetY = 0) => {
      const c = surf(id)?.canvas; if (!images.get(img) || !c || !(dstWidth > 0) || !(dstHeight > 0)) return;
      [dstX, dstY, dstWidth, dstHeight] = snapRect(id, dstX, dstY, dstWidth, dstHeight);
      stats.draws2d++;
      const fullWidth = imageWidth(img), fullHeight = imageHeight(img);
      srcX = Math.min(Math.max(srcX, 0), Math.max(0, fullWidth - 1)); srcY = Math.min(Math.max(srcY, 0), Math.max(0, fullHeight - 1));
      const sw = Math.min(srcWidth > 0 ? srcWidth : Infinity, fullWidth - srcX), sh = Math.min(srcHeight > 0 ? srcHeight : Infinity, fullHeight - srcY);
      const stepX = tileSizeX > 0 ? tileSizeX : sw, stepY = tileSizeY > 0 ? tileSizeY : sh;
      const art = artwork(img, c, scaleType === 2 ? Math.max(stepX / sw, stepY / sh) : Math.max(dstWidth / sw, dstHeight / sh));
      if (!art) return;
      const nearest = resample === 2;
      const filter = nearest ? CanvasKit.FilterMode.Nearest : CanvasKit.FilterMode.Linear, mip = nearest ? CanvasKit.MipmapMode.None : CanvasKit.MipmapMode.Nearest;
      const p = imagePaint(alpha);
      const tint = (colorA & 255) > 0 ? [r & 255, g & 255, b & 255] : [255, 255, 255];
      const filterColor = tintFilter(tint[0] / 255, tint[1] / 255, tint[2] / 255, brightness);
      if (filterColor) p.setColorFilter(filterColor);
      setBlendMode(p, blendMode);
      const blit = (sx, sy, ssw, ssh, dx, dy, ddw, ddh) => drawArt(c, art, sx, sy, ssw, ssh, dx, dy, ddw, ddh, p, filter, mip);
      if (scaleType === 1 && (tileSizeX > 0 || tileSizeY > 0)) {
        const bx = Math.min(tileSizeX > 0 ? tileSizeX : sw, sw), by = Math.min(tileSizeY > 0 ? tileSizeY : sh, sh);
        const dxs = [dstX, dstX + bx, dstX + dstWidth - bx], dxw = [bx, dstWidth - 2 * bx, bx];
        const dys = [dstY, dstY + by, dstY + dstHeight - by], dyh = [by, dstHeight - 2 * by, by];
        const sxs = [srcX, srcX + bx, srcX + sw - bx], sxw = [bx, sw - 2 * bx, bx];
        const sys = [srcY, srcY + by, srcY + sh - by], syh = [by, sh - 2 * by, by];
        for (let a = 0; a < 3; a++)for (let e = 0; e < 3; e++)if (dxw[e] > 0 && dyh[a] > 0) blit(sxs[e], sys[a], sxw[e], syh[a], dxs[e], dys[a], dxw[e], dyh[a]);
      } else if (scaleType === 2) {
        const shader = tileShader(img, art, [srcX, srcY, sw, sh, stepX, stepY], filter, mip, dstX + tileOffsetX, dstY + tileOffsetY);
        p.setShader(shader);
        c.drawRect(rect(dstX, dstY, dstWidth, dstHeight), p);
        shader.delete();
      } else if (scaleType === 3 || scaleType === 4) {
        const k = scaleType === 3 ? Math.min(dstWidth / sw, dstHeight / sh) : Math.max(dstWidth / sw, dstHeight / sh);
        const dw = sw * k, dh = sh * k, dx = dstX + (dstWidth - dw) / 2, dy = dstY + (dstHeight - dh) / 2;
        if (scaleType === 4) { c.save(); c.clipRect(rect(dstX, dstY, dstWidth, dstHeight), CanvasKit.ClipOp.Intersect, true); blit(srcX, srcY, sw, sh, dx, dy, dw, dh); c.restore(); }
        else blit(srcX, srcY, sw, sh, ...snapRect(id, dx, dy, dw, dh));
      } else {
        blit(srcX, srcY, sw, sh, dstX, dstY, dstWidth, dstHeight);
      }
      p.delete(); filterColor?.delete();
    },
    Kine_Skia_Surface_DrawParticleBatch: (id, img, ptr, count) => {
      const c = surf(id)?.canvas;
      if (!c || !images.get(img) || !ptr || !count) return;
      const values = new Float32Array(memory.buffer, ptr, count * 16);
      const art = artwork(img, c, particleScale(values, count)), modes = new Int32Array(memory.buffer, ptr, count * 16);
      const unit = value => Math.min(Math.max(value, 0), 1);
      const p = new CanvasKit.Paint();
      let filterColor = null, filterKey = "", blendMode = null;
      p.setAntiAlias(true);
      for (let at = 0; at < count * 16; at += 16) {
        const [srcX, srcY, srcWidth, srcHeight, x, y, half, scaleX, scaleY, rotation, r, g, b, opacity] = values.subarray(at, at + 14);
        const brightness = values[at + 15];
        if (!(half > 0) || !(opacity > 0)) continue;
        p.setAlphaf(unit(opacity));
        if (modes[at + 14] !== blendMode) { blendMode = modes[at + 14]; setBlendMode(p, blendMode); }
        const key = r + "|" + g + "|" + b + "|" + brightness;
        if (key !== filterKey) {
          filterKey = key;
          filterColor?.delete();
          filterColor = tintFilter(unit(r), unit(g), unit(b), brightness);
          p.setColorFilter(filterColor);
        }
        c.save(); c.translate(x, y); c.rotate(rotation, 0, 0); c.scale(scaleX, scaleY);
        drawArt(c, art, srcX, srcY, srcWidth, srcHeight, -half, -half, half * 2, half * 2, p);
        c.restore();
      }
      p.delete(); filterColor?.delete();
      stats.draws2d++;
    },
    Kine_Skia_Surface_DrawShaderParticles: (id, shaderId, img, ptr, statesPtr, count) => {
      const c = surf(id)?.canvas, shader = shaders.get(shaderId);
      if (!c || !shader || !ptr || !statesPtr || !count) return;
      const values = new Float32Array(memory.buffer, ptr, count * 16), modes = new Int32Array(memory.buffer, ptr, count * 16);
      const states = new Float32Array(memory.buffer, statesPtr, count * 4);
      const art = images.get(img) ? artwork(img, c, particleScale(values, count)) : null;
      const texture = art
        ? art.image.makeShaderOptions(CanvasKit.TileMode.Clamp, CanvasKit.TileMode.Clamp, CanvasKit.FilterMode.Linear, CanvasKit.MipmapMode.Nearest, [1 / art.kx, 0, 0, 0, 1 / art.ky, 0, 0, 0, 1])
        : CanvasKit.Shader.MakeColor(CanvasKit.WHITE, CanvasKit.ColorSpace.SRGB);
      if (!shaderNumbers(shader, "kineTextured", [art ? 1 : 0])) { texture.delete(); return; }
      const p = imagePaint(255);
      for (let index = 0; index < count; index++) {
        const at = index * 16;
        const [srcX, srcY, srcWidth, srcHeight, x, y, half, scaleX, scaleY, rotation, r, g, b, opacity] = values.subarray(at, at + 14);
        if (!(half > 0) || !(opacity > 0)) continue;
        const brightness = Number.isFinite(values[at + 15]) ? values[at + 15] : 1;
        shaderNumbers(shader, "kineSource", [srcX, srcY, srcWidth, srcHeight]);
        shaderNumbers(shader, "kineColor", [r * brightness, g * brightness, b * brightness, Math.min(opacity, 1)]);
        shaderNumbers(shader, "kineState", [...states.subarray(index * 4, index * 4 + 4)]);
        shaderNumbers(shader, "kineHalfSize", [half]);
        const fill = shader.effect.makeShaderWithChildren(shader.values, [texture]);
        p.setShader(fill);
        setBlendMode(p, modes[at + 14]);
        c.save(); c.translate(x, y); c.rotate(rotation, 0, 0); c.scale(scaleX, scaleY);
        c.drawRect(rect(-half, -half, half * 2, half * 2), p);
        c.restore();
        fill.delete();
      }
      p.delete(); texture.delete();
      stats.draws2d++;
    },
    Kine_Skia_Surface_DrawImageScaledEx: (...args) => skia.Kine_Skia_Surface_DrawImageScaled(...args),
    Kine_Skia_Surface_DrawImageOutlineSized: (id, img, x, y, w, h, t, r, g, b, a) => skia.Kine_Skia_Surface_DrawRoundRect(id, x, y, w, h, 0, 0, r, g, b, a, t),
    Kine_Skia_Image_CreateFromRGBA: (pixels, w, h) => {
      if (!pixels || w <= 0 || h <= 0 || pixels.length !== w * h * 4) return 0;
      const canvas = document.createElement("canvas");
      canvas.width = w; canvas.height = h;
      const context = canvas.getContext("2d");
      if (!context) return 0;
      const flipped = new Uint8ClampedArray(pixels.length);
      const rowBytes = w * 4;
      for (let y = 0; y < h; y++) {
        flipped.set(pixels.subarray((h - 1 - y) * rowBytes, (h - y) * rowBytes), y * rowBytes);
      }
      context.putImageData(new ImageData(flipped, w, h), 0, 0);
      const image = imageFromSource(canvas);
      return image ? handle(images, image) : 0;
    },
    Kine_Skia_Surface_DrawImageHandle: (id, imageId, x, y, w, h, r = 1, g = 1, b = 1, opacity = 1) => {
      const s = surf(id);
      if (!s || !images.get(imageId) || w <= 0 || h <= 0) return;
      const p = paint(r, g, b, Math.max(0, Math.min(1, opacity)));
      if (r !== 1 || g !== 1 || b !== 1) {
        p.setColorFilter(CanvasKit.ColorFilter.MakeBlend(CanvasKit.Color(r, g, b, 1), CanvasKit.BlendMode.Modulate));
      }
      drawWholeImage(s.canvas, imageId, x, y, w, h, p);
      p.delete();
    },
    Kine_Skia_Surface_DrawImageShadow: (id, img, x, y, w, h, ox, oy, blur, spread, r, g, b, a) => {
      const c = surf(id)?.canvas;
      if (!images.get(img) || !c || !(w > 0) || !(h > 0) || !(a & 255)) return;
      blur = Math.max(0, blur); spread = Math.max(0, spread);
      const grown = spread > 0 ? CanvasKit.ImageFilter.MakeDilate(spread, spread, null) : null;
      const shadow = CanvasKit.ImageFilter.MakeDropShadowOnly(ox, oy, blur, blur, CanvasKit.Color(...color(r, g, b, a)), grown);
      const p = imagePaint(255);
      p.setImageFilter(shadow);
      drawWholeImage(c, img, x, y, w, h, p);
      p.delete(); shadow.delete(); grown?.delete();
    },
    Kine_Skia_Surface_DrawPixels: (id, ptr, w, h, rowBytes, x, y, dstW, dstH, flipY, alpha) => {
      const s = surf(id);
      if (!s || ptr <= 0 || w <= 0 || h <= 0 || rowBytes < w * 4 || ptr + rowBytes * h > heap8().length) return;
      const src = heap8(), data = new Uint8ClampedArray(w * h * 4);
      for (let row = 0; row < h; row++) {
        const sourceRow = flipY ? h - 1 - row : row;
        data.set(src.subarray(ptr + sourceRow * rowBytes, ptr + sourceRow * rowBytes + w * 4), row * w * 4);
      }
      const image = CanvasKit.MakeImage({ width: w, height: h, colorType: CanvasKit.ColorType.RGBA_8888, alphaType: CanvasKit.AlphaType.Premul, colorSpace: CanvasKit.ColorSpace.SRGB }, data, w * 4);
      if (image) {
        const p = new CanvasKit.Paint();
        p.setAlphaf(Math.max(0, Math.min(255, alpha)) / 255);
        s.canvas.drawImageRectOptions(image, rect(0, 0, w, h), rect(x, y, dstW, dstH), CanvasKit.FilterMode.Linear, CanvasKit.MipmapMode.None, p);
        p.delete(); image.delete(); stats.pixelUploads = (stats.pixelUploads || 0) + 1;
      }
    }, Kine_Skia_Surface_GetPixel: (id, x, y, pr, pg, pb, pa) => { const s = surf(id); const data = s ? readSurfacePixels(s, x, y, 1, 1) : null; if (data) { const h = heap8(); h[pr] = data[0]; h[pg] = data[1]; h[pb] = data[2]; h[pa] = data[3]; } },
    Kine_Skia_RuntimeShader_Create: src => {
      shaderError = "";
      const effect = CanvasKit.RuntimeEffect.Make(cstr(src), error => { shaderError = error; });
      if (!effect) { shaderError ||= "The shader did not compile"; return 0; }
      const uniforms = new Map();
      for (let i = 0; i < effect.getUniformCount(); i++) uniforms.set(effect.getUniformName(i), effect.getUniform(i));
      const slots = [...uniforms.values()].map(uniform => uniform.slot);
      for (const uniform of uniforms.values()) uniform.extent = Math.min(effect.getUniformFloatCount(), ...slots.filter(slot => slot > uniform.slot)) - uniform.slot;
      return handle(shaders, { effect, uniforms, values: new Float32Array(effect.getUniformFloatCount()) });
    },
    Kine_Skia_RuntimeShader_Destroy: id => { shaders.get(id)?.effect.delete(); shaders.delete(id); },
    Kine_Skia_RuntimeShader_SetUniform: (id, name, ptr, count) => {
      const shader = shaders.get(id);
      return shader && ptr && count > 0 ? shaderNumbers(shader, cstr(name), [...new Float32Array(memory.buffer, ptr, count)]) : 0;
    },
    Kine_Skia_RuntimeShader_GetLastError: () => shaderText(shaderError),
    Kine_Skia_Surface_DrawImageShader: (id, shaderId, imagesPointer, count, resample, x, y, w, h, extentWidth, extentHeight) => {
      const c = surf(id)?.canvas, shader = shaders.get(shaderId);
      if (!c || !shader || !imagesPointer || !(w > 0) || !(h > 0) || !(extentWidth > 0) || !(extentHeight > 0)) return 0;
      const ids = [...new Uint32Array(memory.buffer, imagesPointer, count)];
      if (ids.some(image => image && (vectors.has(image) || !images.get(image)))) return 0;
      const filter = resample === 2 ? CanvasKit.FilterMode.Nearest : CanvasKit.FilterMode.Linear;
      const mip = resample === 2 ? CanvasKit.MipmapMode.None : CanvasKit.MipmapMode.Nearest;
      const children = ids.map(image => {
        if (!image) return CanvasKit.Shader.MakeColor([0, 0, 0, 0], CanvasKit.ColorSpace.SRGB);
        const art = artwork(image, c, 1).image;
        return art.makeShaderOptions(CanvasKit.TileMode.Clamp, CanvasKit.TileMode.Clamp, filter, mip,
          [extentWidth / art.width(), 0, 0, 0, extentHeight / art.height(), 0, 0, 0, 1]);
      });
      const fill = shader.effect.makeShaderWithChildren(shader.values, children);
      if (fill) {
        const p = imagePaint(255);
        p.setShader(fill);
        c.save(); c.translate(x, y);
        c.drawRect(rect(0, 0, w, h), p);
        c.restore(); p.delete(); fill.delete();
      }
      children.forEach(safeDelete);
      return fill ? 1 : 0;
    },
    Kine_Skia_Surface_BeginPostProcess2D: id => beginOffscreen(id, "postProcess"),
    Kine_Skia_Surface_BeginShaderPasses2D: id => {
      if (!beginOffscreen(id, "shaderPasses")) return 0;
      Object.assign(surf(id).shaderPasses, { images: [], drawn: false });
      return 1;
    },
    Kine_Skia_Surface_DrawShaderPass2D: (id, shaderId, inputs, imagesPointer, count, x, y, last) => {
      const s = surf(id), passes = s?.shaderPasses, shader = shaders.get(shaderId);
      if (!passes || passes.drawn || !shader || !captureShaderPassScene(s) || count !== shader.inputs.length) return 0;
      const [left, top, right, bottom] = passes.bounds;
      const view = CanvasKit.Matrix.multiply(passes.canvas.getTotalMatrix(), CanvasKit.Matrix.translated(x, y));
      const inverse = CanvasKit.Matrix.invert(view);
      if (!inverse) return 0;
      const toView = CanvasKit.Matrix.multiply(inverse, CanvasKit.Matrix.translated(left, top));
      const sources = count ? [...new Int32Array(memory.buffer, inputs, count)] : [];
      const textures = count ? [...new Uint32Array(memory.buffer, imagesPointer, count)] : [];
      const { Clamp, Repeat } = CanvasKit.TileMode, { FilterMode, MipmapMode } = CanvasKit;
      const children = sources.map((source, index) => {
        if (passes.images[source]) return passes.images[source].makeShaderOptions(Clamp, Clamp, FilterMode.Linear, MipmapMode.None, toView);
        const image = textures[index] && images.get(textures[index]);
        return image ? image.makeShaderOptions(Repeat, Repeat, FilterMode.Linear, MipmapMode.None)
          : CanvasKit.Shader.MakeColor([0, 0, 0, 0], CanvasKit.ColorSpace.SRGB);
      });
      const fill = count ? shader.effect.makeShaderWithChildren(shader.values, children) : shader.effect.makeShader(shader.values);
      children.forEach(safeDelete);
      if (!fill) return 0;
      const p = new CanvasKit.Paint();
      p.setShader(fill);
      let done = 1;
      if (last) {
        const c = passes.canvas, current = CanvasKit.Matrix.invert(c.getTotalMatrix());
        c.save(); c.concat(current);
        c.clipRect(CanvasKit.LTRBRect(left, top, right, bottom), CanvasKit.ClipOp.Intersect, false);
        c.concat(view); c.drawPaint(p); c.restore();
        passes.drawn = true;
      } else {
        const target = passes.surface.makeSurface({ width: right - left, height: bottom - top, alphaType: CanvasKit.AlphaType.Premul,
          colorType: CanvasKit.ColorType.RGBA_8888, colorSpace: CanvasKit.ColorSpace.SRGB });
        if (target) {
          const c = target.getCanvas();
          c.translate(-left, -top); c.concat(view);
          p.setBlendMode(CanvasKit.BlendMode.Src); c.drawPaint(p);
          target.flush();
          passes.images.push(target.makeImageSnapshot());
          safeDelete(target);
        } else done = 0;
      }
      p.delete(); fill.delete();
      return done;
    },
    Kine_Skia_Surface_EndShaderPasses2D: id => {
      const s = surf(id), passes = s?.shaderPasses;
      if (!passes) return;
      const captured = captureShaderPassScene(s), world = s.surface;
      s.surface = passes.surface; s.canvas = passes.canvas; s.shaderPasses = null;
      const inverse = CanvasKit.Matrix.invert(s.canvas.getTotalMatrix());
      if (captured && !passes.drawn && inverse) {
        s.canvas.save(); s.canvas.concat(inverse);
        s.canvas.drawImage(passes.images.at(-1), passes.bounds[0], passes.bounds[1]);
        s.canvas.restore();
      }
      passes.images.forEach(safeDelete);
      safeDelete(world);
    },
    Kine_Skia_ShaderPass_Create: src => {
      const id = skia.Kine_Skia_RuntimeShader_Create(src);
      if (id) {
        const code = cstr(src).replace(/\/\*[\s\S]*?\*\/|\/\/.*/g, " ");
        shaders.get(id).inputs = [...code.matchAll(/\buniform\s+shader\s+(\w+)\s*;/g)].map(match => match[1]);
      }
      return id;
    },
    Kine_Skia_ShaderPass_GetInputName: (id, index) => {
      const name = shaders.get(id)?.inputs?.[index];
      return name ? shaderText(name) : 0;
    },
    Kine_Skia_Image_CreateFromPixels: (pointer, width, height) => {
      if (!pointer || !(width > 0) || !(height > 0)) return 0;
      const image = CanvasKit.MakeImage({ width, height, colorType: CanvasKit.ColorType.RGBA_8888, alphaType: CanvasKit.AlphaType.Unpremul,
        colorSpace: CanvasKit.ColorSpace.SRGB }, heap8().slice(pointer, pointer + width * height * 4), width * 4);
      return image ? handle(images, image) : 0;
    },
    Kine_Skia_Surface_EndPostProcess2D: (id, pointer, count) => {
      const s = surf(id);
      if (!s?.postProcess) return;
      const world = s.surface, { surface, canvas: c, bounds } = s.postProcess;
      s.surface = surface; s.canvas = c; s.postProcess = null;
      const values = pointer && count >= 33 ? [...new Float32Array(memory.buffer, pointer, count)] : new Array(33).fill(0);
      world.flush();
      const image = world.makeImageSnapshot(bounds), matrix = c.getTotalMatrix();
      const inverse = CanvasKit.Matrix.invert(matrix);
      if (image && inverse) {
        const [left, top, right, bottom] = bounds, trash = [image];
        const scale = Math.sqrt(Math.abs(matrix[0] * matrix[4] - matrix[1] * matrix[3]));
        const source = image.makeShaderOptions(CanvasKit.TileMode.Clamp, CanvasKit.TileMode.Clamp, CanvasKit.FilterMode.Nearest, CanvasKit.MipmapMode.None, [1, 0, left, 0, 1, top, 0, 0, 1]);
        trash.push(source);
        const draw = (fill, sigma, mode) => {
          const p = new CanvasKit.Paint(), margin = sigma > .05 ? Math.ceil(sigma * 3) : 0;
          p.setShader(fill); p.setBlendMode(mode); trash.push(p);
          if (margin) { const blur = CanvasKit.ImageFilter.MakeBlur(sigma, sigma, CanvasKit.TileMode.Decal, null); p.setImageFilter(blur); trash.push(blur); }
          c.drawRect(CanvasKit.LTRBRect(left - margin, top - margin, right + margin, bottom + margin), p);
        };
        c.save(); c.concat(inverse);
        c.clipRect(CanvasKit.LTRBRect(left, top, right, bottom), CanvasKit.ClipOp.Intersect, false);
        const grade = new CanvasKit.Paint(); trash.push(grade);
        if (values[12] > 0) { const filter = CanvasKit.ColorFilter.MakeMatrix(values.slice(13, 33)); grade.setColorFilter(filter); trash.push(filter); }
        c.saveLayer(grade, CanvasKit.LTRBRect(left, top, right, bottom));
        draw(source, values[0] * scale, CanvasKit.BlendMode.SrcOver);
        if (values[1] > 0) {
          bloomEffect ??= CanvasKit.RuntimeEffect.Make(BLOOM_SOURCE);
          const threshold = Math.min(Math.max(values[3], 0), .95);
          const glow = bloomEffect.makeShaderWithChildren([threshold, values[1] / (1 - threshold)], [source]);
          trash.push(glow);
          draw(glow, values[2] * scale, CanvasKit.BlendMode.Plus);
        }
        c.restore();
        if (values[11] > 0) {
          vignetteEffect ??= CanvasKit.RuntimeEffect.Make(VIGNETTE_SOURCE);
          const shade = vignetteEffect.makeShader([left, top, right - left, bottom - top, ...values.slice(4, 12)]);
          trash.push(shade);
          draw(shade, 0, CanvasKit.BlendMode.SrcOver);
        }
        c.restore();
        trash.forEach(safeDelete);
      } else safeDelete(image);
      safeDelete(world);
    },
    Kine_Skia_Surface_DrawRuntimeShaderRect: (id, shaderId, x, y, w, h) => {
      const c = surf(id)?.canvas, shader = shaders.get(shaderId);
      if (!c || !shader || !(w > 0) || !(h > 0)) return;
      const fill = shader.effect.makeShader(shader.values), p = imagePaint(255);
      p.setShader(fill);
      c.drawRect(rect(...snapRect(id, x, y, w, h)), p);
      p.delete(); fill.delete();
    }
  };

                                                                         
                                                                              
  let webgl = null, materialManifest = {};
  const decodeMaterialImage = async url => {
    const response = await fetch(url);
    if (!response.ok) throw Error(`${url}: ${response.status}`);
    const bitmap = await createImageBitmap(await response.blob(), { colorSpaceConversion: "none", premultiplyAlpha: "none" });
    const canvas = new OffscreenCanvas(bitmap.width, bitmap.height);
    const context = canvas.getContext("2d", { willReadFrequently: true });
    context.drawImage(bitmap, 0, 0);
    const pixels = context.getImageData(0, 0, bitmap.width, bitmap.height).data;
    bitmap.close();
    return { pixels, width: canvas.width, height: canvas.height };
  };
  const materials = {
                                                                               
                                                                        
    host_request_builtin_material: material => {
      const paths = materialManifest[material];
      if (!paths?.albedo) return 0;
      const channels = ["albedo", "normal", "orm", "height"];
      Promise.all(channels.map(channel => paths[channel] ? decodeMaterialImage(paths[channel]).catch(error => { console.warn("Material texture", error); return null; }) : null))
        .then(images => {
          const args = [], pointers = [];
          for (const image of images) {
            if (!image) { args.push(0, 0, 0); continue; }
            const pointer = wasm.kine_web_gl_alloc(image.pixels.length);
            heap8().set(image.pixels, pointer);
            pointers.push(pointer);
            args.push(pointer, image.width, image.height);
          }
          wasm.web_builtin_material_ready(material, ...args, wasm.default_context_ptr());
          for (const pointer of pointers) wasm.kine_web_gl_free(pointer);
          stats.materials++;
        });
      return 1;
    },
  };

                                                                             
                                                                            
                                                                               
                                                                         
  const EH = (() => {
    const u8 = () => new Int8Array(memory.buffer);
    const u32 = () => new Uint32Array(memory.buffer);
    const setTempRet0 = v => wasm._emscripten_tempret_set(v);
    const stackSave = () => wasm.emscripten_stack_get_current();
    const stackRestore = p => wasm._emscripten_stack_restore(p);
    let exceptionLast = 0, uncaughtExceptionCount = 0;
    const exceptionCaught = [];
    class ExceptionInfo {
      constructor(excPtr) { this.excPtr = excPtr; this.ptr = excPtr - 24; }
      set_type(t) { u32()[(this.ptr + 4) >> 2] = t; } get_type() { return u32()[(this.ptr + 4) >> 2]; }
      set_destructor(d) { u32()[(this.ptr + 8) >> 2] = d; } get_destructor() { return u32()[(this.ptr + 8) >> 2]; }
      set_caught(c) { u8()[this.ptr + 12] = c ? 1 : 0; } get_caught() { return u8()[this.ptr + 12] !== 0; }
      set_rethrown(r) { u8()[this.ptr + 13] = r ? 1 : 0; } get_rethrown() { return u8()[this.ptr + 13] !== 0; }
      init(type, destructor) { this.set_adjusted_ptr(0); this.set_type(type); this.set_destructor(destructor); }
      set_adjusted_ptr(p) { u32()[(this.ptr + 16) >> 2] = p; } get_adjusted_ptr() { return u32()[(this.ptr + 16) >> 2]; }
    }
    const findMatchingCatch = args => {
      const thrown = exceptionLast;
      if (!thrown) { setTempRet0(0); return 0; }
      const info = new ExceptionInfo(thrown);
      info.set_adjusted_ptr(thrown);
      const thrownType = info.get_type();
      if (!thrownType) { setTempRet0(0); return thrown; }
      for (const caughtType of args) {
        if (caughtType === 0 || caughtType === thrownType) break;
        if (wasm.__cxa_can_catch(caughtType, thrownType, info.ptr + 16)) { setTempRet0(caughtType); return thrown; }
      }
      setTempRet0(thrownType);
      return thrown;
    };
    const invoke = (ret, index, args) => {
      const sp = stackSave();
      try { return ret ? table.get(index)(...args) : table.get(index)(...args); }
      catch (e) { stackRestore(sp); if (e !== e + 0) throw e; wasm.setThrew(1, 0); return ret ? 0 : undefined; }
    };
    return {
      __cxa_begin_catch: ptr => {
        const info = new ExceptionInfo(ptr);
        if (!info.get_caught()) { info.set_caught(true); uncaughtExceptionCount--; }
        info.set_rethrown(false);
        exceptionCaught.push(info);
        return wasm.__cxa_get_exception_ptr(ptr);
      },
      __cxa_end_catch: () => {
        wasm.setThrew(0, 0);
        const info = exceptionCaught.pop();
        if (info) wasm.__cxa_decrement_exception_refcount(info.excPtr);
        exceptionLast = 0;
      },
      __cxa_throw: (ptr, type, destructor) => {
        const info = new ExceptionInfo(ptr);
        info.init(type, destructor);
        wasm.__cxa_increment_exception_refcount(ptr);
        exceptionLast = ptr;
        uncaughtExceptionCount++;
        throw ptr;
      },
      __cxa_rethrow_primary_exception: ptr => {
        if (!ptr) return;
        const info = new ExceptionInfo(ptr);
        exceptionCaught.push(info);
        info.set_rethrown(true);
        const last = exceptionCaught.pop();
        if (!last) { throw new Error("no exception to throw"); }
        const p = last.excPtr;
        if (!last.get_rethrown()) { exceptionCaught.push(last); last.set_rethrown(true); last.set_caught(false); uncaughtExceptionCount++; }
        wasm.__cxa_increment_exception_refcount(p);
        exceptionLast = p;
        throw p;
      },
      __cxa_find_matching_catch_2: () => findMatchingCatch([]),
      __cxa_find_matching_catch_3: a0 => findMatchingCatch([a0]),
      __cxa_find_matching_catch_4: (a0, a1) => findMatchingCatch([a0, a1]),
      __cxa_find_matching_catch_5: (a0, a1, a2) => findMatchingCatch([a0, a1, a2]),
      __cxa_rethrow: () => {
        const info = exceptionCaught.pop();
        if (!info) throw new Error("no exception to rethrow");
        const ptr = info.excPtr;
        if (!info.get_rethrown()) { exceptionCaught.push(info); info.set_rethrown(true); info.set_caught(false); uncaughtExceptionCount++; }
        exceptionLast = ptr;
        throw ptr;
      },
      __cxa_uncaught_exceptions: () => uncaughtExceptionCount,
      llvm_eh_typeid_for: type => type,
      __resumeException: ptr => { if (!exceptionLast) exceptionLast = ptr; throw exceptionLast; },
      _emscripten_throw_longjmp: () => { throw Infinity; },
      invoke_v: index => invoke(false, index, []),
      invoke_vi: (index, a1) => invoke(false, index, [a1]),
      invoke_vii: (index, a1, a2) => invoke(false, index, [a1, a2]),
      invoke_viii: (index, a1, a2, a3) => invoke(false, index, [a1, a2, a3]),
      invoke_ii: (index, a1) => invoke(true, index, [a1]),
      invoke_iii: (index, a1, a2) => invoke(true, index, [a1, a2]),
      invoke_iiii: (index, a1, a2, a3) => invoke(true, index, [a1, a2, a3]),
      invoke_j: index => { const sp = stackSave(); try { return table.get(index)(); } catch (e) { stackRestore(sp); if (e !== e + 0) throw e; wasm.setThrew(1, 0); return 0n; } }
    };
  })();

                                                                          
  const viewportDraw = (surface, texture, atlasSize, sx, sy, sw, sh, x, y, w, h, r, g, b, opacity) => {
    const s = surf(surface);
    if (!s || !webgl || w <= 0 || h <= 0) return;
    const source = webgl.readTextureRegion(texture, sx, sy, sw, sh);
    if (!source) return;
    const image = CanvasKit.MakeImageFromCanvasImageSource(source);
    if (!image) return;
    const p = paint(255, 255, 255, Math.max(0, Math.min(1, opacity)));
    if (r !== 1 || g !== 1 || b !== 1) p.setColorFilter(CanvasKit.ColorFilter.MakeBlend(CanvasKit.Color(r * 255, g * 255, b * 255, 1), CanvasKit.BlendMode.Modulate));
    s.canvas.drawImageRectOptions(image, rect(0, 0, sw, sh), rect(x, y, w, h), CanvasKit.FilterMode.Linear, CanvasKit.MipmapMode.None, p);
    p.delete(); image.delete();
  };
  const emscriptenPrint = method => p => { const text = cstr(p); if (text.trim()) console[method](text.trimEnd()); };
  const env = new Proxy({}, {
    get: (_, name) => {
      if (name in EH) return EH[name];
      if (webgl && name in webgl.api) return webgl.api[name];
      if (name === "emscripten_out") return emscriptenPrint("log");
      if (name === "emscripten_err") return emscriptenPrint("warn");
      if (name === "kine_web_viewport_draw") return viewportDraw;
      if (String(name).startsWith("Kine_Skia_") && name in skia) return skia[name];
      if (name === "emscripten_get_now" || name === "emscripten_date_now") return () => performance.now();
      if (name === "emscripten_get_heap_max") return () => memory.buffer.byteLength;
      if (name === "emscripten_resize_heap") return requested => { try { memory.grow(Math.max(0, Math.ceil((requested - memory.buffer.byteLength) / 65536))); return 1; } catch { return 0; } };
      if (String(name).startsWith("invoke_")) return (index, ...args) => table.get(index)(...args);
      return () => 0;
    }
  });
                                                                         
  for (const name of ["__syscall_stat64", "__syscall_lstat64", "__syscall_newfstatat", "__syscall_fstat64", "__syscall_mkdirat", "__syscall_chdir", "__syscall_unlinkat", "__syscall_rmdir", "__syscall_readlinkat", "__syscall_getcwd"]) EH[name] = () => -44;
  const wasiWrite64 = (ptr, value) => { if (ptr) heap32().setBigUint64(ptr, typeof value === "bigint" ? value : BigInt(Math.round(value)), true); };
  const wasiNosys = () => 52;
  const wasi = {
    args_sizes_get: (count, size) => { heap32().setUint32(count, 0, true); heap32().setUint32(size, 0, true); return 0; },
    args_get: () => 0,
    environ_sizes_get: (count, size) => { heap32().setUint32(count, 0, true); heap32().setUint32(size, 0, true); return 0; },
    environ_get: () => 0,
    clock_res_get: (id, result) => { wasiWrite64(result, 1000000); return 0; },
    clock_time_get: (id, precision, result) => { wasiWrite64(result, performance.now() * 1e6); return 0; },
    fd_advise: wasiNosys,
    fd_allocate: wasiNosys,
    fd_close: () => 0,
    fd_datasync: () => 0,
    fd_fdstat_get: (fd, result) => { if (result) { heap8().fill(0, result, result + 24); heap8()[result] = 2; } return 0; },
    fd_fdstat_set_flags: () => 0,
    fd_fdstat_set_rights: () => 0,
    fd_filestat_get: (fd, result) => { if (result) { heap8().fill(0, result, result + 64); heap8()[result + 16] = 2; } return 0; },
    fd_filestat_set_size: wasiNosys,
    fd_filestat_set_times: wasiNosys,
    fd_pread: (fd, iovs, count, offset, read) => { if (read) heap32().setUint32(read, 0, true); return 0; },
    fd_prestat_get: () => 8,
    fd_prestat_dir_name: () => 8,
    fd_pwrite: wasiNosys,
    fd_read: (fd, iovs, count, read) => { if (read) heap32().setUint32(read, 0, true); return 0; },
    fd_readdir: wasiNosys,
    fd_renumber: wasiNosys,
    fd_seek: (fd, offset, whence, result) => { wasiWrite64(result, 0); return 0; },
    fd_sync: () => 0,
    fd_tell: (fd, result) => { wasiWrite64(result, 0); return 0; },
    fd_write: (fd, iovs, count, written) => { let total = 0, out = ""; const dv = heap32(); for (let i = 0; i < count; i++) { const p = dv.getUint32(iovs + i * 8, true), n = dv.getUint32(iovs + i * 8 + 4, true); out += decoder.decode(heap8().subarray(p, p + n)); total += n; } if (written) dv.setUint32(written, total, true); if (out.trim()) console.log(out.trimEnd()); return 0; },
    path_create_directory: wasiNosys,
    path_filestat_get: wasiNosys,
    path_filestat_set_times: wasiNosys,
    path_link: wasiNosys,
    path_open: wasiNosys,
    path_readlink: wasiNosys,
    path_remove_directory: wasiNosys,
    path_rename: wasiNosys,
    path_symlink: wasiNosys,
    path_unlink_file: wasiNosys,
    poll_oneoff: (input, output, subscriptions, result) => { if (result) heap32().setUint32(result, 0, true); return 0; },
    proc_exit: code => { throw Error(`WASI proc_exit(${code})`); },
    proc_raise: wasiNosys,
    sched_yield: () => 0,
    random_get: (buf, len) => { try { crypto.getRandomValues(heap8().subarray(buf, buf + len)); } catch { } return 0; },
    sock_accept: wasiNosys,
    sock_recv: wasiNosys,
    sock_send: wasiNosys,
    sock_shutdown: wasiNosys
  };

  async function start() {
    await initializeBrowserFilesystem();
    await phase("Loading CanvasKit");
    const engineFetch = fetch("kinemium_engine.wasm");
                                                                          
    const compiled = engineFetch.then(response=>{if(!response.ok)throw Error("WASM download: "+response.status);return WebAssembly.compileStreaming(response);});
    compiled.catch(()=>{});
                                                                              
                                                 
    const gameFile = document.querySelector('meta[name="kinemium-game"]')?.content;
    const gameFetch = gameFile
      ? fetch(gameFile).then(response => { if (!response.ok) throw Error(`Game download: ${response.status}`); return response.arrayBuffer(); })
      : Promise.resolve(null);
    gameFetch.catch(() => {});
    const manifestFetch = fetch("material-manifest.json").then(r=>r.ok?r.json():{}).catch(()=>({}));
    CanvasKit = await CanvasKitInit({ locateFile: f => `canvaskit/${f}` });
    defaultTypeface = CanvasKit.Typeface.MakeFreeTypeFaceFromData(await (await fetch("fonts/Roboto.ttf")).arrayBuffer());
    await phase("Loading core fonts");
    await Promise.all(["Montserrat-Regular.ttf","JetBrainsMono-Regular.ttf","RobotoMono-Regular.ttf"].map(name=>preloadFont(name).catch(error=>console.warn(error))));
    await phase("Creating WebGL 2 context");
    if (!globalThis.createKinemiumWebGL) throw new Error("webgl_bridge.js is missing");
    webgl = createKinemiumWebGL({ canvas: worldEl, memory: () => memory, alloc: size => wasm.kine_web_gl_alloc(size) });
    stats.renderer = `Filament on WebGL 2 (${webgl.gl.getParameter(webgl.gl.VERSION)})`;
    materialManifest = await manifestFetch;
    await phase("starting-odin-luau-jolt");
    const memoryInterface = new odin.WasmMemoryInterface();
    let imports = odin.setupDefaultImports(memoryInterface, null, memoryInterface.memory);
                                                                                     
                                             
    if (/[?&]skiaprofile\b/.test(location.search)) {
      const profile = window.__kinemiumSkiaProfile = {};
      for (const [name, fn] of Object.entries(skia)) {
        if (typeof fn !== "function") continue;
        skia[name] = (...args) => {
          const t = performance.now();
          try { return fn(...args); } finally { const entry = profile[name] ??= [0, 0]; entry[0]++; entry[1] += performance.now() - t; }
        };
      }
    }
    imports = { ...imports, kinemium_platform: withStubs(platform), kinemium_skia: withStubs(skia), kinemium_materials: withStubs(materials), kinemium_audio: withStubs(audio), kinemium_storage: withStubs(storage), kinemium_net: withStubs(net), env, wasi_snapshot_preview1: withStubs(wasi) };
    await phase("Downloading and compiling WebAssembly");
    const module = await compiled;
    await phase("Instantiating WebAssembly");
    const instance = await WebAssembly.instantiate(module, imports);
    wasm = instance.exports; memory = wasm.memory; table = wasm.__indirect_function_table;
    memoryInterface.setExports(wasm); memoryInterface.setMemory(memory);
    await phase("Initializing native libraries");
                                                                           
                                                            
    wasm.__wasm_call_ctors?.();
    await phase("Starting Odin runtime");
    wasm._start();
    const context = wasm.default_context_ptr();
    const game = await gameFetch;
    if (game) {
      await phase("Loading game");
      const pointer = wasm.web_payload_alloc(game.byteLength, context);
      new Uint8Array(memory.buffer, pointer, game.byteLength).set(new Uint8Array(game));
      if (!wasm.web_payload_commit(context)) throw Error("The game file is damaged or from an incompatible Kinemium version");
      document.documentElement.dataset.gameLoaded = "true";
    }
    try {
      globalThis.KinemiumCrash?.configure(JSON.parse(memoryInterface.loadCstring(wasm.crash_report_config(context))));
    } catch (error) { console.warn("Crash reporting unavailable", error); }
    await phase("odin-context-ready");
    await phase("luau-vm-ready");
    await phase("installing-engine-environment");
    await new Promise(resolve => requestAnimationFrame(resolve));
    wasm.initialize_environment(context);
    await phase("engine-environment-ready");
    await phase("running-studio-luau-modules");
    await new Promise(resolve => requestAnimationFrame(resolve));
    wasm.initialize_scripts(context);
    await phase("studio-luau-modules-ready");
    await phase("creating-skia-and-filament");
    await new Promise(resolve => requestAnimationFrame(resolve));
    if (!wasm.initialize_renderer(context)) throw Error("Renderer initialization failed");
    await phase("engine-ready");
    document.documentElement.dataset.engineReady = "true";
    let then = performance.now();
    const frame = now => { try { stats.frameCalls = (stats.frameCalls || 0) + 1; const t0 = performance.now(); for(const id of pendingFontNotifications){wasm.web_font_ready?.(id,context);} pendingFontNotifications.clear(); const keep = wasm.step(Math.min((now - then) / 1000, .1), context); stats.stepMs = performance.now() - t0; if (now - then > 0) stats.fps = Math.round(1000 / (now - then)); then = now; if (keep) requestAnimationFrame(frame); else wasm._end(); } catch (error) { console.error("Kinemium frame trap", error?.stack || error); globalThis.KinemiumCrash?.report(error, "frame"); showFailure(error); } };
    requestAnimationFrame(frame);
  }
  start().catch(error => { console.error(error); globalThis.KinemiumCrash?.report(error, "startup"); showFailure(error); });
})();
