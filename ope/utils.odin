package ope

import "core:math/linalg"

SCREEN_WIDTH :: 800
SCREEN_HEIGHT :: 600

get_model :: proc(
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
) -> matrix[4, 4]f32 {
	model_mat := linalg.MATRIX4F32_IDENTITY
	model_mat *= linalg.matrix4_translate_f32(position)
	model_mat *= linalg.matrix4_rotate_f32(angle, rotation)
	model_mat *= linalg.matrix4_scale_f32(scale)

	return model_mat
}
