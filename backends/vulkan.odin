package backends

import "vendor:glfw"
import vk "vendor:vulkan"

import "core:fmt"
import "core:os"

import utils "../utils"

MAX_FRAMES_IN_FLIGHT :: 2

VulkanContext :: struct {
	instance:            vk.Instance,
	window:              glfw.WindowHandle,
	framebuffer_resized: bool,
	queue_indices:       [QueueFamily]int,
}

QueueFamily :: enum {
	Graphics,
	Present,
}

vulkan_context: VulkanContext

DEVICE_EXTENSIONS: []cstring = {"VK_KHR_swapchain"}

VALIDATION_LAYERS: []cstring = {"VK_LAYER_KHRONOS_validation"}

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

	vk.load_proc_addresses_global(rawptr(glfw.GetInstanceProcAddress))

	create_instance()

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
	extensions := make([dynamic]cstring, context.temp_allocator)
	append(&extensions, ..glfw_extensions)

	when ODIN_OS == .Darwin {
		append(&extensions, vk.KHR_PORTABILITY_ENUMERATION_EXTENSION_NAME)
		create_info.flags |= {.ENUMERATE_PORTABILITY_KHR}
	}

	create_info.ppEnabledExtensionNames = raw_data(extensions)
	create_info.enabledExtensionCount = u32(len(extensions))

	when ODIN_DEBUG {
		layer_count: u32
		vk.EnumerateInstanceLayerProperties(&layer_count, nil)
		layers := make([]vk.LayerProperties, layer_count)
		vk.EnumerateInstanceLayerProperties(&layer_count, raw_data(layers))

		outer: for name in VALIDATION_LAYERS {
			for &layer in &layers {
				if name == cstring(&layer.layerName[0]) do continue outer
			}
			fmt.printfln("validation layer %s, not available", name)
			os.exit(1)
		}

		create_info.ppEnabledLayerNames = &VALIDATION_LAYERS[0]
		create_info.enabledLayerCount = u32(len(VALIDATION_LAYERS))
		fmt.println("validation layers loaded")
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
