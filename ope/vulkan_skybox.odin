package ope

import vk "vendor:vulkan"

vulkan_create_skybox :: proc(paths: [6]cstring) {
	vk_context.data.skybox_cubemap = vk_load_cubemap(paths)
	vk_context.data.skybox_cube = vk_init_cube()
}

vulkan_draw_skybox :: proc() {
	data := &vk_context.data
	if !data.frame_active do return
	cmd := data.command_buffers[data.current_image_index]

	vk.CmdBindPipeline(cmd, .GRAPHICS, data.skybox_pipeline)

	// Allocate transient descriptor set for skybox (binding 0 = UBO, binding 1 = cubemap)
	pool := data.frame_desc_pools[data.current_frame]
	alloc_info := vk.DescriptorSetAllocateInfo {
		sType              = .DESCRIPTOR_SET_ALLOCATE_INFO,
		descriptorPool     = pool,
		descriptorSetCount = 1,
		pSetLayouts        = &data.skybox_set_layout,
	}
	skybox_set: vk.DescriptorSet
	assert(vk.AllocateDescriptorSets(vk_device(), &alloc_info, &skybox_set) == .SUCCESS)

	// Strip translation from view matrix just like opengl_draw_skybox
	view := get_view(&ope_context.camera)
	view[3] = {0, 0, 0, 1}
	proj := get_proj(ope_context.window)
	skybox_vp := proj * view

	vk.CmdPushConstants(
		cmd,
		data.skybox_pipeline_layout,
		{.VERTEX},
		0,
		size_of(matrix[4, 4]f32),
		&skybox_vp,
	)

	img_info := vk.DescriptorImageInfo {
		sampler     = data.skybox_cubemap.sampler,
		imageView   = data.skybox_cubemap.img.view,
		imageLayout = .SHADER_READ_ONLY_OPTIMAL,
	}
	write := vk.WriteDescriptorSet {
		sType           = .WRITE_DESCRIPTOR_SET,
		dstSet          = skybox_set,
		dstBinding      = 0,
		descriptorCount = 1,
		descriptorType  = .COMBINED_IMAGE_SAMPLER,
		pImageInfo      = &img_info,
	}
	vk.UpdateDescriptorSets(vk_device(), 1, &write, 0, nil)

	vk.CmdBindDescriptorSets(
		cmd,
		.GRAPHICS,
		data.skybox_pipeline_layout,
		0,
		1,
		&skybox_set,
		0,
		nil,
	)

	offsets := [1]vk.DeviceSize{0}
	vk.CmdBindVertexBuffers(cmd, 0, 1, &data.skybox_cube.vertex_buffer.buffer, &offsets[0])
	vk.CmdBindIndexBuffer(cmd, data.skybox_cube.index_buffer.buffer, 0, .UINT32)
	vk.CmdDrawIndexed(cmd, data.skybox_cube.index_count, 1, 0, 0, 0)

	// Restore main pipeline for any subsequent draws
	vk.CmdBindPipeline(cmd, .GRAPHICS, data.graphics_pipeline)
}
