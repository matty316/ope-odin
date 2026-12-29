package ope

import "core:math/linalg"
import gl "vendor:OpenGL"

OpenGLTriangle :: struct {
	vao: u32,
}

OpenGLQuad :: struct {
	vao: u32,
}

OpenGLCube :: struct {
	vao: u32,
}

OpenGLMesh :: struct {
	vao:         u32,
	index_count: i32,
}

opengl_init_triangle :: proc() -> OpenGLTriangle {
	triangle: OpenGLTriangle

	if ope_context.backend == .OpenGL {
		triangle.vao = create_buffers_dsa(triangle_vertices)
	} else {
		triangle.vao = create_buffers(triangle_vertices)
	}

	return triangle
}

opengl_init_quad :: proc() -> OpenGLQuad {
	quad: OpenGLQuad

	if ope_context.backend == .OpenGL {
		quad.vao = create_buffers_with_indices_dsa(quad_vertices, quad_indices)
	} else {
		quad.vao = create_buffers_with_indices(quad_vertices, quad_indices)
	}

	return quad
}

opengl_init_cube :: proc() -> OpenGLCube {
	cube: OpenGLCube

	if ope_context.backend == .OpenGL {
		cube.vao = create_buffers_with_indices_dsa(cube_vertices, cube_indices)
	} else {
		cube.vao = create_buffers_with_indices(cube_vertices, cube_indices)
	}

	return cube
}

opengl_init_mesh :: proc(vertices: []Vertex, indices: []u32) -> OpenGLMesh {
	mesh: OpenGLMesh

	if ope_context.backend == .OpenGL {
		mesh.vao = create_buffers_with_indices_dsa(vertices, indices)
	} else {
		mesh.vao = create_buffers_with_indices(vertices, indices)
	}
	mesh.index_count = i32(len(indices))

	return mesh
}

gl_set_uniforms :: proc(
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	diffuse: OpenGLTexture,
	specular: OpenGLTexture,
	normal: OpenGLTexture,
	color: Color,
	tiling: f32,
	shininess: f32,
	emissive: f32,
) {
	model_mat := get_model(position, rotation, angle, scale)

	if gl_context.rendering_shadow {
		set_mat4(gl_context.shadow_program, "model", &model_mat)
		return
	}

	if gl_context.rendering_point_shadow {
		set_mat4(gl_context.point_shadow_program, "model", &model_mat)
		return
	}

	set_mat4(gl_context.shader_program, "model", &model_mat)

	normal_mat := linalg.matrix4_inverse_transpose_f32(model_mat)
	set_mat4(gl_context.shader_program, "normal_mat", &normal_mat)

	set_vec4(gl_context.shader_program, "color", color)
	set_float(gl_context.shader_program, "tiling", tiling)
	set_float(gl_context.shader_program, "shininess", shininess)

	if ope_context.backend == .OpenGL {
		gl.BindTextureUnit(0, diffuse.id)
		gl.BindTextureUnit(1, specular.id)
		gl.BindTextureUnit(7, normal.id)
	} else {
		gl.ActiveTexture(gl.TEXTURE0)
		gl.BindTexture(gl.TEXTURE_2D, diffuse.id)

		gl.ActiveTexture(gl.TEXTURE1)
		gl.BindTexture(gl.TEXTURE_2D, specular.id)

		gl.ActiveTexture(gl.TEXTURE7)
		gl.BindTexture(gl.TEXTURE_2D, normal.id)
	}

	set_float(gl_context.shader_program, "emissive", emissive)
}

opengl_draw_triangle :: proc(
	triangle: ^OpenGLTriangle,
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	diffuse: OpenGLTexture,
	specular: OpenGLTexture,
	normal: OpenGLTexture,
	color: Color,
	tiling: f32,
	shininess: f32,
	emissive: f32,
) {
	gl_set_uniforms(
		position,
		rotation,
		angle,
		scale,
		diffuse,
		specular,
		normal,
		color,
		tiling,
		shininess,
		emissive,
	)

	gl.BindVertexArray(triangle.vao)
	gl.DrawArrays(gl.TRIANGLES, 0, 3)
}

