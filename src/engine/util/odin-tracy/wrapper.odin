#+build !js
package tracy

import "core:c"

TRACY_ENABLE :: #config(TRACY_ENABLE, false)
TRACY_CALLSTACK :: #config(TRACY_CALLSTACK, 0)

SourceLocationData :: ___tracy_source_location_data
ZoneCtx :: ___tracy_c_zone_context
LockCtx :: __tracy_lockable_context_data
SharedLockCtx :: __tracy_shared_lockable_context_data

// Zone markup

// NOTE: These automatically calls ZoneEnd() at end of scope.
@(deferred_out = ZoneEnd)
Zone :: #force_inline proc(
	active := true,
	depth: i32 = TRACY_CALLSTACK,
	loc := #caller_location,
) -> (
	ctx: ZoneCtx,
) {when TRACY_ENABLE {ctx = ZoneBegin(active, depth, "", 0, loc)}; return}
@(deferred_out = ZoneEnd)
ZoneN :: #force_inline proc(
	name: string,
	active := true,
	depth: i32 = TRACY_CALLSTACK,
	loc := #caller_location,
) -> (
	ctx: ZoneCtx,
) {when TRACY_ENABLE {ctx = ZoneBegin(active, depth, name, 0, loc)}; return}
@(deferred_out = ZoneEnd)
ZoneC :: #force_inline proc(
	color: u32,
	active := true,
	depth: i32 = TRACY_CALLSTACK,
	loc := #caller_location,
) -> (
	ctx: ZoneCtx,
) {when TRACY_ENABLE {ctx = ZoneBegin(active, depth, "", color, loc)}; return}
@(deferred_out = ZoneEnd)
ZoneNC :: #force_inline proc(
	name: string,
	color: u32,
	active := true,
	depth: i32 = TRACY_CALLSTACK,
	loc := #caller_location,
) -> (
	ctx: ZoneCtx,
) {when TRACY_ENABLE {ctx = ZoneBegin(active, depth, name, color, loc)}; return}

ZoneText :: #force_inline proc(ctx: ZoneCtx, text: string) {when TRACY_ENABLE {___tracy_emit_zone_text(
		ctx,
		_sl(text),
	)}}
ZoneName :: #force_inline proc(ctx: ZoneCtx, name: string) {when TRACY_ENABLE {___tracy_emit_zone_name(
		ctx,
		_sl(name),
	)}}
ZoneColor :: #force_inline proc(ctx: ZoneCtx, color: u32) {when TRACY_ENABLE {___tracy_emit_zone_color(ctx, color)}}
ZoneValue :: #force_inline proc(ctx: ZoneCtx, value: u64) {when TRACY_ENABLE {___tracy_emit_zone_value(ctx, value)}}

// NOTE: scoped Zone*() procs also exists, no need of calling this directly.
ZoneBegin :: proc(
	active: bool,
	depth: i32,
	name: string = "",
	color: u32 = 0,
	loc := #caller_location,
) -> (
	ctx: ZoneCtx,
) {
	when TRACY_ENABLE {
		/* From manual, page 61:
		     The variable representing an allocated source location is of an opaque type.
		     After it is passed to one of the zone begin functions, its value cannot be
		     reused (the variable is consumed). You must allocate a new source location for
		     each zone begin event, even if the location data would be the same as in the
		     previous instance.
		*/
		id := ___tracy_alloc_srcloc_name(
			u32(loc.line),
			_sl(loc.file_path),
			_sl(loc.procedure),
			_sl(name),
			color,
		)
		ctx = ___tracy_emit_zone_begin_alloc_callstack(id, depth, b32(active))
	}
	return
}

// NOTE: scoped Zone*() procs also exists, no need of calling this directly.
ZoneEnd :: #force_inline proc(ctx: ZoneCtx) {
	when TRACY_ENABLE {
		___tracy_emit_zone_end(ctx)
	}
}

// Memory profiling
// (See allocator.odin for an implementation of an Odin custom allocator using memory profiling.)
Alloc :: #force_inline proc(
	ptr: rawptr,
	size: c.size_t,
	depth: i32 = TRACY_CALLSTACK,
) {when TRACY_ENABLE {___tracy_emit_memory_alloc_callstack(ptr, size, depth)}}
Free :: #force_inline proc(
	ptr: rawptr,
	depth: i32 = TRACY_CALLSTACK,
) {when TRACY_ENABLE {___tracy_emit_memory_free_callstack(ptr, depth)}}
MemoryDiscard :: #force_inline proc(name: cstring) {when TRACY_ENABLE {___tracy_emit_memory_discard(name)}}
AllocN :: #force_inline proc(
	ptr: rawptr,
	size: c.size_t,
	name: cstring,
	depth: i32 = TRACY_CALLSTACK,
) {when TRACY_ENABLE {___tracy_emit_memory_alloc_callstack_named(ptr, size, depth, name)}}
FreeN :: #force_inline proc(
	ptr: rawptr,
	name: cstring,
	depth: i32 = TRACY_CALLSTACK,
) {when TRACY_ENABLE {___tracy_emit_memory_free_callstack_named(ptr, depth, name)}}

