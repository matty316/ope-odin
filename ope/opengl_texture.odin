package ope

import "core:math"
import gl "vendor:OpenGL"
import stb "vendor:stb/image"

OpenGLTexture :: struct {
	id: u32,
}

gl_load_texture :: proc(path: cstring) -> OpenGLTexture {
	w, h, pixels := load_image(path, true)

	texture: OpenGLTexture
	gl.GenTextures(1, &texture.id)
	gl.BindTexture(gl.TEXTURE_2D, texture.id)

	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.REPEAT)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.REPEAT)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR)
	gl.TexParameterf(gl.TEXTURE_2D, gl.TEXTURE_MAX_ANISOTROPY, 16.0)

	gl.TexImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, w, h, 0, gl.RGBA, gl.UNSIGNED_BYTE, pixels)

	gl.GenerateMipmap(gl.TEXTURE_2D)

	stb.image_free(pixels)

	return texture
}

gl_load_texture_dsa :: proc(path: cstring) -> OpenGLTexture {
	w, h, pixels := load_image(path, true)

	levels := i32(math.floor(math.log2(f32(max(w, h))))) + 1

	texture: OpenGLTexture
	gl.CreateTextures(gl.TEXTURE_2D, 1, &texture.id)
	gl.TextureParameteri(texture.id, gl.TEXTURE_WRAP_S, gl.REPEAT)
	gl.TextureParameteri(texture.id, gl.TEXTURE_WRAP_T, gl.REPEAT)
	gl.TextureParameteri(texture.id, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR)
	gl.TextureParameteri(texture.id, gl.TEXTURE_MAG_FILTER, gl.LINEAR)
	gl.TextureParameterf(texture.id, gl.TEXTURE_MAX_ANISOTROPY, 16.0)

	gl.TextureStorage2D(texture.id, levels, gl.RGBA8, w, h)
	gl.TextureSubImage2D(texture.id, 0, 0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, pixels)

	gl.GenerateTextureMipmap(texture.id)

	stb.image_free(pixels)

	return texture
}

gl_load_cubemap :: proc(paths: [6]cstring) -> OpenGLTexture {
	texture: OpenGLTexture
	gl.GenTextures(1, &texture.id)
	gl.BindTexture(gl.TEXTURE_CUBE_MAP, texture.id)

	gl.TexParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MIN_FILTER, gl.LINEAR)
	gl.TexParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MAG_FILTER, gl.LINEAR)
	gl.TexParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
	gl.TexParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
	gl.TexParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_R, gl.CLAMP_TO_EDGE)

	for path, i in paths {
		w, h, pixels := load_image(path, false)
		gl.TexImage2D(
			gl.TEXTURE_CUBE_MAP_POSITIVE_X + u32(i),
			0,
			gl.RGBA8,
			w,
			h,
			0,
			gl.RGBA,
			gl.UNSIGNED_BYTE,
			pixels,
		)
		stb.image_free(pixels)
	}

	return texture
}

gl_load_cubemap_dsa :: proc(paths: [6]cstring) -> OpenGLTexture {
	w, h, first_pixels := load_image(paths[0], false)

	texture: OpenGLTexture
	gl.CreateTextures(gl.TEXTURE_CUBE_MAP, 1, &texture.id)

	gl.TextureParameteri(texture.id, gl.TEXTURE_MIN_FILTER, gl.LINEAR)
	gl.TextureParameteri(texture.id, gl.TEXTURE_MAG_FILTER, gl.LINEAR)
	gl.TextureParameteri(texture.id, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
	gl.TextureParameteri(texture.id, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
	gl.TextureParameteri(texture.id, gl.TEXTURE_WRAP_R, gl.CLAMP_TO_EDGE)

	gl.TextureStorage2D(texture.id, 1, gl.RGBA8, w, h)

	// Upload face 0 (+X)
	gl.TextureSubImage3D(
		texture.id,
		0,
		0,
		0,
		0, // xoffset, yoffset, zoffset (face index)
		w,
		h,
		1,
		gl.RGBA,
		gl.UNSIGNED_BYTE,
		first_pixels,
	)
	stb.image_free(first_pixels)

	// Upload faces 1..5 (-X, +Y, -Y, +Z, -Z)
	for i in 1 ..< 6 {
		width, height, pixels := load_image(paths[i], false)
		assert(width == w && height == h)

		gl.TextureSubImage3D(
			texture.id,
			0,
			0,
			0,
			i32(i),
			width,
			height,
			1,
			gl.RGBA,
			gl.UNSIGNED_BYTE,
			pixels,
		)
		stb.image_free(pixels)
	}

	return texture
}

gl_create_depth_texture :: proc(w, h: i32) -> (texture: OpenGLTexture) {
	create_frame_buffer()

	if ope_context.backend == .OpenGL {
		gl.CreateTextures(gl.TEXTURE_2D, 1, &texture.id)
		gl.TextureStorage2D(texture.id, 1, gl.DEPTH_COMPONENT24, w, h)

		gl.TextureParameteri(texture.id, gl.TEXTURE_MIN_FILTER, gl.NEAREST)
		gl.TextureParameteri(texture.id, gl.TEXTURE_MAG_FILTER, gl.NEAREST)
		gl.TextureParameteri(texture.id, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_BORDER)
		gl.TextureParameteri(texture.id, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_BORDER)

		border_color := [4]f32{1.0, 1.0, 1.0, 1.0}
		gl.TextureParameterfv(texture.id, gl.TEXTURE_BORDER_COLOR, &border_color[0])

		gl.NamedFramebufferTexture(gl_context.fbo, gl.DEPTH_ATTACHMENT, texture.id, 0)
		gl.NamedFramebufferDrawBuffer(gl_context.fbo, gl.NONE)
		gl.NamedFramebufferReadBuffer(gl_context.fbo, gl.NONE)

		status := gl.CheckNamedFramebufferStatus(gl_context.fbo, gl.FRAMEBUFFER)
		assert(status == gl.FRAMEBUFFER_COMPLETE)
	} else {
		gl.GenTextures(1, &texture.id)
		gl.BindTexture(gl.TEXTURE_2D, texture.id)
		gl.TexImage2D(
			gl.TEXTURE_2D,
			0,
			gl.DEPTH_COMPONENT24,
			w,
			h,
			0,
			gl.DEPTH_COMPONENT,
			gl.FLOAT,
			nil,
		)

		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_BORDER)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_BORDER)

		border_color := [4]f32{1.0, 1.0, 1.0, 1.0}
		gl.TexParameterfv(gl.TEXTURE_2D, gl.TEXTURE_BORDER_COLOR, &border_color[0])

		gl.BindFramebuffer(gl.FRAMEBUFFER, gl_context.fbo)
		gl.FramebufferTexture2D(gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, texture.id, 0)
		gl.DrawBuffer(gl.NONE)
		gl.ReadBuffer(gl.NONE)

		status := gl.CheckFramebufferStatus(gl.FRAMEBUFFER)
		assert(status == gl.FRAMEBUFFER_COMPLETE)
		gl.BindFramebuffer(gl.FRAMEBUFFER, 0)
	}

	return texture
}

