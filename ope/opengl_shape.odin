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

create_buffers :: proc(vertices: []Vertex) -> u32 {
	vao, vbo: u32

	gl.GenVertexArrays(1, &vao)
	gl.GenBuffers(1, &vbo)

	gl.BindVertexArray(vao)

	gl.BindBuffer(gl.ARRAY_BUFFER, vbo)
	gl.BufferData(
		gl.ARRAY_BUFFER,
		size_of(Vertex) * len(vertices),
		raw_data(vertices),
		gl.STATIC_DRAW,
	)

	gl.VertexAttribPointer(0, 3, gl.FLOAT, gl.FALSE, 3 * size_of(f32), offset_of(Vertex, pos))
	gl.EnableVertexAttribArray(0)

	gl.VertexAttribPointer(1, 3, gl.FLOAT, gl.FALSE, 6 * size_of(f32), offset_of(Vertex, norm))
	gl.EnableVertexAttribArray(1)

	gl.VertexAttribPointer(2, 2, gl.FLOAT, gl.FALSE, 8 * size_of(f32), offset_of(Vertex, uv))
	gl.EnableVertexAttribArray(2)


	// 	gl.CreateVertexArrays(1, &vao)
	// 	gl.CreateBuffers(1, &vbo)
	//
	// 	gl.NamedBufferStorage(
	// 		vbo,
	// 		size_of(Vertex) * len(vertices),
	// 		raw_data(vertices),
	// 		gl.DYNAMIC_STORAGE_BIT,
	// 	)
	//
	// 	gl.VertexArrayVertexBuffer(vao, 0, vbo, 0, size_of(Vertex))
	//
	// 	gl.EnableVertexArrayAttrib(vao, 0)
	// 	gl.EnableVertexArrayAttrib(vao, 1)
	// 	gl.EnableVertexArrayAttrib(vao, 2)
	//
	// 	gl.VertexArrayAttribFormat(vao, 0, 3, gl.FLOAT, gl.FALSE, u32(offset_of(Vertex, pos)))
	// 	gl.VertexArrayAttribFormat(vao, 1, 3, gl.FLOAT, gl.FALSE, u32(offset_of(Vertex, norm)))
	// 	gl.VertexArrayAttribFormat(vao, 2, 2, gl.FLOAT, gl.FALSE, u32(offset_of(Vertex, uv)))
	//
	// 	gl.VertexArrayAttribBinding(vao, 0, 0)
	// 	gl.VertexArrayAttribBinding(vao, 1, 0)
	// 	gl.VertexArrayAttribBinding(vao, 2, 0)

	return vao
}

create_buffers_with_indices :: proc(vertices: []Vertex, indices: []u32) -> u32 {
	vao, vbo, ibo: u32

	gl.GenVertexArrays(1, &vao)
	gl.GenBuffers(1, &vbo)
	gl.GenBuffers(1, &ibo)

	gl.BindVertexArray(vao)

	gl.BindBuffer(gl.ARRAY_BUFFER, vbo)
	gl.BufferData(
		gl.ARRAY_BUFFER,
		size_of(Vertex) * len(vertices),
		raw_data(vertices),
		gl.STATIC_DRAW,
	)

	gl.BindBuffer(gl.ELEMENT_ARRAY_BUFFER, ibo)
	gl.BufferData(
		gl.ELEMENT_ARRAY_BUFFER,
		size_of(u32) * len(indices),
		raw_data(indices),
		gl.STATIC_DRAW,
	)

	gl.VertexAttribPointer(0, 3, gl.FLOAT, gl.FALSE, size_of(Vertex), offset_of(Vertex, pos))
	gl.EnableVertexAttribArray(0)

	gl.VertexAttribPointer(1, 3, gl.FLOAT, gl.FALSE, size_of(Vertex), offset_of(Vertex, norm))
	gl.EnableVertexAttribArray(1)

	gl.VertexAttribPointer(2, 2, gl.FLOAT, gl.FALSE, size_of(Vertex), offset_of(Vertex, uv))
	gl.EnableVertexAttribArray(2)


	// 	gl.CreateVertexArrays(1, &vao)
	// 	gl.CreateBuffers(1, &vbo)
	// 	gl.CreateBuffers(1, &ibo)
	//
	// 	gl.NamedBufferStorage(
	// 		vbo,
	// 		size_of(Vertex) * len(vertices),
	// 		raw_data(vertices),
	// 		gl.DYNAMIC_STORAGE_BIT,
	// 	)
	//
	// 	gl.NamedBufferStorage(
	// 		ibo,
	// 		size_of(u32) * len(indices),
	// 		raw_data(indices),
	// 		gl.DYNAMIC_STORAGE_BIT,
	// 	)
	//
	// 	gl.VertexArrayVertexBuffer(vao, 0, vbo, 0, size_of(Vertex))
	// 	gl.VertexArrayElementBuffer(vao, ibo)
	//
	// 	gl.EnableVertexArrayAttrib(vao, 0)
	// 	gl.EnableVertexArrayAttrib(vao, 1)
	// 	gl.EnableVertexArrayAttrib(vao, 2)
	//
	// 	gl.VertexArrayAttribFormat(vao, 0, 3, gl.FLOAT, gl.FALSE, u32(offset_of(Vertex, pos)))
	// 	gl.VertexArrayAttribFormat(vao, 1, 3, gl.FLOAT, gl.FALSE, u32(offset_of(Vertex, norm)))
	// 	gl.VertexArrayAttribFormat(vao, 2, 2, gl.FLOAT, gl.FALSE, u32(offset_of(Vertex, uv)))
	//
	// 	gl.VertexArrayAttribBinding(vao, 0, 0)
	// 	gl.VertexArrayAttribBinding(vao, 1, 0)
	// 	gl.VertexArrayAttribBinding(vao, 2, 0)

	return vao
}

