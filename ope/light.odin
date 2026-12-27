package ope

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
	case .OpenGL:
		gl_add_dir_light({direction, ambient, diffuse, specular})
	case .Vulkan:
		break
	case .Metal:
		break
	}
}

add_point_light :: proc() {
	switch ope_context.backend {
	case .OpenGL:
	case .Vulkan:
		break
	case .Metal:
		break
	}
}
