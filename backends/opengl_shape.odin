package backends

import "core:math/linalg"
import gl "vendor:OpenGL"

import "../utils"

OpenGLTriangle :: struct {
	vao: u32,
}

OpenGLQuad :: struct {
	vao: u32,
}

opengl_init_triangle :: proc() -> OpenGLTriangle {
	triangle: OpenGLTriangle
	//odinfmt: disable
	vertices : []utils.Vertex = {
		{pos = {-0.5, -0.5, 0.0}},
		{pos = { 0.5, -0.5, 0.0}},
		{pos = { 0.0,  0.5, 0.0}},
	}
	//odinfmt: enable

	triangle.vao = create_buffers(vertices)

	return triangle
}

opengl_init_quad :: proc() -> OpenGLQuad {
	quad: OpenGLQuad
	
	//odinfmt: disable
	vertices : []utils.Vertex = {
		{pos = { 0.5,  0.5, 0.0}},
		{pos = { 0.5, -0.5, 0.0}},
		{pos = {-0.5, -0.5, 0.0}},
		{pos = {-0.5,  0.5, 0.0}},
	}

	indices : []u32 = {
		0, 1, 3,
		1, 2, 3
	}
	//odinfmt: enable

	quad.vao = create_buffers_with_indices(vertices, indices)

	return quad
}

create_buffers :: proc(vertices: []utils.Vertex) -> u32 {
	vao, vbo: u32
	gl.CreateVertexArrays(1, &vao)
	gl.CreateBuffers(1, &vbo)

	gl.NamedBufferStorage(
		vbo,
		size_of(utils.Vertex) * len(vertices),
		raw_data(vertices),
		gl.DYNAMIC_STORAGE_BIT,
	)

	gl.VertexArrayVertexBuffer(vao, 0, vbo, 0, size_of(utils.Vertex))

	gl.EnableVertexArrayAttrib(vao, 0)

	gl.VertexArrayAttribFormat(vao, 0, 3, gl.FLOAT, gl.FALSE, u32(offset_of(utils.Vertex, pos)))

	gl.VertexArrayAttribBinding(vao, 0, 0)

	return vao
}

create_buffers_with_indices :: proc(vertices: []utils.Vertex, indices: []u32) -> u32 {
	vao, vbo, ibo: u32
	gl.CreateVertexArrays(1, &vao)
	gl.CreateBuffers(1, &vbo)
	gl.CreateBuffers(1, &ibo)

	gl.NamedBufferStorage(
		vbo,
		size_of(utils.Vertex) * len(vertices),
		raw_data(vertices),
		gl.DYNAMIC_STORAGE_BIT,
	)

	gl.NamedBufferStorage(
		ibo,
		size_of(u32) * len(indices),
		raw_data(indices),
		gl.DYNAMIC_STORAGE_BIT,
	)

	gl.VertexArrayVertexBuffer(vao, 0, vbo, 0, size_of(utils.Vertex))
	gl.VertexArrayElementBuffer(vao, ibo)

	gl.EnableVertexArrayAttrib(vao, 0)

	gl.VertexArrayAttribFormat(vao, 0, 3, gl.FLOAT, gl.FALSE, u32(offset_of(utils.Vertex, pos)))

	gl.VertexArrayAttribBinding(vao, 0, 0)

	return vao
}


opengl_draw_triangle :: proc(
	triangle: ^OpenGLTriangle,
	position: linalg.Vector3f32,
	rotation: linalg.Vector3f32,
	angle: f32,
	scale: linalg.Vector3f32,
) {
	set_model(position, rotation, angle, scale)

	gl.BindVertexArray(triangle.vao)
	gl.DrawArrays(gl.TRIANGLES, 0, 3)
}

opengl_draw_quad :: proc(
	quad: ^OpenGLQuad,
	position: linalg.Vector3f32,
	rotation: linalg.Vector3f32,
	angle: f32,
	scale: linalg.Vector3f32,
) {
	set_model(position, rotation, angle, scale)

	gl.BindVertexArray(quad.vao)
	gl.DrawElements(gl.TRIANGLES, 6, gl.UNSIGNED_INT, nil)
}

set_model :: proc(
	position: linalg.Vector3f32,
	rotation: linalg.Vector3f32,
	angle: f32,
	scale: linalg.Vector3f32,
) {
	model_mat := linalg.MATRIX4F32_IDENTITY
	model_mat *= linalg.matrix4_translate_f32(position)
	model_mat *= linalg.matrix4_rotate_f32(angle, rotation)
	model_mat *= linalg.matrix4_scale_f32(scale)

	set_mat4(gl_context.shader_program, "model", &model_mat)
}
