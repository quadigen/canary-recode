#+build !js
package renderer

import "core:strings"
import sdl "vendor:sdl3"
import vk "vendor:vulkan"

import kineffi "../bindings"
import crash "../crash"


report_vulkan_gpu :: proc(compositor: ^kineffi.KineVulkanCompositor) {
	info: kineffi.KineVulkanCompositorInfo
	if kineffi.Kine_VulkanCompositor_GetInfo(compositor, &info) == 0 ||
	   info.instance == nil ||
	   info.physicalDevice == nil {
		return
	}


	get_instance_proc := cast(vk.ProcGetInstanceProcAddr)sdl.Vulkan_GetVkGetInstanceProcAddr()
	if get_instance_proc == nil {return}
	get_properties := cast(vk.ProcGetPhysicalDeviceProperties)get_instance_proc(
		cast(vk.Instance)info.instance,
		"vkGetPhysicalDeviceProperties",
	)
	if get_properties == nil {return}
	properties: vk.PhysicalDeviceProperties
	get_properties(cast(vk.PhysicalDevice)info.physicalDevice, &properties)
	name := strings.truncate_to_byte(string(properties.deviceName[:]), 0)
	if name == "" {return}
	crash.set_gpu(name, crash.gpu_vendor_name(properties.vendorID), "Vulkan")

	driver: vk.PhysicalDeviceDriverProperties
	driver.sType = .PHYSICAL_DEVICE_DRIVER_PROPERTIES
	if properties.apiVersion >= vk.API_VERSION_1_2 {
		get_properties2 := cast(vk.ProcGetPhysicalDeviceProperties2)get_instance_proc(
			cast(vk.Instance)info.instance,
			"vkGetPhysicalDeviceProperties2",
		)
		if get_properties2 != nil {
			properties2 := vk.PhysicalDeviceProperties2 {
				sType = .PHYSICAL_DEVICE_PROPERTIES_2,
				pNext = &driver,
			}
			get_properties2(cast(vk.PhysicalDevice)info.physicalDevice, &properties2)
		}
	}
	crash.set_vulkan_details(
		properties.apiVersion,
		properties.vendorID,
		properties.driverVersion,
		strings.truncate_to_byte(string(driver.driverName[:]), 0),
		strings.truncate_to_byte(string(driver.driverInfo[:]), 0),
	)
}


report_gl_gpu :: proc() {
	GL_VENDOR :: 0x1F00
	GL_RENDERER :: 0x1F01
	Get_String :: #type proc "c" (name: u32) -> cstring
	get_string := cast(Get_String)sdl.GL_GetProcAddress("glGetString")
	if get_string == nil {return}
	renderer_name := get_string(GL_RENDERER)
	if renderer_name == nil || renderer_name == "" {return}
	vendor := get_string(GL_VENDOR)
	crash.set_gpu(string(renderer_name), string(vendor) if vendor != nil else "", "OpenGL")
}
