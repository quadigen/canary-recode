package kineffi


import sdl3 "../platform"


when ODIN_OS == .JS {

	foreign import kine_filament "../../../build/web-native/lib/kine_filament_web.o"


} else when ODIN_OS == .Windows {

	foreign import kine_filament {"../../../vendor/build/lib/kine_sdl3.lib", "../../../vendor/build/lib/kine_filament.lib", "../../../vendor/build/lib/kine_filament_filament-iblprefilter.lib", "../../../vendor/build/lib/kine_filament_matp.lib", "../../../vendor/build/lib/kine_filament_filamat.lib", "../../../vendor/build/lib/kine_filament_filament.lib", "../../../vendor/build/lib/kine_filament_backend.lib", "../../../vendor/build/lib/kine_filament_bluegl.lib", "../../../vendor/build/lib/kine_filament_bluevk.lib", "../../../vendor/build/lib/kine_filament_filabridge.lib", "../../../vendor/build/lib/kine_filament_filaflat.lib", "../../../vendor/build/lib/kine_filament_utils.lib", "../../../vendor/build/lib/kine_filament_geometry.lib", "../../../vendor/build/lib/kine_filament_smol-v.lib", "../../../vendor/build/lib/kine_filament_zstd.lib", "../../../vendor/build/lib/kine_filament_uberarchive.lib", "../../../vendor/build/lib/kine_filament_shaders.lib", "../../../vendor/build/lib/kine_assimp.lib", "../../../vendor/build/lib/kine_zlib.lib", "../../../vendor/build/lib/kine_vk.lib", "../../../vendor/build/lib/kine_skia.lib", "../../../vendor/build/lib/kine_skia_skiacore.lib", "../../../vendor/build/lib/kine_skia_svg.lib", "../../../vendor/build/lib/kine_skia_skshaper.lib", "../../../vendor/build/lib/kine_skia_skunicode_core.lib", "../../../vendor/build/lib/kine_skia_skunicode_icu.lib", "../../../vendor/build/lib/kine_vulkan_loader.lib", "system:advapi32.lib", "system:d2d1.lib", "system:delayimp.lib", "system:dwrite.lib", "system:dxgi.lib", "system:gdi32.lib", "system:imm32.lib", "system:ole32.lib", "system:oleaut32.lib", "system:opengl32.lib", "system:setupapi.lib", "system:shell32.lib", "system:shlwapi.lib", "system:user32.lib", "system:version.lib", "system:winmm.lib"}


} else when #config(KINE_ANDROID, false) {

	foreign import kine_filament "../../../build/android-native/lib/libkine_filament_shim.a"


} else when ODIN_OS == .Darwin {

	foreign import kine_filament {"../../../vendor/build/lib/KinemiumLibs.a", "system:vulkan", "system:c++", "system:z", "system:AppKit.framework", "system:Cocoa.framework", "system:CoreFoundation.framework", "system:CoreGraphics.framework", "system:CoreServices.framework", "system:CoreText.framework", "system:CoreVideo.framework", "system:IOKit.framework", "system:Metal.framework", "system:MetalKit.framework", "system:OpenGL.framework", "system:QuartzCore.framework", "system:UniformTypeIdentifiers.framework"}


} else {

	foreign import kine_filament {"../../../vendor/build/lib/KinemiumLibs.a", "system:vulkan", "system:c++", "system:EGL", "system:GL", "system:X11", "system:dl", "system:pthread", "system:m"}


}


KineFilamentContext :: struct {}

KineFilamentPassStats :: struct {
	world, clouds, waterDepth, sharedDepth, customDepth, screenEffects:          u32,
	customPost, outlineMask, outlineComposite, reflectionFaces:                  u32,
	viewportScene, viewportClear, viewportCopy, viewportShadow, viewportPresent: u32,
}

KineFilamentBatchStats :: struct {
	activeBatches, activeChunks, retainedChunks, createdChunks, destroyedChunks: u32,
	unchangedBatches, transformUploads, colorUploads, uvUploads, boundsUpdates:  u32,
}

KineFilamentCullingStats :: struct {
	chunks, outsideView, occluded, tooSmall: u32,
	reducedChunks, occluders:                u32,
	triangles, trianglesSkipped:             u64,
	milliseconds:                            f32,
	pendingLods:                             u32,
}

KineXRControllerState :: struct {
	trigger, grip, stick_x, stick_y: f32,
	active_mask:                     u32,
}


KineFilamentMesh :: struct {}
KineFilamentAnimator :: struct {}
KineFilamentAnimationTrack :: struct {}

KineAnimationTrackState :: struct {
	length:         f32,
	timePosition:   f32,
	speed:          f32,
	weightCurrent:  f32,
	weightTarget:   f32,
	animationIndex: i32,
	priority:       i32,
	isPlaying:      i32,
	looped:         i32,
	active:         i32,
}

KineAnimationEvent :: struct {
	kind:      i32,
	time:      f32,
	name:      [128]u8,
	parameter: [128]u8,
}

KineAnimationTrackEvents :: struct {
	stopped: i32,
	ended:   i32,
	didLoop: i32,
}

KINE_ANIMATION_PRIORITY_CORE :: i32(0)
KINE_ANIMATION_PRIORITY_IDLE :: i32(1)
KINE_ANIMATION_PRIORITY_MOVEMENT :: i32(2)
KINE_ANIMATION_PRIORITY_ACTION :: i32(3)
KINE_ANIMATION_PRIORITY_ACTION2 :: i32(4)
KINE_ANIMATION_PRIORITY_ACTION3 :: i32(5)
KINE_ANIMATION_PRIORITY_ACTION4 :: i32(6)


KineFilamentMeshData :: struct {}


KineFilamentMeshList :: struct {}
KineFilamentMeshBundle :: struct {}


KineFilamentTex :: struct {}


KineFilamentInstanceBatch :: struct {}


KineFilamentShader :: struct {}


KineFilamentShaderCompile :: struct {}


@(default_calling_convention = "c")


foreign kine_filament {
	Kine_Image_Decode :: proc(data: rawptr, size: uint, width, height: ^i32) -> [^]u8 ---
	Kine_Image_DecodeFile :: proc(path: cstring, width, height: ^i32) -> [^]u8 ---
	Kine_Image_Info :: proc(data: rawptr, size: uint, width, height: ^i32) -> bool ---
	Kine_Image_DecodeExrHeights :: proc(data: rawptr, size: uint, width, height: ^i32) -> [^]f32 ---
	Kine_Image_FreeHeights :: proc(heights: [^]f32) ---
	Kine_Image_Free :: proc(pixels: [^]u8) ---


	Kine_Filament_Shader_Destroy :: proc(shader: ^KineFilamentShader) ---
	Kine_Filament_Shader_Share :: proc(source: ^KineFilamentShader) -> ^KineFilamentShader ---


	Kine_Filament_Shader_SetUniform :: proc(shader: ^KineFilamentShader, name: cstring, values: ^f32, valueCount: i32) -> bool ---


	Kine_Filament_Shader_SetTextureFromPixels :: proc(shader: ^KineFilamentShader, name: cstring, width, height, rowBytes: i32, pixelsRGBA8: rawptr, srgb: bool) -> bool ---


	Kine_Filament_Shader_SetGeometryOptions :: proc(shader: ^KineFilamentShader, subdivisions: i32, boundsPadding: f32) -> bool ---


	Kine_Filament_Shader_TransferTextures :: proc(source, destination: ^KineFilamentShader) ---


	Kine_Filament_Shader_HasTexture :: proc(shader: ^KineFilamentShader, name: cstring) -> bool ---


	Kine_Filament_SetGlobalShader :: proc(ctx: ^KineFilamentContext, shader: ^KineFilamentShader) -> bool ---


	Kine_Filament_SetPostProcessShader :: proc(ctx: ^KineFilamentContext, shader: ^KineFilamentShader) -> bool ---
	Kine_Filament_SetPostProcessChain :: proc(ctx: ^KineFilamentContext, shaders: ^^KineFilamentShader, count: i32) -> bool ---


	Kine_Filament_Shader_GetLastError :: proc() -> cstring ---


}


