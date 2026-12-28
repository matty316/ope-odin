package ope

import gl "vendor:OpenGL"

create_frame_buffer :: proc() {
	if ope_context.backend == .OpenGL {
		gl.CreateFramebuffers(1, &gl_context.fbo)
	} else {
		gl.GenFramebuffers(1, &gl_context.fbo)
	}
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
