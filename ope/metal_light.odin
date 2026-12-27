#+build darwin
package ope

mtl_add_dir_light :: proc(light: DirLight) {
	mtl_context.dirLight = light
}

mtl_add_point_light :: proc(light: PointLight) {
	assert(mtl_context.num_of_point_lights < MAX_POINT_LIGHTS, "ope, thats too many point lights")

	mtl_context.point_lights[mtl_context.num_of_point_lights] = light
	mtl_context.num_of_point_lights += 1
}
