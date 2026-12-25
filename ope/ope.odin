package ope

import backends "../backends"
import "core:fmt"

Backend :: enum {
	OpenGL,
	Vulkan,
	Metal,
}

init :: proc(backend: Backend = .OpenGL) {
	switch backend {
	case .OpenGL:
		ok := backends.init_opengl()
		assert(ok)
	case .Vulkan:
		fmt.printfln("ope, vulkan not implemented yet")
	case .Metal:
		fmt.printfln("ope, metal not implemented yet")
	}
}
