#+build js
package native_api

Language_Watch :: struct {}

language_watch_start :: proc(ctx: ^Context) {}
language_watch_stop :: proc(ctx: ^Context) {}
language_watch_begin :: proc(ctx: ^Context, script: u64) {}
language_watch_end :: proc(ctx: ^Context) {}
