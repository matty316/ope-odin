package backends

import "vendor:glfw"
import vk "vendor:vulkan"

import utils "../utils"

MAX_FRAMES_IN_FLIGHT :: 2

VulkanContext :: struct {
	instance:            ^vk.Instance,
	window:              glfw.WindowHandle,
	framebuffer_resized: bool,
	queue_indices:       [QueueFamily]int,
}

QueueFamily :: enum {
	Graphics,
	Present,
}

vulkan_context: VulkanContext

init_vulkan :: proc() -> bool {
	vulkan_init_window()

	for &q in &vulkan_context.queue_indices do q = -1
	
	//odinfmt: disable
	vertices : []f32 = {
		-0.5, -0.5, 0.0,
		 0.5, -0.5, 0.0,
		 0.0,  0.5, 0.0,
	}
	//odinfmt: enable

	context.user_ptr = &vulkan_context.instance
	get_proc_address :: proc(p: rawptr, name: cstring) {
		(cast(^rawptr)p)^ = glfw.GetInstanceProcAddress((^vk.Instance)(context.user_ptr)^, name)
	}

	vk.load_proc_addresses(get_proc_address)
	create_instance()
	vk.load_proc_addresses(get_proc_address)

	return true
}

create_instance :: proc() {
	app_info: vk.ApplicationInfo
	app_info.sType = .APPLICATION_INFO
	app_info.pApplicationName = "OpeVulkan"
	app_info.applicationVersion = vk.MAKE_VERSION(0, 0, 1)
	app_info.pEngineName = "No engine"
	app_info.engineVersion = vk.MAKE_VERSION(1, 0, 0)
	app_info.apiVersion = vk.API_VERSION_1_3

	create_info: vk.InstanceCreateInfo
	create_info.sType = .INSTANCE_CREATE_INFO
	create_info.pApplicationInfo = &app_info

	glfw_extensions := glfw.GetRequiredInstanceExtensions()
	create_info.ppEnabledExtensionNames = raw_data(glfw_extensions)
	create_info.enabledExtensionCount = u32(len(glfw_extensions))

	when ODIN_DEBUG {

	} else {
		create_info.enabledLayerCount = 0
	}
}

vulkan_init_window :: proc() {
	glfw.Init()
	glfw.WindowHint(glfw.CLIENT_API, glfw.NO_API)
	glfw.WindowHint(glfw.RESIZABLE, false)

	vulkan_context.window = glfw.CreateWindow(
		utils.SCREEN_WIDTH,
		utils.SCREEN_HEIGHT,
		"OpeVulkan",
		nil,
		nil,
	)
	glfw.SetFramebufferSizeCallback(vulkan_context.window, framebuffer_size_callback)
}

vulkan_window_should_close :: proc() -> bool {
	return true
}

vulkan_begin_drawing :: proc() {

}

vulkan_draw :: proc() {

}

vulkan_end_drawing :: proc() {

}

framebuffer_size_callback :: proc "c" (window: glfw.WindowHandle, w, h: i32) {
	vulkan_context.framebuffer_resized = true
}
