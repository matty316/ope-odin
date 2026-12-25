package demo

import "../ope"

main :: proc() {
	ope.init(.Metal)

	for !ope.window_should_close() {
		ope.begin_drawing()

		ope.draw()

		ope.end_drawing()
	}

	ope.cleanup()
}
