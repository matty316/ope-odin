#+build darwin
package ope

mtl_add_dir_light :: proc(light: DirLight) {
	ope_context.dir_light = light
}

mtl_add_point_light :: proc(light: PointLight) {
	assert(ope_context.num_of_point_lights < MAX_POINT_LIGHTS, "ope, thats too many point lights")

	ope_context.point_lights[ope_context.num_of_point_lights] = light
	ope_context.num_of_point_lights += 1
}
