package ope

import "core:math"
import "core:math/linalg"
import sdl "vendor:sdl3"

PLAYER_HEIGHT :: 2

Movement_Direction :: enum {
	Forward,
	Backward,
	Left,
	Right,
}
Movement :: bit_set[Movement_Direction]

Camera :: struct {
	position:          [3]f32,
	front:             [3]f32,
	up:                [3]f32,
	right:             [3]f32,
	world_up:          [3]f32,
	orientation:       quaternion128,
	speed:             f32,
	mouse_sensitivity: f32,
}

camera :: proc(position: [3]f32 = {0, 0, 3}, up: [3]f32 = {0, 1, 0}) -> Camera {
	c := Camera {
		position          = position,
		up                = up,
		orientation       = linalg.QUATERNIONF32_IDENTITY,
		world_up          = up,
		speed             = 5,
		mouse_sensitivity = 0.1,
	}

	update_camera_vecs(&c)
	return c
}

update_camera_vecs :: proc(c: ^Camera) {
	c.orientation = linalg.normalize(c.orientation)

	c.front = linalg.quaternion_mul_vector3(c.orientation, [3]f32{0, 0, -1})
	c.right = linalg.quaternion_mul_vector3(c.orientation, [3]f32{1, 0, 0})
	c.up = linalg.quaternion_mul_vector3(c.orientation, [3]f32{0, 1, 0})
}

get_view :: proc(c: ^Camera) -> matrix[4, 4]f32 {
	return linalg.matrix4_look_at_f32(c.position, c.position + c.front, c.up)
}

process_keyboard :: proc(c: ^Camera, movement: Movement, deltaTime: f32) {
	velocity := c.speed * deltaTime

	flat_front := linalg.normalize0([3]f32{c.front.x, 0, c.front.z})
	flat_right := linalg.normalize0([3]f32{c.right.x, 0, c.right.z})

	dir: [3]f32
	if .Forward in movement do dir += flat_front
	if .Backward in movement do dir -= flat_front
	if .Left in movement do dir -= flat_right
	if .Right in movement do dir += flat_right

	c.position += linalg.normalize0(dir) * velocity
	c.position.y = PLAYER_HEIGHT
}

process_mouse :: proc(c: ^Camera, dx: f32, dy: f32) {
	yaw_rad := linalg.to_radians(-dx * c.mouse_sensitivity)
	pitch_rad := linalg.to_radians(-dy * c.mouse_sensitivity)

	// Yaw around world_up (pre-multiply) to prevent unintended camera roll
	q_yaw := linalg.quaternion_angle_axis_f32(yaw_rad, c.world_up)

	// Pitch around local right axis (post-multiply)
	q_pitch := linalg.quaternion_angle_axis_f32(pitch_rad, [3]f32{1, 0, 0})

	c.orientation = q_yaw * c.orientation * q_pitch
	update_camera_vecs(c)
}

get_proj :: proc(window: ^sdl.Window) -> matrix[4, 4]f32 {
	fov := f32(linalg.to_radians(45.0))

	w, h: i32
	sdl.GetWindowSizeInPixels(window, &w, &h)

	aspect := f32(w) / f32(h)
	proj := linalg.matrix4_perspective_f32(fov, aspect, 0.1, 1000.0, true)

	// Remaps Z from [-1, 1] to [0, 1] for Vulkan / Metal / DirectX
	z_zero_to_one := matrix[4, 4]f32{
		1, 0, 0, 0,
		0, 1, 0, 0,
		0, 0, 0.5, 0.5,
		0, 0, 0, 1,
	}

	return z_zero_to_one * proj
}

get_model :: proc(
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
) -> matrix[4, 4]f32 {
	quat := linalg.quaternion_angle_axis_f32(angle, linalg.normalize0(rotation))

	model_mat := linalg.MATRIX4F32_IDENTITY
	model_mat *= linalg.matrix4_translate_f32(position)
	model_mat *= linalg.matrix4_from_quaternion_f32(quat)
	model_mat *= linalg.matrix4_scale_f32(scale)

	return model_mat
}
