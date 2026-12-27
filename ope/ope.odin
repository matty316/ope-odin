package ope

import "core:fmt"
import "core:os"
import "vendor:glfw"

Backend :: enum {
	OpenGL,
	OpenGL3,
	Vulkan,
	Metal,
}

OpeContext :: struct {
	backend:       Backend,
	white_texture: Texture,
	black_texture: Texture,
	floor:         Shape,
}

ope_context: OpeContext

init_auto :: proc(title: cstring, w, h: i32, fullscreen: bool) {
	when ODIN_OS == .Darwin {
		init(title, w, h, fullscreen, .Metal)
	} else {
		init(title, w, h, fullscreen, .OpenGL)
	}
}

init :: proc(title: cstring, w, h: i32, fullscreen: bool, backend: Backend) {
	ope_context = {
		backend = backend,
	}

	ok: bool
	switch backend {
	case .OpenGL:
		when ODIN_OS != .Darwin {
			ok = init_opengl(title, w, h, fullscreen)
		} else {
			fmt.println("ope, opengl 4.6 not supported on apple platforms. try .OpenGL3 or .Metal")
			os.exit(1)
		}
	case .OpenGL3:
		ok = init_opengl(title, w, h, fullscreen)
	case .Vulkan:
		ok = init_vulkan(w, h)
	case .Metal:
		when ODIN_OS == .Darwin {
			ok = init_metal(title, w, h, fullscreen)
		} else {
			fmt.println("ope, metal is only available on apple platforms")
			os.exit(1)
		}
	}
	assert(ok)

	ope_context.white_texture = load_texture("../textures/white.png")
	ope_context.black_texture = load_texture("../textures/black.png")
	ope_context.floor = create_quad()
}

window_should_close :: proc() -> bool {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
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
	case .OpenGL, .OpenGL3:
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
	case .OpenGL, .OpenGL3:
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
	case .OpenGL, .OpenGL3:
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
