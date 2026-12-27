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

	triangle.vao = create_buffers(utils.triangle_vertices)

	return triangle
}

opengl_init_quad :: proc() -> OpenGLQuad {
	quad: OpenGLQuad

	quad.vao = create_buffers_with_indices(utils.quad_vertices, utils.quad_indices)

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
	gl.EnableVertexArrayAttrib(vao, 1)

	gl.VertexArrayAttribFormat(vao, 0, 3, gl.FLOAT, gl.FALSE, u32(offset_of(utils.Vertex, pos)))
	gl.VertexArrayAttribFormat(vao, 1, 2, gl.FLOAT, gl.FALSE, u32(offset_of(utils.Vertex, uv)))

	gl.VertexArrayAttribBinding(vao, 0, 0)
	gl.VertexArrayAttribBinding(vao, 1, 0)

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
	gl.EnableVertexArrayAttrib(vao, 1)

	gl.VertexArrayAttribFormat(vao, 0, 3, gl.FLOAT, gl.FALSE, u32(offset_of(utils.Vertex, pos)))
	gl.VertexArrayAttribFormat(vao, 1, 2, gl.FLOAT, gl.FALSE, u32(offset_of(utils.Vertex, uv)))

	gl.VertexArrayAttribBinding(vao, 0, 0)
	gl.VertexArrayAttribBinding(vao, 1, 0)

	return vao
}


opengl_draw_triangle :: proc(
	triangle: ^OpenGLTriangle,
	position: linalg.Vector3f32,
	rotation: linalg.Vector3f32,
	angle: f32,
	scale: linalg.Vector3f32,
	texture: OpenGLTexture,
) {
	model_mat := utils.get_model(position, rotation, angle, scale)
	set_mat4(gl_context.shader_program, "model", &model_mat)

	gl.BindTextureUnit(0, texture.id)

	gl.BindVertexArray(triangle.vao)
	gl.DrawArrays(gl.TRIANGLES, 0, 3)
}

opengl_draw_quad :: proc(
	quad: ^OpenGLQuad,
	position: linalg.Vector3f32,
	rotation: linalg.Vector3f32,
	angle: f32,
	scale: linalg.Vector3f32,
	texture: OpenGLTexture,
) {
	model_mat := utils.get_model(position, rotation, angle, scale)
	set_mat4(gl_context.shader_program, "model", &model_mat)

	gl.BindTextureUnit(0, texture.id)

	gl.BindVertexArray(quad.vao)
	gl.DrawElements(gl.TRIANGLES, 6, gl.UNSIGNED_INT, nil)
}
