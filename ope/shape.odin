package ope

import "core:c"
import "core:math/linalg"

Shape :: union {
	Triangle,
	Quad,
	Cube,
	Mesh,
}

when ODIN_OS == .Darwin {
	Triangle :: union {
		OpenGLTriangle,
		MetalTriangle,
		VkTriangle,
	}
} else {
	Triangle :: union {
		OpenGLTriangle,
		VkTriangle,
	}
}

when ODIN_OS == .Darwin {
	Quad :: union {
		OpenGLQuad,
		MetalQuad,
		VkQuad,
	}
} else {
	Quad :: union {
		OpenGLQuad,
		VkQuad,
	}
}

when ODIN_OS == .Darwin {
	Cube :: union {
		OpenGLCube,
		MetalCube,
		VkCube,
	}
} else {
	Cube :: union {
		OpenGLCube,
		VkCube,
	}
}

when ODIN_OS == .Darwin {
	Mesh :: union {
		OpenGLMesh,
		VkMesh,
		MetalMesh,
	}
} else {
	Mesh :: union {
		OpenGLMesh,
		VkMesh,
	}
}

create_triangle :: proc() -> Shape {
	triangle: Triangle
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		triangle = opengl_init_triangle()
	case .Vulkan:
		triangle = vk_init_triangle()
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
		quad = vk_init_quad()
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
		cube = vk_init_cube()
	case .Metal:
		when ODIN_OS == .Darwin {
			cube = metal_init_cube()
		}
	}
	return cube
}

create_mesh :: proc(vertices: []Vertex, indices: []u32) -> Shape {
	mesh: Mesh
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		mesh = opengl_init_mesh(vertices, indices)
	case .Vulkan:
		mesh = vk_init_mesh(vertices, indices)
	case .Metal:
		when ODIN_OS == .Darwin {
			mesh = metal_init_mesh(vertices, indices)
		}
	}

	return mesh
}

draw_shape :: proc(
	shape: ^Shape,
	position: [3]f32 = {0, 0, 0},
	rotation: [3]f32 = {1, 1, 1},
	angle: f32 = 0,
	scale: [3]f32 = {1, 1, 1},
	diffuse: Texture = ope_context.white_texture,
	specular: Texture = ope_context.black_texture,
	normal: Texture = ope_context.normal_texture,
	color: Color = WHITE,
	tiling: f32 = 1,
	shininess: f32 = 16,
	emissive: f32 = 0,
) {
	angle_radians := linalg.to_radians(angle)

	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		if (gl_context.rendering_shadow || gl_context.rendering_point_shadow) && emissive > 0.0 {
			return
		}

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
				normal.(OpenGLTexture),
				color,
				tiling,
				shininess,
				emissive,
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
				normal.(OpenGLTexture),
				color,
				tiling,
				shininess,
				emissive,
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
				normal.(OpenGLTexture),
				color,
				tiling,
				shininess,
				emissive,
			)
		case Mesh:
			mesh: OpenGLMesh = s.(OpenGLMesh)
			opengl_draw_mesh(
				&mesh,
				position,
				rotation,
				angle_radians,
				scale,
				diffuse.(OpenGLTexture),
				specular.(OpenGLTexture),
				normal.(OpenGLTexture),
				color,
				tiling,
				shininess,
				emissive,
			)
		}
	case .Vulkan:
		if (vk_context.data.rendering_shadow || vk_context.data.rendering_point_shadow) &&
		   emissive > 0.0 {
			return
		}

		switch s in shape {
		case Triangle:
			triangle: VkTriangle = s.(VkTriangle)
			vk_draw_triangle(
				&triangle,
				position,
				rotation,
				angle_radians,
				scale,
				diffuse.(VkTexture),
				specular.(VkTexture),
				normal.(VkTexture),
				color,
				tiling,
				shininess,
				emissive,
			)
		case Quad:
			quad: VkQuad = s.(VkQuad)
			vk_draw_quad(
				&quad,
				position,
				rotation,
				angle_radians,
				scale,
				diffuse.(VkTexture),
				specular.(VkTexture),
				normal.(VkTexture),
				color,
				tiling,
				shininess,
				emissive,
			)
		case Cube:
			cube: VkCube = s.(VkCube)
			vk_draw_cube(
				&cube,
				position,
				rotation,
				angle_radians,
				scale,
				diffuse.(VkTexture),
				specular.(VkTexture),
				normal.(VkTexture),
				color,
				tiling,
				shininess,
				emissive,
			)
		case Mesh:
			mesh: VkMesh = s.(VkMesh)
			vk_draw_mesh(
				&mesh,
				position,
				rotation,
				angle_radians,
				scale,
				diffuse.(VkTexture),
				specular.(VkTexture),
				normal.(VkTexture),
				color,
				tiling,
				shininess,
				emissive,
			)
		}
	case .Metal:
		when ODIN_OS == .Darwin {
			if (mtl_context.rendering_shadow || mtl_context.rendering_point_shadow) &&
			   emissive > 0.0 {
				return
			}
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
					normal.(MetalTexture),
					color,
					tiling,
					shininess,
					emissive,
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
					normal.(MetalTexture),
					color,
					tiling,
					shininess,
					emissive,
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
					normal.(MetalTexture),
					color,
					tiling,
					shininess,
					emissive,
				)
			case Mesh:
				mesh: MetalMesh = s.(MetalMesh)
				metal_draw_mesh(
					&mesh,
					position,
					rotation,
					angle_radians,
					scale,
					diffuse.(MetalTexture),
					specular.(MetalTexture),
					normal.(MetalTexture),
					color,
					tiling,
					shininess,
					emissive,
				)
			}
		}
	}
}

