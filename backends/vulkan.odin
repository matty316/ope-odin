package backends

import "vendor:glfw"
import vk "vendor:vulkan"

import "base:runtime"
import "core:fmt"
import "core:log"
import "core:os"
import "core:slice"
import "core:strings"

import utils "../utils"

ENABLE_VALIDATION_LAYERS :: #config(ENABLE_VALIDATION_LAYERS, ODIN_DEBUG)

MAX_FRAMES_IN_FLIGHT :: 2

VulkanContext :: struct {
	ctx:                        runtime.Context,
	window:                     glfw.WindowHandle,
	framebuffer_resized:        bool,
	instance:                   vk.Instance,
	physical_device:            vk.PhysicalDevice,
	device:                     vk.Device,
	surface:                    vk.SurfaceKHR,
	graphics_queue:             vk.Queue,
	present_queue:              vk.Queue,
	swapchain:                  Swapchain,
	vert_shader_module:         vk.ShaderModule,
	frag_shader_module:         vk.ShaderModule,
	shader_stages:              [2]vk.PipelineShaderStageCreateInfo,
	render_pass:                vk.RenderPass,
	pipeline_layout:            vk.PipelineLayout,
	pipeline:                   vk.Pipeline,
	command_pool:               vk.CommandPool,
	command_buffers:            [MAX_FRAMES_IN_FLIGHT]vk.CommandBuffer,
	image_available_semaphores: [MAX_FRAMES_IN_FLIGHT]vk.Semaphore,
	render_finished_semaphores: [MAX_FRAMES_IN_FLIGHT]vk.Semaphore,
	in_flight_fences:           [MAX_FRAMES_IN_FLIGHT]vk.Fence,
	dbg_messenger:              vk.DebugUtilsMessengerEXT,
}

Swapchain :: struct {
	swapchain:              vk.SwapchainKHR,
	swapchain_images:       []vk.Image,
	swapchain_views:        []vk.ImageView,
	swapchain_format:       vk.SurfaceFormatKHR,
	swapchain_extent:       vk.Extent2D,
	swapchain_framebuffers: []vk.Framebuffer,
}

DEVICE_EXTENSIONS := []cstring{vk.KHR_SWAPCHAIN_EXTENSION_NAME}

vk_context: VulkanContext

init_vulkan :: proc() -> bool {
	context.logger = log.create_console_logger()
	vk_context.ctx = context

	glfw.Init()

	glfw.WindowHint(glfw.CLIENT_API, glfw.NO_API)
	glfw.WindowHint(glfw.RESIZABLE, glfw.TRUE)

	vk_context.window = glfw.CreateWindow(
		utils.SCREEN_WIDTH,
		utils.SCREEN_HEIGHT,
		"OpeVulkan",
		nil,
		nil,
	)

	glfw.SetFramebufferSizeCallback(vk_context.window, framebuffer_size_callback)

	vk.load_proc_addresses_global(rawptr(glfw.GetInstanceProcAddress))
	assert(vk.CreateInstance != nil)

	create_info := vk.InstanceCreateInfo {
		sType            = .INSTANCE_CREATE_INFO,
		pApplicationInfo = &vk.ApplicationInfo {
			sType = .APPLICATION_INFO,
			pApplicationName = "OpeVulkan",
			applicationVersion = vk.MAKE_VERSION(1, 0, 0),
			pEngineName = "no engine",
			engineVersion = vk.MAKE_VERSION(1, 0, 0),
			apiVersion = vk.API_VERSION_1_0,
		},
	}

	extensions := slice.clone_to_dynamic(
		glfw.GetRequiredInstanceExtensions(),
		context.temp_allocator,
	)

	when ODIN_OS == .Darwin {
		create_info.flags |= {.ENUMERATE_PORTABILITY_KHR}
		append(&extensions, vk.KHR_PORTABILITY_ENUMERATION_EXTENSION_NAME)
	}

	when ENABLE_VALIDATION_LAYERS {
		create_info.ppEnabledLayerNames = raw_data([]cstring{"VK_LAYER_KHRONOS_validation"})
		create_info.enabledLayerCount = 1
		append(&extensions, vk.EXT_DEBUG_UTILS_EXTENSION_NAME)

		severity: vk.DebugUtilsMessageSeverityFlagsEXT
		if context.logger.lowest_level <= .Error {
			severity |= {.ERROR}
		}
		if context.logger.lowest_level <= .Warning {
			severity |= {.WARNING}
		}
		if context.logger.lowest_level <= .Info {
			severity |= {.INFO}
		}
		if context.logger.lowest_level <= .Debug {
			severity |= {.VERBOSE}
		}

		dbg_create_info := vk.DebugUtilsMessengerCreateInfoEXT {
			sType           = .DEBUG_UTILS_MESSENGER_CREATE_INFO_EXT,
			messageSeverity = severity,
			messageType     = {.GENERAL, .VALIDATION, .PERFORMANCE, .DEVICE_ADDRESS_BINDING}, // all of them.
			pfnUserCallback = vk_messenger_callback,
		}
		create_info.pNext = &dbg_create_info
	}

	create_info.enabledExtensionCount = u32(len(extensions))
	create_info.ppEnabledExtensionNames = raw_data(extensions)

	must(vk.CreateInstance(&create_info, nil, &vk_context.instance))

	vk.load_proc_addresses_instance(vk_context.instance)

	when ENABLE_VALIDATION_LAYERS {
		must(
			vk.CreateDebugUtilsMessengerEXT(
				vk_context.instance,
				&dbg_create_info,
				nil,
				&vk_context.dbg_messenger,
			),
		)
	}

	must(pick_physical_device())

	return true
}

@(require_results)
pick_physical_device :: proc() -> vk.Result {
	return .SUCCESS
}

vulkan_window_should_close :: proc() -> bool {
	// return bool(glfw.WindowShouldClose(vk_context.window))
	return true
}

vulkan_begin_drawing :: proc() {

}

vulkan_draw :: proc() {

}

vulkan_end_drawing :: proc() {

}

framebuffer_size_callback :: proc "c" (window: glfw.WindowHandle, w, h: i32) {
	vk_context.framebuffer_resized = true
}

must :: proc(result: vk.Result, loc := #caller_location) {
	if result != .SUCCESS {
		log.panicf("vulkan failure %v", result, location = loc)
	}
}

vulkan_cleanup :: proc() {
	vk.DestroyInstance(vk_context.instance, nil)
	when ENABLE_VALIDATION_LAYERS {
		vk.DestroyDebugUtilsMessengerEXT(vk_context.instance, vk_context.dbg_messenger, nil)
	}
}

vk_messenger_callback :: proc "system" (
	messageSeverity: vk.DebugUtilsMessageSeverityFlagsEXT,
	messageTypes: vk.DebugUtilsMessageTypeFlagsEXT,
	pCallbackData: ^vk.DebugUtilsMessengerCallbackDataEXT,
	pUserData: rawptr,
) -> b32 {
	context = vk_context.ctx

	level: log.Level
	if .ERROR in messageSeverity {
		level = .Error
	} else if .WARNING in messageSeverity {
		level = .Warning
	} else if .INFO in messageSeverity {
		level = .Info
	} else {
		level = .Debug
	}

	log.logf(level, "vulkan[%v]: %s", messageTypes, pCallbackData.pMessage)
	return false
}
