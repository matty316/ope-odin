package ope

import "core:fmt"
import "core:os"
import "vendor:glfw"

Backend :: enum {
	OpenGL,
	Vulkan,
	Metal,
}

OpeContext :: struct {
	backend:       Backend,
	white_texture: Texture,
	black_texture: Texture,
}

ope_context: OpeContext

init :: proc(b: Maybe(Backend) = nil) {
	backend: Backend
	if chosen, ok := b.?; ok {
		backend = chosen
	} else {
		when ODIN_OS == .Darwin {
			backend = .Metal
		} else {
			backend = .OpenGL
		}
	}
	ope_context = {
		backend = backend,
	}
	ok: bool
	switch backend {
	case .OpenGL:
		when ODIN_OS != .Darwin {
			ok = init_opengl()
		} else {
			fmt.println("ope, opengl is only available on non apple platforms")
			os.exit(1)
		}
	case .Vulkan:
		ok = init_vulkan()
	case .Metal:
		when ODIN_OS == .Darwin {
			ok = init_metal()
		} else {
			fmt.println("ope, metal is only available on apple platforms")
			os.exit(1)
		}
	}
	assert(ok)

	ope_context.white_texture = load_texture("../textures/white.png")
	ope_context.black_texture = load_texture("../textures/black.png")
}

window_should_close :: proc() -> bool {
	switch ope_context.backend {
	case .OpenGL:
		return opengl_window_should_close()
	case .Vulkan:
		return vulkan_window_should_close()
	case .Metal:
		when ODIN_OS == .Darwin {
			return metal_window_should_close()
		} else {
			fmt.println("ope, metal is only available on apple platforms")
			os.exit(1)
		}
	}
	return true
}

begin_drawing :: proc() {
	switch ope_context.backend {
	case .OpenGL:
		opengl_begin_drawing()
	case .Vulkan:
		vulkan_begin_drawing()
	case .Metal:
		when ODIN_OS == .Darwin {
			metal_begin_drawing()
		} else {
			fmt.println("ope, metal is only available on apple platforms")
			os.exit(1)
		}
	}
}

end_drawing :: proc() {
	switch ope_context.backend {
	case .OpenGL:
		opengl_end_drawing()
	case .Vulkan:
		vulkan_end_drawing()
	case .Metal:
		when ODIN_OS == .Darwin {
			metal_end_drawing()
		} else {
			fmt.println("ope, metal is only available on apple platforms")
			os.exit(1)
		}
	}
}

cleanup :: proc() {
	switch ope_context.backend {
	case .OpenGL:
	//todo
	case .Vulkan:
		vulkan_cleanup()
	case .Metal:
		when ODIN_OS == .Darwin {
			//todo
		} else {
			fmt.println("ope, metal is only available on apple platforms")
			os.exit(1)
		}
	}
}
