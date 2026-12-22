use std::cell::{Cell, RefCell};
use std::ffi::c_void;
use std::rc::Rc;
use std::sync::Arc;

use dpi::PhysicalSize;
use euclid::default::Size2D as UntypedSize2D;
use gleam::gl::{self, Gl};
use servo::{DeviceIntRect, RenderingContext, RgbaImage};
use surfman::{
    Adapter, Connection, Context, ContextAttributeFlags, ContextAttributes, Device, Error, GLApi,
    GLVersion, Surface, SurfaceAccess, SurfaceInfo, SurfaceTexture, SurfaceType,
};

const GL_HANDLE_TYPE_OPAQUE_FD_EXT: u32 = 0x9586;
const GL_DEDICATED_MEMORY_OBJECT_EXT: u32 = 0x9581;
const GL_TEXTURE_TILING_EXT: u32 = 0x9580;
const GL_OPTIMAL_TILING_EXT: u32 = 0x9584;
const GL_NUM_DEVICE_UUIDS_EXT: u32 = 0x9596;
const GL_DEVICE_UUID_EXT: u32 = 0x9597;
const GL_DRIVER_UUID_EXT: u32 = 0x9598;
const GL_LAYOUT_SHADER_READ_ONLY_EXT: u32 = 0x9591;
const GL_RGBA8: u32 = 0x8058;

type CreateObjects = unsafe extern "system" fn(i32, *mut u32);
type DeleteObjects = unsafe extern "system" fn(i32, *const u32);
type MemoryParameteriv = unsafe extern "system" fn(u32, u32, *const i32);
type ImportMemoryFd = unsafe extern "system" fn(u32, u64, u32, i32);
type TexStorageMem2D = unsafe extern "system" fn(u32, i32, u32, i32, i32, u32, u64);
type ImportSemaphoreFd = unsafe extern "system" fn(u32, u32, i32);
type SemaphoreOp = unsafe extern "system" fn(u32, u32, *const u32, u32, *const u32, *const u32);
type GetUnsignedBytev = unsafe extern "system" fn(u32, *mut u8);
type GetUnsignedBytei = unsafe extern "system" fn(u32, u32, *mut u8);

struct Interop {
    create_memory_objects: CreateObjects,
    delete_memory_objects: DeleteObjects,
    memory_parameteriv: MemoryParameteriv,
    import_memory_fd: ImportMemoryFd,
    tex_storage_mem_2d: TexStorageMem2D,
    gen_semaphores: CreateObjects,
    delete_semaphores: DeleteObjects,
    import_semaphore_fd: ImportSemaphoreFd,
    signal_semaphore: SemaphoreOp,
    wait_semaphore: SemaphoreOp,
    get_unsigned_bytev: GetUnsignedBytev,
    get_unsigned_bytei: GetUnsignedBytei,
}

pub struct SharedSlot {
    texture: u32,
    memory: u32,
    semaphore: u32,
    pending_signal: bool,
}

pub struct GpuContext {
    gleam_gl: Rc<dyn Gl>,
    glow_gl: Arc<glow::Context>,
    device: RefCell<Device>,
    context: RefCell<Context>,
    size: Cell<PhysicalSize<u32>>,
    framebuffer: u32,
    depth: Cell<u32>,
    own_texture: Cell<u32>,
    interop: Option<Interop>,
}

#[cfg(unix)]
pub fn close_fd(fd: i32) {
    if fd >= 0 {
        unsafe extern "C" {
            fn close(fd: i32) -> i32;
        }
        unsafe {
            close(fd);
        }
    }
}

#[cfg(not(unix))]
pub fn close_fd(_fd: i32) {}

