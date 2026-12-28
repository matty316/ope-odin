package ope

import "core:fmt"
import "core:math/linalg"
import "core:os"
import gl "vendor:OpenGL"
import sdl "vendor:sdl3"

OpenGLContext :: struct {
	gl_ctx:         sdl.GLContext,
	shader_program: u32,
	skybox_program: u32,
	skybox_cubemap: OpenGLTexture,
	skybox_cube:    OpenGLCube,
}

gl_context: OpenGLContext

init_opengl :: proc(title: cstring, w, h: i32, fullscreen: bool) -> bool {
	gl_context.gl_ctx = sdl.GL_CreateContext(ope_context.window)
	if gl_context.gl_ctx == nil {
		fmt.printfln("SDL_GL_CreateContext failed: %s", sdl.GetError())
		return false
	}

	ok := sdl.GL_MakeCurrent(ope_context.window, gl_context.gl_ctx)
	assert(ok)

	// Enable VSync (1) or disable (0)
	sdl.GL_SetSwapInterval(1)

	if ope_context.backend == .OpenGL {
		gl.load_up_to(4, 6, sdl.gl_set_proc_address)
	} else {
		gl.load_up_to(3, 3, sdl.gl_set_proc_address)
	}

	vertex_shader := string(#load("../shaders/shader.vert.glsl"))
	fragment_shader := string(#load("../shaders/shader.frag.glsl"))
	program_ok: bool
	gl_context.shader_program, program_ok = gl.load_shaders_source(vertex_shader, fragment_shader)
	if !program_ok {
		msg, err_type := gl.get_last_error_message()
		fmt.printfln("Shader error (%v): %s", err_type, msg)
		os.exit(1)
	}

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

opengl_window_should_close :: proc() -> bool {
	return ope_context.should_close
}

opengl_begin_drawing :: proc() {
	now := sdl.GetPerformanceCounter()
	ope_context.delta_time =
		f32(now - ope_context.last_counter) / f32(sdl.GetPerformanceFrequency())
	ope_context.last_counter = now

	process_inputs()

	gl.ClearColor(0.2, 0.3, 0.3, 1.0)
	gl.Clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT)

	gl.UseProgram(gl_context.shader_program)

	view := get_view(&ope_context.camera)
	w, h: i32
	sdl.GetWindowSizeInPixels(ope_context.window, &w, &h)
	if w <= 0 || h <= 0 do return
	gl.Viewport(0, 0, w, h)
	proj := linalg.matrix4_perspective_f32(linalg.to_radians(f32(45)), f32(w) / f32(h), 0.1, 100)

	vp := proj * view

	set_mat4(gl_context.shader_program, "vp", &vp)
	set_vec3(gl_context.shader_program, "view_pos", ope_context.camera.position)
	set_int(gl_context.shader_program, "numOfPointLights", ope_context.num_of_point_lights)
}

opengl_end_drawing :: proc() {
	sdl.GL_SwapWindow(ope_context.window)
	poll_events()
}

opengl_cleanup :: proc() {
	if gl_context.gl_ctx != nil {
		sdl.GL_DestroyContext(gl_context.gl_ctx)
		gl_context.gl_ctx = nil
	}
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