gl_create_depth_cubemap :: proc(size: i32) -> (texture: OpenGLTexture) {
	if ope_context.backend == .OpenGL {
		gl.CreateTextures(gl.TEXTURE_CUBE_MAP, 1, &texture.id)
		gl.TextureStorage2D(texture.id, 1, gl.DEPTH_COMPONENT24, size, size)

		gl.TextureParameteri(texture.id, gl.TEXTURE_MIN_FILTER, gl.NEAREST)
		gl.TextureParameteri(texture.id, gl.TEXTURE_MAG_FILTER, gl.NEAREST)
		gl.TextureParameteri(texture.id, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
		gl.TextureParameteri(texture.id, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
		gl.TextureParameteri(texture.id, gl.TEXTURE_WRAP_R, gl.CLAMP_TO_EDGE)
	} else {
		gl.GenTextures(1, &texture.id)
		gl.BindTexture(gl.TEXTURE_CUBE_MAP, texture.id)

		gl.TexParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_BASE_LEVEL, 0)
		gl.TexParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MAX_LEVEL, 0)
		gl.TexParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MIN_FILTER, gl.NEAREST)
		gl.TexParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_MAG_FILTER, gl.NEAREST)
		gl.TexParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
		gl.TexParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
		gl.TexParameteri(gl.TEXTURE_CUBE_MAP, gl.TEXTURE_WRAP_R, gl.CLAMP_TO_EDGE)

		for i in 0 ..< 6 {
			gl.TexImage2D(
				gl.TEXTURE_CUBE_MAP_POSITIVE_X + u32(i),
				0,
				gl.DEPTH_COMPONENT24,
				size,
				size,
				0,
				gl.DEPTH_COMPONENT,
				gl.FLOAT,
				nil,
			)
		}

		gl.BindTexture(gl.TEXTURE_CUBE_MAP, 0)
	}

	return texture
}

gl_create_r8_texture :: proc(w, h: i32, pixels: []u8) -> OpenGLTexture {
	texture: OpenGLTexture
	gl.GenTextures(1, &texture.id)
	gl.BindTexture(gl.TEXTURE_2D, texture.id)

	gl.PixelStorei(gl.UNPACK_ALIGNMENT, 1)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR)

	gl.TexImage2D(gl.TEXTURE_2D, 0, gl.R8, w, h, 0, gl.RED, gl.UNSIGNED_BYTE, raw_data(pixels))
	gl.BindTexture(gl.TEXTURE_2D, 0)
	return texture
}

gl_create_r8_texture_dsa :: proc(w, h: i32, pixels: []u8) -> OpenGLTexture {
	texture: OpenGLTexture
	gl.CreateTextures(gl.TEXTURE_2D, 1, &texture.id)

	gl.PixelStorei(gl.UNPACK_ALIGNMENT, 1)
	gl.TextureParameteri(texture.id, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
	gl.TextureParameteri(texture.id, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
	gl.TextureParameteri(texture.id, gl.TEXTURE_MIN_FILTER, gl.LINEAR)
	gl.TextureParameteri(texture.id, gl.TEXTURE_MAG_FILTER, gl.LINEAR)

	gl.TextureStorage2D(texture.id, 1, gl.R8, w, h)
	gl.TextureSubImage2D(texture.id, 0, 0, 0, w, h, gl.RED, gl.UNSIGNED_BYTE, raw_data(pixels))
	return texture
}
