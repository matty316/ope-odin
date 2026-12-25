package ope

import "core:fmt"

Backend :: enum {
	OpenGL,
}

init :: proc(backend: Backend) {
	fmt.println("Gimme a cold POP!")
}