// Frame markup
FrameMark :: #force_inline proc(name: cstring = nil) {when TRACY_ENABLE {___tracy_emit_frame_mark(name)}}
FrameMarkStart :: #force_inline proc(name: cstring) {when TRACY_ENABLE {___tracy_emit_frame_mark_start(name)}}
FrameMarkEnd :: #force_inline proc(name: cstring) {when TRACY_ENABLE {___tracy_emit_frame_mark_end(name)}}
FrameImage :: #force_inline proc(
	image: rawptr,
	w, h: u16,
	offset: u8,
	flip: b32,
) {when TRACY_ENABLE {___tracy_emit_frame_image(image, w, h, offset, flip)}}

// Plots
Plot :: #force_inline proc(name: cstring, value: f64) {when TRACY_ENABLE {___tracy_emit_plot(name, value)}}
PlotF :: #force_inline proc(name: cstring, value: f32) {when TRACY_ENABLE {___tracy_emit_plot_float(name, value)}}
PlotI :: #force_inline proc(name: cstring, value: i64) {when TRACY_ENABLE {___tracy_emit_plot_int(name, value)}}
PlotConfig :: #force_inline proc(
	name: cstring,
	type: TracyPlotFormatEnum,
	step, fill: b32,
	color: u32,
) {when TRACY_ENABLE {___tracy_emit_plot_config(name, type, step, fill, color)}}
AppInfo :: #force_inline proc(name: string) {when TRACY_ENABLE {___tracy_emit_message_appinfo(_sl(name))}}

// Messages
MessageS :: #force_inline proc(
	txt: string,
	depth: i32 = TRACY_CALLSTACK,
) {when TRACY_ENABLE {___tracy_emit_logString(.Info, 0, depth, _ls(txt))}}
MessageCS :: #force_inline proc(
	txt: string,
	color: u32 = 0,
	depth: i32 = TRACY_CALLSTACK,
) {when TRACY_ENABLE {___tracy_emit_logString(.Info, i32(color), depth, _ls(txt))}}

SetThreadName :: #force_inline proc(name: cstring) {when TRACY_ENABLE {___tracy_set_thread_name(name)}}

// Connection status
IsConnected :: #force_inline proc() -> bool {return(
		cast(bool)___tracy_connected() when TRACY_ENABLE else false \
	)}

// Fibers
when TRACY_FIBERS {
	FiberEnter :: #force_inline proc(name: cstring) {when TRACY_ENABLE {___tracy_fiber_enter(name)}}
	FiberLeave :: #force_inline proc() {when TRACY_ENABLE {___tracy_fiber_leave()}}
}

// These are also available but no higher level wrapper provided at this time.
/*
	___tracy_emit_gpu_zone_begin
	___tracy_emit_gpu_zone_begin_callstack
	___tracy_emit_gpu_zone_begin_alloc
	___tracy_emit_gpu_zone_begin_alloc_callstack
	___tracy_emit_gpu_zone_end
	___tracy_emit_gpu_time
	___tracy_emit_gpu_new_context
	___tracy_emit_gpu_context_name
	___tracy_emit_gpu_calibration
	___tracy_emit_gpu_time_sync

	___tracy_emit_gpu_zone_begin_serial
	___tracy_emit_gpu_zone_begin_callstack_serial
	___tracy_emit_gpu_zone_begin_alloc_serial
	___tracy_emit_gpu_zone_begin_alloc_callstack_serial
	___tracy_emit_gpu_zone_end_serial
	___tracy_emit_gpu_time_serial
	___tracy_emit_gpu_new_context_serial
	___tracy_emit_gpu_context_name_serial
	___tracy_emit_gpu_calibration_serial
	___tracy_emit_gpu_time_sync_serial

	___tracy_announce_lockable_ctx
	___tracy_terminate_lockable_ctx
	___tracy_before_lock_lockable_ctx
	___tracy_after_lock_lockable_ctx
	___tracy_after_unlock_lockable_ctx
	___tracy_after_try_lock_lockable_ctx
	___tracy_mark_lockable_ctx
	___tracy_custom_name_lockable_ctx

	___tracy_announce_shared_lockable_ctx
	___tracy_terminate_shared_lockable_ctx
	___tracy_before_lock_shared_lockable_ctx
	___tracy_after_lock_shared_lockable_ctx
	___tracy_after_unlock_shared_lockable_ctx
	___tracy_after_try_lock_shared_lockable_ctx
	___tracy_before_lock_shared_shared_lockable_ctx
	___tracy_after_lock_shared_shared_lockable_ctx
	___tracy_after_unlock_shared_shared_lockable_ctx
	___tracy_after_try_lock_shared_shared_lockable_ctx
	___tracy_mark_shared_lockable_ctx
	___tracy_custom_name_shared_lockable_ctx
*/

// Helper for passing cstring+length to Tracy functions.
@(private = "file")
_sl :: proc(s: string) -> (cstring, c.size_t) {return cstring(raw_data(s)), c.size_t(len(s))}

// Helper for passing length+cstring to Tracy functions.
@(private = "file")
_ls :: proc(s: string) -> (c.size_t, cstring) {return c.size_t(len(s)), cstring(raw_data(s))}