create_buffers_dsa :: proc(vertices: []Vertex) -> u32 {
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
	gl.EnableVertexArrayAttrib(vao, 2)

	gl.VertexArrayAttribFormat(vao, 0, 3, gl.FLOAT, gl.FALSE, u32(offset_of(Vertex, pos)))
	gl.VertexArrayAttribFormat(vao, 1, 3, gl.FLOAT, gl.FALSE, u32(offset_of(Vertex, norm)))
	gl.VertexArrayAttribFormat(vao, 2, 2, gl.FLOAT, gl.FALSE, u32(offset_of(Vertex, uv)))

	gl.VertexArrayAttribBinding(vao, 0, 0)
	gl.VertexArrayAttribBinding(vao, 1, 0)
	gl.VertexArrayAttribBinding(vao, 2, 0)

	return vao
}

create_buffers_with_indices_dsa :: proc(vertices: []Vertex, indices: []u32) -> u32 {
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
	gl.EnableVertexArrayAttrib(vao, 2)

	gl.VertexArrayAttribFormat(vao, 0, 3, gl.FLOAT, gl.FALSE, u32(offset_of(Vertex, pos)))
	gl.VertexArrayAttribFormat(vao, 1, 3, gl.FLOAT, gl.FALSE, u32(offset_of(Vertex, norm)))
	gl.VertexArrayAttribFormat(vao, 2, 2, gl.FLOAT, gl.FALSE, u32(offset_of(Vertex, uv)))

	gl.VertexArrayAttribBinding(vao, 0, 0)
	gl.VertexArrayAttribBinding(vao, 1, 0)
	gl.VertexArrayAttribBinding(vao, 2, 0)

	return vao
}

opengl_draw_triangle :: proc(
	triangle: ^OpenGLTriangle,
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	diffuse: OpenGLTexture,
	specular: OpenGLTexture,
	color: Color,
	tiling: f32,
	shininess: f32,
) {
	model_mat := get_model(position, rotation, angle, scale)
	set_mat4(gl_context.shader_program, "model", &model_mat)

	normal_mat := linalg.matrix4_inverse_transpose_f32(model_mat)
	set_mat4(gl_context.shader_program, "normal_mat", &normal_mat)

	set_vec4(gl_context.shader_program, "color", color)
	set_float(gl_context.shader_program, "tiling", tiling)
	set_float(gl_context.shader_program, "shininess", shininess)

	if ope_context.backend == .OpenGL {
		gl.BindTextureUnit(0, diffuse.id)
		gl.BindTextureUnit(1, specular.id)
	} else {
		gl.ActiveTexture(gl.TEXTURE0)
		gl.BindTexture(gl.TEXTURE_2D, diffuse.id)

		gl.ActiveTexture(gl.TEXTURE1)
		gl.BindTexture(gl.TEXTURE_2D, specular.id)
	}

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
	color: Color,
	tiling: f32,
	shininess: f32,
) {
	model_mat := get_model(position, rotation, angle, scale)
	set_mat4(gl_context.shader_program, "model", &model_mat)

	normal_mat := linalg.matrix4_inverse_transpose_f32(model_mat)
	set_mat4(gl_context.shader_program, "normal_mat", &normal_mat)

	set_vec4(gl_context.shader_program, "color", color)
	set_float(gl_context.shader_program, "tiling", tiling)
	set_float(gl_context.shader_program, "shininess", shininess)

	if ope_context.backend == .OpenGL {
		gl.BindTextureUnit(0, diffuse.id)
		gl.BindTextureUnit(1, specular.id)
	} else {
		gl.ActiveTexture(gl.TEXTURE0)
		gl.BindTexture(gl.TEXTURE_2D, diffuse.id)

		gl.ActiveTexture(gl.TEXTURE1)
		gl.BindTexture(gl.TEXTURE_2D, specular.id)
	}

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
	color: Color,
	tiling: f32,
	shininess: f32,
) {
	model_mat := get_model(position, rotation, angle, scale)
	set_mat4(gl_context.shader_program, "model", &model_mat)

	normal_mat := linalg.matrix4_inverse_transpose_f32(model_mat)
	set_mat4(gl_context.shader_program, "normal_mat", &normal_mat)

	set_vec4(gl_context.shader_program, "color", color)
	set_float(gl_context.shader_program, "tiling", tiling)
	set_float(gl_context.shader_program, "shininess", shininess)

	if ope_context.backend == .OpenGL {
		gl.BindTextureUnit(0, diffuse.id)
		gl.BindTextureUnit(1, specular.id)
	} else {
		gl.ActiveTexture(gl.TEXTURE0)
		gl.BindTexture(gl.TEXTURE_2D, diffuse.id)

		gl.ActiveTexture(gl.TEXTURE1)
		gl.BindTexture(gl.TEXTURE_2D, specular.id)
	}

	gl.BindVertexArray(cube.vao)
	gl.DrawElements(gl.TRIANGLES, 36, gl.UNSIGNED_INT, nil)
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
