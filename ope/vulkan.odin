package ope

import "base:runtime"
import "core:fmt"
import "core:log"
import "core:mem"
import "core:strings"

import sdl "vendor:sdl3"
import vk "vendor:vulkan"

import vkb "../libs/vkb"
import vma "../libs/vma"

MAX_FRAMES_IN_FLIGHT :: 2
MINIMUM_API_VERSION :: vk.API_VERSION_1_3
MSAA_SAMPLES :: vk.SampleCountFlags{._4}

Init :: struct {
	instance:        vkb.Instance,
	surface:         vk.SurfaceKHR,
	physical_device: vkb.Physical_Device,
	device:          vkb.Device,
	swapchain:       vkb.Swapchain,
}

RenderData :: struct {
	graphics_queue:          vk.Queue,
	present_queue:           vk.Queue,
	swapchain_images:        []vk.Image,
	swapchain_image_views:   []vk.ImageView,
	msaa_color_image:        AllocatedImage,
	depth_image:             AllocatedImage,
	scene_set_layout:        vk.DescriptorSetLayout,
	material_set_layout:     vk.DescriptorSetLayout,
	skybox_set_layout:       vk.DescriptorSetLayout,
	frame_desc_pools:        [MAX_FRAMES_IN_FLIGHT]vk.DescriptorPool,
	scene_ubo_buffers:       [MAX_FRAMES_IN_FLIGHT]AllocatedBuffer,
	scene_ubo:               SceneUBO,
	pipeline_layout:         vk.PipelineLayout,
	graphics_pipeline:       vk.Pipeline,
	skybox_pipeline_layout:  vk.PipelineLayout,
	skybox_pipeline:         vk.Pipeline,
	skybox_cubemap:          VkTexture,
	skybox_cube:             VkCube,
	command_pool:            vk.CommandPool,
	command_buffers:         []vk.CommandBuffer,
	available_semaphores:    []vk.Semaphore,
	finished_semaphores:     []vk.Semaphore,
	in_flight_fences:        []vk.Fence,
	image_in_flight:         []vk.Fence,
	current_frame:           uint,
	current_image_index:     u32,
	frame_active:            bool,
	shadow_pipeline_layout:  vk.PipelineLayout,
	shadow_pipeline:         vk.Pipeline,
	point_shadow_pipeline:   vk.Pipeline,
	shadow_depth_image:      AllocatedImage,
	point_shadow_images:     [MAX_POINT_SHADOWS]AllocatedImage,
	point_shadow_face_views: [MAX_POINT_SHADOWS][6]vk.ImageView,
	shadow_sampler:          vk.Sampler,
	shadow_cmd_buffers:      [MAX_FRAMES_IN_FLIGHT]vk.CommandBuffer,
	shadow_cmd_recording:    bool,
	rendering_shadow:        bool,
	rendering_point_shadow:  bool,
	current_point_light:     i32,
	current_point_face:      i32,
	light_space_mat:         matrix[4, 4]f32,
	point_shadow_mat:        matrix[4, 4]f32,
	point_shadow_light_pos:  [3]f32,
	hdr_resolve_image:       AllocatedImage,
	msaa_bright_image:       AllocatedImage,
	bright_resolve_image:    AllocatedImage,
	bloom_mips:              [4]AllocatedImage,
	bloom_sampler:           vk.Sampler,
	bloom_set_layout:        vk.DescriptorSetLayout,
	bloom_pipeline_layout:   vk.PipelineLayout,
	downsample_pipeline:     vk.Pipeline,
	upsample_pipeline:       vk.Pipeline,
	composite_pipeline:      vk.Pipeline,
	text_set_layout:         vk.DescriptorSetLayout,
	text_pipeline_layout:    vk.PipelineLayout,
	text_pipeline:           vk.Pipeline,
	text_vertex_buffers:     [MAX_FRAMES_IN_FLIGHT]AllocatedBuffer,
	text_index_buffers:      [MAX_FRAMES_IN_FLIGHT]AllocatedBuffer,
	text_vertex_offset:      int,
	text_index_offset:       int,
}

VkContext :: struct {
	init:      Init,
	data:      RenderData,
	allocator: vma.Allocator,
}

vk_context: VkContext

device_initialization :: proc(init: ^Init) -> (ok: bool) {
	vk.load_proc_addresses_global(cast(rawptr)sdl.Vulkan_GetVkGetInstanceProcAddr())

	instance_builder: vkb.Instance_Builder
	vkb.instance_builder_init(&instance_builder)

	vkb.instance_builder_require_api_version(&instance_builder, MINIMUM_API_VERSION)

	ext_count: u32
	sdl_extensions := sdl.Vulkan_GetInstanceExtensions(&ext_count)
	if sdl_extensions == nil {
		fmt.eprintfln("Failed to get SDL Vulkan extensions: %s", sdl.GetError())
		return
	}
	for i in 0 ..< ext_count {
		vkb.instance_builder_enable_extension(&instance_builder, string(sdl_extensions[i]))
	}

	when ODIN_DEBUG {
		info: vkb.System_Info
		info_err := vkb.system_info_init(&info)
		if info_err != nil {
			fmt.eprintfln("Failed to get system info: %#v", info_err)
			return
		}
		defer vkb.system_info_uninit(&info)

		vkb.instance_builder_use_default_debug_messenger(&instance_builder)
		vkb.instance_builder_request_validation_layers(&instance_builder)

		VK_LAYER_LUNARG_MONITOR :: "VK_LAYER_LUNARG_monitor"

		if vkb.system_info_is_layer_available(info, VK_LAYER_LUNARG_MONITOR) {
			// Displays FPS in the application's title bar. It is only compatible with the
			// Win32 and XCB windowing systems. Mark as not required layer.
			// https://vulkan.lunarg.com/doc/sdk/latest/windows/monitor_layer.html
			when ODIN_OS == .Windows || ODIN_OS == .Linux {
				vkb.instance_builder_enable_layer(&instance_builder, VK_LAYER_LUNARG_MONITOR)
			}
		}
	}

	vkb_instance_err := vkb.instance_builder_build(&instance_builder, &init.instance)
	vk.load_proc_addresses_instance(init.instance.vk_instance)
	if vkb_instance_err != nil {
		fmt.eprintfln("Failed to build instance: %#v", vkb_instance_err)
		return
	}
	defer if !ok {
		vkb.destroy_instance(&init.instance)
	}

	// Surface
	surface: vk.SurfaceKHR
	if !sdl.Vulkan_CreateSurface(ope_context.window, init.instance.vk_instance, nil, &surface) {
		fmt.eprintfln("Failed to create Vulkan surface: %s", sdl.GetError())
		return
	}
	defer if !ok {
		vkb.destroy_surface(&init.instance, surface)
	}

	// Physical device
	features10 := vk.PhysicalDeviceFeatures {
		samplerAnisotropy = true,
	}

	features11 := vk.PhysicalDeviceVulkan11Features {
		sType                = .PHYSICAL_DEVICE_VULKAN_1_1_FEATURES,
		shaderDrawParameters = true,
	}

	features13 := vk.PhysicalDeviceVulkan13Features {
		sType            = .PHYSICAL_DEVICE_VULKAN_1_3_FEATURES,
		synchronization2 = true,
		dynamicRendering = true,
	}


	selector: vkb.Physical_Device_Selector
	vkb.physical_device_selector_init(&selector, init.instance)
	defer vkb.physical_device_selector_uninit(&selector)

	vkb.physical_device_selector_set_minimum_version(&selector, MINIMUM_API_VERSION)
	vkb.physical_device_selector_set_surface(&selector, surface)
	vkb.physical_device_selector_set_required_features(&selector, features10)
	vkb.physical_device_selector_set_required_features_11(&selector, features11)
	vkb.physical_device_selector_set_required_features_13(&selector, features13)

	vkb_physical_device_err := vkb.physical_device_selector_select(
		&selector,
		&init.physical_device,
	)
	if vkb_physical_device_err != nil {
		fmt.eprintfln("Failed to select physical device: %#v", vkb_physical_device_err)
		return
	}
	defer if !ok {
		vkb.destroy_physical_device(&init.physical_device)
	}

	// Device
	device_builder: vkb.Device_Builder
	vkb.device_builder_init(&device_builder)
	defer vkb.device_builder_uninit(&device_builder)

	vkb_device_err := vkb.device_builder_build(
		&device_builder,
		&init.physical_device,
		&init.device,
	)
	if vkb_device_err != nil {
		fmt.eprintfln("Failed to get logical device: %#v", vkb_device_err)
		return
	}
	vk.load_proc_addresses_device(init.device.vk_device)

	init.surface = surface

	//vma
	vk_funcs := vma.create_vulkan_functions()

	vma_info := vma.AllocatorCreateInfo {
		vulkanApiVersion = MINIMUM_API_VERSION,
		physicalDevice   = init.physical_device.vk_physical_device,
		device           = init.device.vk_device,
		instance         = init.instance.vk_instance,
		pVulkanFunctions = &vk_funcs,
	}
	assert(vma.CreateAllocator(&vma_info, &vk_context.allocator) == .SUCCESS)

	return true
}

