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
	case .OpenGL, .OpenGL3:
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
	case .OpenGL, .OpenGL3:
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
	case .OpenGL, .OpenGL3:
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
	diffuse: Texture = ope_context.white_texture,
	specular: Texture = ope_context.black_texture,
	color: Color = WHITE,
	tiling: f32 = 1,
	shininess: f32 = 16,
) {
	angle_radians := linalg.to_radians(angle)

	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		switch s in shape {
		case Triangle:
			triangle: OpenGLTriangle = s.(OpenGLTriangle)
			opengl_draw_triangle(
				&triangle,
				position,
				rotation,
				angle_radians,
				scale,
				diffuse.(OpenGLTexture),
				specular.(OpenGLTexture),
				color,
				tiling,
				shininess,
			)
		case Quad:
			quad: OpenGLQuad = s.(OpenGLQuad)
			opengl_draw_quad(
				&quad,
				position,
				rotation,
				angle_radians,
				scale,
				diffuse.(OpenGLTexture),
				specular.(OpenGLTexture),
				color,
				tiling,
				shininess,
			)
		case Cube:
			cube: OpenGLCube = s.(OpenGLCube)
			opengl_draw_cube(
				&cube,
				position,
				rotation,
				angle_radians,
				scale,
				diffuse.(OpenGLTexture),
				specular.(OpenGLTexture),
				color,
				tiling,
				shininess,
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
					diffuse.(MetalTexture),
					specular.(MetalTexture),
					color,
					tiling,
					shininess,
				)
			case Quad:
				quad: MetalQuad = s.(MetalQuad)
				metal_draw_quad(
					&quad,
					position,
					rotation,
					angle_radians,
					scale,
					diffuse.(MetalTexture),
					specular.(MetalTexture),
					color,
					tiling,
					shininess,
				)
			case Cube:
				cube: MetalCube = s.(MetalCube)
				metal_draw_cube(
					&cube,
					position,
					rotation,
					angle_radians,
					scale,
					diffuse.(MetalTexture),
					specular.(MetalTexture),
					color,
					tiling,
					shininess,
				)
			}
		}
	}
}

draw_floor :: proc(diffuse: Texture, specular: Texture, scale: [3]f32 = 100, tiling: f32 = 32) {
	draw_shape(
		&ope_context.floor,
		position = {0, -0.5, 0},
		rotation = {1, 0, 0},
		angle = -90,
		scale = scale,
		diffuse = diffuse,
		specular = specular,
		tiling = tiling,
	)
}

create_skybox :: proc(paths: [6]cstring) {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		opengl_create_skybox(paths)
	case .Vulkan:
		break
	case .Metal:
		when ODIN_OS == .Darwin {
			mtl_create_skybox(paths)
		}
	}
}

draw_skybox :: proc() {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		opengl_draw_skybox()
	case .Vulkan:
		break
	case .Metal:
		when ODIN_OS == .Darwin {
			mtl_draw_skybox()
		}
	}
}
