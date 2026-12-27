package ope

import gl "vendor:OpenGL"
import stb "vendor:stb/image"

OpenGLTexture :: struct {
	id: u32,
}

gl_load_texture :: proc(path: cstring) -> OpenGLTexture {
	w, h, pixels := load_image(path)

	texture: OpenGLTexture
	gl.GenTextures(1, &texture.id)
	gl.BindTexture(gl.TEXTURE_2D, texture.id)

	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.REPEAT)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.REPEAT)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR)

	gl.TexStorage2D(gl.TEXTURE_2D, 1, gl.RGBA8, w, h)
	gl.TexSubImage2D(gl.TEXTURE_2D, 0, 0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, pixels)

	gl.GenerateMipmap(texture.id)

	stb.image_free(pixels)

	return texture
}

gl_load_texture_dsa :: proc(path: cstring) -> OpenGLTexture {
	w, h, pixels := load_image(path)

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
