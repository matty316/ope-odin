package demo

import "../ope"

main :: proc() {
	ope.init()

	shape := ope.create_quad()
	texture := ope.load_texture("../textures/container.jpg")

	for !ope.window_should_close() {
		ope.begin_drawing()

		ope.draw_shape(&shape, position = {0, 0, -3}, scale = 3, texture = texture)

		ope.end_drawing()
	}

	ope.cleanup()
}
