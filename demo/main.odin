package demo

import "../ope"

main :: proc() {
	ope.init_auto() // auto picks backend based os. apple == .Metal, everything else == .OpenGL
	// ope.init(.OpenGL3) // .OpenGL3 == OpenGL 3.3, .OpenGL == OpenGL 4.6, .Metal == Metal, .Vulkan == Vulkan

	shape := ope.create_cube()
	floor := ope.create_quad()
	diffuse := ope.load_texture("../textures/container2.png")
	specular := ope.load_texture("../textures/container2_specular.png")
	floor_diff := ope.load_texture("../textures/Mosaic_BaseColor.png")
	floor_spec := ope.load_texture("../textures/Mosaic_Metallic.png")

	//ope.add_dir_light()
	ope.add_point_light({0, 2, 0})
	ope.add_point_light({20, 2, 0})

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

		ope.draw_shape(
			&floor,
			position = {0, -0.5, 0},
			rotation = {1, 0, 0},
			angle = -90,
			scale = 100,
			diffuse = floor_diff,
			specular = floor_spec,
			tiling = 32,
		)

		ope.end_drawing()
	}

	ope.cleanup()
}
