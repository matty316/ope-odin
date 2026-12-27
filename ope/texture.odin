package ope

import "../backends"
import "vendor:stb/image"

when ODIN_OS == .Darwin {
	Texture :: union {
		backends.MetalTexture,
	}
} else {
	Texture :: union {}
}

load_texture :: proc(path: cstring) -> Texture {
	switch ope_context.backend {
	case .OpenGL:
		break
	case .Vulkan:
		break
	case .Metal:
		when ODIN_OS == .Darwin {
			return backends.mtl_load_texture(path)
		}
	}
	return {}
}