KINE_FILAMENT_DRAW_CAST_SHADOWS :: (1 << 0)


KINE_FILAMENT_DRAW_RECEIVE_SHADOWS :: (1 << 1)


KINE_FILAMENT_DRAW_CULLING :: (1 << 2)


KINE_FILAMENT_DRAW_WORLD_POSITION :: (1 << 3)
KINE_FILAMENT_DRAW_SNOW_MOVER :: (1 << 4)
KINE_FILAMENT_DRAW_NO_GRASS :: (1 << 5)

KineFilamentDrawItem :: struct {
	mesh:          ^KineFilamentMesh,
	tex:           ^KineFilamentTex,
	transform:     [16]f32,
	r:             f32,
	g:             f32,
	b:             f32,
	param1:        f32,
	param2:        f32,
	param3:        f32,
	transmission:  f32,
	materialKind:  i32,
	flags:         u32,
	reserved:      u32,
	shader:        ^KineFilamentShader,
	worldPosition: [3]f64,
}


KineReflectionProbeDesc :: struct {
	position:        [3]f64,
	rotation:        [9]f32,
	halfExtents:     [3]f32,
	intensity:       f32,
	blendDistance:   f32,
	refreshInterval: f32,
	resolution:      i32,
	revision:        u32,
	enabled:         bool,
	boxProjection:   bool,
}

KineAreaLightDesc :: struct {
	position:  [3]f64,
	right:     [3]f32,
	up:        [3]f32,
	color:     [3]f32,
	intensity: f32,
	range:     f32,
	innerCone: f32,
	outerCone: f32,
	enabled:   bool,
}

KineFilamentWaterParams :: struct {
	speed:              f32,
	strength:           f32,
	octaves:            f32,
	height:             f32,
	waveScale:          f32,
	foamAmount:         f32,
	absorptionR:        f32,
	absorptionG:        f32,
	absorptionB:        f32,
	clearCoat:          f32,
	clearCoatRoughness: f32,
	ocean:              f32,
	oceanWindSpeed:     f32,
	oceanWindDirection: f32,
	oceanChoppiness:    f32,
	oceanPatch:         f32,
	planarReflection:   f32,
	planarHeight:       f32,
	depthShading:       f32,
	scatterR:           f32,
	scatterG:           f32,
	scatterB:           f32,
	scatterDensity:     f32,
	rippleDetail:       f32,
}

KINE_MAX_RENDER_WATER_COMPARTMENTS :: 32
KINE_WATER_MESH_RESOLUTION :: 40
KINE_MAX_WATER_SPLASHES :: 16

KineFilamentWaterSplash :: struct {
	x, z:     f32,
	age:      f32,
	strength: f32,
}

KINE_MAX_SNOW_PUSHERS :: 64
KINE_SNOW_PUSHER_BOX :: 0
KINE_SNOW_PUSHER_BALL :: 1
KINE_SNOW_PUSHER_CYLINDER :: 2
KineFilamentSnowPusher :: struct {
	position: [3]f64,
	id:       u64,
	axes:     [3][3]f32,
	ground:   f32,
	shape:    i32,
}

KineFilamentWaterCompartment :: struct {
	rows:          [3][4]f32,
	voxels:        ^u8,
	mesh_revision: u64,
}


KineFilamentParticleItem :: struct {
	transform:     [16]f32,
	r:             u8,
	g:             u8,
	b:             u8,
	a:             u8,
	worldPosition: [3]f64,
}

KineFilamentParticleStyle :: struct {
	mesh:           ^KineFilamentMesh,
	base_texture:   ^KineFilamentTex,
	detail_texture: ^KineFilamentTex,
	warp_texture:   ^KineFilamentTex,
	shader:         ^KineFilamentShader,
	softness:       f32,
	light_influence: f32,
	distortion:     f32,
	material_kind:  i32,
}

KineFilamentMirrorItem :: struct {
	id:           u64,
	position:     [3]f64,
	right:        [3]f32,
	up:           [3]f32,
	normal:       [3]f32,
	size:         [2]f32,
	tint:         [3]f32,
	reflectivity: f32,
	resolution:   f32,
	shadows:      u32,
	reserved:     u32,
}

KineFilamentParticleFxItem :: struct {
	particle: KineFilamentParticleItem,
	fx:       [16]f32,
	uv:       [4]f32,
}


KineGLTextureInfo :: struct {
	id:      u32,
	width:   i32,
	height:  i32,
	mipmaps: i32,
	format:  i32,
}


KineFilamentVulkanBackend :: struct {
	instance:                 rawptr,
	physicalDevice:           rawptr,
	device:                   rawptr,
	queue:                    rawptr,
	graphicsQueueFamilyIndex: u32,
	maxApiVersion:            u32,
	getInstanceProcAddr:      rawptr,
	getDeviceProcAddr:        rawptr,
}


KINE_MAT_DEFAULT :: 0


KINE_MAT_GLASS :: 1


KINE_MAT_NEON :: 2


KINE_MAT_WATER :: 3


KINE_MAT_OUTLINE :: 4


KINE_MAT_GIZMO :: 5


KINE_MAT_PARTICLE :: 6


KINE_MAT_TERRAIN :: 7


KINE_MAT_HIGHLIGHT_OUTLINE :: 8


KINE_MAT_HIGHLIGHT_FILL :: 9


KINE_MAT_HIGHLIGHT_OUTLINE_TOP :: 10


KINE_MAT_HIGHLIGHT_FILL_TOP :: 11


KINE_MAT_OUTLINE_MASK :: 12


KINE_MAT_FORCEFIELD :: 13


KINE_MAT_FADE :: 14


KINE_MAT_NEON_FADE :: 15
KINE_MAT_FOLIAGE :: 16
KINE_MAT_PARTICLE_FX :: 17
KINE_MAT_PARTICLE_LIT :: 18
KINE_MAT_PARTICLE_DISTORT :: 19
KINE_MAT_DISTORTION :: 20
KINE_MAT_TERRAIN_DETAIL :: 21


KINE_GIZMO_AXIS_NONE :: 0


KINE_GIZMO_AXIS_X :: 1


KINE_GIZMO_AXIS_Y :: 2


KINE_GIZMO_AXIS_Z :: 3


KINE_GIZMO_AXIS_CENTER :: 4


KINE_GIZMO_AXIS_XY :: 5


KINE_GIZMO_AXIS_YZ :: 6


KINE_GIZMO_AXIS_XZ :: 7


KINE_GIZMO_AXIS_COUNT :: 8


KINE_MESH_CUBE :: 1


KINE_MESH_SPHERE :: 2


KINE_MESH_PYRAMID :: 3


KINE_MESH_PARTICLE_QUAD :: 4


KINE_MESH_DISPLACED_CUBE :: 5


KINE_MESH_CYLINDER :: 6


KINE_MESH_WATER_GRID :: 7


KINE_GIZMO_MOVE :: 10


KINE_GIZMO_ROTATE :: 11


