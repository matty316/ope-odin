#+build darwin
package ope

import "core:math/linalg"
import ns "core:sys/darwin/Foundation"
import mtl "vendor:darwin/Metal"

mtl_begin_render_shadow :: proc(w, h: i32) {
	if mtl_context.command_buffer == nil {
		mtl_context.command_buffer = mtl_context.command_queue->commandBuffer()
	}
	mtl_context.rendering_shadow = true

	rpd := mtl.RenderPassDescriptor.renderPassDescriptor()
	da := rpd->depthAttachment()
	da->setTexture(mtl_context.shadow_depth_texture)
	da->setLoadAction(.Clear)
	da->setClearDepth(1.0)
	da->setStoreAction(.Store)

	enc := mtl_context.command_buffer->renderCommandEncoderWithDescriptor(rpd)
	enc->setViewport(mtl.Viewport{0, 0, f64(w), f64(h), 0, 1})
	enc->setDepthStencilState(mtl_context.depth_stencil_state)
	enc->setRenderPipelineState(mtl_context.shadow_pipeline)
	enc->setCullMode(.Back)
	enc->setFrontFacingWinding(.CounterClockwise)
	mtl_context.render_command_encoder = enc

	near_plane: f32 = 1.0
	far_plane: f32 = 75.0
	gl_ortho := linalg.matrix_ortho3d_f32(-20, 20, -20, 20, near_plane, far_plane)

	// Remap Z from [-1, 1] to [0, 1] for Metal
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

	mtl_context.light_space_mat = proj * view
}

mtl_end_render_shadow :: proc() {
	mtl_context.render_command_encoder->endEncoding()
	mtl_context.render_command_encoder = nil
	mtl_context.rendering_shadow = false
}

mtl_begin_render_point_shadow :: proc(light_index: i32, face: i32, size: i32) {
	if light_index < 0 || light_index >= MAX_POINT_SHADOWS do return
	assert(light_index >= 0 && light_index < ope_context.num_of_point_lights)
	assert(face >= 0 && face < 6)

	if mtl_context.command_buffer == nil {
		mtl_context.command_buffer = mtl_context.command_queue->commandBuffer()
	}
	mtl_context.rendering_point_shadow = true

	rpd := mtl.RenderPassDescriptor.renderPassDescriptor()
	da := rpd->depthAttachment()
	da->setTexture(mtl_context.point_shadow_maps[light_index])
	da->setSlice(ns.UInteger(face))
	da->setLoadAction(.Clear)
	da->setClearDepth(1.0)
	da->setStoreAction(.Store)

	enc := mtl_context.command_buffer->renderCommandEncoderWithDescriptor(rpd)
	enc->setViewport(mtl.Viewport{0, 0, f64(size), f64(size), 0, 1})
	enc->setDepthStencilState(mtl_context.depth_stencil_state)
	enc->setRenderPipelineState(mtl_context.point_shadow_pipeline)
	enc->setCullMode(.Back)
	enc->setFrontFacingWinding(.CounterClockwise)
	mtl_context.render_command_encoder = enc

	light_pos := ope_context.point_lights[light_index].position
	proj := linalg.matrix4_perspective_f32(
		linalg.to_radians(f32(90.0)),
		1.0,
		0.1,
		POINT_SHADOW_FAR,
		true,
	)

	// Metal top-down UV convention (up = +Y for side faces) + left-handed Z slices
	dirs := [6][3]f32{{1, 0, 0}, {-1, 0, 0}, {0, 1, 0}, {0, -1, 0}, {0, 0, -1}, {0, 0, 1}}
	ups := [6][3]f32{{0, 1, 0}, {0, 1, 0}, {0, 0, 1}, {0, 0, -1}, {0, 1, 0}, {0, 1, 0}}

	view := linalg.matrix4_look_at_f32(light_pos, light_pos + dirs[face], ups[face])
	mtl_context.point_shadow_mat = proj * view
	mtl_context.point_shadow_light_pos = light_pos
}

mtl_end_render_point_shadow :: proc() {
	mtl_context.render_command_encoder->endEncoding()
	mtl_context.render_command_encoder = nil
	mtl_context.rendering_point_shadow = false
}
