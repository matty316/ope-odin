package ope

import "../backends"

Shape :: union {
	Triangle,
	Quad,
	Cube,
}

Triangle :: union {
	backends.OpenGLTriangle,
	backends.MetalTriangle,
}

Quad :: union {}

Cube :: union {}

create_triangle :: proc() -> Shape {
	triangle: Triangle
	switch ope_context.backend {
	case .OpenGL:
		triangle = backends.opengl_init_triangle()
	case .Vulkan:
		break
	case .Metal:
		triangle = backends.metal_init_triangle()
	}
	return triangle
}

draw_shape :: proc(shape: ^Shape) {
	switch ope_context.backend {
	case .OpenGL:
		opengl_triangle: backends.OpenGLTriangle = shape.(Triangle).(backends.OpenGLTriangle)
		backends.opengl_draw_triangle(&opengl_triangle)
	case .Vulkan:
		break
	case .Metal:
		metal_triangle: backends.MetalTriangle = shape.(Triangle).(backends.MetalTriangle)
		backends.metal_draw_triangle(&metal_triangle)
	}
}