KINE_GIZMO_SCALE :: 12


KineFilamentGizmo :: struct {}


@(default_calling_convention = "c")


foreign kine_filament {


	Kine_Filament_Create :: proc(width: i32, height: i32) -> ^KineFilamentContext ---


	Kine_Filament_CreateForSDLWindow :: proc(sdlWindow: rawptr, width: i32, height: i32) -> ^KineFilamentContext ---
	Kine_Filament_CreateForSDLWindowGL :: proc(sdlWindow: rawptr, width: i32, height: i32) -> ^KineFilamentContext ---


	Kine_Filament_CreateForVulkanCompositor :: proc(compositor: rawptr, width: i32, height: i32) -> ^KineFilamentContext ---


	Kine_Filament_CreateForVulkanCompositorWindow :: proc(sdlWindow: ^sdl3.Window, width: i32, height: i32) -> ^KineFilamentContext ---


	Kine_Filament_GetVulkanCompositor :: proc(ctx: ^KineFilamentContext) -> rawptr ---
	Kine_Filament_GetDisplayRefreshRate :: proc(ctx: ^KineFilamentContext) -> f32 ---
	Kine_Filament_GetResolutionScale :: proc(ctx: ^KineFilamentContext) -> f32 ---
	Kine_Filament_SetAdaptiveShadowResolution :: proc(ctx: ^KineFilamentContext, enabled: bool) ---
	Kine_Filament_GetEffectiveShadowMapSize :: proc(ctx: ^KineFilamentContext) -> u32 ---
	Kine_Filament_ReportFrameTiming :: proc(ctx: ^KineFilamentContext, seconds: f32, presentSeconds: f32) ---
	Kine_Filament_SetTargetFrameRate :: proc(ctx: ^KineFilamentContext, hz: f32) ---
	Kine_Filament_GetGpuFrameSeconds :: proc(ctx: ^KineFilamentContext) -> f32 ---


	Kine_Filament_GetColorTextureId :: proc(ctx: ^KineFilamentContext) -> i32 ---


	Kine_Filament_GetVulkanBackend :: proc(ctx: ^KineFilamentContext, outBackend: ^KineFilamentVulkanBackend) -> i32 ---


	Kine_Filament_Destroy :: proc(ctx: ^KineFilamentContext) ---


	Kine_Filament_CreateMesh :: proc(ctx: ^KineFilamentContext, shape: i32) -> ^KineFilamentMesh ---


	Kine_Filament_SetColorLut :: proc(ctx: ^KineFilamentContext, rgb: ^f32, size: i32, intensity: f32) -> bool ---
	Kine_Filament_SetLightCookie :: proc(ctx: ^KineFilamentContext, light: i32, values: ^f32, width, height: i32, polar: bool, upX, upY, upZ: f32) -> bool ---


	when ODIN_OS != .JS {

		Kine_Filament_SetCullingOptions :: proc(ctx: ^KineFilamentContext, occlusion, automaticLod: bool, minimumPixels, lodPixelError: f32) ---
		Kine_Filament_GetCullingStats :: proc(ctx: ^KineFilamentContext, out: ^KineFilamentCullingStats) ---
	}


	when ODIN_OS != .JS {

		Kine_Filament_GetWaterGrid :: proc(ctx: ^KineFilamentContext, width, depth: f32) -> ^KineFilamentMesh ---

	}


	Kine_Filament_SetWaterParams :: proc(ctx: ^KineFilamentContext, params: ^KineFilamentWaterParams) ---

	Kine_Filament_SetWaterCompartments :: proc(ctx: ^KineFilamentContext, compartments: ^KineFilamentWaterCompartment, count: i32) ---

	Kine_Filament_SetWaterTime :: proc(ctx: ^KineFilamentContext, time: f32) ---

	Kine_Filament_SetOceanField :: proc(ctx: ^KineFilamentContext, texels: [^]u16, size: i32, revision: u64) ---

	Kine_Filament_SetSnowPushers :: proc(ctx: ^KineFilamentContext, pushers: [^]KineFilamentSnowPusher, count: i32) ---
	Kine_Filament_SetWaterSplashes :: proc(ctx: ^KineFilamentContext, splashes: ^KineFilamentWaterSplash, count: i32) ---

	Kine_Filament_SetUnderwater :: proc(ctx: ^KineFilamentContext, underwater: bool) ---


	Kine_Filament_SetTerrainGrassOptions :: proc(ctx: ^KineFilamentContext, enabled: bool, density: f32, height: f32, visibleDistance: f32, windStrength: f32, materialLayerMask: u32) ---

	Kine_Filament_SetGrassInteractors :: proc(ctx: ^KineFilamentContext, spheres: [^]f32, count: u32) ---


	Kine_Filament_GetWaterParams :: proc(ctx: ^KineFilamentContext, out: ^KineFilamentWaterParams) -> bool ---


	Kine_Filament_RenderFrame :: proc(ctx: ^KineFilamentContext, deltaTime: f32) ---

	when ODIN_OS == .Linux && !#config(KINE_ANDROID, false) {
		Kine_Filament_XR_Poll :: proc(ctx: ^KineFilamentContext) ---
		Kine_Filament_XR_IdleFrame :: proc(ctx: ^KineFilamentContext) ---
		Kine_Filament_XR_FinishFrame :: proc(ctx: ^KineFilamentContext) ---
		Kine_Filament_XR_GetUIPointer :: proc(ctx: ^KineFilamentContext, hand: i32, u, v, trigger: ^f32) -> bool ---
		Kine_Filament_XR_BeginUI :: proc(ctx: ^KineFilamentContext, width, height: i32, out_width, out_height: ^i32) -> ^KineSkiaSurface ---
		Kine_Filament_XR_Active :: proc(ctx: ^KineFilamentContext) -> bool ---
		Kine_Filament_XR_Available :: proc(ctx: ^KineFilamentContext) -> bool ---
		Kine_Filament_XR_GetPose :: proc(ctx: ^KineFilamentContext, index: i32, out: ^f32) -> bool ---
		Kine_Filament_XR_GetControllerState :: proc(ctx: ^KineFilamentContext, hand: i32, out: ^KineXRControllerState) -> bool ---
		Kine_Filament_XR_SetHaptic :: proc(ctx: ^KineFilamentContext, hand: i32, amplitude, seconds, frequency: f32) -> bool ---
	}


	Kine_Filament_Resize :: proc(ctx: ^KineFilamentContext, width: i32, height: i32) ---


	Kine_Filament_SetViewport :: proc(ctx: ^KineFilamentContext, x: i32, y: i32, width: i32, height: i32) ---


	Kine_Filament_Shader_Create :: proc(ctx: ^KineFilamentContext, materialSource: cstring) -> ^KineFilamentShader ---


	Kine_Filament_Shader_CompileStart :: proc(source: cstring) -> ^KineFilamentShaderCompile ---


	Kine_Filament_Shader_CompilePoll :: proc(ctx: ^KineFilamentContext, job: ^KineFilamentShaderCompile, shader: ^^KineFilamentShader) -> bool ---


	Kine_Filament_Shader_CompileRelease :: proc(job: ^KineFilamentShaderCompile) ---
	Kine_Filament_Shader_DispatchTexture :: proc(shader: ^KineFilamentShader, name: cstring, words: ^u32, bytes: uint, width, height: u32) -> bool ---
	Kine_Filament_ComputeTextureStats :: proc(out: ^u64) ---


	Kine_Filament_Shader_ResolveFade :: proc(shader: ^KineFilamentShader) -> ^KineFilamentShader ---


	Kine_Filament_SetDecalColor :: proc(ctx: ^KineFilamentContext, decal: i32, r: f32, g: f32, b: f32, a: f32) -> i32 ---


	Kine_Filament_CreateMeshFromMemory :: proc(ctx: ^KineFilamentContext, data: rawptr, data_size: uintptr, format_hint: cstring) -> ^KineFilamentMesh ---


	Kine_Filament_CreateMeshFromPath :: proc(ctx: ^KineFilamentContext, path: cstring) -> ^KineFilamentMesh ---


	Kine_Filament_GetMeshTexture :: proc(mesh: ^KineFilamentMesh) -> ^KineFilamentTex ---


	Kine_Filament_ListMeshes :: proc(path: cstring) -> ^KineFilamentMeshList ---


	Kine_Filament_GetMeshListCount :: proc(list: ^KineFilamentMeshList) -> i32 ---


	Kine_Filament_GetMeshListName :: proc(list: ^KineFilamentMeshList, mesh_index: u32) -> cstring ---


	Kine_Filament_DestroyMeshList :: proc(list: ^KineFilamentMeshList) ---


	Kine_Filament_CreateMeshFromPathIndexed :: proc(ctx: ^KineFilamentContext, path: cstring, mesh_index: u32) -> ^KineFilamentMesh ---


	Kine_Filament_CreateMeshFromMemoryIndexed :: proc(ctx: ^KineFilamentContext, data: rawptr, data_size: uintptr, format_hint: cstring, mesh_index: u32) -> ^KineFilamentMesh ---

	Kine_Filament_CreateMeshBundleFromPath :: proc(ctx: ^KineFilamentContext, path: cstring) -> ^KineFilamentMeshBundle ---

	Kine_Filament_CreateMeshBundleFromMemory :: proc(ctx: ^KineFilamentContext, data: rawptr, data_size: uintptr, format_hint: cstring) -> ^KineFilamentMeshBundle ---

	Kine_Filament_GetMeshBundleCount :: proc(bundle: ^KineFilamentMeshBundle) -> i32 ---

	Kine_Filament_MeshBundleIsEmpty :: proc(bundle: ^KineFilamentMeshBundle) -> bool ---

	Kine_Filament_TakeMeshBundleMesh :: proc(ctx: ^KineFilamentContext, bundle: ^KineFilamentMeshBundle, mesh_index: u32) -> ^KineFilamentMesh ---

	Kine_Filament_DestroyMeshBundle :: proc(ctx: ^KineFilamentContext, bundle: ^KineFilamentMeshBundle) ---


	Kine_Filament_LoadMeshDataFromPathIndexed :: proc(path: cstring, mesh_index: u32) -> ^KineFilamentMeshData ---


	Kine_Filament_LoadMeshDataFromPath :: proc(path: cstring) -> ^KineFilamentMeshData ---


	Kine_Filament_CreateSky :: proc(ctx: ^KineFilamentContext, r: f32, g: f32, b: f32, a: f32) ---


	Kine_Filament_SetPostProcessing :: proc(ctx: ^KineFilamentContext, enabled: bool) ---


	Kine_Filament_SetBloom :: proc(ctx: ^KineFilamentContext, enabled: bool, strength: f32, resolution: i32, levels: i32, threshold: bool, lensFlare: bool) ---


	Kine_Filament_SetAmbientOcclusion :: proc(ctx: ^KineFilamentContext, enabled: bool, radius: f32, power: f32, intensity: f32, quality: i32, aoType: i32) ---


	Kine_Filament_SetAntiAliasing :: proc(ctx: ^KineFilamentContext, fxaa: bool, taa: bool, msaa: bool, sampleCount: i32) ---


	Kine_Filament_SetDynamicResolution :: proc(ctx: ^KineFilamentContext, enabled: bool, minScale: f32, maxScale: f32, quality: i32, sharpness: f32) ---


	Kine_Filament_SetDepthOfField :: proc(ctx: ^KineFilamentContext, enabled: bool, cocScale: f32, cocAspectRatio: f32, maxApertureDiameter: f32, maxForegroundCOC: i32, maxBackgroundCOC: i32) ---


	Kine_Filament_SetFocusDistance :: proc(ctx: ^KineFilamentContext, distance: f32) ---


	Kine_Filament_SetVignette :: proc(ctx: ^KineFilamentContext, enabled: bool, midPoint: f32, roundness: f32, feather: f32, r: f32, g: f32, b: f32, a: f32) ---


	Kine_Filament_SetScreenSpaceReflections :: proc(ctx: ^KineFilamentContext, enabled: bool, thickness: f32, bias: f32, maxDistance: f32, stride: f32) ---


	Kine_Filament_SetColorGrading :: proc(ctx: ^KineFilamentContext, exposure: f32, contrast: f32, saturation: f32, vibrance: f32, temperature: f32, tint: f32) ---


	Kine_Filament_ClearColorGrading :: proc(ctx: ^KineFilamentContext) -> i32 ---


	Kine_Filament_SetRenderQuality :: proc(ctx: ^KineFilamentContext, hdrQuality: i32) ---


	Kine_Filament_SetDithering :: proc(ctx: ^KineFilamentContext, enabled: bool) ---


	Kine_Filament_SetShadowOptions :: proc(ctx: ^KineFilamentContext, enabled: bool, shadowType: i32) ---


	Kine_Filament_SetSunShadowOptions :: proc(ctx: ^KineFilamentContext, mapSize: i32, cascades: i32, shadowFar: f32, shadowNearHint: f32, shadowFarHint: f32, stable: bool, contactShadows: bool) -> i32 ---


	Kine_Filament_SetShadowStrength :: proc(ctx: ^KineFilamentContext, strength: f32) ---
	Kine_Filament_SetShadowViewQuality :: proc(ctx: ^KineFilamentContext, penumbraScale: f32, penumbraRatioScale: f32, vsmHighPrecision: bool, vsmBleedReduction: f32) ---

	Kine_Filament_SetShadowExtraOptions :: proc(ctx: ^KineFilamentContext, maxPenumbraRatio: f32, maxSearchRadius: f32, vsmAnisotropy: i32, vsmMipmapping: bool, vsmMSAASamples: i32, sunAngularRadius: f32, sunHaloSize: f32, sunHaloFalloff: f32) ---

	Kine_Filament_SetSunShadowOptionsAdvanced :: proc(ctx: ^KineFilamentContext, mapSize: i32, cascades: i32, shadowFar: f32, shadowNearHint: f32, shadowFarHint: f32, stable: bool, lispsm: bool, cascadeLambda: f32, contactShadows: bool, contactSteps: i32, contactDistance: f32, constantBias: f32, normalBias: f32, polygonOffsetConstant: f32, polygonOffsetSlope: f32, bulbRadius: f32, vsmBlur: f32, vsmELVSM: bool) ---


	Kine_Filament_SetSunRays :: proc(ctx: ^KineFilamentContext, enabled: bool, distance: f32, cutOffDistance: f32, maximumOpacity: f32, height: f32, heightFalloff: f32, density: f32, inScatteringStart: f32, inScatteringSize: f32, r: f32, g: f32, b: f32, fogColorFromIbl: bool) -> i32 ---


	Kine_Filament_UpdateTexFromPixels :: proc(ctx: ^KineFilamentContext, tex: ^KineFilamentTex, width: i32, height: i32, rowBytes: i32, pixelsRGBA8: rawptr) -> i32 ---


	Kine_Filament_GetEngine :: proc(ctx: ^KineFilamentContext) -> ^i32 ---


	Kine_Filament_GetScene :: proc(ctx: ^KineFilamentContext) -> ^i32 ---


	Kine_Filament_GetView :: proc(ctx: ^KineFilamentContext) -> ^i32 ---


	Kine_Filament_GetCamera :: proc(ctx: ^KineFilamentContext) -> ^i32 ---


	Kine_Filament_IsOpenGL :: proc(ctx: ^KineFilamentContext) -> bool ---
	Kine_Filament_SetCameraLookAt :: proc(ctx: ^KineFilamentContext, eyeX: f32, eyeY: f32, eyeZ: f32, targetX: f32, targetY: f32, targetZ: f32, upX: f32, upY: f32, upZ: f32) ---


	Kine_Filament_SetCameraPose :: proc(ctx: ^KineFilamentContext, x, y, z, dx, dy, dz, ux, uy, uz: f64) ---


	Kine_Filament_BlitToScreen :: proc(ctx: ^KineFilamentContext, dstX: i32, dstY: i32, dstWidth: i32, dstHeight: i32) -> i32 ---


	Kine_Filament_SetCameraPerspective :: proc(ctx: ^KineFilamentContext, fovYDegrees: f64, aspect: f64, nearPlane: f64, farPlane: f64) ---


	Kine_Filament_SetAdvancedEffect :: proc(ctx: ^KineFilamentContext, effect: i32, enabled: bool, values: ^f32, count: i32) ---


	Kine_Filament_GetAdvancedEffect :: proc(ctx: ^KineFilamentContext, effect: i32, enabled: ^bool, values: ^f32, capacity: i32) -> bool ---


	Kine_Filament_GetReflectionProbeRegion :: proc(ctx: ^KineFilamentContext, center, radius: ^f32) -> bool ---


	Kine_Filament_GetReflectionProbeCaptureCount :: proc(ctx: ^KineFilamentContext) -> u64 ---


	Kine_Filament_SetHalfResolutionLighting :: proc(ctx: ^KineFilamentContext, enabled: bool) ---
	Kine_Filament_SetCloudResolutionScale :: proc(ctx: ^KineFilamentContext, scale: f32) ---
	Kine_Filament_SetCloudShadowOptions :: proc(ctx: ^KineFilamentContext, cast_shadows: bool, intensity: f32, scale: f32, speed: f32, softness: f32, max_distance: f32) ---
	Kine_Filament_SetCloudLook :: proc(ctx: ^KineFilamentContext, billow: f32, brightness: f32, scale: f32, seed: f32) ---


	Kine_Filament_SetClouds :: proc(ctx: ^KineFilamentContext, enabled: bool, cover: f32, density: f32, height: f32, thickness: f32, r: f32, g: f32, b: f32) ---


	Kine_Filament_SetCameraPosition :: proc(ctx: ^KineFilamentContext, x: f32, y: f32, z: f32) ---


	Kine_Filament_SetCameraDirection :: proc(ctx: ^KineFilamentContext, dx: f32, dy: f32, dz: f32) ---


	Kine_Filament_DestroyMesh :: proc(ctx: ^KineFilamentContext, mesh: ^KineFilamentMesh) ---


	Kine_Filament_CreateTex :: proc(ctx: ^KineFilamentContext, tex: ^KineGLTextureInfo) -> i32 ---


	Kine_Filament_CreateTexFromPixels :: proc(ctx: ^KineFilamentContext, width: i32, height: i32, rowBytes: i32, pixelsRGBA8: rawptr) -> ^KineFilamentTex ---


	Kine_Filament_CreatePbrTexFromPixels :: proc(ctx: ^KineFilamentContext, width: i32, height: i32, albedoRowBytes: i32, albedoRGBA8: rawptr, normalWidth: i32, normalHeight: i32, normalRowBytes: i32, normalRGBA8: rawptr, ormWidth: i32, ormHeight: i32, ormRowBytes: i32, ormRGBA8: rawptr, heightWidth: i32, heightHeight: i32, heightRowBytes: i32, heightRGBA8: rawptr, heightScale: f32) -> ^KineFilamentTex ---


	Kine_Filament_GetMeshBoneCount :: proc(mesh: ^KineFilamentMesh) -> i32 ---
	Kine_Filament_GetMeshVertexCount :: proc(mesh: ^KineFilamentMesh) -> u64 ---
	Kine_Filament_GetMeshIndexCount :: proc(mesh: ^KineFilamentMesh) -> u64 ---
	Kine_Filament_GetMeshTriangleCount :: proc(mesh: ^KineFilamentMesh) -> u64 ---
	Kine_Filament_GetMeshCpuGeometryBufferBytes :: proc(mesh: ^KineFilamentMesh) -> u64 ---
	Kine_Filament_GetMeshCpuAnimationBufferBytes :: proc(mesh: ^KineFilamentMesh) -> u64 ---


	Kine_Filament_GetMeshBounds :: proc(mesh: ^KineFilamentMesh, center, halfExtent: ^f32) -> bool ---


	Kine_Filament_SetUseImportedMaterials :: proc(ctx: ^KineFilamentContext, mesh: ^KineFilamentMesh, enabled: bool) ---


	Kine_Filament_GetMeshMaterialCount :: proc(mesh: ^KineFilamentMesh) -> i32 ---


	Kine_Filament_GetMeshMaterialTexture :: proc(mesh: ^KineFilamentMesh, index: i32) -> ^KineFilamentTex ---


	Kine_Filament_GetMeshBoneName :: proc(mesh: ^KineFilamentMesh, boneIndex: i32) -> cstring ---


	Kine_Filament_GetMeshBoneParent :: proc(mesh: ^KineFilamentMesh, boneIndex: i32) -> i32 ---


	Kine_Filament_CopyMeshBoneBindTransform :: proc(mesh: ^KineFilamentMesh, boneIndex: i32, outTransform16: ^f32) -> bool ---

	Kine_Filament_CopyMeshBoneGlobalTransform :: proc(mesh: ^KineFilamentMesh, boneIndex: i32, outTransform16: ^f32) -> bool ---


	Kine_Filament_SetMeshBoneTransforms :: proc(ctx: ^KineFilamentContext, mesh: ^KineFilamentMesh, boneTransforms16: ^f32, boneCount: i32) -> bool ---


	Kine_Filament_SetMeshProceduralLocalPose :: proc(ctx: ^KineFilamentContext, mesh: ^KineFilamentMesh, localTransforms16: ^f32, mask: ^u8, boneCount: i32) -> bool ---
	Kine_Filament_ClearMeshProceduralPose :: proc(ctx: ^KineFilamentContext, mesh: ^KineFilamentMesh) -> bool ---

	Kine_Filament_GetMeshAnimationCount :: proc(mesh: ^KineFilamentMesh) -> i32 ---


	Kine_Filament_GetMeshAnimationName :: proc(mesh: ^KineFilamentMesh, animationIndex: i32) -> cstring ---


	Kine_Filament_GetMeshAnimationDuration :: proc(mesh: ^KineFilamentMesh, animationIndex: i32) -> f32 ---


	Kine_Filament_ApplyMeshAnimation :: proc(ctx: ^KineFilamentContext, mesh: ^KineFilamentMesh, animationIndex: i32, timeSeconds: f32, loop: bool) -> bool ---

	Kine_Filament_AnimatorCreate :: proc(ctx: ^KineFilamentContext, mesh: ^KineFilamentMesh) -> ^KineFilamentAnimator ---
	Kine_Filament_AnimatorDestroy :: proc(animator: ^KineFilamentAnimator) ---
	Kine_Filament_AnimatorLoadAnimation :: proc(animator: ^KineFilamentAnimator, animationIndex: i32) -> ^KineFilamentAnimationTrack ---
	Kine_Filament_AnimatorGetTrackCount :: proc(animator: ^KineFilamentAnimator) -> i32 ---
	Kine_Filament_AnimatorGetTrack :: proc(animator: ^KineFilamentAnimator, trackIndex: i32) -> ^KineFilamentAnimationTrack ---
	Kine_Filament_AnimatorStep :: proc(animator: ^KineFilamentAnimator, dt: f32) -> bool ---
	Kine_Filament_StepAnimations :: proc(ctx: ^KineFilamentContext, dt: f32) ---
	Kine_Filament_SetAnimationAutoStep :: proc(ctx: ^KineFilamentContext, enabled: bool) ---

	Kine_Filament_MeshCreateAnimation :: proc(mesh: ^KineFilamentMesh, name: cstring, duration: f32) -> i32 ---
	Kine_Filament_MeshImportAnimations :: proc(target, source: ^KineFilamentMesh) -> i32 ---
	Kine_Filament_MeshAddAnimationPose :: proc(mesh: ^KineFilamentMesh, index: i32, boneName: cstring, time: f32, cf: ^f32, weight: f32) -> bool ---
	Kine_Filament_MeshAddAnimationEvent :: proc(mesh: ^KineFilamentMesh, index: i32, time: f32, name: cstring, parameter: cstring, marker: bool) -> bool ---
	Kine_Filament_MeshGetKeyframeTime :: proc(mesh: ^KineFilamentMesh, index: i32, name: cstring) -> f32 ---
	Kine_Filament_AnimationTrackPopEvent :: proc(track: ^KineFilamentAnimationTrack, event: ^KineAnimationEvent) -> bool ---
	Kine_Filament_AnimationTrackDestroy :: proc(track: ^KineFilamentAnimationTrack) ---
	Kine_Filament_AnimationTrackPlay :: proc(track: ^KineFilamentAnimationTrack, fadeTime, weight, speed: f32) -> bool ---
	Kine_Filament_AnimationTrackStop :: proc(track: ^KineFilamentAnimationTrack, fadeTime: f32) -> bool ---
	Kine_Filament_AnimationTrackAdjustWeight :: proc(track: ^KineFilamentAnimationTrack, weight, fadeTime: f32) -> bool ---
	Kine_Filament_AnimationTrackAdjustSpeed :: proc(track: ^KineFilamentAnimationTrack, speed: f32) -> bool ---
	Kine_Filament_AnimationTrackSetTimePosition :: proc(track: ^KineFilamentAnimationTrack, timeSeconds: f32) -> bool ---
	Kine_Filament_AnimationTrackSetLooped :: proc(track: ^KineFilamentAnimationTrack, looped: bool) -> bool ---
	Kine_Filament_AnimationTrackSetPriority :: proc(track: ^KineFilamentAnimationTrack, priority: i32) -> bool ---
	Kine_Filament_AnimationTrackGetState :: proc(track: ^KineFilamentAnimationTrack, outState: ^KineAnimationTrackState) -> bool ---
	Kine_Filament_AnimationTrackConsumeEvents :: proc(track: ^KineFilamentAnimationTrack, outEvents: ^KineAnimationTrackEvents) -> bool ---


	Kine_Filament_CreateGizmo :: proc(ctx: ^KineFilamentContext, gizmoType: i32) -> ^KineFilamentGizmo ---


	Kine_Filament_GetMeshDataVertexCount :: proc(meshData: ^KineFilamentMeshData) -> i32 ---


	Kine_Filament_GetMeshDataIndexCount :: proc(meshData: ^KineFilamentMeshData) -> i32 ---


	Kine_Filament_CopyMeshDataPositions :: proc(meshData: ^KineFilamentMeshData, outPositions: ^f32, positionFloatCapacity: i32) -> i32 ---


	Kine_Filament_CopyMeshDataVertices :: proc(meshData: ^KineFilamentMeshData, outVertices: ^f32, floatCapacity: i32) -> bool ---


	Kine_Filament_CopyMeshDataIndices :: proc(meshData: ^KineFilamentMeshData, outIndices: ^u32, indexCapacity: i32) -> i32 ---


	Kine_Filament_DestroyMeshData :: proc(meshData: ^KineFilamentMeshData) ---


	Kine_Filament_DebugPrintPixel :: proc(ctx: ^KineFilamentContext) -> i32 ---


	Kine_Filament_DestroyGizmo :: proc(ctx: ^KineFilamentContext, gizmo: ^KineFilamentGizmo) ---


	Kine_Filament_DestroyTex :: proc(ctx: ^KineFilamentContext, tex: ^KineFilamentTex) ---


	Kine_Filament_UpdateCustomMesh :: proc(ctx: ^KineFilamentContext, mesh: ^KineFilamentMesh, vertexData: ^f32, vertexCount: i32) -> bool ---


	Kine_Filament_DrawMeshEx :: proc(ctx: ^KineFilamentContext, mesh: ^KineFilamentMesh, materialKind: i32, r: f32, g: f32, b: f32, param1: f32, param2: f32, param3: f32, transmission: f32, mat4: ^f32, castShadows: bool, receiveShadows: bool, culling: bool, tex: ^KineFilamentTex) -> i32 ---


	Kine_Filament_DrawMeshList :: proc(ctx: ^KineFilamentContext, items: ^KineFilamentDrawItem, itemCount: u32) ---


	Kine_Filament_DrawMeshListVersioned :: proc(ctx: ^KineFilamentContext, items: ^KineFilamentDrawItem, itemCount: u32, streamId: u64, version: u64) ---


	Kine_Filament_DestroyInstanceBatch :: proc(batch: ^KineFilamentInstanceBatch) -> i32 ---


	Kine_Filament_UpdateInstanceTransforms :: proc(batch: ^KineFilamentInstanceBatch, indices: ^u32, transforms: ^f32, dirtyCount: u32) -> i32 ---


	Kine_Filament_DrawParticles :: proc(ctx: ^KineFilamentContext, texture: ^KineFilamentTex, items: ^KineFilamentParticleItem, itemCount: u32, uvScaleX: f32, uvScaleY: f32, uvOffsetX: f32, uvOffsetY: f32, castShadows: bool, culling: bool) ---

	Kine_Filament_DrawParticleEffects :: proc(ctx: ^KineFilamentContext, baseTexture, detailTexture, warpTexture: ^KineFilamentTex, items: ^KineFilamentParticleFxItem, itemCount: u32) ---
	Kine_Filament_DrawStyledParticles :: proc(ctx: ^KineFilamentContext, style: ^KineFilamentParticleStyle, items: ^KineFilamentParticleFxItem, itemCount: u32) ---
	Kine_Filament_DrawDistortion :: proc(ctx: ^KineFilamentContext, mesh: ^KineFilamentMesh, transform: ^f32, worldPosition: ^f64, tint: ^f32, opacity, strength, noiseScale, speed, edgeFade: f32, rounded: bool) ---
	Kine_Filament_SetMirrors :: proc(ctx: ^KineFilamentContext, items: ^KineFilamentMirrorItem, count: u32) ---
	Kine_Filament_GetActiveMirrorCount :: proc(ctx: ^KineFilamentContext) -> u32 ---


	Kine_Filament_DrawMeshOutline :: proc(ctx: ^KineFilamentContext, mesh: ^KineFilamentMesh, r: f32, g: f32, b: f32, thickness: f32, mat4: ^f32) -> i32 ---


	Kine_Filament_DrawGizmo :: proc(ctx: ^KineFilamentContext, gizmo: ^KineFilamentGizmo, mat4: ^f64, hoveredAxis: i32, selectedAxis: i32) ---


	Kine_Filament_PickGizmo :: proc(ctx: ^KineFilamentContext, gizmo: ^KineFilamentGizmo, mat4: ^f64, screenX: f32, screenY: f32) -> i32 ---


	Kine_Filament_GetGizmoDragDelta :: proc(ctx: ^KineFilamentContext, gizmo: ^KineFilamentGizmo, mat4: ^f64, axis: i32, startX: f32, startY: f32, currentX: f32, currentY: f32) -> f32 ---


	Kine_Filament_DrawGizmoLine :: proc(ctx: ^KineFilamentContext, ax: f64, ay: f64, az: f64, bx: f64, by: f64, bz: f64, r: f32, g: f32, b: f32, thickness: f32) ---


	Kine_Filament_DrawGizmoLines :: proc(ctx: ^KineFilamentContext, points: ^f64, segmentCount: u32, r: f32, g: f32, b: f32, thickness: f32) ---


	Kine_Filament_DrawGizmoCube :: proc(ctx: ^KineFilamentContext, mat4: ^f64, r: f32, g: f32, b: f32, wire: bool, thickness: f32) ---


	Kine_Filament_DrawGizmoSphere :: proc(ctx: ^KineFilamentContext, cx: f64, cy: f64, cz: f64, radius: f32, r: f32, g: f32, b: f32, wire: bool, thickness: f32, segments: i32) ---


	Kine_Filament_DrawGizmoCylinder :: proc(ctx: ^KineFilamentContext, mat4: ^f64, r: f32, g: f32, b: f32, wire: bool, thickness: f32, segments: i32) ---


	Kine_Filament_DrawGizmoMesh :: proc(ctx: ^KineFilamentContext, mesh: ^KineFilamentMesh, mat4: ^f64, r: f32, g: f32, b: f32) ---


	Kine_Filament_DrawGizmoWireMesh :: proc(ctx: ^KineFilamentContext, mesh: ^KineFilamentMesh, mat4: ^f64, r: f32, g: f32, b: f32, thickness: f32, featureAngleDeg: f32) ---


	Kine_Filament_GetGizmoPlaneDragDelta :: proc(ctx: ^KineFilamentContext, gizmo: ^KineFilamentGizmo, mat4: ^f64, axis: i32, startX: f32, startY: f32, currentX: f32, currentY: f32, outFirst: ^f32, outSecond: ^f32) -> i32 ---


	Kine_Filament_CreateCustomMesh :: proc(ctx: ^KineFilamentContext, vertexData: ^f32, vertexCount: i32, indices: ^u16, indexCount: i32) -> ^KineFilamentMesh ---


	Kine_Filament_CreateCustomMesh32 :: proc(ctx: ^KineFilamentContext, vertexData: ^f32, vertexCount: i32, indices: ^u32, indexCount: i32) -> ^KineFilamentMesh ---


	Kine_Filament_CreateCustomMeshEx :: proc(ctx: ^KineFilamentContext, vertexData: ^f32, colorData: ^f32, vertexCount: i32, indices: ^u16, indexCount: i32) -> ^KineFilamentMesh ---


	Kine_Filament_CreateCustomMeshEx32 :: proc(ctx: ^KineFilamentContext, vertexData: ^f32, colorData: ^f32, vertexCount: i32, indices: ^u32, indexCount: i32) -> ^KineFilamentMesh ---


	Kine_Filament_CreateTerrainMesh :: proc(ctx: ^KineFilamentContext, vertexData: ^f32, materialWeights: ^f32, vertexCount: i32, indices: ^u16, indexCount: i32, detailed: bool) -> ^KineFilamentMesh ---

	Kine_Filament_UploadTerrainField :: proc(ctx: ^KineFilamentContext, mesh: ^KineFilamentMesh, samples: ^f32, layerSamples: ^f32, sampleSize, sampleOrigin, boundsMin, boundsMax: ^i32, voxelSize, isoLevel: f32) -> bool ---

	Kine_Filament_CreateTerrainTextureSet :: proc(ctx: ^KineFilamentContext, layers: [^]^KineFilamentTex, count: i32) -> ^KineFilamentTex ---
	Kine_Filament_CreateTerrainDetailSet :: proc(ctx: ^KineFilamentContext, size, layers: i32, albedoHeight, surface: rawptr, macroWidth, macroHeight: i32, macro: rawptr, rect: [^]f32, strata, ripples: f32) -> ^KineFilamentTex ---


	Kine_Filament_ReadPixels :: proc(ctx: ^KineFilamentContext, outPixels: rawptr) -> i32 ---
	Kine_Filament_SceneCapture_Request :: proc(ctx: ^KineFilamentContext) -> bool ---
	Kine_Filament_SceneCapture_Info :: proc(ctx: ^KineFilamentContext, width, height: ^i32, serial: ^u64) -> bool ---
	Kine_Filament_SceneCapture_Copy :: proc(ctx: ^KineFilamentContext, output: rawptr, capacity: u64) -> bool ---


	Kine_Filament_GetWidth :: proc(ctx: ^KineFilamentContext) -> i32 ---


	Kine_Filament_GetHeight :: proc(ctx: ^KineFilamentContext) -> i32 ---


	Kine_Filament_GetSkyboxRevision :: proc(ctx: ^KineFilamentContext) -> u64 ---
	Kine_Filament_SetSkyAtmosphere :: proc(ctx: ^KineFilamentContext, sunDirX: f32, sunDirY: f32, sunDirZ: f32, skyR: f32, skyG: f32, skyB: f32, horizonR: f32, horizonG: f32, horizonB: f32, groundR: f32, groundG: f32, groundB: f32, sunIntensity: f32) ---


	Kine_Filament_CreateSkyboxPixels :: proc(ctx: ^KineFilamentContext, size: i32, rgba: [^]u8, showSun: bool) -> i32 ---
	Kine_Filament_CreateSkyboxCubemap :: proc(ctx: ^KineFilamentContext, texPosX: ^KineGLTextureInfo, texNegX: ^KineGLTextureInfo, texPosY: ^KineGLTextureInfo, texNegY: ^KineGLTextureInfo, texPosZ: ^KineGLTextureInfo, texNegZ: ^KineGLTextureInfo) -> i32 ---


	Kine_Filament_SetSun :: proc(ctx: ^KineFilamentContext, sunDirX: f32, sunDirY: f32, sunDirZ: f32, sunIntensity: f32) ---
	Kine_Filament_SetSunColor :: proc(ctx: ^KineFilamentContext, r: f32, g: f32, b: f32) ---
	Kine_Filament_SetReflectionProbe :: proc(ctx: ^KineFilamentContext, id: i32, desc: ^KineReflectionProbeDesc) -> i32 ---
	Kine_Filament_RemoveReflectionProbe :: proc(ctx: ^KineFilamentContext, id: i32) ---
	Kine_Filament_GetActiveReflectionProbe :: proc(ctx: ^KineFilamentContext) -> i32 ---
	Kine_Filament_GetReflectionProbeCaptures :: proc(ctx: ^KineFilamentContext, id: i32) -> u64 ---
	Kine_Filament_SetAreaLight :: proc(ctx: ^KineFilamentContext, id: i32, desc: ^KineAreaLightDesc) -> i32 ---
	Kine_Filament_RemoveAreaLight :: proc(ctx: ^KineFilamentContext, id: i32) ---
	Kine_Filament_GetActiveAreaLightCount :: proc(ctx: ^KineFilamentContext) -> i32 ---


	Kine_Filament_CreateLight :: proc(ctx: ^KineFilamentContext, px: f64, py: f64, pz: f64, cr: f32, cg: f32, cb: f32, intensity: f32, falloff: f32) -> i32 ---


	Kine_Filament_CreateLightEx :: proc(ctx: ^KineFilamentContext, lightType: i32, px: f64, py: f64, pz: f64, dx: f32, dy: f32, dz: f32, cr: f32, cg: f32, cb: f32, intensity: f32, falloff: f32, innerConeRadians: f32, outerConeRadians: f32, castShadows: bool, enabled: bool) -> i32 ---


	Kine_Filament_SetColorLight :: proc(ctx: ^KineFilamentContext, light: i32, r: f32, g: f32, b: f32) ---


	Kine_Filament_SetIntensityLight :: proc(ctx: ^KineFilamentContext, light: i32, intensity: f32) ---


	Kine_Filament_SetFalloffLight :: proc(ctx: ^KineFilamentContext, light: i32, falloff: f32) ---


	Kine_Filament_SetPositionLight :: proc(ctx: ^KineFilamentContext, light: i32, x: f64, y: f64, z: f64) ---


	Kine_Filament_SetDirectionLight :: proc(ctx: ^KineFilamentContext, light: i32, x: f32, y: f32, z: f32) ---


	Kine_Filament_SetConeLight :: proc(ctx: ^KineFilamentContext, light: i32, innerRadians: f32, outerRadians: f32) ---


	Kine_Filament_SetShadowLight :: proc(ctx: ^KineFilamentContext, light: i32, castShadows: bool) ---


	Kine_Filament_SetEnabledLight :: proc(ctx: ^KineFilamentContext, light: i32, enabled: bool) ---


	Kine_Filament_RemoveLight :: proc(ctx: ^KineFilamentContext, light: i32) ---


	Kine_Filament_CreateDecal :: proc(ctx: ^KineFilamentContext, width: f32, height: f32, texture: ^KineFilamentTex, offsetStudsU: f32, offsetStudsV: f32, studsPerTileU: f32, studsPerTileV: f32, culling: bool, castShadows: bool, receiveShadows: bool) -> i32 ---


	Kine_Filament_CreateMeshDecal :: proc(ctx: ^KineFilamentContext, mesh: ^KineFilamentMesh, texture: ^KineFilamentTex) -> i32 ---


	Kine_Filament_EditMeshDecal :: proc(ctx: ^KineFilamentContext, decal: i32, mesh: ^KineFilamentMesh, culling: bool, castShadows: bool, receiveShadows: bool) -> bool ---


	Kine_Filament_SetMeshDoubleSided :: proc(mesh: ^KineFilamentMesh) ---


	Kine_Filament_SetDecalTiling :: proc(ctx: ^KineFilamentContext, decal: i32, width: f32, height: f32, offsetStudsU: f32, offsetStudsV: f32, studsPerTileU: f32, studsPerTileV: f32) -> i32 ---


	Kine_Filament_RemoveDecal :: proc(ctx: ^KineFilamentContext, decal: i32) ---


	Kine_Filament_SetDecalTransform :: proc(ctx: ^KineFilamentContext, decal: i32, mat4: ^f64) -> i32 ---


	Kine_Filament_EditDecal :: proc(ctx: ^KineFilamentContext, decal: i32, width: f32, height: f32, culling: bool, castShadows: bool, receiveShadows: bool) -> i32 ---


}


