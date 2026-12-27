package ope

import "base:runtime"
import "core:fmt"
import "core:math/linalg"
import "core:os"
import gl "vendor:OpenGL"
import "vendor:glfw"

OpenGLContext :: struct {
	window:                glfw.WindowHandle,
	shader_program:        u32,
	camera:                Camera,
	first_mouse:           bool,
	last_x, last_y:        f32,
	delta_time, last_time: f32,
	num_of_point_lights:   i32,
	skybox_program:        u32,
	skybox_cubemap:        OpenGLTexture,
	skybox_cube:           OpenGLCube,
}

gl_context: OpenGLContext

init_opengl :: proc(title: cstring, w, h: i32, fullscreen: bool) -> bool {
	glfw.Init()

	gl_context = {
		camera      = camera(),
		first_mouse = true,
		last_x      = f32(w) / 2,
		last_y      = f32(h) / 2,
		delta_time  = 0,
		last_time   = f32(glfw.GetTime()),
	}

	if ope_context.backend == .OpenGL {
		glfw.WindowHint(glfw.CONTEXT_VERSION_MAJOR, 4)
		glfw.WindowHint(glfw.CONTEXT_VERSION_MINOR, 6)
	} else {
		glfw.WindowHint(glfw.CONTEXT_VERSION_MAJOR, 3)
		glfw.WindowHint(glfw.CONTEXT_VERSION_MINOR, 3)
	}
	glfw.WindowHint(glfw.OPENGL_PROFILE, glfw.OPENGL_CORE_PROFILE)

	when ODIN_OS == .Darwin {
		glfw.WindowHint(glfw.OPENGL_FORWARD_COMPAT, glfw.TRUE)
	}

	gl_context.window = glfw.CreateWindow(
		w,
		h,
		"OpeGL",
		fullscreen ? glfw.GetPrimaryMonitor() : nil,
		nil,
	)
	assert(gl_context.window != nil)

	glfw.MakeContextCurrent(gl_context.window)
	glfw.SetCursorPosCallback(gl_context.window, gl_mouse_callback)

	glfw.SetInputMode(gl_context.window, glfw.CURSOR, glfw.CURSOR_DISABLED)

	if ope_context.backend == .OpenGL {
		gl.load_up_to(4, 6, glfw.gl_set_proc_address)
	} else {
		gl.load_up_to(3, 3, glfw.gl_set_proc_address)
	}

	vertex_shader := string(#load("../shaders/shader.vert.glsl"))
	fragment_shader := string(#load("../shaders/shader.frag.glsl"))
	program_ok: bool
	gl_context.shader_program, program_ok = gl.load_shaders_source(vertex_shader, fragment_shader)
	assert(program_ok)

	skybox_vert := string(#load("../shaders/skybox.vert.glsl"))
	skybox_frag := string(#load("../shaders/skybox.frag.glsl"))
	skybox_ok: bool
	gl_context.skybox_program, skybox_ok = gl.load_shaders_source(skybox_vert, skybox_frag)
	assert(skybox_ok)

	gl.UseProgram(gl_context.skybox_program)
	set_int(gl_context.skybox_program, "skybox", 0)
	gl.UseProgram(gl_context.shader_program)

	gl.Enable(gl.DEPTH_TEST)

	gl.Enable(gl.CULL_FACE)
	gl.CullFace(gl.BACK)

	return true
}

opengl_process_inputs :: proc(window: glfw.WindowHandle) {
	if glfw.GetKey(window, glfw.KEY_ESCAPE) == glfw.PRESS {
		glfw.SetWindowShouldClose(window, true)
	}

	movement: Movement
	if glfw.GetKey(window, glfw.KEY_W) == glfw.PRESS do movement += {.Forward}
	if glfw.GetKey(window, glfw.KEY_S) == glfw.PRESS do movement += {.Backward}
	if glfw.GetKey(window, glfw.KEY_A) == glfw.PRESS do movement += {.Left}
	if glfw.GetKey(window, glfw.KEY_D) == glfw.PRESS do movement += {.Right}

	process_keyboard(&gl_context.camera, movement, gl_context.delta_time)
}

opengl_window_should_close :: proc() -> bool {
	return bool(glfw.WindowShouldClose(gl_context.window))
}

opengl_begin_drawing :: proc() {
	current_time := f32(glfw.GetTime())
	gl_context.delta_time = current_time - gl_context.last_time
	gl_context.last_time = current_time

	opengl_process_inputs(gl_context.window)

	gl.ClearColor(0.2, 0.3, 0.3, 1.0)
	gl.Clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT)

	gl.UseProgram(gl_context.shader_program)

	view := get_view(&gl_context.camera)
	w, h := glfw.GetFramebufferSize(gl_context.window)
	if w <= 0 || h <= 0 do return
	gl.Viewport(0, 0, w, h)
	proj := linalg.matrix4_perspective_f32(linalg.to_radians(f32(45)), f32(w) / f32(h), 0.1, 100)

	vp := proj * view

	set_mat4(gl_context.shader_program, "vp", &vp)

	set_vec3(gl_context.shader_program, "view_pos", gl_context.camera.position)
	set_int(gl_context.shader_program, "numOfPointLights", gl_context.num_of_point_lights)
}

opengl_end_drawing :: proc() {
	glfw.SwapBuffers(gl_context.window)
	glfw.PollEvents()
}

set_bool :: proc(program: u32, name: cstring, value: bool) {
	gl.Uniform1i(gl.GetUniformLocation(program, name), i32(value))
}

set_int :: proc(program: u32, name: cstring, value: i32) {
	gl.Uniform1i(gl.GetUniformLocation(program, name), value)
}

set_float :: proc(program: u32, name: cstring, value: f32) {
	gl.Uniform1f(gl.GetUniformLocation(program, name), value)
}

set_vec3 :: proc(program: u32, name: cstring, value: [3]f32) {
	v := value
	gl.Uniform3fv(gl.GetUniformLocation(program, name), 1, &v[0])
}

set_vec4 :: proc(program: u32, name: cstring, value: [4]f32) {
	v := value
	gl.Uniform4fv(gl.GetUniformLocation(program, name), 1, &v[0])
}

set_mat4 :: proc(program: u32, name: cstring, mat: ^matrix[4, 4]f32) {
	gl.UniformMatrix4fv(gl.GetUniformLocation(program, name), 1, false, &mat[0, 0])
}

gl_mouse_callback :: proc "c" (window: glfw.WindowHandle, xposIn, yposIn: f64) {
	context = runtime.default_context()
	xpos := f32(xposIn)
	ypos := f32(yposIn)

	if gl_context.first_mouse {
		gl_context.last_x = xpos
		gl_context.last_y = ypos
		gl_context.first_mouse = false
	}

	xoffset := xpos - gl_context.last_x
	yoffset := ypos - gl_context.last_y

	gl_context.last_x = xpos
	gl_context.last_y = ypos

	process_mouse(&gl_context.camera, xoffset, yoffset)
}
