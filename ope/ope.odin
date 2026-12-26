package ope

import backends "../backends"
import "core:fmt"
import "core:os"
import "vendor:glfw"

Backend :: enum {
	OpenGL,
	Vulkan,
	Metal,
}

OpeContext :: struct {
	backend: Backend,
}

ope_context: OpeContext

init :: proc(backend: Backend = .OpenGL) {
	ope_context = {
		backend = backend,
	}
	ok: bool
	switch backend {
	case .OpenGL:
		ok = backends.init_opengl()
	case .Vulkan:
		ok = backends.init_vulkan()
	case .Metal:
		when ODIN_OS == .Darwin {
			ok = backends.init_metal()
		} else {
			fmt.println("ope, metal is only available on apple platforms")
			os.exit(1)
		}
	}
	assert(ok)
}

window_should_close :: proc() -> bool {
	switch ope_context.backend {
	case .OpenGL:
		return backends.opengl_window_should_close()
	case .Vulkan:
		return backends.vulkan_window_should_close()
	case .Metal:
		when ODIN_OS == .Darwin {
			return backends.metal_window_should_close()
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
		backends.opengl_begin_drawing()
	case .Vulkan:
		backends.vulkan_begin_drawing()
	case .Metal:
		when ODIN_OS == .Darwin {
			backends.metal_begin_drawing()
		} else {
			fmt.println("ope, metal is only available on apple platforms")
			os.exit(1)
		}
	}
}

draw :: proc() {
	switch ope_context.backend {
	case .OpenGL:
		backends.opengl_draw()
	case .Vulkan:
		backends.vulkan_draw()
	case .Metal:
		when ODIN_OS == .Darwin {
			backends.metal_draw()
		} else {
			fmt.println("ope, metal is only available on apple platforms")
			os.exit(1)
		}
	}
}

end_drawing :: proc() {
	switch ope_context.backend {
	case .OpenGL:
		backends.opengl_end_drawing()
	case .Vulkan:
		backends.vulkan_end_drawing()
	case .Metal:
		when ODIN_OS == .Darwin {
			backends.metal_end_drawing()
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
		backends.vulkan_cleanup()
	case .Metal:
		when ODIN_OS == .Darwin {
			//todo
		} else {
			fmt.println("ope, metal is only available on apple platforms")
			os.exit(1)
		}
	}
}
