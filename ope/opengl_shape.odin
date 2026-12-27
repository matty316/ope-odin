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

opengl_init_triangle :: proc() -> OpenGLTriangle {
	triangle: OpenGLTriangle

	triangle.vao = create_buffers(triangle_vertices)

	return triangle
}

opengl_init_quad :: proc() -> OpenGLQuad {
	quad: OpenGLQuad

	quad.vao = create_buffers_with_indices(quad_vertices, quad_indices)

	return quad
}

opengl_init_cube :: proc() -> OpenGLCube {
	cube: OpenGLCube

	cube.vao = create_buffers_with_indices(cube_vertices, cube_indices)

	return cube
}

create_buffers :: proc(vertices: []Vertex) -> u32 {
	vao, vbo: u32
	gl.CreateVertexArrays(1, &vao)
	gl.CreateBuffers(1, &vbo)

	gl.NamedBufferStorage(
		vbo,
		size_of(Vertex) * len(vertices),
		raw_data(vertices),
		gl.DYNAMIC_STORAGE_BIT,
	)

	gl.VertexArrayVertexBuffer(vao, 0, vbo, 0, size_of(Vertex))

	gl.EnableVertexArrayAttrib(vao, 0)
	gl.EnableVertexArrayAttrib(vao, 1)

	gl.VertexArrayAttribFormat(vao, 0, 3, gl.FLOAT, gl.FALSE, u32(offset_of(Vertex, pos)))
	gl.VertexArrayAttribFormat(vao, 1, 2, gl.FLOAT, gl.FALSE, u32(offset_of(Vertex, uv)))

	gl.VertexArrayAttribBinding(vao, 0, 0)
	gl.VertexArrayAttribBinding(vao, 1, 0)

	return vao
}

create_buffers_with_indices :: proc(vertices: []Vertex, indices: []u32) -> u32 {
	vao, vbo, ibo: u32
	gl.CreateVertexArrays(1, &vao)
	gl.CreateBuffers(1, &vbo)
	gl.CreateBuffers(1, &ibo)

	gl.NamedBufferStorage(
		vbo,
		size_of(Vertex) * len(vertices),
		raw_data(vertices),
		gl.DYNAMIC_STORAGE_BIT,
	)

	gl.NamedBufferStorage(
		ibo,
		size_of(u32) * len(indices),
		raw_data(indices),
		gl.DYNAMIC_STORAGE_BIT,
	)

	gl.VertexArrayVertexBuffer(vao, 0, vbo, 0, size_of(Vertex))
	gl.VertexArrayElementBuffer(vao, ibo)

	gl.EnableVertexArrayAttrib(vao, 0)
	gl.EnableVertexArrayAttrib(vao, 1)

	gl.VertexArrayAttribFormat(vao, 0, 3, gl.FLOAT, gl.FALSE, u32(offset_of(Vertex, pos)))
	gl.VertexArrayAttribFormat(vao, 1, 2, gl.FLOAT, gl.FALSE, u32(offset_of(Vertex, uv)))

	gl.VertexArrayAttribBinding(vao, 0, 0)
	gl.VertexArrayAttribBinding(vao, 1, 0)

	return vao
}

opengl_draw_triangle :: proc(
	triangle: ^OpenGLTriangle,
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	texture: OpenGLTexture,
	color: Color,
	tiling: f32,
) {
	model_mat := get_model(position, rotation, angle, scale)
	set_mat4(gl_context.shader_program, "model", &model_mat)

	set_vec4(gl_context.shader_program, "color", color)
	set_float(gl_context.shader_program, "tiling", tiling)

	gl.BindTextureUnit(0, texture.id)

	gl.BindVertexArray(triangle.vao)
	gl.DrawArrays(gl.TRIANGLES, 0, 3)
}

opengl_draw_quad :: proc(
	quad: ^OpenGLQuad,
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	texture: OpenGLTexture,
	color: Color,
	tiling: f32,
) {
	model_mat := get_model(position, rotation, angle, scale)
	set_mat4(gl_context.shader_program, "model", &model_mat)

	set_vec4(gl_context.shader_program, "color", color)
	set_float(gl_context.shader_program, "tiling", tiling)

	gl.BindTextureUnit(0, texture.id)

	gl.BindVertexArray(quad.vao)
	gl.DrawElements(gl.TRIANGLES, 6, gl.UNSIGNED_INT, nil)
}

opengl_draw_cube :: proc(
	cube: ^OpenGLCube,
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	texture: OpenGLTexture,
	color: Color,
	tiling: f32,
) {
	model_mat := get_model(position, rotation, angle, scale)
	set_mat4(gl_context.shader_program, "model", &model_mat)

	set_vec4(gl_context.shader_program, "color", color)
	set_float(gl_context.shader_program, "tiling", tiling)

	gl.BindTextureUnit(0, texture.id)

	gl.BindVertexArray(cube.vao)
	gl.DrawElements(gl.TRIANGLES, 36, gl.UNSIGNED_INT, nil)
}
