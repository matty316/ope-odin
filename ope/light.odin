package ope

MAX_POINT_LIGHTS :: 4

DirLight :: struct {
	direction: [3]f32,
	ambient:   [3]f32,
	diffuse:   [3]f32,
	specular:  [3]f32,
}

PointLight :: struct {
	position:    [3]f32,
	ambient:     [3]f32,
	diffuse:     [3]f32,
	specular:    [3]f32,
	attenuation: [3]f32,
}

add_dir_light :: proc(
	direction: [3]f32 = {-0.2, -1, -0.3},
	ambient: [3]f32 = {0.05, 0.05, 0.05},
	diffuse: [3]f32 = {0.4, 0.4, 0.4},
	specular: [3]f32 = {0.5, 0.5, 0.5},
) {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		gl_add_dir_light({direction, ambient, diffuse, specular})
	case .Vulkan:
		vk_add_dir_light({direction, ambient, diffuse, specular})
	case .Metal:
		when ODIN_OS == .Darwin {
			mtl_add_dir_light({direction, ambient, diffuse, specular})
		} else {break}
	}
}

add_point_light :: proc(
	position: [3]f32,
	ambient: [3]f32 = {0.05, 0.05, 0.05},
	diffuse: [3]f32 = {0.8, 0.8, 0.8},
	specular: [3]f32 = {1, 1, 1},
	attenuation: [3]f32 = {1, 0.09, 0.032},
) {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		gl_add_point_light({position, ambient, diffuse, specular, attenuation})
	case .Vulkan:
		vk_add_point_light({position, ambient, diffuse, specular, attenuation})
	case .Metal:
		when ODIN_OS == .Darwin {
			mtl_add_point_light({position, ambient, diffuse, specular, attenuation})
		} else {break}
	}
}