create_swapchain :: proc(init: ^Init, data: ^RenderData) -> (ok: bool) {
	builder: vkb.Swapchain_Builder
	vkb.swapchain_builder_init(&builder, init.device)
	defer vkb.swapchain_builder_uninit(&builder)

	w, h: i32
	sdl.GetWindowSizeInPixels(ope_context.window, &w, &h)
	vkb.swapchain_builder_set_desired_extent(&builder, u32(w), u32(h))

	vkb.swapchain_builder_set_old_swapchain(&builder, init.swapchain)
	vkb.swapchain_builder_set_desired_format(
		&builder,
		{format = .B8G8R8A8_UNORM, colorSpace = .SRGB_NONLINEAR},
	)
	vkb.swapchain_builder_set_desired_present_mode(&builder, .FIFO)

	swapchain: vkb.Swapchain
	if swapchain_err := vkb.swapchain_builder_build(&builder, &swapchain); swapchain_err != nil {
		fmt.eprintfln("Failed to build swapchain: %#v", swapchain_err)
		return
	}
	if init.swapchain.vk_swapchain != {} {
		vkb.destroy_swapchain(&init.swapchain)
	}
	init.swapchain = swapchain

	// Populate images & image views (previously empty slices)
	images_err: vkb.Error
	data.swapchain_images, images_err = vkb.swapchain_get_images(init.swapchain)
	if images_err != nil {
		fmt.eprintfln("Failed to get swapchain images: %#v", images_err)
		return
	}

	views_err: vkb.Error
	if data.msaa_color_image.image != 0 {
		vk_destroy_image(&data.msaa_color_image)
		vk_destroy_image(&data.hdr_resolve_image)
		vk_destroy_image(&data.msaa_bright_image)
		vk_destroy_image(&data.bright_resolve_image)
	}
	sw := init.swapchain.vk_extent.width
	sh := init.swapchain.vk_extent.height
	data.msaa_color_image = vk_create_image(
		sw,
		sh,
		.R16G16B16A16_SFLOAT,
		{.TRANSIENT_ATTACHMENT, .COLOR_ATTACHMENT},
		samples = MSAA_SAMPLES,
	)
	data.hdr_resolve_image = vk_create_image(
		sw,
		sh,
		.R16G16B16A16_SFLOAT,
		{.COLOR_ATTACHMENT, .SAMPLED},
	)
	data.msaa_bright_image = vk_create_image(
		sw,
		sh,
		.R16G16B16A16_SFLOAT,
		{.TRANSIENT_ATTACHMENT, .COLOR_ATTACHMENT},
		samples = MSAA_SAMPLES,
	)
	data.bright_resolve_image = vk_create_image(
		sw,
		sh,
		.R16G16B16A16_SFLOAT,
		{.COLOR_ATTACHMENT, .SAMPLED},
	)
	// Destroy old mips alongside hdr images if data.msaa_color_image.image != 0:
	for i in 0 ..< 4 {
		vk_destroy_image(&data.bloom_mips[i])
	}

	// Create 4 bloom mip levels:
	mw := sw
	mh := sh
	for i in 0 ..< 4 {
		mw = max(1, mw / 2)
		mh = max(1, mh / 2)
		data.bloom_mips[i] = vk_create_image(
			mw,
			mh,
			.R16G16B16A16_SFLOAT,
			{.COLOR_ATTACHMENT, .SAMPLED},
		)
	}


	if data.depth_image.image != 0 {
		vk_destroy_image(&data.depth_image)
	}
	data.depth_image = vk_create_image(
		init.swapchain.vk_extent.width,
		init.swapchain.vk_extent.height,
		.D32_SFLOAT,
		{.DEPTH_STENCIL_ATTACHMENT},
		samples = MSAA_SAMPLES,
	)

	data.swapchain_image_views, views_err = vkb.swapchain_get_image_views(init.swapchain)
	if views_err != nil {
		fmt.eprintfln("Failed to get swapchain image views: %#v", views_err)
		return
	}

	return true
}

get_queues :: proc(init: ^Init, data: ^RenderData) -> (ok: bool) {
	graphics_queue, graphics_queue_err := vkb.device_get_queue(init.device, .Graphics)
	if graphics_queue_err != nil {
		fmt.eprintfln("Failed to get graphics queue: %#v", graphics_queue_err)
		return
	}

	present_queue, present_queue_err := vkb.device_get_queue(init.device, .Present)
	if present_queue_err != nil {
		fmt.eprintfln("Failed to get present queue: %#v", present_queue_err)
		return
	}

	data.graphics_queue = graphics_queue
	data.present_queue = present_queue

	return true
}

create_shader_module :: proc(
	init: ^Init,
	code: []u8,
) -> (
	shader_module: vk.ShaderModule,
	ok: bool,
) {
	vertex_module_info := vk.ShaderModuleCreateInfo {
		sType    = .SHADER_MODULE_CREATE_INFO,
		codeSize = len(code),
		pCode    = cast(^u32)raw_data(code),
	}

	if res := vk.CreateShaderModule(
		init.device.vk_device,
		&vertex_module_info,
		nil,
		&shader_module,
	); res != .SUCCESS {
		log.fatalf("failed to create shader module: [%v]", res)
		return
	}

	return shader_module, true
}

create_descriptors_and_ubos :: proc(init: ^Init, data: ^RenderData) -> (ok: bool) {
	dev := init.device.vk_device

	// 1. Set 0 Layout: SceneUBO (0) + shadowMap (1) + pointShadowMaps[4] (2)
	scene_bindings := [3]vk.DescriptorSetLayoutBinding {
		{
			binding = 0,
			descriptorType = .UNIFORM_BUFFER,
			descriptorCount = 1,
			stageFlags = {.VERTEX, .FRAGMENT},
		},
		{
			binding = 1,
			descriptorType = .COMBINED_IMAGE_SAMPLER,
			descriptorCount = 1,
			stageFlags = {.FRAGMENT},
		},
		{
			binding = 2,
			descriptorType = .COMBINED_IMAGE_SAMPLER,
			descriptorCount = MAX_POINT_SHADOWS,
			stageFlags = {.FRAGMENT},
		},
	}
	scene_layout_info := vk.DescriptorSetLayoutCreateInfo {
		sType        = .DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
		bindingCount = u32(len(scene_bindings)),
		pBindings    = &scene_bindings[0],
	}
	if res := vk.CreateDescriptorSetLayout(dev, &scene_layout_info, nil, &data.scene_set_layout);
	   res != .SUCCESS {
		log.fatalf("Failed to create scene descriptor set layout: [%v]", res)
		return
	}

	// 2. Set 1 Layout: diffuse (0) + specular (1)
	mat_bindings := [3]vk.DescriptorSetLayoutBinding {
		{
			binding = 0,
			descriptorType = .COMBINED_IMAGE_SAMPLER,
			descriptorCount = 1,
			stageFlags = {.FRAGMENT},
		},
		{
			binding = 1,
			descriptorType = .COMBINED_IMAGE_SAMPLER,
			descriptorCount = 1,
			stageFlags = {.FRAGMENT},
		},
		{
			binding = 2,
			descriptorType = .COMBINED_IMAGE_SAMPLER,
			descriptorCount = 1,
			stageFlags = {.FRAGMENT},
		},
	}
	mat_layout_info := vk.DescriptorSetLayoutCreateInfo {
		sType        = .DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
		bindingCount = 3,
		pBindings    = &mat_bindings[0],
	}
	if res := vk.CreateDescriptorSetLayout(dev, &mat_layout_info, nil, &data.material_set_layout);
	   res != .SUCCESS {
		log.fatalf("Failed to create material descriptor set layout: [%v]", res)
		return
	}

	// 3. Skybox Set 0 Layout: cubemap sampler (0)
	skybox_binding := vk.DescriptorSetLayoutBinding {
		binding         = 0,
		descriptorType  = .COMBINED_IMAGE_SAMPLER,
		descriptorCount = 1,
		stageFlags      = {.FRAGMENT},
	}
	skybox_layout_info := vk.DescriptorSetLayoutCreateInfo {
		sType        = .DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
		bindingCount = 1,
		pBindings    = &skybox_binding,
	}
	if res := vk.CreateDescriptorSetLayout(dev, &skybox_layout_info, nil, &data.skybox_set_layout);
	   res != .SUCCESS {
		log.fatalf("Failed to create skybox descriptor set layout: [%v]", res)
		return
	}

	// 4. Per-frame resettable Descriptor Pools & persistently mapped SceneUBO buffers
	pool_sizes := [2]vk.DescriptorPoolSize {
		{type = .UNIFORM_BUFFER, descriptorCount = 100},
		{type = .COMBINED_IMAGE_SAMPLER, descriptorCount = 2000},
	}
	pool_info := vk.DescriptorPoolCreateInfo {
		sType         = .DESCRIPTOR_POOL_CREATE_INFO,
		maxSets       = 1024,
		poolSizeCount = 2,
		pPoolSizes    = &pool_sizes[0],
	}

	for i in 0 ..< MAX_FRAMES_IN_FLIGHT {
		if res := vk.CreateDescriptorPool(dev, &pool_info, nil, &data.frame_desc_pools[i]);
		   res != .SUCCESS {
			log.fatalf("Failed to create frame descriptor pool: [%v]", res)
			return
		}

		ubo_res: vk.Result
		data.scene_ubo_buffers[i], ubo_res = vk_create_buffer(
			size_of(SceneUBO),
			{.UNIFORM_BUFFER},
			{.HOST_ACCESS_SEQUENTIAL_WRITE, .MAPPED},
		)
		if ubo_res != .SUCCESS {
			log.fatalf("Failed to create SceneUBO buffer: [%v]", ubo_res)
			return
		}
	}

	return true
}

