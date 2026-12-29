package ope

import "core:math/linalg"
import vk "vendor:vulkan"

ShadowPushConstants :: struct {
	model:     matrix[4, 4]f32,
	vp:        matrix[4, 4]f32,
	light_pos: [3]f32,
	far_plane: f32,
}

vk_ensure_shadow_cmd :: proc() -> vk.CommandBuffer {
	init := &vk_context.init
	data := &vk_context.data

	if !data.shadow_cmd_recording {
		vk.WaitForFences(
			init.device.vk_device,
			1,
			&data.in_flight_fences[data.current_frame],
			true,
			max(u64),
		)
		cmd := data.shadow_cmd_buffers[data.current_frame]
		vk.ResetCommandBuffer(cmd, {})
		begin_info := vk.CommandBufferBeginInfo {
			sType = .COMMAND_BUFFER_BEGIN_INFO,
			flags = {.ONE_TIME_SUBMIT},
		}
		assert(vk.BeginCommandBuffer(cmd, &begin_info) == .SUCCESS)
		data.shadow_cmd_recording = true
	}

	return data.shadow_cmd_buffers[data.current_frame]
}

vk_transition_depth_layer :: proc(
	cmd: vk.CommandBuffer,
	image: vk.Image,
	old_layout, new_layout: vk.ImageLayout,
	base_layer: u32 = 0,
	layer_count: u32 = 1,
) {
	src_stage: vk.PipelineStageFlags2
	src_access: vk.AccessFlags2
	dst_stage: vk.PipelineStageFlags2
	dst_access: vk.AccessFlags2

	if new_layout == .DEPTH_ATTACHMENT_OPTIMAL {
		src_stage = {.FRAGMENT_SHADER, .TOP_OF_PIPE}
		src_access = {.SHADER_READ}
		dst_stage = {.EARLY_FRAGMENT_TESTS, .LATE_FRAGMENT_TESTS}
		dst_access = {.DEPTH_STENCIL_ATTACHMENT_WRITE}
	} else {
		src_stage = {.EARLY_FRAGMENT_TESTS, .LATE_FRAGMENT_TESTS}
		src_access = {.DEPTH_STENCIL_ATTACHMENT_WRITE}
		dst_stage = {.FRAGMENT_SHADER}
		dst_access = {.SHADER_READ}
	}

	barrier := vk.ImageMemoryBarrier2 {
		sType = .IMAGE_MEMORY_BARRIER_2,
		srcStageMask = src_stage,
		srcAccessMask = src_access,
		dstStageMask = dst_stage,
		dstAccessMask = dst_access,
		oldLayout = old_layout,
		newLayout = new_layout,
		srcQueueFamilyIndex = vk.QUEUE_FAMILY_IGNORED,
		dstQueueFamilyIndex = vk.QUEUE_FAMILY_IGNORED,
		image = image,
		subresourceRange = {
			aspectMask = {.DEPTH},
			baseMipLevel = 0,
			levelCount = 1,
			baseArrayLayer = base_layer,
			layerCount = layer_count,
		},
	}
	dep := vk.DependencyInfo {
		sType                   = .DEPENDENCY_INFO,
		imageMemoryBarrierCount = 1,
		pImageMemoryBarriers    = &barrier,
	}
	vk.CmdPipelineBarrier2(cmd, &dep)
}

vk_begin_render_shadow :: proc(w, h: i32) {
	data := &vk_context.data
	cmd := vk_ensure_shadow_cmd()
	data.rendering_shadow = true

	vk_transition_depth_layer(
		cmd,
		data.shadow_depth_image.image,
		.UNDEFINED,
		.DEPTH_ATTACHMENT_OPTIMAL,
	)

	depth_attachment := vk.RenderingAttachmentInfo {
		sType = .RENDERING_ATTACHMENT_INFO,
		imageView = data.shadow_depth_image.view,
		imageLayout = .DEPTH_ATTACHMENT_OPTIMAL,
		loadOp = .CLEAR,
		storeOp = .STORE,
		clearValue = {depthStencil = {depth = 1.0, stencil = 0}},
	}
	rendering_info := vk.RenderingInfo {
		sType = .RENDERING_INFO,
		renderArea = {offset = {0, 0}, extent = {u32(w), u32(h)}},
		layerCount = 1,
		pDepthAttachment = &depth_attachment,
	}
	vk.CmdBeginRendering(cmd, &rendering_info)

	viewport := vk.Viewport{0, 0, f32(w), f32(h), 0, 1}
	scissor := vk.Rect2D{{0, 0}, {u32(w), u32(h)}}
	vk.CmdSetViewport(cmd, 0, 1, &viewport)
	vk.CmdSetScissor(cmd, 0, 1, &scissor)
	vk.CmdBindPipeline(cmd, .GRAPHICS, data.shadow_pipeline)

	gl_ortho := linalg.matrix_ortho3d_f32(-20, 20, -20, 20, 1.0, 75.0)
	z_remap := matrix[4, 4]f32{
		1, 0, 0, 0,
		0, 1, 0, 0,
		0, 0, 0.5, 0.5,
		0, 0, 0, 1,
	}
	proj := z_remap * gl_ortho

	target_pos := linalg.Vector3f32{0, 0, 0}
	dir := linalg.normalize(ope_context.dir_light.direction.xyz)
	light_pos := target_pos - dir * 30.0
	up := abs(dir.y) > 0.99 ? linalg.Vector3f32{0, 0, -1} : linalg.Vector3f32{0, 1, 0}
	view := linalg.matrix4_look_at_f32(light_pos, target_pos, up)

	data.light_space_mat = proj * view
}

