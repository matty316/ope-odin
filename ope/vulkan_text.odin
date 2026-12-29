package ope

import "core:mem"
import vk "vendor:vulkan"

MAX_TEXT_QUADS :: 4096

TextPushConstants :: struct {
	screen_size: [2]f32,
}

vk_create_text_resources :: proc(init: ^Init, data: ^RenderData) -> (ok: bool) {
	dev := init.device.vk_device

	binding := vk.DescriptorSetLayoutBinding {
		binding         = 0,
		descriptorType  = .COMBINED_IMAGE_SAMPLER,
		descriptorCount = 1,
		stageFlags      = {.FRAGMENT},
	}
	set_info := vk.DescriptorSetLayoutCreateInfo {
		sType        = .DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
		bindingCount = 1,
		pBindings    = &binding,
	}
	if vk.CreateDescriptorSetLayout(dev, &set_info, nil, &data.text_set_layout) != .SUCCESS do return

	push_range := vk.PushConstantRange {
		stageFlags = {.VERTEX},
		offset     = 0,
		size       = size_of(TextPushConstants),
	}
	layout_info := vk.PipelineLayoutCreateInfo {
		sType                  = .PIPELINE_LAYOUT_CREATE_INFO,
		setLayoutCount         = 1,
		pSetLayouts            = &data.text_set_layout,
		pushConstantRangeCount = 1,
		pPushConstantRanges    = &push_range,
	}
	if vk.CreatePipelineLayout(dev, &layout_info, nil, &data.text_pipeline_layout) != .SUCCESS do return

	text_code := #load("../shaders/text.spv")
	text_module := create_shader_module(init, text_code) or_return
	defer vk.DestroyShaderModule(dev, text_module, nil)

	stages := [2]vk.PipelineShaderStageCreateInfo {
		{
			sType = .PIPELINE_SHADER_STAGE_CREATE_INFO,
			stage = {.VERTEX},
			module = text_module,
			pName = "vertMain",
		},
		{
			sType = .PIPELINE_SHADER_STAGE_CREATE_INFO,
			stage = {.FRAGMENT},
			module = text_module,
			pName = "fragMain",
		},
	}

	bind_desc := vk.VertexInputBindingDescription {
		binding   = 0,
		stride    = size_of(TextVertex),
		inputRate = .VERTEX,
	}
	attr_descs := [3]vk.VertexInputAttributeDescription {
		{
			location = 0,
			binding = 0,
			format = .R32G32_SFLOAT,
			offset = u32(offset_of(TextVertex, pos)),
		},
		{
			location = 1,
			binding = 0,
			format = .R32G32_SFLOAT,
			offset = u32(offset_of(TextVertex, uv)),
		},
		{
			location = 2,
			binding = 0,
			format = .R32G32B32A32_SFLOAT,
			offset = u32(offset_of(TextVertex, color)),
		},
	}
	vertex_input := vk.PipelineVertexInputStateCreateInfo {
		sType                           = .PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO,
		vertexBindingDescriptionCount   = 1,
		pVertexBindingDescriptions      = &bind_desc,
		vertexAttributeDescriptionCount = 3,
		pVertexAttributeDescriptions    = &attr_descs[0],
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
		cullMode    = {},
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
		blendEnable         = true,
		srcColorBlendFactor = .SRC_ALPHA,
		dstColorBlendFactor = .ONE_MINUS_SRC_ALPHA,
		colorBlendOp        = .ADD,
		srcAlphaBlendFactor = .ONE,
		dstAlphaBlendFactor = .ONE_MINUS_SRC_ALPHA,
		alphaBlendOp        = .ADD,
		colorWriteMask      = {.R, .G, .B, .A},
	}
	blending := vk.PipelineColorBlendStateCreateInfo {
		sType           = .PIPELINE_COLOR_BLEND_STATE_CREATE_INFO,
		attachmentCount = 1,
		pAttachments    = &blend_att,
	}

	rend_info := vk.PipelineRenderingCreateInfo {
		sType                   = .PIPELINE_RENDERING_CREATE_INFO,
		colorAttachmentCount    = 1,
		pColorAttachmentFormats = &init.swapchain.vk_image_format,
	}

	pipe_info := vk.GraphicsPipelineCreateInfo {
		sType               = .GRAPHICS_PIPELINE_CREATE_INFO,
		stageCount          = 2,
		pStages             = &stages[0],
		pVertexInputState   = &vertex_input,
		pInputAssemblyState = &input_assembly,
		pViewportState      = &viewport_state,
		pRasterizationState = &rasterizer,
		pMultisampleState   = &multisampling,
		pDepthStencilState  = &depth_stencil,
		pColorBlendState    = &blending,
		pDynamicState       = &dynamic_state,
		layout              = data.text_pipeline_layout,
		pNext               = &rend_info,
	}
	if vk.CreateGraphicsPipelines(dev, 0, 1, &pipe_info, nil, &data.text_pipeline) != .SUCCESS do return

	v_size := vk.DeviceSize(MAX_TEXT_QUADS * 4 * size_of(TextVertex))
	i_size := vk.DeviceSize(MAX_TEXT_QUADS * 6 * size_of(u32))
	for f in 0 ..< MAX_FRAMES_IN_FLIGHT {
		v_res, i_res: vk.Result
		data.text_vertex_buffers[f], v_res = vk_create_buffer(
			v_size,
			{.VERTEX_BUFFER},
			{.HOST_ACCESS_SEQUENTIAL_WRITE, .MAPPED},
		)
		if v_res != .SUCCESS do return

		data.text_index_buffers[f], i_res = vk_create_buffer(
			i_size,
			{.INDEX_BUFFER},
			{.HOST_ACCESS_SEQUENTIAL_WRITE, .MAPPED},
		)
		if i_res != .SUCCESS do return
	}

	return true
}