create_graphics_pipeline :: proc(init: ^Init, data: ^RenderData) -> (ok: bool) {
	// 1. Load SPIR-V shader module
	shader_code := #load("../shaders/shader.spv")
	shader_module := create_shader_module(init, shader_code) or_return
	defer vk.DestroyShaderModule(init.device.vk_device, shader_module, nil)

	vertex_stage_info := vk.PipelineShaderStageCreateInfo {
		sType  = .PIPELINE_SHADER_STAGE_CREATE_INFO,
		stage  = {.VERTEX},
		module = shader_module,
		pName  = "vertMain",
	}

	fragment_stage_info := vk.PipelineShaderStageCreateInfo {
		sType  = .PIPELINE_SHADER_STAGE_CREATE_INFO,
		stage  = {.FRAGMENT},
		module = shader_module,
		pName  = "fragMain",
	}

	shader_stages := []vk.PipelineShaderStageCreateInfo{vertex_stage_info, fragment_stage_info}

	// 2. Dynamic state
	dynamic_states := []vk.DynamicState{.VIEWPORT, .SCISSOR}
	dynamic_state := vk.PipelineDynamicStateCreateInfo {
		sType             = .PIPELINE_DYNAMIC_STATE_CREATE_INFO,
		dynamicStateCount = u32(len(dynamic_states)),
		pDynamicStates    = raw_data(dynamic_states),
	}

	// 3. Vertex input (pos, norm, uv)
	binding_desc := vk.VertexInputBindingDescription {
		binding   = 0,
		stride    = size_of(Vertex),
		inputRate = .VERTEX,
	}

	vert_attr_desc := []vk.VertexInputAttributeDescription {
		{
			binding = 0,
			location = 0,
			format = .R32G32B32_SFLOAT,
			offset = u32(offset_of(Vertex, pos)),
		},
		{
			binding = 0,
			location = 1,
			format = .R32G32B32_SFLOAT,
			offset = u32(offset_of(Vertex, norm)),
		},
		{binding = 0, location = 2, format = .R32G32_SFLOAT, offset = u32(offset_of(Vertex, uv))},
	}

	vertex_input_info := vk.PipelineVertexInputStateCreateInfo {
		sType                           = .PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
		vertexBindingDescriptionCount   = 1,
		pVertexBindingDescriptions      = &binding_desc,
		vertexAttributeDescriptionCount = u32(len(vert_attr_desc)),
		pVertexAttributeDescriptions    = raw_data(vert_attr_desc),
	}

	// 4. Input assembly
	input_assembly_info := vk.PipelineInputAssemblyStateCreateInfo {
		sType                  = .PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO,
		topology               = .TRIANGLE_LIST,
		primitiveRestartEnable = false,
	}

	// 5. Viewport & scissor state (actual values set dynamically via vk.CmdSetViewport/Scissor)
	viewport := vk.Viewport {
		x        = 0.0,
		y        = 0.0,
		width    = f32(init.swapchain.vk_extent.width),
		height   = f32(init.swapchain.vk_extent.height),
		minDepth = 0.0,
		maxDepth = 1.0,
	}

	scissor := vk.Rect2D {
		offset = {0, 0},
		extent = init.swapchain.vk_extent,
	}

	viewport_state := vk.PipelineViewportStateCreateInfo {
		sType         = .PIPELINE_VIEWPORT_STATE_CREATE_INFO,
		viewportCount = 1,
		pViewports    = &viewport,
		scissorCount  = 1,
		pScissors     = &scissor,
	}

	// 6. Rasterizer (CCW matches OpenGL winding when using negative viewport height)
	rasteriser := vk.PipelineRasterizationStateCreateInfo {
		sType                   = .PIPELINE_RASTERIZATION_STATE_CREATE_INFO,
		depthClampEnable        = false,
		rasterizerDiscardEnable = false,
		polygonMode             = .FILL,
		lineWidth               = 1.0,
		cullMode                = {.BACK},
		frontFace               = .COUNTER_CLOCKWISE,
		depthBiasEnable         = false,
	}

	// 7. Multisampling
	multisampling := vk.PipelineMultisampleStateCreateInfo {
		sType                 = .PIPELINE_MULTISAMPLE_STATE_CREATE_INFO,
		sampleShadingEnable   = false,
		rasterizationSamples  = MSAA_SAMPLES,
		minSampleShading      = 1.0,
		pSampleMask           = nil,
		alphaToCoverageEnable = false,
		alphaToOneEnable      = false,
	}

	// 8. Depth stencil state
	depth_stencil := vk.PipelineDepthStencilStateCreateInfo {
		sType                 = .PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO,
		depthTestEnable       = true,
		depthWriteEnable      = true,
		depthCompareOp        = .LESS,
		depthBoundsTestEnable = false,
		stencilTestEnable     = false,
	}

	// 9. Color blending
	color_blend_attachment := vk.PipelineColorBlendAttachmentState {
		colorWriteMask      = {.R, .G, .B, .A},
		blendEnable         = true,
		srcColorBlendFactor = .SRC_ALPHA,
		dstColorBlendFactor = .ONE_MINUS_SRC_ALPHA,
		colorBlendOp        = .ADD,
		srcAlphaBlendFactor = .ONE,
		dstAlphaBlendFactor = .ZERO,
		alphaBlendOp        = .ADD,
	}

	color_blend_attachments := [2]vk.PipelineColorBlendAttachmentState {
		color_blend_attachment,
		color_blend_attachment,
	}

	color_blending := vk.PipelineColorBlendStateCreateInfo {
		sType           = .PIPELINE_COLOR_BLEND_STATE_CREATE_INFO,
		logicOpEnable   = false,
		logicOp         = .COPY,
		attachmentCount = 2,
		pAttachments    = &color_blend_attachments[0],
		blendConstants  = {0.0, 0.0, 0.0, 0.0},
	}

	// 10. Pipeline layout (Set 0 = SceneUBO, Set 1 = Material Textures, Push Constants = ObjectPushConstants)
	set_layouts := [2]vk.DescriptorSetLayout{data.scene_set_layout, data.material_set_layout}
	push_range := vk.PushConstantRange {
		stageFlags = {.VERTEX, .FRAGMENT},
		offset     = 0,
		size       = size_of(ObjectPushConstants),
	}

	pipeline_layout_info := vk.PipelineLayoutCreateInfo {
		sType                  = .PIPELINE_LAYOUT_CREATE_INFO,
		setLayoutCount         = u32(len(set_layouts)),
		pSetLayouts            = &set_layouts[0],
		pushConstantRangeCount = 1,
		pPushConstantRanges    = &push_range,
	}

	if res := vk.CreatePipelineLayout(
		init.device.vk_device,
		&pipeline_layout_info,
		nil,
		&data.pipeline_layout,
	); res != .SUCCESS {
		log.fatalf("Failed to create pipeline layout: [%v]", res)
		return
	}

	// 11. Dynamic rendering formats (color + D32_SFLOAT depth)
	hdr_formats := [2]vk.Format{.R16G16B16A16_SFLOAT, .R16G16B16A16_SFLOAT}
	rendering_info := vk.PipelineRenderingCreateInfo {
		sType                   = .PIPELINE_RENDERING_CREATE_INFO,
		colorAttachmentCount    = 2,
		pColorAttachmentFormats = &hdr_formats[0],
		depthAttachmentFormat   = .D32_SFLOAT,
	}


	// 12. Create graphics pipeline
	pipeline_info := vk.GraphicsPipelineCreateInfo {
		sType               = .GRAPHICS_PIPELINE_CREATE_INFO,
		stageCount          = u32(len(shader_stages)),
		pStages             = raw_data(shader_stages),
		pVertexInputState   = &vertex_input_info,
		pInputAssemblyState = &input_assembly_info,
		pViewportState      = &viewport_state,
		pRasterizationState = &rasteriser,
		pMultisampleState   = &multisampling,
		pDepthStencilState  = &depth_stencil,
		pColorBlendState    = &color_blending,
		pDynamicState       = &dynamic_state,
		layout              = data.pipeline_layout,
		renderPass          = 0,
		pNext               = &rendering_info,
	}

	if res := vk.CreateGraphicsPipelines(
		init.device.vk_device,
		0,
		1,
		&pipeline_info,
		nil,
		&data.graphics_pipeline,
	); res != .SUCCESS {
		log.fatalf("Failed to create graphics pipeline: [%v]", res)
		return
	}

	return true
}

create_skybox_pipeline :: proc(init: ^Init, data: ^RenderData) -> (ok: bool) {
	skybox_code := #load("../shaders/skybox.spv")
	skybox_module := create_shader_module(init, skybox_code) or_return
	defer vk.DestroyShaderModule(init.device.vk_device, skybox_module, nil)

	shader_stages := [2]vk.PipelineShaderStageCreateInfo {
		{
			sType = .PIPELINE_SHADER_STAGE_CREATE_INFO,
			stage = {.VERTEX},
			module = skybox_module,
			pName = "vertMain",
		},
		{
			sType = .PIPELINE_SHADER_STAGE_CREATE_INFO,
			stage = {.FRAGMENT},
			module = skybox_module,
			pName = "fragMain",
		},
	}

	// Only position attribute (location = 0) needed from Vertex
	binding_desc := vk.VertexInputBindingDescription {
		binding   = 0,
		stride    = size_of(Vertex),
		inputRate = .VERTEX,
	}
	pos_attr_desc := vk.VertexInputAttributeDescription {
		binding  = 0,
		location = 0,
		format   = .R32G32B32_SFLOAT,
		offset   = u32(offset_of(Vertex, pos)),
	}
	vertex_input_info := vk.PipelineVertexInputStateCreateInfo {
		sType                           = .PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
		vertexBindingDescriptionCount   = 1,
		pVertexBindingDescriptions      = &binding_desc,
		vertexAttributeDescriptionCount = 1,
		pVertexAttributeDescriptions    = &pos_attr_desc,
	}

	input_assembly_info := vk.PipelineInputAssemblyStateCreateInfo {
		sType    = .PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO,
		topology = .TRIANGLE_LIST,
	}

	dynamic_states := [2]vk.DynamicState{.VIEWPORT, .SCISSOR}
	dynamic_state := vk.PipelineDynamicStateCreateInfo {
		sType             = .PIPELINE_DYNAMIC_STATE_CREATE_INFO,
		dynamicStateCount = 2,
		pDynamicStates    = &dynamic_states[0],
	}

	viewport_state := vk.PipelineViewportStateCreateInfo {
		sType         = .PIPELINE_VIEWPORT_STATE_CREATE_INFO,
		viewportCount = 1,
		scissorCount  = 1,
	}

	// Cull disabled (matches gl.Disable(gl.CULL_FACE))
	rasteriser := vk.PipelineRasterizationStateCreateInfo {
		sType       = .PIPELINE_RASTERIZATION_STATE_CREATE_INFO,
		polygonMode = .FILL,
		lineWidth   = 1.0,
		cullMode    = {},
		frontFace   = .COUNTER_CLOCKWISE,
	}

	multisampling := vk.PipelineMultisampleStateCreateInfo {
		sType                = .PIPELINE_MULTISAMPLE_STATE_CREATE_INFO,
		rasterizationSamples = MSAA_SAMPLES,
		minSampleShading     = 1.0,
	}

	// LEQUAL + no depth write (matches gl.DepthFunc(gl.LEQUAL) & gl.DepthMask(gl.FALSE))
	depth_stencil := vk.PipelineDepthStencilStateCreateInfo {
		sType            = .PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO,
		depthTestEnable  = true,
		depthWriteEnable = false,
		depthCompareOp   = .LESS_OR_EQUAL,
	}

	color_blend_attachment := vk.PipelineColorBlendAttachmentState {
		colorWriteMask = {.R, .G, .B, .A},
		blendEnable    = false,
	}
	color_blend_attachments := [2]vk.PipelineColorBlendAttachmentState {
		color_blend_attachment,
		color_blend_attachment,
	}
	color_blending := vk.PipelineColorBlendStateCreateInfo {
		sType           = .PIPELINE_COLOR_BLEND_STATE_CREATE_INFO,
		attachmentCount = 2,
		pAttachments    = &color_blend_attachments[0],
	}

	// Push constant for skybox_vp (mat4) + Set 0 for cubemap sampler
	push_range := vk.PushConstantRange {
		stageFlags = {.VERTEX},
		offset     = 0,
		size       = size_of(matrix[4, 4]f32),
	}
	layout_info := vk.PipelineLayoutCreateInfo {
		sType                  = .PIPELINE_LAYOUT_CREATE_INFO,
		setLayoutCount         = 1,
		pSetLayouts            = &data.skybox_set_layout,
		pushConstantRangeCount = 1,
		pPushConstantRanges    = &push_range,
	}
	if res := vk.CreatePipelineLayout(
		init.device.vk_device,
		&layout_info,
		nil,
		&data.skybox_pipeline_layout,
	); res != .SUCCESS {
		log.fatalf("Failed to create skybox pipeline layout: [%v]", res)
		return
	}

	hdr_formats := [2]vk.Format{.R16G16B16A16_SFLOAT, .R16G16B16A16_SFLOAT}
	rendering_info := vk.PipelineRenderingCreateInfo {
		sType                   = .PIPELINE_RENDERING_CREATE_INFO,
		colorAttachmentCount    = 2,
		pColorAttachmentFormats = &hdr_formats[0],
		depthAttachmentFormat   = .D32_SFLOAT,
	}

	pipeline_info := vk.GraphicsPipelineCreateInfo {
		sType               = .GRAPHICS_PIPELINE_CREATE_INFO,
		stageCount          = 2,
		pStages             = &shader_stages[0],
		pVertexInputState   = &vertex_input_info,
		pInputAssemblyState = &input_assembly_info,
		pViewportState      = &viewport_state,
		pRasterizationState = &rasteriser,
		pMultisampleState   = &multisampling,
		pDepthStencilState  = &depth_stencil,
		pColorBlendState    = &color_blending,
		pDynamicState       = &dynamic_state,
		layout              = data.skybox_pipeline_layout,
		pNext               = &rendering_info,
	}

	if res := vk.CreateGraphicsPipelines(
		init.device.vk_device,
		0,
		1,
		&pipeline_info,
		nil,
		&data.skybox_pipeline,
	); res != .SUCCESS {
		log.fatalf("Failed to create skybox pipeline: [%v]", res)
		return
	}

	return true
}


