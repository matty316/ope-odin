package ope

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
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR)

	gl.TexImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, w, h, 0, gl.RGBA, gl.UNSIGNED_BYTE, pixels)

	gl.GenerateMipmap(gl.TEXTURE_2D)

	stb.image_free(pixels)

	return texture
}

gl_load_texture_dsa :: proc(path: cstring) -> OpenGLTexture {
	w, h, pixels := load_image(path, true)

	texture: OpenGLTexture
	gl.CreateTextures(gl.TEXTURE_2D, 1, &texture.id)
	gl.TextureParameteri(texture.id, gl.TEXTURE_WRAP_S, gl.REPEAT)
	gl.TextureParameteri(texture.id, gl.TEXTURE_WRAP_T, gl.REPEAT)
	gl.TextureParameteri(texture.id, gl.TEXTURE_MIN_FILTER, gl.LINEAR)
	gl.TextureParameteri(texture.id, gl.TEXTURE_MAG_FILTER, gl.LINEAR)

	gl.TextureStorage2D(texture.id, 1, gl.RGBA8, w, h)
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