vulkan_flush_text_batch :: proc() {
	init := &vk_context.init
	data := &vk_context.data
	if !data.frame_active do return

	num_indices := len(ope_context.text_indices)
	if num_indices == 0 do return

	f := data.current_frame
	v_offset := data.text_vertex_offset
	i_offset := data.text_index_offset
	num_verts := len(ope_context.text_vertices)

	if v_offset + num_verts > MAX_TEXT_QUADS * 4 || i_offset + num_indices > MAX_TEXT_QUADS * 6 {
		return
	}

	v_dst :=
		uintptr(data.text_vertex_buffers[f].info.pMappedData) +
		uintptr(v_offset * size_of(TextVertex))
	i_dst :=
		uintptr(data.text_index_buffers[f].info.pMappedData) + uintptr(i_offset * size_of(u32))
	mem.copy(rawptr(v_dst), raw_data(ope_context.text_vertices), num_verts * size_of(TextVertex))
	mem.copy(rawptr(i_dst), raw_data(ope_context.text_indices), num_indices * size_of(u32))

	cmd := data.command_buffers[data.current_image_index]
	pool := data.frame_desc_pools[f]

	set: vk.DescriptorSet
	alloc_info := vk.DescriptorSetAllocateInfo {
		sType              = .DESCRIPTOR_SET_ALLOCATE_INFO,
		descriptorPool     = pool,
		descriptorSetCount = 1,
		pSetLayouts        = &data.text_set_layout,
	}
	assert(vk.AllocateDescriptorSets(init.device.vk_device, &alloc_info, &set) == .SUCCESS)

	tex := ope_context.active_font_texture.(VkTexture)
	img_info := vk.DescriptorImageInfo {
		sampler     = tex.sampler,
		imageView   = tex.img.view,
		imageLayout = .SHADER_READ_ONLY_OPTIMAL,
	}
	write := vk.WriteDescriptorSet {
		sType           = .WRITE_DESCRIPTOR_SET,
		dstSet          = set,
		dstBinding      = 0,
		descriptorCount = 1,
		descriptorType  = .COMBINED_IMAGE_SAMPLER,
		pImageInfo      = &img_info,
	}
	vk.UpdateDescriptorSets(init.device.vk_device, 1, &write, 0, nil)

	vk.CmdBindPipeline(cmd, .GRAPHICS, data.text_pipeline)
	vk.CmdBindDescriptorSets(cmd, .GRAPHICS, data.text_pipeline_layout, 0, 1, &set, 0, nil)

	tpc := TextPushConstants {
		screen_size = {f32(init.swapchain.vk_extent.width), f32(init.swapchain.vk_extent.height)},
	}
	vk.CmdPushConstants(
		cmd,
		data.text_pipeline_layout,
		{.VERTEX},
		0,
		size_of(TextPushConstants),
		&tpc,
	)

	vb := data.text_vertex_buffers[f].buffer
	vb_off := vk.DeviceSize(v_offset * size_of(TextVertex))
	vk.CmdBindVertexBuffers(cmd, 0, 1, &vb, &vb_off)
	vk.CmdBindIndexBuffer(
		cmd,
		data.text_index_buffers[f].buffer,
		vk.DeviceSize(i_offset * size_of(u32)),
		.UINT32,
	)
	vk.CmdDrawIndexed(cmd, u32(num_indices), 1, 0, 0, 0)

	data.text_vertex_offset += num_verts
	data.text_index_offset += num_indices
}