create_command_pool :: proc(init: ^Init, data: ^RenderData) -> (ok: bool) {
	queue_family_index, queue_family_index_err := vkb.device_get_queue_index(
		init.device,
		.Graphics,
	)
	if queue_family_index_err != nil {
		fmt.eprintfln("Failed to get queue index: %#v", queue_family_index_err)
		return
	}

	create_info := vk.CommandPoolCreateInfo {
		sType            = .COMMAND_POOL_CREATE_INFO,
		flags            = {.RESET_COMMAND_BUFFER},
		queueFamilyIndex = queue_family_index,
	}

	if res := vk.CreateCommandPool(init.device.vk_device, &create_info, nil, &data.command_pool);
	   res != .SUCCESS {
		log.fatalf("Failed to create command pool: [%v]", res)
		return
	}

	return true
}

create_command_buffers :: proc(init: ^Init, data: ^RenderData) -> (ok: bool) {
	data.command_buffers = make([]vk.CommandBuffer, len(data.swapchain_images))
	defer if !ok {delete(data.command_buffers)}

	allocate_info := vk.CommandBufferAllocateInfo {
		sType              = .COMMAND_BUFFER_ALLOCATE_INFO,
		commandPool        = data.command_pool,
		level              = .PRIMARY,
		commandBufferCount = u32(len(data.command_buffers)),
	}

	if res := vk.AllocateCommandBuffers(
		init.device.vk_device,
		&allocate_info,
		raw_data(data.command_buffers),
	); res != .SUCCESS {
		log.fatalf("Failed to allocate command buffers: [%v]", res)
		return
	}

	return true
}

create_sync_objects :: proc(init: ^Init, data: ^RenderData) -> (ok: bool) {
	data.available_semaphores = make([]vk.Semaphore, MAX_FRAMES_IN_FLIGHT)
	data.finished_semaphores = make([]vk.Semaphore, init.swapchain.image_count)
	data.in_flight_fences = make([]vk.Fence, MAX_FRAMES_IN_FLIGHT)
	data.image_in_flight = make([]vk.Fence, init.swapchain.image_count)

	semaphore_info := vk.SemaphoreCreateInfo {
		sType = .SEMAPHORE_CREATE_INFO,
	}

	fence_info := vk.FenceCreateInfo {
		sType = .FENCE_CREATE_INFO,
		flags = {.SIGNALED},
	}

	for i in 0 ..< init.swapchain.image_count {
		if res := vk.CreateSemaphore(
			init.device.vk_device,
			&semaphore_info,
			nil,
			&data.finished_semaphores[i],
		); res != .SUCCESS {
			log.errorf("failed to create synchronization objects for a frame: [%v]", res)
			return
		}
	}

	for i in 0 ..< MAX_FRAMES_IN_FLIGHT {
		if res := vk.CreateSemaphore(
			init.device.vk_device,
			&semaphore_info,
			nil,
			&data.available_semaphores[i],
		); res != .SUCCESS {
			log.errorf("failed to create synchronization objects for a frame: [%v]", res)
			return
		}

		if res := vk.CreateFence(
			init.device.vk_device,
			&fence_info,
			nil,
			&data.in_flight_fences[i],
		); res != .SUCCESS {
			log.errorf("Failed to create \"in_flight\" fence: [%v]", res)
			return
		}
	}

	return true
}

recreate_swapchain :: proc(init: ^Init, data: ^RenderData) -> (ok: bool) {
	vk.DeviceWaitIdle(init.device.vk_device)

	vk.DestroyCommandPool(init.device.vk_device, data.command_pool, nil)

	delete(data.command_buffers)

	vkb.swapchain_destroy_image_views(init.swapchain, data.swapchain_image_views)
	delete(data.swapchain_images)
	delete(data.swapchain_image_views)

	if !create_swapchain(init, data) {return}
	if !create_command_pool(init, data) {return}
	if !create_command_buffers(init, data) {return}

	return true
}

vulkan_cleanup :: proc() {
	init := &vk_context.init
	data := &vk_context.data

	vk.DeviceWaitIdle(init.device.vk_device)

	for i in 0 ..< init.swapchain.image_count {
		vk.DestroySemaphore(init.device.vk_device, data.finished_semaphores[i], nil)
	}
	for i in 0 ..< MAX_FRAMES_IN_FLIGHT {
		vk.DestroySemaphore(init.device.vk_device, data.available_semaphores[i], nil)
		vk.DestroyFence(init.device.vk_device, data.in_flight_fences[i], nil)
	}
	delete(data.finished_semaphores)
	delete(data.available_semaphores)
	delete(data.in_flight_fences)
	delete(data.image_in_flight)

	vk.DestroyCommandPool(init.device.vk_device, data.command_pool, nil)
	delete(data.command_buffers)

	// Destroy bloom resources
	for i in 0 ..< 4 {
		vk_destroy_image(&data.bloom_mips[i])
	}
	vk_destroy_image(&data.hdr_resolve_image)
	vk_destroy_image(&data.msaa_bright_image)
	vk_destroy_image(&data.bright_resolve_image)
	vk.DestroySampler(init.device.vk_device, data.bloom_sampler, nil)
	vk.DestroyPipeline(init.device.vk_device, data.downsample_pipeline, nil)
	vk.DestroyPipeline(init.device.vk_device, data.upsample_pipeline, nil)
	vk.DestroyPipeline(init.device.vk_device, data.composite_pipeline, nil)
	vk.DestroyPipelineLayout(init.device.vk_device, data.bloom_pipeline_layout, nil)
	vk.DestroyDescriptorSetLayout(init.device.vk_device, data.bloom_set_layout, nil)

	// Destroy text resources
	vk.DestroyPipeline(init.device.vk_device, data.text_pipeline, nil)
	vk.DestroyPipelineLayout(init.device.vk_device, data.text_pipeline_layout, nil)
	vk.DestroyDescriptorSetLayout(init.device.vk_device, data.text_set_layout, nil)
	for i in 0 ..< MAX_FRAMES_IN_FLIGHT {
		vk_destroy_buffer(vk_context.allocator, &data.text_vertex_buffers[i])
		vk_destroy_buffer(vk_context.allocator, &data.text_index_buffers[i])
	}

	// Destroy shadow resources
	vk.DestroySampler(init.device.vk_device, data.shadow_sampler, nil)
	vk_destroy_image(&data.shadow_depth_image)
	for i in 0 ..< MAX_POINT_SHADOWS {
		for face in 0 ..< 6 {
			vk.DestroyImageView(init.device.vk_device, data.point_shadow_face_views[i][face], nil)
		}
		vk_destroy_image(&data.point_shadow_images[i])
	}
	vk.DestroyPipeline(init.device.vk_device, data.point_shadow_pipeline, nil)
	vk.DestroyPipeline(init.device.vk_device, data.shadow_pipeline, nil)
	vk.DestroyPipelineLayout(init.device.vk_device, data.shadow_pipeline_layout, nil)

	// Destroy skybox resources
	vk_destroy_texture(&data.skybox_cubemap)
	vk_destroy_buffer(vk_context.allocator, &data.skybox_cube.vertex_buffer)
	vk_destroy_buffer(vk_context.allocator, &data.skybox_cube.index_buffer)

	// Destroy pipelines & layouts
	vk.DestroyPipeline(init.device.vk_device, data.skybox_pipeline, nil)
	vk.DestroyPipelineLayout(init.device.vk_device, data.skybox_pipeline_layout, nil)
	vk.DestroyPipeline(init.device.vk_device, data.graphics_pipeline, nil)
	vk.DestroyPipelineLayout(init.device.vk_device, data.pipeline_layout, nil)

	// Destroy descriptors & SceneUBO buffers
	for i in 0 ..< MAX_FRAMES_IN_FLIGHT {
		vk.DestroyDescriptorPool(init.device.vk_device, data.frame_desc_pools[i], nil)
		vk_destroy_buffer(vk_context.allocator, &data.scene_ubo_buffers[i])
	}
	vk.DestroyDescriptorSetLayout(init.device.vk_device, data.scene_set_layout, nil)
	vk.DestroyDescriptorSetLayout(init.device.vk_device, data.material_set_layout, nil)
	vk.DestroyDescriptorSetLayout(init.device.vk_device, data.skybox_set_layout, nil)

	// Destroy depth image & swapchain
	vk_destroy_image(&data.msaa_color_image)
	vk_destroy_image(&data.depth_image)
	vkb.swapchain_destroy_image_views(init.swapchain, data.swapchain_image_views)
	delete(data.swapchain_image_views)
	delete(data.swapchain_images)
	vkb.destroy_swapchain(&init.swapchain)

	vma.DestroyAllocator(vk_context.allocator)

	vkb.destroy_device(&init.device)
	vkb.destroy_physical_device(&init.physical_device)
	vkb.destroy_surface(&init.instance, init.surface)
	vkb.destroy_instance(&init.instance)
}

