package ope

import "../backends"

when ODIN_OS == .Darwin {
	Texture :: union {
		backends.MetalTexture,
		backends.OpenGLTexture,
	}
} else {
	Texture :: union {
		backends.OpenGLTexture,
	}
}

load_texture :: proc(path: cstring) -> Texture {
	switch ope_context.backend {
	case .OpenGL:
		return backends.gl_load_texture(path)
	case .Vulkan:
		break
	case .Metal:
		when ODIN_OS == .Darwin {
			return backends.mtl_load_texture(path)
		}
	}
	return {}
}