impl GpuContext {
    pub fn new(size: PhysicalSize<u32>) -> Result<Self, Error> {
        if size.width == 0 || size.height == 0 {
            return Err(Error::Failed);
        }
        let connection = Connection::new()?;
        let adapter = connection.create_hardware_adapter()?;
        let device = connection.create_device(&adapter)?;
        let flags = ContextAttributeFlags::ALPHA | ContextAttributeFlags::DEPTH | ContextAttributeFlags::STENCIL;
        let gl_api = connection.gl_api();
        let version = match gl_api {
            GLApi::GLES => GLVersion { major: 3, minor: 0 },
            GLApi::GL => GLVersion { major: 3, minor: 2 },
        };
        let descriptor = device.create_context_descriptor(&ContextAttributes { flags, version })?;
        let mut context = device.create_context(&descriptor, None)?;
        let surface = match device.create_surface(
            &context,
            SurfaceAccess::GPUOnly,
            SurfaceType::Generic { size: euclid::Size2D::new(16, 16) },
        ) {
            Ok(surface) => surface,
            Err(error) => {
                let _ = device.destroy_context(&mut context);
                return Err(error);
            },
        };
        if let Err((error, mut surface)) = device.bind_surface_to_context(&mut context, surface) {
            let _ = device.destroy_surface(&mut context, &mut surface);
            let _ = device.destroy_context(&mut context);
            return Err(error);
        }
        if let Err(error) = device.make_context_current(&context) {
            let _ = device.destroy_context(&mut context);
            return Err(error);
        }
        let gleam_gl: Rc<dyn Gl> = match gl_api {
            GLApi::GL => unsafe { gl::GlFns::load_with(|name| device.get_proc_address(&context, name)) },
            GLApi::GLES => unsafe { gl::GlesFns::load_with(|name| device.get_proc_address(&context, name)) },
        };
        let glow_gl = unsafe { glow::Context::from_loader_function(|name| device.get_proc_address(&context, name)) };
        let interop = Self::load_interop(&device, &context);

        let framebuffer = gleam_gl.gen_framebuffers(1)[0];
        let gpu = GpuContext {
            gleam_gl,
            glow_gl: Arc::new(glow_gl),
            device: RefCell::new(device),
            context: RefCell::new(context),
            size: Cell::new(size),
            framebuffer,
            depth: Cell::new(0),
            own_texture: Cell::new(0),
            interop,
        };
        gpu.allocate_attachments(size);
        Ok(gpu)
    }

    fn load_interop(device: &Device, context: &Context) -> Option<Interop> {
        let load = |name: &str| -> Option<*const c_void> {
            let pointer = device.get_proc_address(context, name);
            (!pointer.is_null()).then_some(pointer)
        };
        unsafe {
            Some(Interop {
                create_memory_objects: std::mem::transmute::<*const c_void, CreateObjects>(load("glCreateMemoryObjectsEXT")?),
                delete_memory_objects: std::mem::transmute::<*const c_void, DeleteObjects>(load("glDeleteMemoryObjectsEXT")?),
                memory_parameteriv: std::mem::transmute::<*const c_void, MemoryParameteriv>(load("glMemoryObjectParameterivEXT")?),
                import_memory_fd: std::mem::transmute::<*const c_void, ImportMemoryFd>(load("glImportMemoryFdEXT")?),
                tex_storage_mem_2d: std::mem::transmute::<*const c_void, TexStorageMem2D>(load("glTexStorageMem2DEXT")?),
                gen_semaphores: std::mem::transmute::<*const c_void, CreateObjects>(load("glGenSemaphoresEXT")?),
                delete_semaphores: std::mem::transmute::<*const c_void, DeleteObjects>(load("glDeleteSemaphoresEXT")?),
                import_semaphore_fd: std::mem::transmute::<*const c_void, ImportSemaphoreFd>(load("glImportSemaphoreFdEXT")?),
                signal_semaphore: std::mem::transmute::<*const c_void, SemaphoreOp>(load("glSignalSemaphoreEXT")?),
                wait_semaphore: std::mem::transmute::<*const c_void, SemaphoreOp>(load("glWaitSemaphoreEXT")?),
                get_unsigned_bytev: std::mem::transmute::<*const c_void, GetUnsignedBytev>(load("glGetUnsignedBytevEXT")?),
                get_unsigned_bytei: std::mem::transmute::<*const c_void, GetUnsignedBytei>(load("glGetUnsignedBytei_vEXT")?),
            })
        }
    }