init_vulkan :: proc(window: ^sdl.Window) -> (ok: bool) {
	vk_init := &vk_context.init
	vk_render_data := &vk_context.data

	if !device_initialization(vk_init) {return}
	if !create_swapchain(vk_init, vk_render_data) {return}
	if !get_queues(vk_init, vk_render_data) {return}
	if !create_descriptors_and_ubos(vk_init, vk_render_data) {return}
	if !create_graphics_pipeline(vk_init, vk_render_data) {return}
	if !create_skybox_pipeline(vk_init, vk_render_data) {return}
	if !create_command_pool(vk_init, vk_render_data) {return}
	if !create_shadow_pipelines(vk_init, vk_render_data) {return}
	if !create_bloom_pipelines(vk_init, vk_render_data) {return}
	if !vk_create_text_resources(vk_init, vk_render_data) {return}
	if !create_command_buffers(vk_init, vk_render_data) {return}
	if !create_sync_objects(vk_init, vk_render_data) {return}
	return true
}

vulkan_begin_drawing :: proc() {
	now := sdl.GetPerformanceCounter()
	ope_context.delta_time =
		f32(now - ope_context.last_counter) / f32(sdl.GetPerformanceFrequency())
	ope_context.last_counter = now

	vk_context.data.text_index_offset = 0
	vk_context.data.text_vertex_offset = 0

	process_inputs()

	w, h: i32
	sdl.GetWindowSizeInPixels(ope_context.window, &w, &h)
	if w <= 0 || h <= 0 do return

	init := &vk_context.init
	data := &vk_context.data

	vk.WaitForFences(
		init.device.vk_device,
		1,
		&data.in_flight_fences[data.current_frame],
		true,
		max(u64),
	)

	// Finish and submit any shadow passes recorded before begin_drawing()
	if data.shadow_cmd_recording {
		shadow_cmd := data.shadow_cmd_buffers[data.current_frame]
		assert(vk.EndCommandBuffer(shadow_cmd) == .SUCCESS)
		data.shadow_cmd_recording = false

		shadow_submit := vk.SubmitInfo {
			sType              = .SUBMIT_INFO,
			commandBufferCount = 1,
			pCommandBuffers    = &shadow_cmd,
		}
		assert(vk.QueueSubmit(data.graphics_queue, 1, &shadow_submit, 0) == .SUCCESS)
	}

	image_index: u32 = 0
	if res := vk.AcquireNextImageKHR(
		init.device.vk_device,
		init.swapchain.vk_swapchain,
		max(u64),
		data.available_semaphores[data.current_frame],
		0,
		&image_index,
	); res == .ERROR_OUT_OF_DATE_KHR {
		recreate_swapchain(init, data)
		return
	} else if res != .SUCCESS && res != .SUBOPTIMAL_KHR {
		log.errorf("Failed to acquire swap chain image: [%v]", res)
		return
	}

	if data.image_in_flight[image_index] != 0 {
		vk.WaitForFences(
			init.device.vk_device,
			1,
			&data.image_in_flight[image_index],
			true,
			max(u64),
		)
	}
	data.image_in_flight[image_index] = data.in_flight_fences[data.current_frame]
	data.current_image_index = image_index

	// Reset per-frame descriptor pool & update Scene UBO
	vk.ResetDescriptorPool(init.device.vk_device, data.frame_desc_pools[data.current_frame], {})

	view := get_view(&ope_context.camera)
	proj := get_proj(ope_context.window)
	data.scene_ubo.vp = proj * view
	data.scene_ubo.light_space_mat = data.light_space_mat
	data.scene_ubo.view_pos = ope_context.camera.position
	data.scene_ubo.num_of_point_lights = ope_context.num_of_point_lights
	data.scene_ubo.point_far_plane = POINT_SHADOW_FAR

	ubo_buf := &data.scene_ubo_buffers[data.current_frame]
	mem.copy(ubo_buf.info.pMappedData, &data.scene_ubo, size_of(SceneUBO))

	// Begin dynamic command buffer recording
	cmd := data.command_buffers[image_index]
	vk.ResetCommandBuffer(cmd, {})
	begin_info := vk.CommandBufferBeginInfo {
		sType = .COMMAND_BUFFER_BEGIN_INFO,
		flags = {.ONE_TIME_SUBMIT},
	}
	assert(vk.BeginCommandBuffer(cmd, &begin_info) == .SUCCESS)

	// Transition swapchain color & depth images
	vk_transition_image(
		cmd,
		data.swapchain_images[image_index],
		.UNDEFINED,
		.COLOR_ATTACHMENT_OPTIMAL,
	)
	vk_transition_image(cmd, data.msaa_color_image.image, .UNDEFINED, .COLOR_ATTACHMENT_OPTIMAL)
	vk_transition_image(
		cmd,
		data.depth_image.image,
		.UNDEFINED,
		.DEPTH_ATTACHMENT_OPTIMAL,
		{.DEPTH},
	)

	vk_transition_image(cmd, data.msaa_color_image.image, .UNDEFINED, .COLOR_ATTACHMENT_OPTIMAL)
	vk_transition_image(cmd, data.hdr_resolve_image.image, .UNDEFINED, .COLOR_ATTACHMENT_OPTIMAL)
	vk_transition_image(cmd, data.msaa_bright_image.image, .UNDEFINED, .COLOR_ATTACHMENT_OPTIMAL)
	vk_transition_image(
		cmd,
		data.bright_resolve_image.image,
		.UNDEFINED,
		.COLOR_ATTACHMENT_OPTIMAL,
	)
	vk_transition_image(
		cmd,
		data.depth_image.image,
		.UNDEFINED,
		.DEPTH_ATTACHMENT_OPTIMAL,
		{.DEPTH},
	)

	color_attachments := [2]vk.RenderingAttachmentInfo {
		{
			sType = .RENDERING_ATTACHMENT_INFO,
			imageView = data.msaa_color_image.view,
			imageLayout = .COLOR_ATTACHMENT_OPTIMAL,
			resolveMode = {.AVERAGE},
			resolveImageView = data.hdr_resolve_image.view,
			resolveImageLayout = .COLOR_ATTACHMENT_OPTIMAL,
			loadOp = .CLEAR,
			storeOp = .DONT_CARE,
			clearValue = {color = {float32 = {0.2, 0.3, 0.3, 1.0}}},
		},
		{
			sType = .RENDERING_ATTACHMENT_INFO,
			imageView = data.msaa_bright_image.view,
			imageLayout = .COLOR_ATTACHMENT_OPTIMAL,
			resolveMode = {.AVERAGE},
			resolveImageView = data.bright_resolve_image.view,
			resolveImageLayout = .COLOR_ATTACHMENT_OPTIMAL,
			loadOp = .CLEAR,
			storeOp = .DONT_CARE,
			clearValue = {color = {float32 = {0.0, 0.0, 0.0, 1.0}}},
		},
	}

	depth_attachment := vk.RenderingAttachmentInfo {
		sType = .RENDERING_ATTACHMENT_INFO,
		imageView = data.depth_image.view,
		imageLayout = .DEPTH_ATTACHMENT_OPTIMAL,
		loadOp = .CLEAR,
		storeOp = .DONT_CARE,
		clearValue = {depthStencil = {depth = 1.0, stencil = 0}},
	}

	rendering_info := vk.RenderingInfo {
		sType = .RENDERING_INFO,
		renderArea = {offset = {0, 0}, extent = init.swapchain.vk_extent},
		layerCount = 1,
		colorAttachmentCount = 2,
		pColorAttachments = &color_attachments[0],
		pDepthAttachment = &depth_attachment,
	}

	vk.CmdBeginRendering(cmd, &rendering_info)

	viewport := vk.Viewport {
		x        = 0.0,
		y        = f32(init.swapchain.vk_extent.height),
		width    = f32(init.swapchain.vk_extent.width),
		height   = -f32(init.swapchain.vk_extent.height),
		minDepth = 0.0,
		maxDepth = 1.0,
	}
	scissor := vk.Rect2D {
		offset = {0, 0},
		extent = init.swapchain.vk_extent,
	}

	vk.CmdSetViewport(cmd, 0, 1, &viewport)
	vk.CmdSetScissor(cmd, 0, 1, &scissor)
	vk.CmdBindPipeline(cmd, .GRAPHICS, data.graphics_pipeline)

	// Bind Set 0 (SceneUBO + shadowMap + pointShadowMaps[4])
	pool := data.frame_desc_pools[data.current_frame]
	set0_alloc := vk.DescriptorSetAllocateInfo {
		sType              = .DESCRIPTOR_SET_ALLOCATE_INFO,
		descriptorPool     = pool,
		descriptorSetCount = 1,
		pSetLayouts        = &data.scene_set_layout,
	}
	scene_set: vk.DescriptorSet
	assert(vk.AllocateDescriptorSets(init.device.vk_device, &set0_alloc, &scene_set) == .SUCCESS)

	ubo_info := vk.DescriptorBufferInfo {
		buffer = ubo_buf.buffer,
		offset = 0,
		range  = size_of(SceneUBO),
	}
	dir_shadow_info := vk.DescriptorImageInfo {
		sampler     = data.shadow_sampler,
		imageView   = data.shadow_depth_image.view,
		imageLayout = .SHADER_READ_ONLY_OPTIMAL,
	}
	pt_shadow_infos: [MAX_POINT_SHADOWS]vk.DescriptorImageInfo
	for i in 0 ..< MAX_POINT_SHADOWS {
		pt_shadow_infos[i] = vk.DescriptorImageInfo {
			sampler     = data.shadow_sampler,
			imageView   = data.point_shadow_images[i].view,
			imageLayout = .SHADER_READ_ONLY_OPTIMAL,
		}
	}

	writes := [3]vk.WriteDescriptorSet {
		{
			sType = .WRITE_DESCRIPTOR_SET,
			dstSet = scene_set,
			dstBinding = 0,
			descriptorCount = 1,
			descriptorType = .UNIFORM_BUFFER,
			pBufferInfo = &ubo_info,
		},
		{
			sType = .WRITE_DESCRIPTOR_SET,
			dstSet = scene_set,
			dstBinding = 1,
			descriptorCount = 1,
			descriptorType = .COMBINED_IMAGE_SAMPLER,
			pImageInfo = &dir_shadow_info,
		},
		{
			sType = .WRITE_DESCRIPTOR_SET,
			dstSet = scene_set,
			dstBinding = 2,
			descriptorCount = MAX_POINT_SHADOWS,
			descriptorType = .COMBINED_IMAGE_SAMPLER,
			pImageInfo = &pt_shadow_infos[0],
		},
	}
	vk.UpdateDescriptorSets(init.device.vk_device, u32(len(writes)), &writes[0], 0, nil)
	vk.CmdBindDescriptorSets(cmd, .GRAPHICS, data.pipeline_layout, 0, 1, &scene_set, 0, nil)

	data.frame_active = true
}