KineFilamentViewport :: struct {}


KineViewportSettings :: struct {
	camera:                              [16]f32,
	ambient, lightColor, lightDirection: [3]f32,
	fieldOfView:                         f32,
	width, height:                       i32,
	shadows, postProcessing:             i32,
	effectMask:                          u32,
	bloom:                               [5]f32,
	ao:                                  [7]f32,
	dof:                                 [6]f32,
	color:                               [7]f32,
	vignette:                            [8]f32,
	reflections:                         [5]f32,
	antialiasing:                        [4]f32,
	dithering, quality:                  i32,
	useWorldSkybox:                      i32,
}


@(default_calling_convention = "c")


foreign kine_filament {


	Kine_Filament_Viewport_Create :: proc(ctx: ^KineFilamentContext) -> ^KineFilamentViewport ---


	Kine_Filament_Viewport_Destroy :: proc(viewport: ^KineFilamentViewport) ---


	Kine_Filament_Viewport_Begin :: proc(ctx: ^KineFilamentContext) ---


	Kine_Filament_Viewport_IsValid :: proc(viewport: ^KineFilamentViewport, ctx: ^KineFilamentContext) -> bool ---


	Kine_Filament_Viewport_Touch :: proc(viewport: ^KineFilamentViewport) ---
	Kine_Filament_Viewport_HasWorldSkybox :: proc(viewport: ^KineFilamentViewport) -> bool ---


	Kine_Filament_Viewport_Update :: proc(viewport: ^KineFilamentViewport, settings: ^KineViewportSettings, items: ^KineFilamentDrawItem, count: u32, version: u64) -> bool ---


	Kine_Filament_Viewport_Draw :: proc(viewport: ^KineFilamentViewport, surface: ^KineSkiaSurface, x, y, width, height, r, g, b, opacity: f32) ---


	Kine_Filament_Viewport_HasWork :: proc(ctx: ^KineFilamentContext) -> bool ---


	Kine_Filament_Viewport_RenderFrame :: proc(ctx: ^KineFilamentContext, dt: f32, renderWorld: bool) ---

	Kine_Filament_Viewport_RenderFrameWithCpuWork :: proc(ctx: ^KineFilamentContext, dt: f32, renderWorld: bool, work: proc "c" (user: rawptr), user: rawptr) ---


	Kine_Filament_SetFrameProfileCallback :: proc(ctx: ^KineFilamentContext, callback: proc "c" (user: rawptr, phase: cstring, begin: bool), user: rawptr) ---
	Kine_Filament_GetLatestGpuFrameTime :: proc(ctx: ^KineFilamentContext, frameId: ^u32, durationNs: ^u64) -> bool ---
	Kine_Filament_GetPassStats :: proc(ctx: ^KineFilamentContext, out: ^KineFilamentPassStats) ---
	Kine_Filament_GetBatchStats :: proc(ctx: ^KineFilamentContext, out: ^KineFilamentBatchStats) ---


	Kine_Filament_Viewport_Primitive :: proc(ctx: ^KineFilamentContext, shape: i32) -> ^KineFilamentMesh ---


	Kine_Filament_Viewport_Mesh :: proc(ctx: ^KineFilamentContext, key: u64, data: rawptr, size: uintptr, hint: cstring) -> ^KineFilamentMesh ---


	Kine_Filament_Viewport_PersistentReuses :: proc(ctx: ^KineFilamentContext) -> u64 ---
	Kine_Filament_Viewport_ReusedRenders :: proc(ctx: ^KineFilamentContext) -> u64 ---
	Kine_Filament_Viewport_Stats :: proc(ctx: ^KineFilamentContext, handles, pages: ^u32, renders: ^u64) ---


}


foreign kine_filament {


	Kine_Filament_LoadMeshDataFromMemoryIndexed :: proc "c" (data: rawptr, data_size: uintptr, format_hint: cstring, mesh_index: u32) -> ^KineFilamentMeshData ---


}
