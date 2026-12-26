package demo

import "../ope"

main :: proc() {
	ope.init(.Metal)

	triangle := ope.create_triangle()

	for !ope.window_should_close() {
		ope.begin_drawing()

		ope.draw_shape(&triangle)

		ope.end_drawing()
	}

	ope.cleanup()
}
