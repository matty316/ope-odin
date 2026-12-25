package backends

import "base:runtime"
import "core:fmt"
import "core:os"
import gl "vendor:OpenGL"
import "vendor:glfw"

SCREEN_WIDTH :: 800
SCREEN_HEIGHT :: 600

init_opengl :: proc() -> bool {
	glfw.Init()
	defer glfw.Terminate()

	glfw.WindowHint(glfw.CONTEXT_VERSION_MAJOR, 3)
	glfw.WindowHint(glfw.CONTEXT_VERSION_MINOR, 3)
	glfw.WindowHint(glfw.OPENGL_PROFILE, glfw.OPENGL_CORE_PROFILE)

	when ODIN_OS == .Darwin {
		glfw.WindowHint(glfw.OPENGL_FORWARD_COMPAT, true)
	}

	window := glfw.CreateWindow(SCREEN_WIDTH, SCREEN_HEIGHT, "OpeGL", nil, nil)
	assert(window != nil)

	glfw.MakeContextCurrent(window)
	glfw.SetFramebufferSizeCallback(window, framebuffer_callback)

	gl.load_up_to(3, 3, glfw.gl_set_proc_address)

	vertex_shader := string(#load("../shaders/shader.vert.glsl"))
	fragment_shader := string(#load("../shaders/shader.frag.glsl"))
	shader_program, program_ok := gl.load_shaders_source(vertex_shader, fragment_shader)
	defer gl.DeleteProgram(shader_program)
	assert(program_ok)
	
	//odinfmt: disable
	vertices : []f32 = {
		-0.5, -0.5, 0.0,
		 0.5, -0.5, 0.0,
		 0.0,  0.5, 0.0,
	}
	//odinfmt: enable

	vbo, vao: u32
	defer {
		gl.DeleteVertexArrays(1, &vao)
		gl.DeleteBuffers(1, &vbo)
	}

	gl.GenVertexArrays(1, &vao)
	gl.GenBuffers(1, &vbo)

	gl.BindVertexArray(vao)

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

	for !glfw.WindowShouldClose(window) {
		process_inputs(window)

		gl.ClearColor(0.2, 0.3, 0.3, 1.0)
		gl.Clear(gl.COLOR_BUFFER_BIT)

		gl.UseProgram(shader_program)
		gl.BindVertexArray(vao)
		gl.DrawArrays(gl.TRIANGLES, 0, 3)

		glfw.SwapBuffers(window)
		glfw.PollEvents()
	}

	return true
}

process_inputs :: proc(window: glfw.WindowHandle) {
	if glfw.GetKey(window, glfw.KEY_ESCAPE) == glfw.PRESS {
		glfw.SetWindowShouldClose(window, true)
	}
}

framebuffer_callback :: proc "c" (window: glfw.WindowHandle, w, h: i32) {
	gl.Viewport(0, 0, w, h)
}
