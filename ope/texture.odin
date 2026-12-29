package ope

import stb "vendor:stb/image"

when ODIN_OS == .Darwin {
	Texture :: union {
		MetalTexture,
		OpenGLTexture,
		VkTexture,
	}
} else {
	Texture :: union {
		OpenGLTexture,
		VkTexture,
	}
}

load_texture :: proc(path: cstring) -> Texture {
	switch ope_context.backend {
	case .OpenGL:
		return gl_load_texture_dsa(path)
	case .OpenGL3:
		return gl_load_texture(path)
	case .Vulkan:
		return vk_load_texture(path)
	case .Metal:
		when ODIN_OS == .Darwin {
			return mtl_load_texture(path)
		}
	}
	return {}
}

load_cubemap :: proc(paths: [6]cstring) -> Texture {
	switch ope_context.backend {
	case .OpenGL:
		return gl_load_cubemap_dsa(paths)
	case .OpenGL3:
		return gl_load_cubemap(paths)
	case .Vulkan:
		return vk_load_cubemap(paths)
	case .Metal:
		when ODIN_OS == .Darwin {
			return mtl_load_cubemap(paths)
		}
	}
	return {}
}

load_image :: proc(path: cstring, flip: bool) -> (i32, i32, [^]u8) {
	stb.set_flip_vertically_on_load(flip ? 1 : 0)
	w, h: i32
	pixels := stb.load(path, &w, &h, nil, 4)
	assert(pixels != nil)
	return w, h, pixels
}

create_r8_texture :: proc(w, h: i32, pixels: []u8) -> Texture {
	switch ope_context.backend {
	case .OpenGL:
		return gl_create_r8_texture_dsa(w, h, pixels)
	case .OpenGL3:
		return gl_create_r8_texture(w, h, pixels)
	case .Vulkan:
		return vk_create_r8_texture(w, h, pixels)
	case .Metal:
		when ODIN_OS == .Darwin {
			return mtl_create_r8_texture(w, h, pixels)
		}
	}
	return {}
}
