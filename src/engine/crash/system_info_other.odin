#+build !linux
#+build !darwin
#+build !windows
package crash

system_info :: proc(allocator := context.allocator) -> (info: System_Info) {return}
