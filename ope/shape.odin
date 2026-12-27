package ope

import "core:c"
import "core:math/linalg"

Shape :: union {
	Triangle,
	Quad,
	Cube,
}
when ODIN_OS == .Darwin {
	Triangle :: union {
		OpenGLTriangle,
		MetalTriangle,
	}
} else {
	Triangle :: union {
		OpenGLTriangle,
	}
}
when ODIN_OS == .Darwin {
	Quad :: union {
		OpenGLQuad,
		MetalQuad,
	}
} else {
	Quad :: union {
		OpenGLQuad,
	}
}

when ODIN_OS == .Darwin {
	Cube :: union {
		OpenGLCube,
		MetalCube,
	}
} else {
	Cube :: union {
		OpenGLCube,
	}
}

create_triangle :: proc() -> Shape {
	triangle: Triangle
	switch ope_context.backend {
	case .OpenGL:
		triangle = opengl_init_triangle()
	case .Vulkan:
		break
	case .Metal:
		when ODIN_OS == .Darwin {
			triangle = metal_init_triangle()
		}
	}
	return triangle
}

create_quad :: proc() -> Shape {
	quad: Quad
	switch ope_context.backend {
	case .OpenGL:
		quad = opengl_init_quad()
	case .Vulkan:
		break
	case .Metal:
		when ODIN_OS == .Darwin {
			quad = metal_init_quad()
		}
	}
	return quad
}

create_cube :: proc() -> Shape {
	cube: Cube
	switch ope_context.backend {
	case .OpenGL:
		cube = opengl_init_cube()
	case .Vulkan:
		break
	case .Metal:
		when ODIN_OS == .Darwin {
			cube = metal_init_cube()
		}
	}
	return cube
}

draw_shape :: proc(
	shape: ^Shape,
	position: [3]f32 = {0, 0, 0},
	rotation: [3]f32 = {1, 1, 1},
	angle: f32 = 0,
	scale: [3]f32 = {1, 1, 1},
	texture: Texture = ope_context.white_texture,
	color: Color = WHITE,
	tiling: f32 = 1,
) {
	angle_radians := linalg.to_radians(angle)

	switch ope_context.backend {
	case .OpenGL:
		switch s in shape {
		case Triangle:
			triangle: OpenGLTriangle = s.(OpenGLTriangle)
			opengl_draw_triangle(
				&triangle,
				position,
				rotation,
				angle_radians,
				scale,
				texture.(OpenGLTexture),
				color,
				tiling,
			)
		case Quad:
			quad: OpenGLQuad = s.(OpenGLQuad)
			opengl_draw_quad(
				&quad,
				position,
				rotation,
				angle_radians,
				scale,
				texture.(OpenGLTexture),
				color,
				tiling,
			)
		case Cube:
			cube: OpenGLCube = s.(OpenGLCube)
			opengl_draw_cube(
				&cube,
				position,
				rotation,
				angle_radians,
				scale,
				texture.(OpenGLTexture),
				color,
				tiling,
			)
		}
	case .Vulkan:
		break
	case .Metal:
		when ODIN_OS == .Darwin {
			switch s in shape {
			case Triangle:
				triangle: MetalTriangle = s.(MetalTriangle)
				metal_draw_triangle(
					&triangle,
					position,
					rotation,
					angle_radians,
					scale,
					texture.(MetalTexture),
					color,
					tiling,
				)
			case Quad:
				quad: MetalQuad = s.(MetalQuad)
				metal_draw_quad(
					&quad,
					position,
					rotation,
					angle_radians,
					scale,
					texture.(MetalTexture),
					color,
					tiling,
				)
			case Cube:
				cube: MetalCube = s.(MetalCube)
				metal_draw_cube(
					&cube,
					position,
					rotation,
					angle_radians,
					scale,
					texture.(MetalTexture),
					color,
					tiling,
				)
			}
		}
	}
}
