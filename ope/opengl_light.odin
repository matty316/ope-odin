package ope

gl_add_dir_light :: proc(dir_light: DirLight) {
	set_vec3(gl_context.shader_program, "dirLight.direction", dir_light.direction)
	set_vec3(gl_context.shader_program, "dirLight.ambient", dir_light.ambient)
	set_vec3(gl_context.shader_program, "dirLight.diffuse", dir_light.diffuse)
	set_vec3(gl_context.shader_program, "dirLight.specular", dir_light.specular)
}