    pub fn renderer_name(&self) -> String {
        self.gleam_gl.get_string(gl::RENDERER)
    }

    pub fn supports_interop(&self) -> bool {
        self.interop.is_some()
    }

    fn allocate_attachments(&self, size: PhysicalSize<u32>) {
        let gl = &self.gleam_gl;
        let old_texture = self.own_texture.get();
        if old_texture != 0 {
            gl.delete_textures(&[old_texture]);
        }
        let old_depth = self.depth.get();
        if old_depth != 0 {
            gl.delete_renderbuffers(&[old_depth]);
        }
        let texture = gl.gen_textures(1)[0];
        gl.bind_texture(gl::TEXTURE_2D, texture);
        gl.tex_image_2d(
            gl::TEXTURE_2D,
            0,
            gl::RGBA as i32,
            size.width as i32,
            size.height as i32,
            0,
            gl::RGBA,
            gl::UNSIGNED_BYTE,
            None,
        );
        gl.tex_parameter_i(gl::TEXTURE_2D, gl::TEXTURE_MAG_FILTER, gl::NEAREST as i32);
        gl.tex_parameter_i(gl::TEXTURE_2D, gl::TEXTURE_MIN_FILTER, gl::NEAREST as i32);
        gl.bind_texture(gl::TEXTURE_2D, 0);
        let depth = gl.gen_renderbuffers(1)[0];
        gl.bind_renderbuffer(gl::RENDERBUFFER, depth);
        gl.renderbuffer_storage(gl::RENDERBUFFER, gl::DEPTH24_STENCIL8, size.width as i32, size.height as i32);
        gl.bind_renderbuffer(gl::RENDERBUFFER, 0);
        gl.bind_framebuffer(gl::FRAMEBUFFER, self.framebuffer);
        gl.framebuffer_renderbuffer(gl::FRAMEBUFFER, gl::DEPTH_STENCIL_ATTACHMENT, gl::RENDERBUFFER, depth);
        gl.framebuffer_texture_2d(gl::FRAMEBUFFER, gl::COLOR_ATTACHMENT0, gl::TEXTURE_2D, texture, 0);
        self.own_texture.set(texture);
        self.depth.set(depth);
    }

    pub fn use_target(&self, shared: Option<&SharedSlot>) {
        let texture = shared.map(|slot| slot.texture).unwrap_or(self.own_texture.get());
        let gl = &self.gleam_gl;
        gl.bind_framebuffer(gl::FRAMEBUFFER, self.framebuffer);
        gl.framebuffer_texture_2d(gl::FRAMEBUFFER, gl::COLOR_ATTACHMENT0, gl::TEXTURE_2D, texture, 0);
    }

    pub fn matches_device(&self, device_uuid: &[u8; 16], driver_uuid: &[u8; 16]) -> bool {
        let Some(interop) = &self.interop else { return false };
        let mut count = [0i32];
        unsafe { self.gleam_gl.get_integer_v(GL_NUM_DEVICE_UUIDS_EXT, &mut count) };
        let mut driver = [0u8; 16];
        unsafe { (interop.get_unsigned_bytev)(GL_DRIVER_UUID_EXT, driver.as_mut_ptr()) };
        if &driver != driver_uuid {
            return false;
        }
        (0..count[0].max(1) as u32).any(|index| {
            let mut device = [0u8; 16];
            unsafe { (interop.get_unsigned_bytei)(GL_DEVICE_UUID_EXT, index, device.as_mut_ptr()) };
            &device == device_uuid
        })
    }

