package renderer

import kineffi "../bindings"

GPU_BUSY_FRACTION :: 0.9

frame_pressure_seconds :: proc(
	compositor: ^kineffi.KineVulkanCompositor,
	refresh_rate: f32,
	waited_ns: u64,
) -> f32 {
	id, gpu_ns: u64
	_ = kineffi.Kine_VulkanCompositor_GetLatestQueueTiming(compositor, &id, &gpu_ns)
	return gpu_pressure_seconds(gpu_ns, refresh_rate, waited_ns)
}

gpu_pressure_seconds :: proc(gpu_ns: u64, refresh_rate: f32, waited_ns: u64) -> f32 {
	waited := f32(waited_ns) / 1_000_000_000
	gpu := f32(gpu_ns) / 1_000_000_000
	return max(waited, gpu) if gpu * refresh_rate > GPU_BUSY_FRACTION else waited
}
