package backends

import "base:runtime"
import "core:fmt"
import "core:os"
import gl "vendor:OpenGL"
import "vendor:glfw"

import utils "../utils"

OpenGLContext :: struct {
	window:              glfw.WindowHandle,
	shader_program, vao: u32,
}

gl_context: OpenGLContext

init_opengl :: proc() -> bool {
	glfw.Init()

	glfw.WindowHint(glfw.CONTEXT_VERSION_MAJOR, 3)
	glfw.WindowHint(glfw.CONTEXT_VERSION_MINOR, 3)
	glfw.WindowHint(glfw.OPENGL_PROFILE, glfw.OPENGL_CORE_PROFILE)

	when ODIN_OS == .Darwin {
		glfw.WindowHint(glfw.OPENGL_FORWARD_COMPAT, true)
	}

	gl_context.window = glfw.CreateWindow(
		utils.SCREEN_WIDTH,
		utils.SCREEN_HEIGHT,
		"OpeGL",
		nil,
		nil,
	)
	assert(gl_context.window != nil)

	glfw.MakeContextCurrent(gl_context.window)
	glfw.SetFramebufferSizeCallback(gl_context.window, framebuffer_callback)

	gl.load_up_to(3, 3, glfw.gl_set_proc_address)

	vertex_shader := string(#load("../shaders/shader.vert.glsl"))
	fragment_shader := string(#load("../shaders/shader.frag.glsl"))
	program_ok: bool
	gl_context.shader_program, program_ok = gl.load_shaders_source(vertex_shader, fragment_shader)
	assert(program_ok)
	
	//odinfmt: disable
	vertices : []f32 = {
		-0.5, -0.5, 0.0,
		 0.5, -0.5, 0.0,
		 0.0,  0.5, 0.0,
	}
	//odinfmt: enable

	vbo: u32

	gl.GenVertexArrays(1, &gl_context.vao)
	gl.GenBuffers(1, &vbo)

	gl.BindVertexArray(gl_context.vao)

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

	return true
}

opengl_process_inputs :: proc(window: glfw.WindowHandle) {
	if glfw.GetKey(window, glfw.KEY_ESCAPE) == glfw.PRESS {
		glfw.SetWindowShouldClose(window, true)
	}
}

framebuffer_callback :: proc "c" (window: glfw.WindowHandle, w, h: i32) {
	gl.Viewport(0, 0, w, h)
}

opengl_window_should_close :: proc() -> bool {
	return bool(glfw.WindowShouldClose(gl_context.window))
}

opengl_begin_drawing :: proc() {
	opengl_process_inputs(gl_context.window)

	gl.ClearColor(0.2, 0.3, 0.3, 1.0)
	gl.Clear(gl.COLOR_BUFFER_BIT)

	gl.UseProgram(gl_context.shader_program)
}

opengl_draw :: proc() {
	gl.BindVertexArray(gl_context.vao)
	gl.DrawArrays(gl.TRIANGLES, 0, 3)
}

opengl_end_drawing :: proc() {
	glfw.SwapBuffers(gl_context.window)
	glfw.PollEvents()
}