draw_floor :: proc(
	diffuse: Texture = ope_context.white_texture,
	specular: Texture = ope_context.black_texture,
	normal: Texture = ope_context.normal_texture,
	color: Color = WHITE,
	scale: [3]f32 = 100,
	tiling: f32 = 32,
) {
	draw_shape(
		&ope_context.floor,
		position = {0, -0.5, 0},
		rotation = {1, 0, 0},
		angle = -90,
		scale = scale,
		diffuse = diffuse,
		specular = specular,
		normal = normal,
		tiling = tiling,
		color = color,
		emissive = 0,
	)
}

draw_ceiling :: proc(
	diffuse: Texture = ope_context.white_texture,
	specular: Texture = ope_context.black_texture,
	normal: Texture = ope_context.normal_texture,
	color: Color = WHITE,
	height: f32 = 10,
	scale: [3]f32 = 100,
	tiling: f32 = 32,
) {
	draw_shape(
		&ope_context.floor,
		position = {0, height, 0},
		rotation = {1, 0, 0},
		angle = 90,
		scale = scale,
		diffuse = diffuse,
		specular = specular,
		normal = normal,
		tiling = tiling,
		color = color,
		emissive = 0,
	)
}

draw_walls :: proc(
	diffuse: Texture = ope_context.white_texture,
	specular: Texture = ope_context.black_texture,
	normal: Texture = ope_context.normal_texture,
	color: Color = WHITE,
	scale: [3]f32 = 100,
	tiling: f32 = 32,
	distance: f32 = 30,
) {
	draw_shape(
		&ope_context.floor,
		position = {0, 0, -distance},
		rotation = {1, 1, 1},
		angle = 0,
		scale = scale,
		diffuse = diffuse,
		normal = normal,
		specular = specular,
		tiling = tiling,
		color = color,
		emissive = 0,
	)
	draw_shape(
		&ope_context.floor,
		position = {0, 0, distance},
		rotation = {1, 0, 0},
		angle = 180,
		scale = scale,
		diffuse = diffuse,
		specular = specular,
		normal = normal,
		tiling = tiling,
		color = color,
		emissive = 0,
	)
	draw_shape(
		&ope_context.floor,
		position = {distance, 0, 0},
		rotation = {0, 1, 0},
		angle = -90,
		scale = scale,
		diffuse = diffuse,
		specular = specular,
		normal = normal,
		tiling = tiling,
		color = color,
		emissive = 0,
	)
	draw_shape(
		&ope_context.floor,
		position = {-distance, 0, 0},
		rotation = {0, 1, 0},
		angle = 90,
		scale = scale,
		diffuse = diffuse,
		specular = specular,
		normal = normal,
		tiling = tiling,
		color = color,
		emissive = 0,
	)
}

create_skybox :: proc(paths: [6]cstring) {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		opengl_create_skybox(paths)
	case .Vulkan:
		vulkan_create_skybox(paths)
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
		vulkan_draw_skybox()
	case .Metal:
		when ODIN_OS == .Darwin {
			mtl_draw_skybox()
		}
	}
}
