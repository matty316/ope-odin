package demo

import "../ope"

main :: proc() {
	// ope.init_auto("ope window", 1280, 720, false) // auto picks backend based os. apple == .Metal, everything else == .OpenGL
	ope.init("ope window", 1280, 720, false, .Vulkan) // .OpenGL3 == OpenGL 3.3, .OpenGL == OpenGL 4.6, .Metal == Metal, .Vulkan == Vulkan

	shape := ope.create_cube()
	floor := ope.create_quad()
	diffuse := ope.load_texture("../textures/container2.png")
	specular := ope.load_texture("../textures/container2_specular.png")
	floor_diff := ope.load_texture("../textures/Mosaic_BaseColor.png")
	floor_spec := ope.load_texture("../textures/Mosaic_Metallic.png")

	//ope.add_dir_light()
	ope.add_point_light({0, 2, 0})
	ope.add_point_light({20, 2, 0})

	ope.create_skybox(
		{
			"../textures/skybox/right.jpg",
			"../textures/skybox/left.jpg",
			"../textures/skybox/top.jpg",
			"../textures/skybox/bottom.jpg",
			"../textures/skybox/front.jpg",
			"../textures/skybox/back.jpg",
		},
	)

	for !ope.window_should_close() {
		ope.begin_drawing()

		ope.draw_shape(
			&shape,
			position = {0, 0, -3},
			scale = 1,
			diffuse = diffuse,
			specular = specular,
		)
		ope.draw_shape(&shape, position = {5, 0, -3}, scale = 1, color = ope.RED)

		ope.draw_floor(floor_diff, floor_spec)

		ope.draw_skybox()

		ope.end_drawing()
	}

	ope.destroy_shape(&shape)
	ope.destroy_shape(&floor)
	ope.destroy_texture(&diffuse)
	ope.destroy_texture(&specular)
	ope.destroy_texture(&floor_diff)
	ope.destroy_texture(&floor_spec)

	ope.cleanup()
}
