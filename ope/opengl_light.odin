package ope

import "core:fmt"
import "core:os"
import "core:strings"

gl_add_dir_light :: proc(dir_light: DirLight) {
	set_vec3(gl_context.shader_program, "dirLight.direction", dir_light.direction)
	set_vec3(gl_context.shader_program, "dirLight.ambient", dir_light.ambient)
	set_vec3(gl_context.shader_program, "dirLight.diffuse", dir_light.diffuse)
	set_vec3(gl_context.shader_program, "dirLight.specular", dir_light.specular)
}

gl_add_point_light :: proc(point_light: PointLight) {
	assert(ope_context.num_of_point_lights < MAX_POINT_LIGHTS, "ope, thats too many point lights")

	pos_str := fmt.tprintf("pointLights[%d].position", ope_context.num_of_point_lights)
	set_vec3(gl_context.shader_program, strings.clone_to_cstring(pos_str), point_light.position)

	amb_str := fmt.tprintf("pointLights[%d].ambient", ope_context.num_of_point_lights)
	set_vec3(gl_context.shader_program, strings.clone_to_cstring(amb_str), point_light.ambient)

	diff_str := fmt.tprintf("pointLights[%d].diffuse", ope_context.num_of_point_lights)
	set_vec3(gl_context.shader_program, strings.clone_to_cstring(diff_str), point_light.diffuse)

	spec_str := fmt.tprintf("pointLights[%d].specular", ope_context.num_of_point_lights)
	set_vec3(gl_context.shader_program, strings.clone_to_cstring(spec_str), point_light.specular)

	attn_str := fmt.tprintf("pointLights[%d].attenuation", ope_context.num_of_point_lights)
	set_vec3(
		gl_context.shader_program,
		strings.clone_to_cstring(attn_str),
		point_light.attenuation,
	)

	ope_context.num_of_point_lights += 1
}