    pub fn import_slot(
        &self,
        width: u32,
        height: u32,
        memory_fd: i32,
        allocation_size: u64,
        semaphore_fd: i32,
    ) -> Option<SharedSlot> {
        let Some(interop) = &self.interop else {
            close_fd(memory_fd);
            close_fd(semaphore_fd);
            return None;
        };
        let gl = &self.gleam_gl;
        while gl.get_error() != gl::NO_ERROR {}
        let mut memory = 0u32;
        let mut semaphore = 0u32;
        unsafe {
            (interop.create_memory_objects)(1, &mut memory);
            let dedicated = [1i32];
            (interop.memory_parameteriv)(memory, GL_DEDICATED_MEMORY_OBJECT_EXT, dedicated.as_ptr());
            (interop.import_memory_fd)(memory, allocation_size, GL_HANDLE_TYPE_OPAQUE_FD_EXT, memory_fd);
        }
        if gl.get_error() != gl::NO_ERROR {
            unsafe { (interop.delete_memory_objects)(1, &memory) };
            close_fd(semaphore_fd);
            return None;
        }
        let texture = gl.gen_textures(1)[0];
        gl.bind_texture(gl::TEXTURE_2D, texture);
        gl.tex_parameter_i(gl::TEXTURE_2D, GL_TEXTURE_TILING_EXT, GL_OPTIMAL_TILING_EXT as i32);
        unsafe {
            (interop.tex_storage_mem_2d)(gl::TEXTURE_2D, 1, GL_RGBA8, width as i32, height as i32, memory, 0);
        }
        gl.tex_parameter_i(gl::TEXTURE_2D, gl::TEXTURE_MAG_FILTER, gl::NEAREST as i32);
        gl.tex_parameter_i(gl::TEXTURE_2D, gl::TEXTURE_MIN_FILTER, gl::NEAREST as i32);
        gl.bind_texture(gl::TEXTURE_2D, 0);
        unsafe {
            (interop.gen_semaphores)(1, &mut semaphore);
            (interop.import_semaphore_fd)(semaphore, GL_HANDLE_TYPE_OPAQUE_FD_EXT, semaphore_fd);
        }
        if gl.get_error() != gl::NO_ERROR {
            gl.delete_textures(&[texture]);
            unsafe {
                (interop.delete_memory_objects)(1, &memory);
                (interop.delete_semaphores)(1, &semaphore);
            }
            return None;
        }
        Some(SharedSlot {
            texture,
            memory,
            semaphore,
            pending_signal: false,
        })
    }

    pub fn release_slot(&self, slot: SharedSlot) {
        let Some(interop) = &self.interop else { return };
        let _ = self.make_current();
        if slot.pending_signal {
            self.wait_slot(&slot);
        }
        self.gleam_gl.finish();
        self.gleam_gl.delete_textures(&[slot.texture]);
        unsafe {
            (interop.delete_memory_objects)(1, &slot.memory);
            (interop.delete_semaphores)(1, &slot.semaphore);
        }
    }

    fn wait_slot(&self, slot: &SharedSlot) {
        let Some(interop) = &self.interop else { return };
        let layout = [GL_LAYOUT_SHADER_READ_ONLY_EXT];
        unsafe {
            (interop.wait_semaphore)(slot.semaphore, 0, std::ptr::null(), 1, &slot.texture, layout.as_ptr());
        }
    }

    pub fn begin_slot(&self, slot: &mut SharedSlot) {
        if slot.pending_signal {
            self.wait_slot(slot);
            slot.pending_signal = false;
        }
        self.use_target(Some(slot));
    }

    pub fn finish_slot(&self, slot: &mut SharedSlot) {
        let Some(interop) = &self.interop else { return };
        let layout = [GL_LAYOUT_SHADER_READ_ONLY_EXT];
        unsafe {
            (interop.signal_semaphore)(slot.semaphore, 0, std::ptr::null(), 1, &slot.texture, layout.as_ptr());
        }
        self.gleam_gl.flush();
        slot.pending_signal = true;
    }

