package ope

GpuDirLight :: struct {
	direction: [3]f32,
	_pad0:     f32,
	ambient:   [3]f32,
	_pad1:     f32,
	diffuse:   [3]f32,
	_pad2:     f32,
	specular:  [3]f32,
	_pad3:     f32,
}

GpuPointLight :: struct {
	position:    [3]f32,
	_pad0:       f32,
	ambient:     [3]f32,
	_pad1:       f32,
	diffuse:     [3]f32,
	_pad2:       f32,
	specular:    [3]f32,
	_pad3:       f32,
	attenuation: [3]f32,
	_pad4:       f32,
}

SceneUBO :: struct {
	vp:                  matrix[4, 4]f32,
	light_space_mat:     matrix[4, 4]f32,
	view_pos:            [3]f32,
	num_of_point_lights: i32,
	dir_light:           GpuDirLight,
	point_lights:        [MAX_POINT_LIGHTS]GpuPointLight,
	point_far_plane:     f32,
	_pad_ubo:            [3]f32,
}

vk_add_dir_light :: proc(dir_light: DirLight) {
	vk_context.data.scene_ubo.dir_light = GpuDirLight {
		direction = dir_light.direction,
		ambient   = dir_light.ambient,
		diffuse   = dir_light.diffuse,
		specular  = dir_light.specular,
	}
}

vk_add_point_light :: proc(point_light: PointLight) {
	idx := ope_context.num_of_point_lights
	vk_context.data.scene_ubo.point_lights[idx] = GpuPointLight {
		position    = point_light.position,
		ambient     = point_light.ambient,
		diffuse     = point_light.diffuse,
		specular    = point_light.specular,
		attenuation = point_light.attenuation,
	}
}