vk_end_render_shadow :: proc() {
	data := &vk_context.data
	cmd := data.shadow_cmd_buffers[data.current_frame]
	vk.CmdEndRendering(cmd)
	vk_transition_depth_layer(
		cmd,
		data.shadow_depth_image.image,
		.DEPTH_ATTACHMENT_OPTIMAL,
		.SHADER_READ_ONLY_OPTIMAL,
	)
	data.rendering_shadow = false
}

vk_begin_render_point_shadow :: proc(light_index: i32, face: i32, size: i32) {
	assert(light_index >= 0 && light_index < ope_context.num_of_point_lights)
	assert(face >= 0 && face < 6)
	if light_index >= MAX_POINT_SHADOWS do return

	data := &vk_context.data
	cmd := vk_ensure_shadow_cmd()
	data.rendering_point_shadow = true
	data.current_point_light = light_index
	data.current_point_face = face

	img := data.point_shadow_images[light_index].image
	face_view := data.point_shadow_face_views[light_index][face]

	vk_transition_depth_layer(cmd, img, .UNDEFINED, .DEPTH_ATTACHMENT_OPTIMAL, u32(face), 1)

	depth_attachment := vk.RenderingAttachmentInfo {
		sType = .RENDERING_ATTACHMENT_INFO,
		imageView = face_view,
		imageLayout = .DEPTH_ATTACHMENT_OPTIMAL,
		loadOp = .CLEAR,
		storeOp = .STORE,
		clearValue = {depthStencil = {depth = 1.0, stencil = 0}},
	}
	rendering_info := vk.RenderingInfo {
		sType = .RENDERING_INFO,
		renderArea = {offset = {0, 0}, extent = {u32(size), u32(size)}},
		layerCount = 1,
		pDepthAttachment = &depth_attachment,
	}
	vk.CmdBeginRendering(cmd, &rendering_info)

	viewport := vk.Viewport{0, 0, f32(size), f32(size), 0, 1}
	scissor := vk.Rect2D{{0, 0}, {u32(size), u32(size)}}
	vk.CmdSetViewport(cmd, 0, 1, &viewport)
	vk.CmdSetScissor(cmd, 0, 1, &scissor)
	vk.CmdBindPipeline(cmd, .GRAPHICS, data.point_shadow_pipeline)

	light_pos := ope_context.point_lights[light_index].position
	proj := linalg.matrix4_perspective_f32(
		linalg.to_radians(f32(90.0)),
		1.0,
		0.1,
		POINT_SHADOW_FAR,
		true,
	)

	dirs := [6][3]f32{{1, 0, 0}, {-1, 0, 0}, {0, 1, 0}, {0, -1, 0}, {0, 0, 1}, {0, 0, -1}}
	ups := [6][3]f32{{0, -1, 0}, {0, -1, 0}, {0, 0, 1}, {0, 0, -1}, {0, -1, 0}, {0, -1, 0}}

	view := linalg.matrix4_look_at_f32(light_pos, light_pos + dirs[face], ups[face])
	data.point_shadow_mat = proj * view
	data.point_shadow_light_pos = light_pos
}

vk_end_render_point_shadow :: proc() {
	data := &vk_context.data
	if !data.rendering_point_shadow do return
	cmd := data.shadow_cmd_buffers[data.current_frame]
	vk.CmdEndRendering(cmd)

	img := data.point_shadow_images[data.current_point_light].image
	vk_transition_depth_layer(
		cmd,
		img,
		.DEPTH_ATTACHMENT_OPTIMAL,
		.SHADER_READ_ONLY_OPTIMAL,
		u32(data.current_point_face),
		1,
	)
	data.rendering_point_shadow = false
}
