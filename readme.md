# ope

a very midwestern rendering framework

## how to use

see demo

```
package demo

import "ope"

main :: proc() {
	ope.init(.Vulkan) // or .OpenGL or .Metal

	for !ope.window_should_close() {
		ope.begin_drawing()

		ope.draw()

		ope.end_drawing()
	}

	ope.cleanup()
}

```

## run demo

```
cd demo
odin run .
```
