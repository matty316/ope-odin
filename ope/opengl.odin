package ope

import "core:fmt"
import "core:math/linalg"
import "core:os"
import gl "vendor:OpenGL"
import sdl "vendor:sdl3"

OpenGLContext :: struct {
	gl_ctx:                 sdl.GLContext,
	shader_program:         u32,
	skybox_program:         u32,
	skybox_cubemap:         OpenGLTexture,
	skybox_cube:            OpenGLCube,
	fbo:                    u32,
	shadow_program:         u32,
	depth_map:              OpenGLTexture,
	light_space_mat:        matrix[4, 4]f32,
	rendering_shadow:       bool,
	point_fbo:              u32,
	point_shadow_program:   u32,
	point_depth_maps:       [MAX_POINT_LIGHTS]OpenGLTexture,
	rendering_point_shadow: bool,
	hdr_fbo:                u32,
	hdr_color_tex:          u32,
	hdr_bright_tex:         u32,
	hdr_depth_rbo:          u32,
	hdr_width:              i32,
	hdr_height:             i32,
	bloom_mip_fbo:          [4]u32,
	bloom_mip_tex:          [4]u32,
	downsample_program:     u32,
	upsample_program:       u32,
	composite_program:      u32,
	fullscreen_vao:         u32,
	text_program:           u32,
	text_vao:               u32,
	text_vbo:               u32,
	text_ebo:               u32,
}

gl_context: OpenGLContext

