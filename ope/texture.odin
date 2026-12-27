package ope

import stb "vendor:stb/image"

when ODIN_OS == .Darwin {
	Texture :: union {
		MetalTexture,
		OpenGLTexture,
	}
} else {
	Texture :: union {
		OpenGLTexture,
	}
}

load_texture :: proc(path: cstring) -> Texture {
	switch ope_context.backend {
	case .OpenGL:
		return gl_load_texture_dsa(path)
	case .OpenGL3:
		return gl_load_texture(path)
	case .Vulkan:
		break
	case .Metal:
		when ODIN_OS == .Darwin {
			return mtl_load_texture(path)
		}
	}
	return {}
}

load_image :: proc(path: cstring) -> (i32, i32, [^]u8) {
	stb.set_flip_vertically_on_load(1)
	w, h: i32
	pixels := stb.load(path, &w, &h, nil, 4)
	assert(pixels != nil)
	return w, h, pixels
}
