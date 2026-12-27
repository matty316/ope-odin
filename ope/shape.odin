package ope

import "core:math/linalg"

import "../backends"

Shape :: union {
	Triangle,
	Quad,
	Cube,
}
when ODIN_OS == .Darwin {
	Triangle :: union {
		backends.OpenGLTriangle,
		backends.MetalTriangle,
	}
} else {
	Triangle :: union {
		backends.OpenGLTriangle,
	}
}
when ODIN_OS == .Darwin {
	Quad :: union {
		backends.OpenGLQuad,
		backends.MetalQuad,
	}
} else {
	Quad :: union {
		backends.OpenGLQuad,
	}
}

Cube :: union {}

create_triangle :: proc() -> Shape {
	triangle: Triangle
	switch ope_context.backend {
	case .OpenGL:
		triangle = backends.opengl_init_triangle()
	case .Vulkan:
		break
	case .Metal:
		when ODIN_OS == .Darwin {
			triangle = backends.metal_init_triangle()
		}
	}
	return triangle
}

create_quad :: proc() -> Shape {
	quad: Quad
	switch ope_context.backend {
	case .OpenGL:
		quad = backends.opengl_init_quad()
	case .Vulkan:
		break
	case .Metal:
		when ODIN_OS == .Darwin {
			quad = backends.metal_init_quad()
		}
	}
	return quad
}

draw_shape :: proc(
	shape: ^Shape,
	position: linalg.Vector3f32 = {0, 0, 0},
	rotation: linalg.Vector3f32 = {1, 1, 1},
	angle: f32 = 0,
	scale: linalg.Vector3f32 = {1, 1, 1},
	texture: Texture = ope_context.white_texture,
) {
	angle_radians := linalg.to_radians(angle)

	switch ope_context.backend {
	case .OpenGL:
		switch s in shape {
		case Triangle:
			triangle: backends.OpenGLTriangle = s.(backends.OpenGLTriangle)
			backends.opengl_draw_triangle(
				&triangle,
				position,
				rotation,
				angle_radians,
				scale,
				texture.(backends.OpenGLTexture),
			)
		case Quad:
			quad: backends.OpenGLQuad = s.(backends.OpenGLQuad)
			backends.opengl_draw_quad(
				&quad,
				position,
				rotation,
				angle_radians,
				scale,
				texture.(backends.OpenGLTexture),
			)
		case Cube:
			break
		}
	case .Vulkan:
		break
	case .Metal:
		when ODIN_OS == .Darwin {
			switch s in shape {
			case Triangle:
				triangle: backends.MetalTriangle = s.(backends.MetalTriangle)
				backends.metal_draw_triangle(
					&triangle,
					position,
					rotation,
					angle_radians,
					scale,
					texture.(backends.MetalTexture),
				)
			case Quad:
				quad: backends.MetalQuad = s.(backends.MetalQuad)
				backends.metal_draw_quad(
					&quad,
					position,
					rotation,
					angle_radians,
					scale,
					texture.(backends.MetalTexture),
				)
			case Cube:
				break
			}
		}
	}
}
