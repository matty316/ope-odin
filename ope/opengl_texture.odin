package ope

import gl "vendor:OpenGL"
import stb "vendor:stb/image"

OpenGLTexture :: struct {
	id: u32,
}

gl_load_texture :: proc(path: cstring) -> OpenGLTexture {
	w, h, pixels := load_image(path)

	texture: OpenGLTexture
	gl.CreateTextures(gl.TEXTURE_2D, 1, &texture.id)
	gl.TextureParameteri(texture.id, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
	gl.TextureParameteri(texture.id, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
	gl.TextureParameteri(texture.id, gl.TEXTURE_MIN_FILTER, gl.NEAREST)
	gl.TextureParameteri(texture.id, gl.TEXTURE_MAG_FILTER, gl.NEAREST)

	gl.TextureStorage2D(texture.id, 1, gl.RGBA8, w, h)
	gl.TextureSubImage2D(texture.id, 0, 0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, pixels)

	gl.GenerateTextureMipmap(texture.id)

	stb.image_free(pixels)

	return texture
}