vulkan_end_drawing :: proc() {
	init := &vk_context.init
	data := &vk_context.data

	if data.frame_active {
		data.frame_active = false
		image_index := data.current_image_index
		cmd := data.command_buffers[image_index]

		vk.CmdEndRendering(cmd)

		// Transition resolved HDR & bright targets for sampling
		vk_transition_image(
			cmd,
			data.hdr_resolve_image.image,
			.COLOR_ATTACHMENT_OPTIMAL,
			.SHADER_READ_ONLY_OPTIMAL,
		)
		vk_transition_image(
			cmd,
			data.bright_resolve_image.image,
			.COLOR_ATTACHMENT_OPTIMAL,
			.SHADER_READ_ONLY_OPTIMAL,
		)

		pool := data.frame_desc_pools[data.current_frame]

		// 1. Downsample chain (bright_resolve -> bloom_mips[0..3])
		vk.CmdBindPipeline(cmd, .GRAPHICS, data.downsample_pipeline)
		mw := init.swapchain.vk_extent.width
		mh := init.swapchain.vk_extent.height
		mip_sizes: [4][2]u32

		for i in 0 ..< 4 {
			mw = max(1, mw / 2)
			mh = max(1, mh / 2)
			mip_sizes[i] = {mw, mh}
			src_view := i == 0 ? data.bright_resolve_image.view : data.bloom_mips[i - 1].view

			vk_transition_image(
				cmd,
				data.bloom_mips[i].image,
				.UNDEFINED,
				.COLOR_ATTACHMENT_OPTIMAL,
			)

			att := vk.RenderingAttachmentInfo {
				sType       = .RENDERING_ATTACHMENT_INFO,
				imageView   = data.bloom_mips[i].view,
				imageLayout = .COLOR_ATTACHMENT_OPTIMAL,
				loadOp      = .DONT_CARE,
				storeOp     = .STORE,
			}
			rend := vk.RenderingInfo {
				sType                = .RENDERING_INFO,
				renderArea           = {{0, 0}, {mw, mh}},
				layerCount           = 1,
				colorAttachmentCount = 1,
				pColorAttachments    = &att,
			}
			vk.CmdBeginRendering(cmd, &rend)

			vp := vk.Viewport{0, 0, f32(mw), f32(mh), 0, 1}
			sc := vk.Rect2D{{0, 0}, {mw, mh}}
			vk.CmdSetViewport(cmd, 0, 1, &vp)
			vk.CmdSetScissor(cmd, 0, 1, &sc)

			set: vk.DescriptorSet
			alloc_info := vk.DescriptorSetAllocateInfo {
				sType              = .DESCRIPTOR_SET_ALLOCATE_INFO,
				descriptorPool     = pool,
				descriptorSetCount = 1,
				pSetLayouts        = &data.bloom_set_layout,
			}
			assert(vk.AllocateDescriptorSets(init.device.vk_device, &alloc_info, &set) == .SUCCESS)

			img0 := vk.DescriptorImageInfo{data.bloom_sampler, src_view, .SHADER_READ_ONLY_OPTIMAL}
			writes := [2]vk.WriteDescriptorSet {
				{
					sType = .WRITE_DESCRIPTOR_SET,
					dstSet = set,
					dstBinding = 0,
					descriptorCount = 1,
					descriptorType = .COMBINED_IMAGE_SAMPLER,
					pImageInfo = &img0,
				},
				{
					sType = .WRITE_DESCRIPTOR_SET,
					dstSet = set,
					dstBinding = 1,
					descriptorCount = 1,
					descriptorType = .COMBINED_IMAGE_SAMPLER,
					pImageInfo = &img0,
				},
			}
			vk.UpdateDescriptorSets(init.device.vk_device, 2, &writes[0], 0, nil)
			vk.CmdBindDescriptorSets(
				cmd,
				.GRAPHICS,
				data.bloom_pipeline_layout,
				0,
				1,
				&set,
				0,
				nil,
			)

			dpc := BloomPushConstants {
				is_first_downsample = i == 0 ? 1 : 0,
			}
			vk.CmdPushConstants(
				cmd,
				data.bloom_pipeline_layout,
				{.FRAGMENT},
				0,
				size_of(BloomPushConstants),
				&dpc,
			)
			vk.CmdDraw(cmd, 3, 1, 0, 0)

			vk.CmdEndRendering(cmd)
			vk_transition_image(
				cmd,
				data.bloom_mips[i].image,
				.COLOR_ATTACHMENT_OPTIMAL,
				.SHADER_READ_ONLY_OPTIMAL,
			)
		}

		// 2. Additive upsample chain (mip 3 -> 2 -> 1 -> 0)
		vk.CmdBindPipeline(cmd, .GRAPHICS, data.upsample_pipeline)
		for i := 3; i > 0; i -= 1 {
			dst_idx := i - 1
			dw := mip_sizes[dst_idx][0]
			dh := mip_sizes[dst_idx][1]

			vk_transition_image(
				cmd,
				data.bloom_mips[dst_idx].image,
				.SHADER_READ_ONLY_OPTIMAL,
				.COLOR_ATTACHMENT_OPTIMAL,
			)

			att := vk.RenderingAttachmentInfo {
				sType       = .RENDERING_ATTACHMENT_INFO,
				imageView   = data.bloom_mips[dst_idx].view,
				imageLayout = .COLOR_ATTACHMENT_OPTIMAL,
				loadOp      = .LOAD,
				storeOp     = .STORE,
			}
			rend := vk.RenderingInfo {
				sType                = .RENDERING_INFO,
				renderArea           = {{0, 0}, {dw, dh}},
				layerCount           = 1,
				colorAttachmentCount = 1,
				pColorAttachments    = &att,
			}
			vk.CmdBeginRendering(cmd, &rend)

			vp := vk.Viewport{0, 0, f32(dw), f32(dh), 0, 1}
			sc := vk.Rect2D{{0, 0}, {dw, dh}}
			vk.CmdSetViewport(cmd, 0, 1, &vp)
			vk.CmdSetScissor(cmd, 0, 1, &sc)

			set: vk.DescriptorSet
			alloc_info := vk.DescriptorSetAllocateInfo {
				sType              = .DESCRIPTOR_SET_ALLOCATE_INFO,
				descriptorPool     = pool,
				descriptorSetCount = 1,
				pSetLayouts        = &data.bloom_set_layout,
			}
			assert(vk.AllocateDescriptorSets(init.device.vk_device, &alloc_info, &set) == .SUCCESS)

			img0 := vk.DescriptorImageInfo {
				data.bloom_sampler,
				data.bloom_mips[i].view,
				.SHADER_READ_ONLY_OPTIMAL,
			}
			writes := [2]vk.WriteDescriptorSet {
				{
					sType = .WRITE_DESCRIPTOR_SET,
					dstSet = set,
					dstBinding = 0,
					descriptorCount = 1,
					descriptorType = .COMBINED_IMAGE_SAMPLER,
					pImageInfo = &img0,
				},
				{
					sType = .WRITE_DESCRIPTOR_SET,
					dstSet = set,
					dstBinding = 1,
					descriptorCount = 1,
					descriptorType = .COMBINED_IMAGE_SAMPLER,
					pImageInfo = &img0,
				},
			}
			vk.UpdateDescriptorSets(init.device.vk_device, 2, &writes[0], 0, nil)
			vk.CmdBindDescriptorSets(
				cmd,
				.GRAPHICS,
				data.bloom_pipeline_layout,
				0,
				1,
				&set,
				0,
				nil,
			)

			upc := BloomPushConstants {
				filter_radius = 0.025,
			}
			vk.CmdPushConstants(
				cmd,
				data.bloom_pipeline_layout,
				{.FRAGMENT},
				0,
				size_of(BloomPushConstants),
				&upc,
			)
			vk.CmdDraw(cmd, 3, 1, 0, 0)

			vk.CmdEndRendering(cmd)
			vk_transition_image(
				cmd,
				data.bloom_mips[dst_idx].image,
				.COLOR_ATTACHMENT_OPTIMAL,
				.SHADER_READ_ONLY_OPTIMAL,
			)
		}

		// 3. Final Tone-Mapping Composite onto Swapchain
		vk_transition_image(
			cmd,
			data.swapchain_images[image_index],
			.UNDEFINED,
			.COLOR_ATTACHMENT_OPTIMAL,
		)
		comp_att := vk.RenderingAttachmentInfo {
			sType       = .RENDERING_ATTACHMENT_INFO,
			imageView   = data.swapchain_image_views[image_index],
			imageLayout = .COLOR_ATTACHMENT_OPTIMAL,
			loadOp      = .DONT_CARE,
			storeOp     = .STORE,
		}
		comp_rend := vk.RenderingInfo {
			sType                = .RENDERING_INFO,
			renderArea           = {{0, 0}, init.swapchain.vk_extent},
			layerCount           = 1,
			colorAttachmentCount = 1,
			pColorAttachments    = &comp_att,
		}
		vk.CmdBeginRendering(cmd, &comp_rend)

		full_vp := vk.Viewport {
			0,
			0,
			f32(init.swapchain.vk_extent.width),
			f32(init.swapchain.vk_extent.height),
			0,
			1,
		}
		full_sc := vk.Rect2D{{0, 0}, init.swapchain.vk_extent}
		vk.CmdBindPipeline(cmd, .GRAPHICS, data.composite_pipeline)
		vk.CmdSetViewport(cmd, 0, 1, &full_vp)
		vk.CmdSetScissor(cmd, 0, 1, &full_sc)

		comp_set: vk.DescriptorSet
		comp_alloc := vk.DescriptorSetAllocateInfo {
			sType              = .DESCRIPTOR_SET_ALLOCATE_INFO,
			descriptorPool     = pool,
			descriptorSetCount = 1,
			pSetLayouts        = &data.bloom_set_layout,
		}
		assert(
			vk.AllocateDescriptorSets(init.device.vk_device, &comp_alloc, &comp_set) == .SUCCESS,
		)

		hdr_info := vk.DescriptorImageInfo {
			data.bloom_sampler,
			data.hdr_resolve_image.view,
			.SHADER_READ_ONLY_OPTIMAL,
		}
		bloom_info := vk.DescriptorImageInfo {
			data.bloom_sampler,
			data.bloom_mips[0].view,
			.SHADER_READ_ONLY_OPTIMAL,
		}
		comp_writes := [2]vk.WriteDescriptorSet {
			{
				sType = .WRITE_DESCRIPTOR_SET,
				dstSet = comp_set,
				dstBinding = 0,
				descriptorCount = 1,
				descriptorType = .COMBINED_IMAGE_SAMPLER,
				pImageInfo = &hdr_info,
			},
			{
				sType = .WRITE_DESCRIPTOR_SET,
				dstSet = comp_set,
				dstBinding = 1,
				descriptorCount = 1,
				descriptorType = .COMBINED_IMAGE_SAMPLER,
				pImageInfo = &bloom_info,
			},
		}
		vk.UpdateDescriptorSets(init.device.vk_device, 2, &comp_writes[0], 0, nil)
		vk.CmdBindDescriptorSets(
			cmd,
			.GRAPHICS,
			data.bloom_pipeline_layout,
			0,
			1,
			&comp_set,
			0,
			nil,
		)

		cpc := BloomPushConstants {
			bloom_intensity = 0.45,
			exposure        = 1.1,
		}
		vk.CmdPushConstants(
			cmd,
			data.bloom_pipeline_layout,
			{.FRAGMENT},
			0,
			size_of(BloomPushConstants),
			&cpc,
		)
		vk.CmdDraw(cmd, 3, 1, 0, 0)

		data.frame_active = true
		flush_text_batch()
		data.frame_active = false

		vk.CmdEndRendering(cmd)
		vk_transition_image(
			cmd,
			data.swapchain_images[image_index],
			.COLOR_ATTACHMENT_OPTIMAL,
			.PRESENT_SRC_KHR,
		)

		assert(vk.EndCommandBuffer(cmd) == .SUCCESS)

		vk.ResetFences(init.device.vk_device, 1, &data.in_flight_fences[data.current_frame])

		wait_stage := vk.PipelineStageFlags{.COLOR_ATTACHMENT_OUTPUT}
		submit_info := vk.SubmitInfo {
			sType                = .SUBMIT_INFO,
			waitSemaphoreCount   = 1,
			pWaitSemaphores      = &data.available_semaphores[data.current_frame],
			pWaitDstStageMask    = &wait_stage,
			commandBufferCount   = 1,
			pCommandBuffers      = &cmd,
			signalSemaphoreCount = 1,
			pSignalSemaphores    = &data.finished_semaphores[image_index],
		}
		assert(
			vk.QueueSubmit(
				data.graphics_queue,
				1,
				&submit_info,
				data.in_flight_fences[data.current_frame],
			) ==
			.SUCCESS,
		)

		present_info := vk.PresentInfoKHR {
			sType              = .PRESENT_INFO_KHR,
			waitSemaphoreCount = 1,
			pWaitSemaphores    = &data.finished_semaphores[image_index],
			swapchainCount     = 1,
			pSwapchains        = &init.swapchain.vk_swapchain,
			pImageIndices      = &image_index,
		}
		res := vk.QueuePresentKHR(data.present_queue, &present_info)
		if res == .ERROR_OUT_OF_DATE_KHR || res == .SUBOPTIMAL_KHR {
			recreate_swapchain(init, data)
		}

		data.current_frame = (data.current_frame + 1) % MAX_FRAMES_IN_FLIGHT
	}

	poll_events()
}


