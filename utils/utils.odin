package utils

import "core:math/linalg"

SCREEN_WIDTH :: 800
SCREEN_HEIGHT :: 600

get_model :: proc(
	position: linalg.Vector3f32,
	rotation: linalg.Vector3f32,
	angle: f32,
	scale: linalg.Vector3f32,
) -> matrix[4, 4]f32 {
	model_mat := linalg.MATRIX4F32_IDENTITY
	model_mat *= linalg.matrix4_translate_f32(position)
	model_mat *= linalg.matrix4_rotate_f32(angle, rotation)
	model_mat *= linalg.matrix4_scale_f32(scale)

	return model_mat
}
