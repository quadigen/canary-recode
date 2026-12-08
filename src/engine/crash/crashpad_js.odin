#+build js
package crash


SUPPORTED :: false

run_watchdog :: proc(args: []string) -> int {return 1}
install :: proc(options: Install_Options) -> bool {return false}
set_annotation :: proc(key, value: string) {}
set_gpu :: proc(name, vendor, api: string) {}
is_installed :: proc() -> bool {return false}
