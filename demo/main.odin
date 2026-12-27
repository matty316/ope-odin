package demo

import "../ope"

main :: proc() {
	ope.init()

	shape := ope.create_cube()
	floor := ope.create_quad()
	texture := ope.load_texture("../textures/container.jpg")
	floor_tex := ope.load_texture("../textures/brick.png")

	for !ope.window_should_close() {
		ope.begin_drawing()

		ope.draw_shape(&shape, position = {0, 0, -3}, scale = 1, texture = texture)
		ope.draw_shape(&shape, position = {5, 0, -3}, scale = 1, color = ope.RED)

		ope.draw_shape(
			&floor,
			position = {0, -0.5, 0},
			rotation = {1, 0, 0},
			angle = 90,
			scale = 100,
			texture = floor_tex,
			tiling = 32,
		)

		ope.end_drawing()
	}

	ope.cleanup()
}