opengl_draw_quad :: proc(
	quad: ^OpenGLQuad,
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	diffuse: OpenGLTexture,
	specular: OpenGLTexture,
	normal: OpenGLTexture,
	color: Color,
	tiling: f32,
	shininess: f32,
	emissive: f32,
) {
	gl_set_uniforms(
		position,
		rotation,
		angle,
		scale,
		diffuse,
		specular,
		normal,
		color,
		tiling,
		shininess,
		emissive,
	)

	gl.BindVertexArray(quad.vao)
	gl.DrawElements(gl.TRIANGLES, 6, gl.UNSIGNED_INT, nil)
}

opengl_draw_cube :: proc(
	cube: ^OpenGLCube,
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	diffuse: OpenGLTexture,
	specular: OpenGLTexture,
	normal: OpenGLTexture,
	color: Color,
	tiling: f32,
	shininess: f32,
	emissive: f32,
) {
	gl_set_uniforms(
		position,
		rotation,
		angle,
		scale,
		diffuse,
		specular,
		normal,
		color,
		tiling,
		shininess,
		emissive,
	)

	gl.BindVertexArray(cube.vao)
	gl.DrawElements(gl.TRIANGLES, 36, gl.UNSIGNED_INT, nil)
}

opengl_draw_mesh :: proc(
	mesh: ^OpenGLMesh,
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	diffuse: OpenGLTexture,
	specular: OpenGLTexture,
	normal: OpenGLTexture,
	color: Color,
	tiling: f32,
	shininess: f32,
	emissive: f32,
) {
	gl_set_uniforms(
		position,
		rotation,
		angle,
		scale,
		diffuse,
		specular,
		normal,
		color,
		tiling,
		shininess,
		emissive,
	)

	gl.BindVertexArray(mesh.vao)
	gl.DrawElements(gl.TRIANGLES, mesh.index_count, gl.UNSIGNED_INT, nil)
}

opengl_create_skybox :: proc(paths: [6]cstring) {
	if ope_context.backend == .OpenGL {
		gl_context.skybox_cubemap = gl_load_cubemap_dsa(paths)
	} else {
		gl_context.skybox_cubemap = gl_load_cubemap(paths)
	}
	gl_context.skybox_cube = opengl_init_cube()
}

opengl_draw_skybox :: proc() {
	// 1. Depth function LEQUAL (so z = 1.0 passes) & disable depth writes
	gl.DepthFunc(gl.LEQUAL)
	gl.DepthMask(gl.FALSE)
	gl.Disable(gl.CULL_FACE)

	gl.UseProgram(gl_context.skybox_program)

	// 2. Strip translation from view matrix
	view := get_view(&ope_context.camera)
	view[3] = {0, 0, 0, 1}
	proj := get_proj(ope_context.window)
	vp := proj * view
	set_mat4(gl_context.skybox_program, "vp", &vp)

	// 3. Bind cubemap & draw cube
	if ope_context.backend == .OpenGL {
		gl.BindTextureUnit(0, gl_context.skybox_cubemap.id)
	} else {
		gl.ActiveTexture(gl.TEXTURE0)
		gl.BindTexture(gl.TEXTURE_CUBE_MAP, gl_context.skybox_cubemap.id)
	}

	gl.BindVertexArray(gl_context.skybox_cube.vao)
	gl.DrawElements(gl.TRIANGLES, 36, gl.UNSIGNED_INT, nil)

	// 4. Restore default state for next frame
	gl.DepthMask(gl.TRUE)
	gl.DepthFunc(gl.LESS)
	gl.Enable(gl.CULL_FACE)
	gl.UseProgram(gl_context.shader_program)
}
