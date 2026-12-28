package ope

SHADOW_WIDTH :: 4096
SHADOW_HEIGHT :: 4096

POINT_SHADOW_FAR :: 25.0

begin_render_shadow :: proc() {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		gl_begin_render_shadow(SHADOW_WIDTH, SHADOW_HEIGHT)
	case .Vulkan:
		break
	case .Metal:
		break
	}
}

end_render_shadow :: proc() {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		gl_end_render_shadow()
	case .Vulkan:
		break
	case .Metal:
		break
	}
}

begin_render_point_shadow :: proc(light_index: i32, face: int) {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		gl_begin_render_point_shadow(light_index, i32(face), SHADOW_WIDTH)
	case .Vulkan:
		break
	case .Metal:
		break
	}
}

end_render_point_shadow :: proc() {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		gl_end_render_point_shadow()
	case .Vulkan:
		break
	case .Metal:
		break
	}
}
