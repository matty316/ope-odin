# ope

a very midwestern rendering framework

## about

ope is a 3D rendering framework. it supports multiple graphics APIs. currently OpenGL 3.3, OpenGL 4.6 and Metal (soon to be Vulkan too). 

i'm buidling this to learn and improve my graphic programming knowledge so probably don't use this to make a triple A game just yet.

## dependencies

glfw

...that's it i think. install it with a package manager

## how to use

see demo

```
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


```

## run demo

```
cd demo
odin run .
```
