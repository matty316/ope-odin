package demo

import "../ope"

main :: proc() {
	ope.init(.OpenGL)

	quad := ope.create_quad()

	for !ope.window_should_close() {
		ope.begin_drawing()

		ope.draw_shape(&quad)

		ope.end_drawing()
	}

	ope.cleanup()
}
