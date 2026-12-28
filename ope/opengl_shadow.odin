package ope

import "core:math/linalg"
import gl "vendor:OpenGL"

gl_begin_render_shadow :: proc(w, h: i32) {

	gl_context.rendering_shadow = true
	gl.Viewport(0, 0, w, h)
	gl.BindFramebuffer(gl.FRAMEBUFFER, gl_context.fbo)
	gl.Clear(gl.DEPTH_BUFFER_BIT)
	near_plane: f32 = 1.0
	far_plane: f32 = 75
	proj := linalg.matrix_ortho3d_f32(-20, 20, -20, 20, near_plane, far_plane)

	target_pos := linalg.Vector3f32{0, 0, 0}
	dir := linalg.normalize(ope_context.dir_light.direction.xyz)
	light_pos := target_pos - dir * 50.0

	// Use with look_at for a directional shadow pass:
	view := linalg.matrix4_look_at_f32(light_pos, target_pos, {0, 1, 0})

	gl_context.light_space_mat = proj * view
	gl.UseProgram(gl_context.shadow_program)
	set_mat4(gl_context.shadow_program, "lightSpaceMatrix", &gl_context.light_space_mat)
}

gl_end_render_shadow :: proc() {
	gl.BindFramebuffer(gl.FRAMEBUFFER, 0)
	gl_context.rendering_shadow = false
}

gl_begin_render_point_shadow :: proc(light_index: i32, face: i32, size: i32) {
	assert(light_index >= 0 && light_index < ope_context.num_of_point_lights)
	assert(face >= 0 && face < 6)

	gl_context.rendering_point_shadow = true
	gl.Viewport(0, 0, size, size)
	gl.BindFramebuffer(gl.FRAMEBUFFER, gl_context.point_fbo)

	cubemap_id := gl_context.point_depth_maps[light_index].id
	gl.FramebufferTexture2D(
		gl.FRAMEBUFFER,
		gl.DEPTH_ATTACHMENT,
		gl.TEXTURE_CUBE_MAP_POSITIVE_X + u32(face),
		cubemap_id,
		0,
	)
	gl.Clear(gl.DEPTH_BUFFER_BIT)

	light_pos := ope_context.point_lights[light_index].position
	proj := linalg.matrix4_perspective_f32(
		linalg.to_radians(f32(90.0)),
		1.0,
		0.1,
		POINT_SHADOW_FAR,
	)

	dirs := [6][3]f32{{1, 0, 0}, {-1, 0, 0}, {0, 1, 0}, {0, -1, 0}, {0, 0, 1}, {0, 0, -1}}
	ups := [6][3]f32{{0, -1, 0}, {0, -1, 0}, {0, 0, 1}, {0, 0, -1}, {0, -1, 0}, {0, -1, 0}}

	view := linalg.matrix4_look_at_f32(light_pos, light_pos + dirs[face], ups[face])
	shadow_mat := proj * view

	gl.UseProgram(gl_context.point_shadow_program)
	set_mat4(gl_context.point_shadow_program, "shadow_mat", &shadow_mat)
	set_vec3(gl_context.point_shadow_program, "light_pos", light_pos)
	set_float(gl_context.point_shadow_program, "far_plane", POINT_SHADOW_FAR)
}

gl_end_render_point_shadow :: proc() {
	gl.BindFramebuffer(gl.FRAMEBUFFER, 0)
	gl_context.rendering_point_shadow = false
}
