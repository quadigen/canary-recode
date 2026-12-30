#+build !js
package native_api

import classes "../classes"
import "core:fmt"
import "core:sync"
import "core:thread"
import "core:time"

LANGUAGE_WATCH_LIMIT_SECONDS :: #config(KINEMIUM_LANGUAGE_WATCH_SECONDS, 10)

Language_Watch :: struct {
	worker:  ^thread.Thread,
	quit:    sync.Sema,
	started: i64,
	lock:    sync.Mutex,
	label:   string,
}

language_watch_start :: proc(ctx: ^Context) {
	watch := &ctx.languages.watch
	if watch.worker != nil {return}
	watch.worker = thread.create_and_start_with_data(watch, language_watch_run)
}

language_watch_stop :: proc(ctx: ^Context) {
	watch := &ctx.languages.watch
	if watch.worker == nil {return}
	sync.sema_post(&watch.quit)
	thread.join(watch.worker)
	thread.destroy(watch.worker)
	watch.worker = nil
	delete(watch.label)
	watch.label = ""
}

@(private)
language_watch_run :: proc(data: rawptr) {
	watch := cast(^Language_Watch)data
	reported: i64
	for !sync.sema_wait_with_timeout(&watch.quit, time.Second) {
		started := sync.atomic_load(&watch.started)
		if started == 0 || started == reported {continue}
		elapsed := time.tick_since(transmute(time.Tick)started)
		if elapsed < LANGUAGE_WATCH_LIMIT_SECONDS * time.Second {continue}
		reported = started
		sync.lock(&watch.lock)
		fmt.eprintfln(
			"[Script] %s has been running for more than %d seconds without waiting, so the game is stuck",
			watch.label,
			LANGUAGE_WATCH_LIMIT_SECONDS,
		)
		sync.unlock(&watch.lock)
	}
}

language_watch_begin :: proc(ctx: ^Context, script: u64) {
	watch := &ctx.languages.watch
	label := ""
	if found := ctx.languages.scripts[script]; found != nil {
		label = classes.Get_Full_Name(found.object)
	} else if ctx.languages.current_owner != nil {
		label = string(ctx.languages.current_owner)
	}
	if label != watch.label {
		sync.lock(&watch.lock)
		delete(watch.label)
		watch.label = fmt.aprint(label)
		sync.unlock(&watch.lock)
	}
	sync.atomic_store(&watch.started, transmute(i64)time.tick_now())
}

language_watch_end :: proc(ctx: ^Context) {
	sync.atomic_store(&ctx.languages.watch.started, 0)
}
