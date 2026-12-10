#+build windows
package crash

import "core:os"
import win32 "core:sys/windows"

redirect_odin_stderr :: proc() {
	handle := win32.GetStdHandle(win32.STD_ERROR_HANDLE)
	if handle == nil || handle == win32.INVALID_HANDLE_VALUE {return}
	if file := os.new_file(uintptr(handle), "<stderr>"); file != nil {os.stderr = file}
}