init_opengl :: proc() -> bool {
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

	gl.BindFragDataLocation(gl_context.shader_program, 0, "FragColor")
	gl.BindFragDataLocation(gl_context.shader_program, 1, "BrightColor")
	gl.LinkProgram(gl_context.shader_program)

	skybox_vert := string(#load("../shaders/skybox.vert.glsl"))
	skybox_frag := string(#load("../shaders/skybox.frag.glsl"))
	skybox_ok: bool
	gl_context.skybox_program, skybox_ok = gl.load_shaders_source(skybox_vert, skybox_frag)
	assert(skybox_ok)

	gl.BindFragDataLocation(gl_context.skybox_program, 0, "FragColor")
	gl.BindFragDataLocation(gl_context.skybox_program, 1, "BrightColor")
	gl.LinkProgram(gl_context.skybox_program)

	gl.UseProgram(gl_context.skybox_program)
	set_int(gl_context.skybox_program, "skybox", 0)
	gl.UseProgram(gl_context.shader_program)

	shadow_ok: bool
	gl_context.shadow_program, shadow_ok = gl.load_shaders_source(
		string(#load("../shaders/shadow.vert.glsl")),
		string(#load("../shaders/shadow.frag.glsl")),
	)
	assert(shadow_ok)

	gl_context.depth_map = gl_create_depth_texture(SHADOW_WIDTH, SHADOW_HEIGHT)

	point_shadow_ok: bool
	gl_context.point_shadow_program, point_shadow_ok = gl.load_shaders_source(
		string(#load("../shaders/point_shadow.vert.glsl")),
		string(#load("../shaders/point_shadow.frag.glsl")),
	)
	assert(point_shadow_ok)

	if ope_context.backend == .OpenGL {
		gl.CreateFramebuffers(1, &gl_context.point_fbo)
		gl.NamedFramebufferDrawBuffer(gl_context.point_fbo, gl.NONE)
		gl.NamedFramebufferReadBuffer(gl_context.point_fbo, gl.NONE)
	} else {
		gl.GenFramebuffers(1, &gl_context.point_fbo)
		gl.BindFramebuffer(gl.FRAMEBUFFER, gl_context.point_fbo)
		gl.DrawBuffer(gl.NONE)
		gl.ReadBuffer(gl.NONE)
		gl.BindFramebuffer(gl.FRAMEBUFFER, 0)
	}

	for i in 0 ..< MAX_POINT_LIGHTS {
		gl_context.point_depth_maps[i] = gl_create_depth_cubemap(SHADOW_WIDTH)
	}

	bloom_vert := string(#load("../shaders/bloom.vert.glsl"))
	down_ok, up_ok, comp_ok: bool
	gl_context.downsample_program, down_ok = gl.load_shaders_source(
		bloom_vert,
		string(#load("../shaders/downsample.frag.glsl")),
	)
	assert(down_ok)
	gl.UseProgram(gl_context.downsample_program)
	set_int(gl_context.downsample_program, "srcTexture", 0)

	gl_context.upsample_program, up_ok = gl.load_shaders_source(
		bloom_vert,
		string(#load("../shaders/upsample.frag.glsl")),
	)
	assert(up_ok)
	gl.UseProgram(gl_context.upsample_program)
	set_int(gl_context.upsample_program, "srcTexture", 0)

	gl_context.composite_program, comp_ok = gl.load_shaders_source(
		bloom_vert,
		string(#load("../shaders/composite.frag.glsl")),
	)
	assert(comp_ok)
	gl.UseProgram(gl_context.composite_program)
	set_int(gl_context.composite_program, "hdrBuffer", 0)
	set_int(gl_context.composite_program, "bloomBlur", 1)

	gl.GenVertexArrays(1, &gl_context.fullscreen_vao)

	text_ok: bool
	gl_context.text_program, text_ok = gl.load_shaders_source(
		string(#load("../shaders/text.vert.glsl")),
		string(#load("../shaders/text.frag.glsl")),
	)
	assert(text_ok)
	gl.UseProgram(gl_context.text_program)
	set_int(gl_context.text_program, "fontAtlas", 0)

	gl.GenVertexArrays(1, &gl_context.text_vao)
	gl.GenBuffers(1, &gl_context.text_vbo)
	gl.GenBuffers(1, &gl_context.text_ebo)

	gl.BindVertexArray(gl_context.text_vao)
	gl.BindBuffer(gl.ARRAY_BUFFER, gl_context.text_vbo)
	gl.BindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl_context.text_ebo)

	// pos (vec2), uv (vec2), color (vec4)
	gl.EnableVertexAttribArray(0)
	gl.VertexAttribPointer(0, 2, gl.FLOAT, false, size_of(TextVertex), offset_of(TextVertex, pos))
	gl.EnableVertexAttribArray(1)
	gl.VertexAttribPointer(1, 2, gl.FLOAT, false, size_of(TextVertex), offset_of(TextVertex, uv))
	gl.EnableVertexAttribArray(2)
	gl.VertexAttribPointer(
		2,
		4,
		gl.FLOAT,
		false,
		size_of(TextVertex),
		offset_of(TextVertex, color),
	)
	gl.BindVertexArray(0)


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

	w, h: i32
	sdl.GetWindowSizeInPixels(ope_context.window, &w, &h)
	if w <= 0 || h <= 0 do return
	gl_resize_hdr_buffers(w, h)
	gl.BindFramebuffer(gl.FRAMEBUFFER, gl_context.hdr_fbo)
	gl.Viewport(0, 0, w, h)

	gl.ClearColor(0.2, 0.3, 0.3, 1.0)
	gl.Clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT)

	gl.UseProgram(gl_context.shader_program)

	view := get_view(&ope_context.camera)

	if w <= 0 || h <= 0 do return
	gl.Viewport(0, 0, w, h)
	proj := linalg.matrix4_perspective_f32(linalg.to_radians(f32(45)), f32(w) / f32(h), 0.1, 100)

	vp := proj * view

	set_mat4(gl_context.shader_program, "vp", &vp)
	set_vec3(gl_context.shader_program, "view_pos", ope_context.camera.position)
	set_int(gl_context.shader_program, "numOfPointLights", ope_context.num_of_point_lights)
	set_mat4(gl_context.shader_program, "light_space_mat", &gl_context.light_space_mat)
	set_int(gl_context.shader_program, "diffuseSampler", 0)
	set_int(gl_context.shader_program, "specularSampler", 1)
	set_int(gl_context.shader_program, "normalSampler", 7)
	set_int(gl_context.shader_program, "shadowMap", 2)
	set_float(gl_context.shader_program, "point_far_plane", POINT_SHADOW_FAR)

	if ope_context.backend == .OpenGL {
		gl.BindTextureUnit(2, gl_context.depth_map.id)
		for i in 0 ..< MAX_POINT_LIGHTS {
			unit := u32(3 + i)
			name := fmt.ctprintf("pointShadowMaps[%d]", i)
			set_int(gl_context.shader_program, name, i32(unit))
			gl.BindTextureUnit(unit, gl_context.point_depth_maps[i].id)
		}
	} else {
		gl.ActiveTexture(gl.TEXTURE2)
		gl.BindTexture(gl.TEXTURE_2D, gl_context.depth_map.id)
		for i in 0 ..< MAX_POINT_LIGHTS {
			unit := u32(3 + i)
			name := fmt.ctprintf("pointShadowMaps[%d]", i)
			set_int(gl_context.shader_program, name, i32(unit))
			gl.ActiveTexture(gl.TEXTURE0 + unit)
			gl.BindTexture(gl.TEXTURE_CUBE_MAP, gl_context.point_depth_maps[i].id)
		}
	}
}

opengl_end_drawing :: proc() {
	w, h := gl_context.hdr_width, gl_context.hdr_height
	if w > 0 && h > 0 {
		gl.Disable(gl.DEPTH_TEST)
		gl.Disable(gl.CULL_FACE)
		gl.BindVertexArray(gl_context.fullscreen_vao)

		// 1. Downsample chain (hdr_bright_tex -> bloom_mip_tex[0..3])
		gl.UseProgram(gl_context.downsample_program)
		mw := w
		mh := h
		mip_sizes: [4][2]i32

		for i in 0 ..< 4 {
			mw = max(1, mw / 2)
			mh = max(1, mh / 2)
			mip_sizes[i] = {mw, mh}

			gl.BindFramebuffer(gl.FRAMEBUFFER, gl_context.bloom_mip_fbo[i])
			gl.Viewport(0, 0, mw, mh)
			set_bool(gl_context.downsample_program, "isFirstDownsample", i == 0)

			src_tex := i == 0 ? gl_context.hdr_bright_tex : gl_context.bloom_mip_tex[i - 1]
			gl.ActiveTexture(gl.TEXTURE0)
			gl.BindTexture(gl.TEXTURE_2D, src_tex)
			gl.DrawArrays(gl.TRIANGLES, 0, 3)
		}

		// 2. Additive upsample chain (mip 3 -> 2 -> 1 -> 0)
		gl.Enable(gl.BLEND)
		gl.BlendFunc(gl.ONE, gl.ONE)
		gl.BlendEquation(gl.FUNC_ADD)

		gl.UseProgram(gl_context.upsample_program)
		set_float(gl_context.upsample_program, "filterRadius", 1.5)

		for i := 3; i > 0; i -= 1 {
			dst_idx := i - 1
			gl.BindFramebuffer(gl.FRAMEBUFFER, gl_context.bloom_mip_fbo[dst_idx])
			gl.Viewport(0, 0, mip_sizes[dst_idx][0], mip_sizes[dst_idx][1])

			gl.ActiveTexture(gl.TEXTURE0)
			gl.BindTexture(gl.TEXTURE_2D, gl_context.bloom_mip_tex[i])
			gl.DrawArrays(gl.TRIANGLES, 0, 3)
		}

		gl.Disable(gl.BLEND)

		// 3. Tone-map & composite onto default framebuffer
		gl.BindFramebuffer(gl.FRAMEBUFFER, 0)
		gl.Viewport(0, 0, w, h)
		gl.UseProgram(gl_context.composite_program)
		set_float(gl_context.composite_program, "bloomIntensity", 0.45)
		set_float(gl_context.composite_program, "exposure", 1.1)

		gl.ActiveTexture(gl.TEXTURE0)
		gl.BindTexture(gl.TEXTURE_2D, gl_context.hdr_color_tex)
		gl.ActiveTexture(gl.TEXTURE1)
		gl.BindTexture(gl.TEXTURE_2D, gl_context.bloom_mip_tex[0])
		gl.DrawArrays(gl.TRIANGLES, 0, 3)

		opengl_flush_text_batch()

		gl.ActiveTexture(gl.TEXTURE0)
		gl.Enable(gl.DEPTH_TEST)
		gl.Enable(gl.CULL_FACE)
	}

	sdl.GL_SwapWindow(ope_context.window)
	poll_events()
}

opengl_cleanup :: proc() {
	if gl_context.gl_ctx != nil {
		sdl.GL_DestroyContext(gl_context.gl_ctx)
		gl_context.gl_ctx = nil
	}
}

gl_resize_hdr_buffers :: proc(w, h: i32) {
	if w <= 0 || h <= 0 do return
	if gl_context.hdr_fbo != 0 && gl_context.hdr_width == w && gl_context.hdr_height == h {
		return
	}
	gl_context.hdr_width = w
	gl_context.hdr_height = h

	if gl_context.hdr_fbo != 0 {
		gl.DeleteFramebuffers(1, &gl_context.hdr_fbo)
		gl.DeleteTextures(1, &gl_context.hdr_color_tex)
		gl.DeleteTextures(1, &gl_context.hdr_bright_tex)
		gl.DeleteRenderbuffers(1, &gl_context.hdr_depth_rbo)
		gl.DeleteFramebuffers(4, &gl_context.bloom_mip_fbo[0])
		gl.DeleteTextures(4, &gl_context.bloom_mip_tex[0])
	}

	gl.GenFramebuffers(1, &gl_context.hdr_fbo)
	gl.BindFramebuffer(gl.FRAMEBUFFER, gl_context.hdr_fbo)

	texs := [2]^u32{&gl_context.hdr_color_tex, &gl_context.hdr_bright_tex}
	for i in 0 ..< 2 {
		gl.GenTextures(1, texs[i])
		gl.BindTexture(gl.TEXTURE_2D, texs[i]^)
		gl.TexImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, w, h, 0, gl.RGBA, gl.FLOAT, nil)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
		gl.FramebufferTexture2D(
			gl.FRAMEBUFFER,
			gl.COLOR_ATTACHMENT0 + u32(i),
			gl.TEXTURE_2D,
			texs[i]^,
			0,
		)
	}

	gl.GenRenderbuffers(1, &gl_context.hdr_depth_rbo)
	gl.BindRenderbuffer(gl.RENDERBUFFER, gl_context.hdr_depth_rbo)
	gl.RenderbufferStorage(gl.RENDERBUFFER, gl.DEPTH_COMPONENT24, w, h)
	gl.FramebufferRenderbuffer(
		gl.FRAMEBUFFER,
		gl.DEPTH_ATTACHMENT,
		gl.RENDERBUFFER,
		gl_context.hdr_depth_rbo,
	)

	attachments := [2]u32{gl.COLOR_ATTACHMENT0, gl.COLOR_ATTACHMENT1}
	gl.DrawBuffers(2, &attachments[0])

	mw := w
	mh := h
	gl.GenFramebuffers(4, &gl_context.bloom_mip_fbo[0])
	gl.GenTextures(4, &gl_context.bloom_mip_tex[0])
	for i in 0 ..< 4 {
		mw = max(1, mw / 2)
		mh = max(1, mh / 2)
		gl.BindFramebuffer(gl.FRAMEBUFFER, gl_context.bloom_mip_fbo[i])
		gl.BindTexture(gl.TEXTURE_2D, gl_context.bloom_mip_tex[i])
		gl.TexImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, mw, mh, 0, gl.RGBA, gl.FLOAT, nil)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
		gl.FramebufferTexture2D(
			gl.FRAMEBUFFER,
			gl.COLOR_ATTACHMENT0,
			gl.TEXTURE_2D,
			gl_context.bloom_mip_tex[i],
			0,
		)
	}

	gl.BindFramebuffer(gl.FRAMEBUFFER, 0)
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

opengl_flush_text_batch :: proc() {
	w, h := gl_context.hdr_width, gl_context.hdr_height
	if w <= 0 || h <= 0 do return

	gl.BindFramebuffer(gl.FRAMEBUFFER, 0)
	gl.Viewport(0, 0, w, h)
	gl.Disable(gl.DEPTH_TEST)
	gl.Disable(gl.CULL_FACE)

	gl.Enable(gl.BLEND)
	gl.BlendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA)
	gl.BlendEquation(gl.FUNC_ADD)

	gl.UseProgram(gl_context.text_program)
	gl.Uniform2f(gl.GetUniformLocation(gl_context.text_program, "screenSize"), f32(w), f32(h))

	gl.ActiveTexture(gl.TEXTURE0)
	gl.BindTexture(gl.TEXTURE_2D, ope_context.active_font_texture.(OpenGLTexture).id)

	gl.BindVertexArray(gl_context.text_vao)
	gl.BindBuffer(gl.ARRAY_BUFFER, gl_context.text_vbo)
	gl.BufferData(
		gl.ARRAY_BUFFER,
		len(ope_context.text_vertices) * size_of(TextVertex),
		raw_data(ope_context.text_vertices),
		gl.STREAM_DRAW,
	)

	gl.BindBuffer(gl.ELEMENT_ARRAY_BUFFER, gl_context.text_ebo)
	gl.BufferData(
		gl.ELEMENT_ARRAY_BUFFER,
		len(ope_context.text_indices) * size_of(u32),
		raw_data(ope_context.text_indices),
		gl.STREAM_DRAW,
	)

	gl.DrawElements(gl.TRIANGLES, i32(len(ope_context.text_indices)), gl.UNSIGNED_INT, nil)

	gl.BindVertexArray(0)
	gl.Disable(gl.BLEND)
	gl.Enable(gl.DEPTH_TEST)
	gl.Enable(gl.CULL_FACE)
}