    pub fn consume_signal(slot: &mut SharedSlot) -> bool {
        std::mem::replace(&mut slot.pending_signal, false)
    }
}

impl Drop for GpuContext {
    fn drop(&mut self) {
        let _ = self.make_current();
        let gl = &self.gleam_gl;
        gl.bind_framebuffer(gl::FRAMEBUFFER, 0);
        gl.delete_framebuffers(&[self.framebuffer]);
        gl.delete_textures(&[self.own_texture.get()]);
        gl.delete_renderbuffers(&[self.depth.get()]);
        let device = &mut self.device.borrow_mut();
        let context = &mut self.context.borrow_mut();
        if let Ok(Some(mut surface)) = device.unbind_surface_from_context(context) {
            let _ = device.destroy_surface(context, &mut surface);
        }
        let _ = device.destroy_context(context);
    }
}

impl RenderingContext for GpuContext {
    fn prepare_for_rendering(&self) {
        self.gleam_gl.bind_framebuffer(gl::FRAMEBUFFER, self.framebuffer);
    }

    fn read_to_image(&self, source: DeviceIntRect) -> Option<RgbaImage> {
        let gl = &self.gleam_gl;
        gl.bind_framebuffer(gl::FRAMEBUFFER, self.framebuffer);
        gl.bind_vertex_array(0);
        let mut pixels = gl.read_pixels(
            source.min.x,
            source.min.y,
            source.width(),
            source.height(),
            gl::RGBA,
            gl::UNSIGNED_BYTE,
        );
        let width = source.width().max(0) as usize;
        let height = source.height().max(0) as usize;
        let stride = width * 4;
        for y in 0..height / 2 {
            let (top, bottom) = pixels.split_at_mut((height - y - 1) * stride);
            top[y * stride..(y + 1) * stride].swap_with_slice(&mut bottom[..stride]);
        }
        RgbaImage::from_raw(width as u32, height as u32, pixels)
    }

    fn size(&self) -> PhysicalSize<u32> {
        self.size.get()
    }

    fn resize(&self, size: PhysicalSize<u32>) {
        if size.width == 0 || size.height == 0 || self.size.get() == size {
            return;
        }
        let _ = self.make_current();
        self.size.set(size);
        self.allocate_attachments(size);
    }

    fn present(&self) {}

    fn make_current(&self) -> Result<(), Error> {
        let device = &self.device.borrow();
        let context = &mut self.context.borrow();
        device.make_context_current(context)
    }

    fn gleam_gl_api(&self) -> Rc<dyn Gl> {
        self.gleam_gl.clone()
    }

    fn glow_gl_api(&self) -> Arc<glow::Context> {
        self.glow_gl.clone()
    }

    fn create_texture(&self, surface: Surface) -> Option<(SurfaceTexture, u32, UntypedSize2D<i32>)> {
        let device = &self.device.borrow();
        let context = &mut self.context.borrow_mut();
        let SurfaceInfo { size, .. } = device.surface_info(&surface);
        let surface_texture = device.create_surface_texture(context, surface).ok()?;
        let gl_texture = device
            .surface_texture_object(&surface_texture)
            .map(|texture| texture.0.get())
            .unwrap_or(0);
        Some((surface_texture, gl_texture, size))
    }

    fn destroy_texture(&self, surface_texture: SurfaceTexture) -> Option<Surface> {
        let device = &self.device.borrow();
        let context = &mut self.context.borrow_mut();
        device
            .destroy_surface_texture(context, surface_texture)
            .map_err(|(error, _)| error)
            .ok()
    }

    fn connection(&self) -> Option<Connection> {
        Some(self.device.borrow().connection())
    }

    fn adapter(&self) -> Option<Adapter> {
        Some(self.device.borrow().adapter())
    }
}
