package ope

SHADOW_WIDTH :: 4096
SHADOW_HEIGHT :: 4096

POINT_SHADOW_FAR :: 25.0
MAX_POINT_SHADOWS :: 4

begin_render_shadow :: proc() {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		gl_begin_render_shadow(SHADOW_WIDTH, SHADOW_HEIGHT)
	case .Vulkan:
		vk_begin_render_shadow(SHADOW_WIDTH, SHADOW_HEIGHT)
	case .Metal:
		when ODIN_OS == .Darwin {
			mtl_begin_render_shadow(SHADOW_WIDTH, SHADOW_HEIGHT)
		}
	}
}

end_render_shadow :: proc() {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		gl_end_render_shadow()
	case .Vulkan:
		vk_end_render_shadow()
	case .Metal:
		when ODIN_OS == .Darwin {
			mtl_end_render_shadow()
		}
	}
}

begin_render_point_shadow :: proc(light_index: i32, face: int) {
	if light_index >= MAX_POINT_SHADOWS do return
	ope_context.rendering_point_shadow = true
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		gl_begin_render_point_shadow(light_index, i32(face), SHADOW_WIDTH)
	case .Vulkan:
		vk_begin_render_point_shadow(light_index, i32(face), SHADOW_WIDTH)
	case .Metal:
		when ODIN_OS == .Darwin {
			mtl_begin_render_point_shadow(light_index, i32(face), SHADOW_WIDTH)
		}
	}
}

end_render_point_shadow :: proc() {
	if !ope_context.rendering_point_shadow do return
	ope_context.rendering_point_shadow = false
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		gl_end_render_point_shadow()
	case .Vulkan:
		vk_end_render_point_shadow()
	case .Metal:
		when ODIN_OS == .Darwin {
			mtl_end_render_point_shadow()
		}
	}
}