vk_device :: proc() -> vk.Device {
	return vk_context.init.device.vk_device
}

create_shadow_pipelines :: proc(init: ^Init, data: ^RenderData) -> (ok: bool) {
	dev := init.device.vk_device

	// 1. Allocate per-frame shadow command buffers
	cmd_alloc := vk.CommandBufferAllocateInfo {
		sType              = .COMMAND_BUFFER_ALLOCATE_INFO,
		commandPool        = data.command_pool,
		level              = .PRIMARY,
		commandBufferCount = MAX_FRAMES_IN_FLIGHT,
	}
	if res := vk.AllocateCommandBuffers(dev, &cmd_alloc, &data.shadow_cmd_buffers[0]);
	   res != .SUCCESS {
		log.fatalf("Failed to allocate shadow command buffers: [%v]", res)
		return
	}

	// 2. Shadow Sampler (Clamp to white border)
	sampler_info := vk.SamplerCreateInfo {
		sType         = .SAMPLER_CREATE_INFO,
		magFilter     = .NEAREST,
		minFilter     = .NEAREST,
		mipmapMode    = .NEAREST,
		addressModeU  = .CLAMP_TO_BORDER,
		addressModeV  = .CLAMP_TO_BORDER,
		addressModeW  = .CLAMP_TO_EDGE,
		borderColor   = .FLOAT_OPAQUE_WHITE,
		maxAnisotropy = 1.0,
		maxLod        = 1.0,
	}
	if res := vk.CreateSampler(dev, &sampler_info, nil, &data.shadow_sampler); res != .SUCCESS {
		log.fatalf("Failed to create shadow sampler: [%v]", res)
		return
	}

	// 3. Directional Depth Image + Point Shadow Cubemaps + Per-Face 2D Views
	data.shadow_depth_image = vk_create_image(
		SHADOW_WIDTH,
		SHADOW_HEIGHT,
		.D32_SFLOAT,
		{.DEPTH_STENCIL_ATTACHMENT, .SAMPLED},
	)

	for i in 0 ..< MAX_POINT_SHADOWS {
		data.point_shadow_images[i] = vk_create_image(
			SHADOW_WIDTH,
			SHADOW_WIDTH,
			.D32_SFLOAT,
			{.DEPTH_STENCIL_ATTACHMENT, .SAMPLED},
			array_layers = 6,
			flags = {.CUBE_COMPATIBLE},
		)
		for face in 0 ..< 6 {
			face_view_info := vk.ImageViewCreateInfo {
				sType = .IMAGE_VIEW_CREATE_INFO,
				image = data.point_shadow_images[i].image,
				viewType = .D2,
				format = .D32_SFLOAT,
				subresourceRange = {
					aspectMask = {.DEPTH},
					baseMipLevel = 0,
					levelCount = 1,
					baseArrayLayer = u32(face),
					layerCount = 1,
				},
			}
			if res := vk.CreateImageView(
				dev,
				&face_view_info,
				nil,
				&data.point_shadow_face_views[i][face],
			); res != .SUCCESS {
				log.fatalf("Failed to create point shadow face view: [%v]", res)
				return
			}
		}
	}

	// Transition all shadow images to SHADER_READ_ONLY_OPTIMAL initially so unused slots are valid
	immediate_submit(data, proc(cmd: vk.CommandBuffer, ptr: rawptr) {
		d := cast(^RenderData)ptr
		vk_transition_depth_layer(
			cmd,
			d.shadow_depth_image.image,
			.UNDEFINED,
			.SHADER_READ_ONLY_OPTIMAL,
		)
		for i in 0 ..< MAX_POINT_SHADOWS {
			vk_transition_depth_layer(
				cmd,
				d.point_shadow_images[i].image,
				.UNDEFINED,
				.SHADER_READ_ONLY_OPTIMAL,
				0,
				6,
			)
		}
	})

	// 4. Shared Shadow Pipeline Layout (Push Constants only)
	push_range := vk.PushConstantRange {
		stageFlags = {.VERTEX, .FRAGMENT},
		offset     = 0,
		size       = size_of(ShadowPushConstants),
	}
	layout_info := vk.PipelineLayoutCreateInfo {
		sType                  = .PIPELINE_LAYOUT_CREATE_INFO,
		pushConstantRangeCount = 1,
		pPushConstantRanges    = &push_range,
	}
	if res := vk.CreatePipelineLayout(dev, &layout_info, nil, &data.shadow_pipeline_layout);
	   res != .SUCCESS {
		log.fatalf("Failed to create shadow pipeline layout: [%v]", res)
		return
	}

	// Shared Pipeline States (Position-only Vertex Input, 1x MSAA, Depth-Only)
	binding_desc := vk.VertexInputBindingDescription {
		binding   = 0,
		stride    = size_of(Vertex),
		inputRate = .VERTEX,
	}
	pos_attr := vk.VertexInputAttributeDescription {
		binding  = 0,
		location = 0,
		format   = .R32G32B32_SFLOAT,
		offset   = u32(offset_of(Vertex, pos)),
	}
	vertex_input := vk.PipelineVertexInputStateCreateInfo {
		sType                           = .PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
		vertexBindingDescriptionCount   = 1,
		pVertexBindingDescriptions      = &binding_desc,
		vertexAttributeDescriptionCount = 1,
		pVertexAttributeDescriptions    = &pos_attr,
	}
	input_assembly := vk.PipelineInputAssemblyStateCreateInfo {
		sType    = .PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO,
		topology = .TRIANGLE_LIST,
	}
	dynamic_states := [2]vk.DynamicState{.VIEWPORT, .SCISSOR}
	dynamic_state := vk.PipelineDynamicStateCreateInfo {
		sType             = .PIPELINE_DYNAMIC_STATE_CREATE_INFO,
		dynamicStateCount = 2,
		pDynamicStates    = &dynamic_states[0],
	}
	viewport_state := vk.PipelineViewportStateCreateInfo {
		sType         = .PIPELINE_VIEWPORT_STATE_CREATE_INFO,
		viewportCount = 1,
		scissorCount  = 1,
	}
	rasterizer := vk.PipelineRasterizationStateCreateInfo {
		sType                   = .PIPELINE_RASTERIZATION_STATE_CREATE_INFO,
		polygonMode             = .FILL,
		lineWidth               = 1.0,
		cullMode                = {.BACK},
		frontFace               = .CLOCKWISE,
		depthBiasEnable         = true,
		depthBiasConstantFactor = 1.25,
		depthBiasSlopeFactor    = 1.75,
	}
	multisampling := vk.PipelineMultisampleStateCreateInfo {
		sType                = .PIPELINE_MULTISAMPLE_STATE_CREATE_INFO,
		rasterizationSamples = {._1},
		minSampleShading     = 1.0,
	}
	depth_stencil := vk.PipelineDepthStencilStateCreateInfo {
		sType            = .PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO,
		depthTestEnable  = true,
		depthWriteEnable = true,
		depthCompareOp   = .LESS,
	}
	rendering_info := vk.PipelineRenderingCreateInfo {
		sType                 = .PIPELINE_RENDERING_CREATE_INFO,
		depthAttachmentFormat = .D32_SFLOAT,
	}

	// 5. Directional Shadow Pipeline (Vertex-only)
	dir_code := #load("../shaders/shadow.spv")
	dir_module := create_shader_module(init, dir_code) or_return
	defer vk.DestroyShaderModule(dev, dir_module, nil)

	dir_stage := vk.PipelineShaderStageCreateInfo {
		sType  = .PIPELINE_SHADER_STAGE_CREATE_INFO,
		stage  = {.VERTEX},
		module = dir_module,
		pName  = "vertMain",
	}
	dir_pipe_info := vk.GraphicsPipelineCreateInfo {
		sType               = .GRAPHICS_PIPELINE_CREATE_INFO,
		stageCount          = 1,
		pStages             = &dir_stage,
		pVertexInputState   = &vertex_input,
		pInputAssemblyState = &input_assembly,
		pViewportState      = &viewport_state,
		pRasterizationState = &rasterizer,
		pMultisampleState   = &multisampling,
		pDepthStencilState  = &depth_stencil,
		pDynamicState       = &dynamic_state,
		layout              = data.shadow_pipeline_layout,
		pNext               = &rendering_info,
	}
	if res := vk.CreateGraphicsPipelines(dev, 0, 1, &dir_pipe_info, nil, &data.shadow_pipeline);
	   res != .SUCCESS {
		log.fatalf("Failed to create directional shadow pipeline: [%v]", res)
		return
	}

	// 6. Point Shadow Pipeline (Vertex + Fragment writing SV_Depth)
	pt_code := #load("../shaders/point_shadow.spv")
	pt_module := create_shader_module(init, pt_code) or_return
	defer vk.DestroyShaderModule(dev, pt_module, nil)

	pt_stages := [2]vk.PipelineShaderStageCreateInfo {
		{
			sType = .PIPELINE_SHADER_STAGE_CREATE_INFO,
			stage = {.VERTEX},
			module = pt_module,
			pName = "vertMain",
		},
		{
			sType = .PIPELINE_SHADER_STAGE_CREATE_INFO,
			stage = {.FRAGMENT},
			module = pt_module,
			pName = "fragMain",
		},
	}
	pt_pipe_info := dir_pipe_info
	pt_pipe_info.stageCount = 2
	pt_pipe_info.pStages = &pt_stages[0]

	if res := vk.CreateGraphicsPipelines(
		dev,
		0,
		1,
		&pt_pipe_info,
		nil,
		&data.point_shadow_pipeline,
	); res != .SUCCESS {
		log.fatalf("Failed to create point shadow pipeline: [%v]", res)
		return
	}

	return true
}

