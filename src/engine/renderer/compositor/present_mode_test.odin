#+build !js
package compositor

import "core:testing"
import vk "vendor:vulkan"

@(test)
performance_present_mode_avoids_composited_immediate_on_windows :: proc(t: ^testing.T) {
	all := []vk.PresentModeKHR{.FIFO, .IMMEDIATE, .MAILBOX}
	when ODIN_OS == .Windows {
		testing.expect_value(t, select_present_mode(.Performance, all), vk.PresentModeKHR.MAILBOX)
	} else {
		testing.expect_value(t, select_present_mode(.Performance, all), vk.PresentModeKHR.IMMEDIATE)
	}
	testing.expect_value(
		t,
		select_present_mode(.Performance, []vk.PresentModeKHR{.FIFO, .IMMEDIATE}),
		vk.PresentModeKHR.IMMEDIATE,
	)
	testing.expect_value(
		t,
		select_present_mode(.Performance, []vk.PresentModeKHR{.FIFO}),
		vk.PresentModeKHR.FIFO,
	)
	testing.expect_value(t, select_present_mode(.Immediate, all), vk.PresentModeKHR.IMMEDIATE)
	testing.expect_value(t, select_present_mode(.Fifo, all), vk.PresentModeKHR.FIFO)
}
