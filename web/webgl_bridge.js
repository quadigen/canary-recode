                                                                   
                                                                             
                                                                        
                                                                          
                                             
(() => {
  "use strict";

  globalThis.createKinemiumWebGL = ({ canvas, memory, alloc, log = console }) => {
    const gl = canvas.getContext("webgl2", {
      alpha: true, depth: true, stencil: true, antialias: false,
      premultipliedAlpha: true, preserveDrawingBuffer: false, powerPreference: "high-performance",
    });
    if (!gl) throw new Error("WebGL 2 is not available in this browser");

                                                                           
                                                                                
    const extensionNames = [];
    for (const name of gl.getSupportedExtensions() || []) {
      if (gl.getExtension(name)) extensionNames.push(name, `GL_${name}`);
    }

    const u8 = () => new Uint8Array(memory().buffer);
    const i32 = () => new Int32Array(memory().buffer);
    const u32 = () => new Uint32Array(memory().buffer);
    const f32 = () => new Float32Array(memory().buffer);
    const decoder = new TextDecoder();
    const encoder = new TextEncoder();
    const cstr = (p, length = -1) => {
      const heap = u8();
      let end = p;
      if (length >= 0) end = p + length; else while (heap[end]) end++;
      return decoder.decode(heap.subarray(p, end));
    };
                                                                              
    const writeString = (s, buf, size, lengthPtr) => {
      if (size <= 0 || !buf) { if (lengthPtr) i32()[lengthPtr >> 2] = 0; return; }
      const bytes = encoder.encode(s).subarray(0, size - 1);
      u8().set(bytes, buf); u8()[buf + bytes.length] = 0;
      if (lengthPtr) i32()[lengthPtr >> 2] = bytes.length;
    };

                                                         
    const tables = {};
    const table = kind => (tables[kind] ||= { objects: [null], free: [] });
    const register = (kind, object) => {
      const t = table(kind);
      const id = t.free.length ? t.free.pop() : t.objects.length;
      t.objects[id] = object; object.__kineId = id;
      return id;
    };
    const lookup = (kind, id) => (id ? table(kind).objects[id] || null : null);
    const release = (kind, id) => {
      const t = table(kind), object = t.objects[id];
      if (!id || !object) return null;
      t.objects[id] = null; t.free.push(id);
      return object;
    };
    const generate = (kind, create) => (n, ptr) => {
      for (let i = 0; i < n; i++) i32()[(ptr >> 2) + i] = register(kind, create());
    };
    const remove = (kind, destroy) => (n, ptr) => {
      for (let i = 0; i < n; i++) {
        const object = release(kind, i32()[(ptr >> 2) + i]);
        if (object) destroy(object);
      }
    };

                                                               
    const pixelView = type => {
      switch (type) {
        case 0x1406: return [f32(), 2];         
        case 0x1404: return [i32(), 2];       
        case 0x1405: case 0x8C3B: case 0x8C3E: case 0x8368: case 0x84FA: case 0x8DAD: return [u32(), 2];
        case 0x1403: case 0x140B: case 0x8D61: case 0x8033: case 0x8034: case 0x8363: return [new Uint16Array(memory().buffer), 1];
        case 0x1402: return [new Int16Array(memory().buffer), 1];
        case 0x1400: return [new Int8Array(memory().buffer), 0];
        default: return [u8(), 0];
      }
    };
    let unpackBuffer = 0, packBuffer = 0, program = null;

                                                          
    const uniformLocation = loc => (program && loc >= 0 ? program.__kineUniforms[loc] || null : null);

    const stringCache = new Map();
    const glString = s => {
      let p = stringCache.get(s);
      if (!p) { const bytes = encoder.encode(s); p = alloc(bytes.length + 1); u8().set(bytes, p); u8()[p + bytes.length] = 0; stringCache.set(s, p); }
      return p;
    };

    const objectKinds = new Map([
      [0x8894, "buffer"], [0x8895, "buffer"], [0x8A28, "buffer"], [0x88ED, "buffer"], [0x88EF, "buffer"],                                                  
      [0x8CA6, "framebuffer"], [0x8CAA, "framebuffer"], [0x8CA7, "renderbuffer"], [0x8B8D, "program"],
      [0x8069, "texture"], [0x8514, "texture"], [0x806A, "texture"], [0x8C1D, "texture"], [0x85B5, "vertexArray"], [0x8919, "sampler"],
    ]);
    const getParameter = pname => {
      switch (pname) {
        case 0x821B: return 3;                 
        case 0x821C: return 0;                 
        case 0x821D: return extensionNames.length;                  
        case 0x87FE: case 0x8DF9: return 0;                                                         
        case 0x86A2: { const f = gl.getParameter(0x86A3); return f ? f.length : 0; }                                  
      }
      const value = gl.getParameter(pname);
      if (value && typeof value === "object" && "__kineId" in value) return value.__kineId;
      if (value === null && objectKinds.has(pname)) return 0;
      return value;
    };
    const writeParameter = (pname, ptr, view) => {
      const value = getParameter(pname);
      const heap = view();
      if (value === null || value === undefined) { heap[ptr >> 2] = 0; return; }
      if (typeof value === "boolean") { heap[ptr >> 2] = value ? 1 : 0; return; }
      if (typeof value === "number") { heap[ptr >> 2] = value; return; }
      if (typeof value === "string") { heap[ptr >> 2] = 0; return; }
      for (let i = 0; i < value.length; i++) heap[(ptr >> 2) + i] = typeof value[i] === "boolean" ? (value[i] ? 1 : 0) : value[i];
    };

    const bufferTarget = (target, id) => {
      if (target === 0x88EC) unpackBuffer = id;                       
      if (target === 0x88EB) packBuffer = id;                       
    };
    const uniformVector = (method, view, size) => (loc, count, ptr) =>
      gl[method](uniformLocation(loc), view(), ptr >> 2, count * size);

    const api = {
      glGetError: () => gl.getError(),
      glGetString: name => {
        switch (name) {
          case 0x1F00: return glString("Kinemium WebGL");          
          case 0x1F01: return glString(gl.getParameter(0x1F01) || "WebGL 2");            
          case 0x1F02: return glString("OpenGL ES 3.0 (WebGL 2.0)");           
          case 0x8B8C: return glString("OpenGL ES GLSL ES 3.00 (WebGL GLSL ES 3.00)");                            
          case 0x1F03: return glString(extensionNames.join(" "));              
        }
        return 0;
      },
      glGetStringi: (name, index) => (name === 0x1F03 && index < extensionNames.length ? glString(extensionNames[index]) : 0),
      glGetIntegerv: (pname, ptr) => writeParameter(pname, ptr, i32),
      glGetFloatv: (pname, ptr) => writeParameter(pname, ptr, f32),
      glGetBooleanv: (pname, ptr) => { const v = getParameter(pname); u8()[ptr] = v ? 1 : 0; },
      glHint: (t, m) => gl.hint(t, m),
      glFinish: () => gl.finish(),
      glFlush: () => gl.flush(),
      glEnable: c => gl.enable(c),
      glDisable: c => gl.disable(c),
      glIsEnabled: c => (gl.isEnabled(c) ? 1 : 0),
      glViewport: (x, y, w, h) => gl.viewport(x, y, w, h),
      glScissor: (x, y, w, h) => gl.scissor(x, y, w, h),
      glClear: m => gl.clear(m),
      glClearColor: (r, g, b, a) => gl.clearColor(r, g, b, a),
      glClearDepthf: d => gl.clearDepth(d),
      glClearStencil: s => gl.clearStencil(s),
      glClearBufferfv: (buffer, drawbuffer, ptr) => gl.clearBufferfv(buffer, drawbuffer, f32(), ptr >> 2),
      glClearBufferiv: (buffer, drawbuffer, ptr) => gl.clearBufferiv(buffer, drawbuffer, i32(), ptr >> 2),
      glClearBufferuiv: (buffer, drawbuffer, ptr) => gl.clearBufferuiv(buffer, drawbuffer, u32(), ptr >> 2),
      glClearBufferfi: (buffer, drawbuffer, depth, stencil) => gl.clearBufferfi(buffer, drawbuffer, depth, stencil),
      glColorMask: (r, g, b, a) => gl.colorMask(!!r, !!g, !!b, !!a),
      glDepthMask: f => gl.depthMask(!!f),
      glDepthFunc: f => gl.depthFunc(f),
      glDepthRangef: (n, f) => gl.depthRange(n, f),
      glCullFace: m => gl.cullFace(m),
      glFrontFace: m => gl.frontFace(m),
      glPolygonOffset: (f, u) => gl.polygonOffset(f, u),
      glBlendFunc: (s, d) => gl.blendFunc(s, d),
      glBlendFuncSeparate: (a, b, c, d) => gl.blendFuncSeparate(a, b, c, d),
      glBlendEquationSeparate: (a, b) => gl.blendEquationSeparate(a, b),
      glBlendColor: (r, g, b, a) => gl.blendColor(r, g, b, a),
      glStencilFuncSeparate: (face, func, ref, mask) => gl.stencilFuncSeparate(face, func, ref, mask),
      glStencilMaskSeparate: (face, mask) => gl.stencilMaskSeparate(face, mask),
      glStencilOpSeparate: (face, fail, zfail, zpass) => gl.stencilOpSeparate(face, fail, zfail, zpass),
      glPixelStorei: (p, v) => gl.pixelStorei(p, v),

                
      glGenBuffers: generate("buffer", () => gl.createBuffer()),
      glDeleteBuffers: remove("buffer", b => gl.deleteBuffer(b)),
      glBindBuffer: (target, id) => { bufferTarget(target, id); gl.bindBuffer(target, lookup("buffer", id)); },
      glBindBufferBase: (target, index, id) => gl.bindBufferBase(target, index, lookup("buffer", id)),
      glBindBufferRange: (target, index, id, offset, size) => gl.bindBufferRange(target, index, lookup("buffer", id), offset, size),
      glBufferData: (target, size, data, usage) => {
        if (data) gl.bufferData(target, u8(), usage, data, size); else gl.bufferData(target, size, usage);
      },
      glBufferSubData: (target, offset, size, data) => gl.bufferSubData(target, offset, u8(), data, size),
      glGetBufferSubData: (target, offset, size, data) => gl.getBufferSubData(target, offset, u8(), data, size),
      glCopyBufferSubData: (r, w, ro, wo, size) => gl.copyBufferSubData(r, w, ro, wo, size),
                                                                              
      glMapBufferRange: () => 0,
      glUnmapBuffer: () => 1,

                                  
      glGenVertexArrays: generate("vertexArray", () => gl.createVertexArray()),
      glDeleteVertexArrays: remove("vertexArray", v => gl.deleteVertexArray(v)),
      glBindVertexArray: id => gl.bindVertexArray(lookup("vertexArray", id)),
      glEnableVertexAttribArray: i => gl.enableVertexAttribArray(i),
      glDisableVertexAttribArray: i => gl.disableVertexAttribArray(i),
      glVertexAttribPointer: (i, size, type, normalized, stride, offset) => gl.vertexAttribPointer(i, size, type, !!normalized, stride, offset),
      glVertexAttribIPointer: (i, size, type, stride, offset) => gl.vertexAttribIPointer(i, size, type, stride, offset),
      glVertexAttrib4f: (i, x, y, z, w) => gl.vertexAttrib4f(i, x, y, z, w),
      glVertexAttribI4ui: (i, x, y, z, w) => gl.vertexAttribI4ui(i, x, y, z, w),
      glVertexAttribDivisor: (i, d) => gl.vertexAttribDivisor(i, d),
      glDrawArrays: (mode, first, count) => gl.drawArrays(mode, first, count),
      glDrawArraysInstanced: (mode, first, count, n) => gl.drawArraysInstanced(mode, first, count, n),
      glDrawElements: (mode, count, type, offset) => gl.drawElements(mode, count, type, offset),
      glDrawElementsInstanced: (mode, count, type, offset, n) => gl.drawElementsInstanced(mode, count, type, offset, n),
      glDrawRangeElements: (mode, start, end, count, type, offset) => gl.drawRangeElements(mode, start, end, count, type, offset),

                              
      glGenTextures: generate("texture", () => gl.createTexture()),
      glDeleteTextures: remove("texture", t => gl.deleteTexture(t)),
      glActiveTexture: unit => gl.activeTexture(unit),
      glBindTexture: (target, id) => gl.bindTexture(target, lookup("texture", id)),
      glTexParameteri: (t, p, v) => gl.texParameteri(t, p, v),
      glTexParameterf: (t, p, v) => gl.texParameterf(t, p, v),
      glTexStorage2D: (t, levels, format, w, h) => gl.texStorage2D(t, levels, format, w, h),
      glTexStorage3D: (t, levels, format, w, h, d) => gl.texStorage3D(t, levels, format, w, h, d),
      glTexImage2D: (t, level, internal, w, h, border, format, type, pixels) => {
        if (unpackBuffer) return gl.texImage2D(t, level, internal, w, h, border, format, type, pixels);
        if (!pixels) return gl.texImage2D(t, level, internal, w, h, border, format, type, null);
        const [view, shift] = pixelView(type);
        gl.texImage2D(t, level, internal, w, h, border, format, type, view, pixels >> shift);
      },
      glTexImage3D: (t, level, internal, w, h, d, border, format, type, pixels) => {
        if (unpackBuffer) return gl.texImage3D(t, level, internal, w, h, d, border, format, type, pixels);
        if (!pixels) return gl.texImage3D(t, level, internal, w, h, d, border, format, type, null);
        const [view, shift] = pixelView(type);
        gl.texImage3D(t, level, internal, w, h, d, border, format, type, view, pixels >> shift);
      },
      glTexSubImage2D: (t, level, x, y, w, h, format, type, pixels) => {
        if (unpackBuffer) return gl.texSubImage2D(t, level, x, y, w, h, format, type, pixels);
        const [view, shift] = pixelView(type);
        gl.texSubImage2D(t, level, x, y, w, h, format, type, view, pixels >> shift);
      },
      glTexSubImage3D: (t, level, x, y, z, w, h, d, format, type, pixels) => {
        if (unpackBuffer) return gl.texSubImage3D(t, level, x, y, z, w, h, d, format, type, pixels);
        const [view, shift] = pixelView(type);
        gl.texSubImage3D(t, level, x, y, z, w, h, d, format, type, view, pixels >> shift);
      },
      glCompressedTexSubImage2D: (t, level, x, y, w, h, format, size, data) => {
        if (unpackBuffer) return gl.compressedTexSubImage2D(t, level, x, y, w, h, format, size, data);
        gl.compressedTexSubImage2D(t, level, x, y, w, h, format, u8(), data, size);
      },
      glCompressedTexSubImage3D: (t, level, x, y, z, w, h, d, format, size, data) => {
        if (unpackBuffer) return gl.compressedTexSubImage3D(t, level, x, y, z, w, h, d, format, size, data);
        gl.compressedTexSubImage3D(t, level, x, y, z, w, h, d, format, u8(), data, size);
      },
      glGenerateMipmap: t => gl.generateMipmap(t),
      glGenSamplers: generate("sampler", () => gl.createSampler()),
      glDeleteSamplers: remove("sampler", s => gl.deleteSampler(s)),
      glBindSampler: (unit, id) => gl.bindSampler(unit, lookup("sampler", id)),
      glSamplerParameteri: (id, p, v) => gl.samplerParameteri(lookup("sampler", id), p, v),
      glSamplerParameterf: (id, p, v) => gl.samplerParameterf(lookup("sampler", id), p, v),
      glReadPixels: (x, y, w, h, format, type, pixels) => {
        if (packBuffer) return gl.readPixels(x, y, w, h, format, type, pixels);
        const [view, shift] = pixelView(type);
        gl.readPixels(x, y, w, h, format, type, view, pixels >> shift);
      },

                     
      glGenFramebuffers: generate("framebuffer", () => gl.createFramebuffer()),
      glDeleteFramebuffers: remove("framebuffer", f => gl.deleteFramebuffer(f)),
      glBindFramebuffer: (target, id) => gl.bindFramebuffer(target, lookup("framebuffer", id)),
      glFramebufferTexture2D: (target, attachment, textarget, id, level) =>
        gl.framebufferTexture2D(target, attachment, textarget, lookup("texture", id), level),
      glFramebufferTextureLayer: (target, attachment, id, level, layer) =>
        gl.framebufferTextureLayer(target, attachment, lookup("texture", id), level, layer),
      glFramebufferRenderbuffer: (target, attachment, rbtarget, id) =>
        gl.framebufferRenderbuffer(target, attachment, rbtarget, lookup("renderbuffer", id)),
      glCheckFramebufferStatus: target => gl.checkFramebufferStatus(target),
      glDrawBuffers: (n, ptr) => gl.drawBuffers(Array.from(u32().subarray(ptr >> 2, (ptr >> 2) + n))),
      glReadBuffer: b => gl.readBuffer(b),
      glBlitFramebuffer: (a, b, c, d, e, f, g, h, mask, filter) => gl.blitFramebuffer(a, b, c, d, e, f, g, h, mask, filter),
      glInvalidateFramebuffer: (target, n, ptr) => gl.invalidateFramebuffer(target, Array.from(u32().subarray(ptr >> 2, (ptr >> 2) + n))),
      glGenRenderbuffers: generate("renderbuffer", () => gl.createRenderbuffer()),
      glDeleteRenderbuffers: remove("renderbuffer", r => gl.deleteRenderbuffer(r)),
      glBindRenderbuffer: (target, id) => gl.bindRenderbuffer(target, lookup("renderbuffer", id)),
      glRenderbufferStorage: (target, format, w, h) => gl.renderbufferStorage(target, format, w, h),
      glRenderbufferStorageMultisample: (target, samples, format, w, h) => gl.renderbufferStorageMultisample(target, samples, format, w, h),

                             
      glCreateShader: type => register("shader", gl.createShader(type)),
      glDeleteShader: id => { const s = release("shader", id); if (s) gl.deleteShader(s); },
      glShaderSource: (id, count, strings, lengths) => {
        let source = "";
        for (let i = 0; i < count; i++) {
          const length = lengths ? i32()[(lengths >> 2) + i] : -1;
          source += cstr(u32()[(strings >> 2) + i], length);
        }
        gl.shaderSource(lookup("shader", id), source);
      },
      glCompileShader: id => gl.compileShader(lookup("shader", id)),
      glGetShaderiv: (id, pname, ptr) => {
        const shader = lookup("shader", id);
        let value;
        if (pname === 0x8B84) { const log = gl.getShaderInfoLog(shader) || ""; value = log ? log.length + 1 : 0; }                   
        else if (pname === 0x8B88) { const s = gl.getShaderSource(shader) || ""; value = s ? s.length + 1 : 0; }                          
        else value = gl.getShaderParameter(shader, pname);
        i32()[ptr >> 2] = typeof value === "boolean" ? (value ? 1 : 0) : value || 0;
      },
      glGetShaderInfoLog: (id, size, lengthPtr, buf) => writeString(gl.getShaderInfoLog(lookup("shader", id)) || "", buf, size, lengthPtr),
      glCreateProgram: () => {
        const p = gl.createProgram();
        p.__kineUniforms = [null]; p.__kineUniformNames = new Map();
        return register("program", p);
      },
      glDeleteProgram: id => { const p = release("program", id); if (p) { if (program === p) program = null; gl.deleteProgram(p); } },
      glAttachShader: (p, s) => gl.attachShader(lookup("program", p), lookup("shader", s)),
      glDetachShader: (p, s) => gl.detachShader(lookup("program", p), lookup("shader", s)),
      glBindAttribLocation: (p, index, name) => gl.bindAttribLocation(lookup("program", p), index, cstr(name)),
      glLinkProgram: id => {
        const p = lookup("program", id);
        gl.linkProgram(p);
        p.__kineUniforms = [null]; p.__kineUniformNames = new Map();
      },
      glGetProgramiv: (id, pname, ptr) => {
        const p = lookup("program", id);
        let value;
        if (pname === 0x8B84) { const log = gl.getProgramInfoLog(p) || ""; value = log ? log.length + 1 : 0; }
        else if (pname === 0x8741) value = 0;                         
        else value = gl.getProgramParameter(p, pname);
        i32()[ptr >> 2] = typeof value === "boolean" ? (value ? 1 : 0) : value || 0;
      },
      glGetProgramInfoLog: (id, size, lengthPtr, buf) => writeString(gl.getProgramInfoLog(lookup("program", id)) || "", buf, size, lengthPtr),
      glGetProgramBinary: (id, size, lengthPtr) => { if (lengthPtr) i32()[lengthPtr >> 2] = 0; },
      glProgramBinary: () => {},
      glUseProgram: id => { program = lookup("program", id); gl.useProgram(program); },
      glGetUniformLocation: (id, namePtr) => {
        const p = lookup("program", id), name = cstr(namePtr);
        if (!p) return -1;
        let loc = p.__kineUniformNames.get(name);
        if (loc !== undefined) return loc;
        const location = gl.getUniformLocation(p, name);
        loc = location ? p.__kineUniforms.push(location) - 1 : -1;
        p.__kineUniformNames.set(name, loc);
        return loc;
      },
      glGetUniformBlockIndex: (id, name) => gl.getUniformBlockIndex(lookup("program", id), cstr(name)),
      glUniformBlockBinding: (id, index, binding) => gl.uniformBlockBinding(lookup("program", id), index, binding),
      glUniform1i: (loc, v) => gl.uniform1i(uniformLocation(loc), v),
      glUniform1ui: (loc, v) => gl.uniform1ui(uniformLocation(loc), v),
      glUniform1f: (loc, v) => gl.uniform1f(uniformLocation(loc), v),
      glUniform1fv: uniformVector("uniform1fv", f32, 1),
      glUniform2fv: uniformVector("uniform2fv", f32, 2),
      glUniform3fv: uniformVector("uniform3fv", f32, 3),
      glUniform4fv: uniformVector("uniform4fv", f32, 4),
      glUniform1iv: uniformVector("uniform1iv", i32, 1),
      glUniform2iv: uniformVector("uniform2iv", i32, 2),
      glUniform3iv: uniformVector("uniform3iv", i32, 3),
      glUniform4iv: uniformVector("uniform4iv", i32, 4),
      glUniformMatrix3fv: (loc, count, transpose, ptr) => gl.uniformMatrix3fv(uniformLocation(loc), !!transpose, f32(), ptr >> 2, count * 9),
      glUniformMatrix4fv: (loc, count, transpose, ptr) => gl.uniformMatrix4fv(uniformLocation(loc), !!transpose, f32(), ptr >> 2, count * 16),

                          
      glGenQueries: generate("query", () => gl.createQuery()),
      glDeleteQueries: remove("query", q => gl.deleteQuery(q)),
      glBeginQuery: (target, id) => gl.beginQuery(target, lookup("query", id)),
      glEndQuery: target => gl.endQuery(target),
      glGetQueryObjectuiv: (id, pname, ptr) => {
        const value = gl.getQueryParameter(lookup("query", id), pname);
        u32()[ptr >> 2] = typeof value === "boolean" ? (value ? 1 : 0) : Number(value || 0);
      },
      glFenceSync: (condition, flags) => register("sync", gl.fenceSync(condition, flags)),
      glDeleteSync: id => { const s = release("sync", id); if (s) gl.deleteSync(s); },
                                                                               
      glClientWaitSync: (id, flags) => gl.clientWaitSync(lookup("sync", id), flags, 0),
    };

                                                                             
                                    
    let readFramebuffer = null, readCanvas = null, readContext = null, readPixels = null;
    const readTextureRegion = (textureId, sx, sy, w, h) => {
      const texture = lookup("texture", textureId);
      if (!texture || w <= 0 || h <= 0) return null;
      readFramebuffer ||= gl.createFramebuffer();
      const previous = gl.getParameter(0x8CAA);                            
      gl.bindFramebuffer(0x8CA8, readFramebuffer);
      gl.framebufferTexture2D(0x8CA8, 0x8CE0, 0x0DE1, texture, 0);
      const size = w * h * 4;
      if (!readPixels || readPixels.length < size) readPixels = new Uint8ClampedArray(size);
      const pixels = readPixels.subarray(0, size);
      const previousPack = gl.getParameter(0x88ED);
      if (previousPack) gl.bindBuffer(0x88EB, null);
      gl.readPixels(sx, sy, w, h, 0x1908, 0x1401, pixels);
      if (previousPack) gl.bindBuffer(0x88EB, previousPack);
      gl.bindFramebuffer(0x8CA8, previous);
                              
      if (!readCanvas) { readCanvas = document.createElement("canvas"); readContext = readCanvas.getContext("2d"); }
      if (readCanvas.width !== w || readCanvas.height !== h) { readCanvas.width = w; readCanvas.height = h; }
      const image = new ImageData(w, h), row = w * 4;
      for (let y = 0; y < h; y++) image.data.set(pixels.subarray((h - 1 - y) * row, (h - y) * row), y * row);
      readContext.putImageData(image, 0, 0);
      return readCanvas;
    };

                                                                                 
    if (/[?&]gldebug\b/.test(location.search)) {
      let reported = 0;
      for (const [name, fn] of Object.entries(api)) {
        if (name === "glGetError") continue;
        api[name] = (...args) => {
          const result = fn(...args);
          const error = gl.getError();
          if (error && reported++ < 200) log.warn(`GL error 0x${error.toString(16)} in ${name}(${args.join(", ")})`);
          return result;
        };
      }
      api.glGetError = () => 0;
    }

    return { gl, api, readTextureRegion, extensions: extensionNames };
  };
})();