BloomPushConstants :: struct {
	filter_radius:       f32,
	bloom_intensity:     f32,
	exposure:            f32,
	is_first_downsample: i32,
}

create_bloom_pipelines :: proc(init: ^Init, data: ^RenderData) -> (ok: bool) {
	dev := init.device.vk_device

	sampler_info := vk.SamplerCreateInfo {
		sType        = .SAMPLER_CREATE_INFO,
		magFilter    = .LINEAR,
		minFilter    = .LINEAR,
		mipmapMode   = .NEAREST,
		addressModeU = .CLAMP_TO_EDGE,
		addressModeV = .CLAMP_TO_EDGE,
		addressModeW = .CLAMP_TO_EDGE,
		maxLod       = 1.0,
	}
	if vk.CreateSampler(dev, &sampler_info, nil, &data.bloom_sampler) != .SUCCESS do return

	bindings := [2]vk.DescriptorSetLayoutBinding {
		{
			binding = 0,
			descriptorType = .COMBINED_IMAGE_SAMPLER,
			descriptorCount = 1,
			stageFlags = {.FRAGMENT},
		},
		{
			binding = 1,
			descriptorType = .COMBINED_IMAGE_SAMPLER,
			descriptorCount = 1,
			stageFlags = {.FRAGMENT},
		},
	}
	set_info := vk.DescriptorSetLayoutCreateInfo {
		sType        = .DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
		bindingCount = 2,
		pBindings    = &bindings[0],
	}
	if vk.CreateDescriptorSetLayout(dev, &set_info, nil, &data.bloom_set_layout) != .SUCCESS do return

	push_range := vk.PushConstantRange {
		stageFlags = {.FRAGMENT},
		offset     = 0,
		size       = size_of(BloomPushConstants),
	}
	layout_info := vk.PipelineLayoutCreateInfo {
		sType                  = .PIPELINE_LAYOUT_CREATE_INFO,
		setLayoutCount         = 1,
		pSetLayouts            = &data.bloom_set_layout,
		pushConstantRangeCount = 1,
		pPushConstantRanges    = &push_range,
	}
	if vk.CreatePipelineLayout(dev, &layout_info, nil, &data.bloom_pipeline_layout) != .SUCCESS do return

	bloom_code := #load("../shaders/bloom.spv")
	bloom_module := create_shader_module(init, bloom_code) or_return
	defer vk.DestroyShaderModule(dev, bloom_module, nil)

	vertex_input := vk.PipelineVertexInputStateCreateInfo {
		sType = .PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
	}
	input_assembly := vk.PipelineInputAssemblyStateCreateInfo {
		sType    = .PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO,
		topology = .TRIANGLE_LIST,
	}
	dynamic_states := [2]vk.DynamicState{.VIEWPORT, .SCISSOR}
	dynamic_state := vk.PipelineDynamicStateCreateInfo {
		sType             = .PIPELINE_DYNAMIC_STATE_CREATE_INFO,
		dynamicStateCount = 2,
		pDynamicStates    = &dynamic_states[0],
	}
	viewport_state := vk.PipelineViewportStateCreateInfo {
		sType         = .PIPELINE_VIEWPORT_STATE_CREATE_INFO,
		viewportCount = 1,
		scissorCount  = 1,
	}
	rasterizer := vk.PipelineRasterizationStateCreateInfo {
		sType       = .PIPELINE_RASTERIZATION_STATE_CREATE_INFO,
		polygonMode = .FILL,
		lineWidth   = 1.0,
	}
	multisampling := vk.PipelineMultisampleStateCreateInfo {
		sType                = .PIPELINE_MULTISAMPLE_STATE_CREATE_INFO,
		rasterizationSamples = {._1},
	}
	depth_stencil := vk.PipelineDepthStencilStateCreateInfo {
		sType = .PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO,
	}
	blend_att := vk.PipelineColorBlendAttachmentState {
		colorWriteMask = {.R, .G, .B, .A},
	}
	blending := vk.PipelineColorBlendStateCreateInfo {
		sType           = .PIPELINE_COLOR_BLEND_STATE_CREATE_INFO,
		attachmentCount = 1,
		pAttachments    = &blend_att,
	}

	// Downsample pipeline (overwrite)
	down_stages := [2]vk.PipelineShaderStageCreateInfo {
		{
			sType = .PIPELINE_SHADER_STAGE_CREATE_INFO,
			stage = {.VERTEX},
			module = bloom_module,
			pName = "vertMain",
		},
		{
			sType = .PIPELINE_SHADER_STAGE_CREATE_INFO,
			stage = {.FRAGMENT},
			module = bloom_module,
			pName = "fragDownsample",
		},
	}
	hdr_fmt := vk.Format.R16G16B16A16_SFLOAT
	hdr_rend := vk.PipelineRenderingCreateInfo {
		sType                   = .PIPELINE_RENDERING_CREATE_INFO,
		colorAttachmentCount    = 1,
		pColorAttachmentFormats = &hdr_fmt,
	}
	down_info := vk.GraphicsPipelineCreateInfo {
		sType               = .GRAPHICS_PIPELINE_CREATE_INFO,
		stageCount          = 2,
		pStages             = &down_stages[0],
		pVertexInputState   = &vertex_input,
		pInputAssemblyState = &input_assembly,
		pViewportState      = &viewport_state,
		pRasterizationState = &rasterizer,
		pMultisampleState   = &multisampling,
		pDepthStencilState  = &depth_stencil,
		pColorBlendState    = &blending,
		pDynamicState       = &dynamic_state,
		layout              = data.bloom_pipeline_layout,
		pNext               = &hdr_rend,
	}
	if vk.CreateGraphicsPipelines(dev, 0, 1, &down_info, nil, &data.downsample_pipeline) != .SUCCESS do return

	// Upsample pipeline (additive blend onto higher mip: loadOp = .LOAD)
	add_att := vk.PipelineColorBlendAttachmentState {
		blendEnable         = true,
		srcColorBlendFactor = .ONE,
		dstColorBlendFactor = .ONE,
		colorBlendOp        = .ADD,
		srcAlphaBlendFactor = .ONE,
		dstAlphaBlendFactor = .ONE,
		alphaBlendOp        = .ADD,
		colorWriteMask      = {.R, .G, .B, .A},
	}
	add_blending := vk.PipelineColorBlendStateCreateInfo {
		sType           = .PIPELINE_COLOR_BLEND_STATE_CREATE_INFO,
		attachmentCount = 1,
		pAttachments    = &add_att,
	}
	up_stages := down_stages
	up_stages[1].pName = "fragUpsample"
	up_info := down_info
	up_info.pStages = &up_stages[0]
	up_info.pColorBlendState = &add_blending
	if vk.CreateGraphicsPipelines(dev, 0, 1, &up_info, nil, &data.upsample_pipeline) != .SUCCESS do return

	// Composite pipeline (tone-map onto swapchain)
	comp_stages := down_stages
	comp_stages[1].pName = "fragComposite"
	comp_rend := vk.PipelineRenderingCreateInfo {
		sType                   = .PIPELINE_RENDERING_CREATE_INFO,
		colorAttachmentCount    = 1,
		pColorAttachmentFormats = &init.swapchain.vk_image_format,
	}
	comp_info := down_info
	comp_info.pStages = &comp_stages[0]
	comp_info.pNext = &comp_rend
	if vk.CreateGraphicsPipelines(dev, 0, 1, &comp_info, nil, &data.composite_pipeline) != .SUCCESS do return

	return true
}
