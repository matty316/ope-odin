package backends

import gl "vendor:OpenGL"

OpenGLTriangle :: struct {
	vao: u32,
}

opengl_init_triangle :: proc() -> OpenGLTriangle {
	triangle: OpenGLTriangle
	//odinfmt: disable
	vertices : []f32 = {
		-0.5, -0.5, 0.0,
		 0.5, -0.5, 0.0,
		 0.0,  0.5, 0.0,
	}
	//odinfmt: enable

	vbo: u32

	gl.GenVertexArrays(1, &triangle.vao)
	gl.GenBuffers(1, &vbo)

	gl.BindVertexArray(triangle.vao)

	gl.BindBuffer(gl.ARRAY_BUFFER, vbo)
	gl.BufferData(
		gl.ARRAY_BUFFER,
		len(vertices) * size_of(f32),
		raw_data(vertices),
		gl.STATIC_DRAW,
	)

	gl.VertexAttribPointer(0, 3, gl.FLOAT, gl.FALSE, 3 * size_of(f32), 0)
	gl.EnableVertexAttribArray(0)

	gl.BindBuffer(gl.ARRAY_BUFFER, 0)

	gl.BindVertexArray(0)

	return triangle
}

opengl_draw_triangle :: proc(triangle: ^OpenGLTriangle) {
	gl.BindVertexArray(triangle.vao)
	gl.DrawArrays(gl.TRIANGLES, 0, 3)
}
