package demo

import "../ope"

main :: proc() {
	ope.init(.Vulkan)

	for !ope.window_should_close() {
		ope.begin_drawing()

		ope.draw()

		ope.end_drawing()
	}

	ope.cleanup()
}
