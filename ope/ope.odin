package ope

import "base:runtime"
import "core:fmt"
import "core:os"
import "vendor:glfw"

Backend :: enum {
	OpenGL,
	OpenGL3,
	Vulkan,
	Metal,
}

GAMECONTROLLER_DB :: #load("../gamecontrollerdb.txt", cstring)

OpeContext :: struct {
	backend:               Backend,
	white_texture:         Texture,
	black_texture:         Texture,
	floor:                 Shape,
	jid:                   i32,
	window:                glfw.WindowHandle,
	camera:                Camera,
	first_mouse:           bool,
	last_x, last_y:        f32,
	delta_time, last_time: f32,
	num_of_point_lights:   i32,
	dir_light:             DirLight,
	point_lights:          [MAX_POINT_LIGHTS]PointLight,
}

ope_context: OpeContext

init_auto :: proc(title: cstring, w, h: i32, fullscreen: bool) {
	when ODIN_OS == .Darwin {
		init(title, w, h, fullscreen, .Metal)
	} else {
		init(title, w, h, fullscreen, .OpenGL)
	}
}

init :: proc(title: cstring, w, h: i32, fullscreen: bool, backend: Backend) {
	ope_context = {
		backend     = backend,
		camera      = camera(),
		first_mouse = true,
		last_x      = f32(w) / 2,
		last_y      = f32(h) / 2,
		delta_time  = 0,
		last_time   = f32(glfw.GetTime()),
	}

	ok: bool
	switch backend {
	case .OpenGL:
		when ODIN_OS != .Darwin {
			ok = init_opengl(title, w, h, fullscreen)
		} else {
			fmt.println("ope, opengl 4.6 not supported on apple platforms. try .OpenGL3 or .Metal")
			os.exit(1)
		}
	case .OpenGL3:
		ok = init_opengl(title, w, h, fullscreen)
	case .Vulkan:
		ok = init_vulkan(w, h)
	case .Metal:
		when ODIN_OS == .Darwin {
			ok = init_metal(title, w, h, fullscreen)
		} else {
			fmt.println("ope, metal is only available on apple platforms")
			os.exit(1)
		}
	}
	assert(ok)

	ope_context.white_texture = load_texture("../textures/white.png")
	ope_context.black_texture = load_texture("../textures/black.png")
	ope_context.floor = create_quad()
	ope_context.last_time = f32(glfw.GetTime())

	init_gamepad()
}

window_should_close :: proc() -> bool {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		return opengl_window_should_close()
	case .Vulkan:
		return vulkan_window_should_close()
	case .Metal:
		when ODIN_OS == .Darwin {
			return metal_window_should_close()
		} else {
			fmt.println("ope, metal is only available on apple platforms")
			os.exit(1)
		}
	}
	return true
}

begin_drawing :: proc() {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		opengl_begin_drawing()
	case .Vulkan:
		vulkan_begin_drawing()
	case .Metal:
		when ODIN_OS == .Darwin {
			metal_begin_drawing()
		} else {
			fmt.println("ope, metal is only available on apple platforms")
			os.exit(1)
		}
	}
}

end_drawing :: proc() {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		opengl_end_drawing()
	case .Vulkan:
		vulkan_end_drawing()
	case .Metal:
		when ODIN_OS == .Darwin {
			metal_end_drawing()
		} else {
			fmt.println("ope, metal is only available on apple platforms")
			os.exit(1)
		}
	}
}

cleanup :: proc() {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
	//todo
	case .Vulkan:
		vulkan_cleanup()
	case .Metal:
		when ODIN_OS == .Darwin {
			//todo
		} else {
			fmt.println("ope, metal is only available on apple platforms")
			os.exit(1)
		}
	}
}

process_inputs :: proc(window: glfw.WindowHandle) {
	if glfw.GetKey(window, glfw.KEY_ESCAPE) == glfw.PRESS {
		glfw.SetWindowShouldClose(window, true)
	}

	movement: Movement
	if glfw.GetKey(window, glfw.KEY_W) == glfw.PRESS do movement += {.Forward}
	if glfw.GetKey(window, glfw.KEY_S) == glfw.PRESS do movement += {.Backward}
	if glfw.GetKey(window, glfw.KEY_A) == glfw.PRESS do movement += {.Left}
	if glfw.GetKey(window, glfw.KEY_D) == glfw.PRESS do movement += {.Right}

	state: glfw.GamepadState
	if ope_context.jid >= 0 && glfw.GetGamepadState(ope_context.jid, &state) {
		if state.buttons[glfw.GAMEPAD_BUTTON_DPAD_UP] == glfw.PRESS do movement += {.Forward}
		if state.buttons[glfw.GAMEPAD_BUTTON_DPAD_DOWN] == glfw.PRESS do movement += {.Backward}
		if state.buttons[glfw.GAMEPAD_BUTTON_DPAD_LEFT] == glfw.PRESS do movement += {.Left}
		if state.buttons[glfw.GAMEPAD_BUTTON_DPAD_RIGHT] == glfw.PRESS do movement += {.Right}
	}

	process_keyboard(&ope_context.camera, movement, ope_context.delta_time)
}

mouse_callback :: proc "c" (window: glfw.WindowHandle, xposIn, yposIn: f64) {
	context = runtime.default_context()
	xpos := f32(xposIn)
	ypos := f32(yposIn)

	if ope_context.first_mouse {
		ope_context.last_x = xpos
		ope_context.last_y = ypos
		ope_context.first_mouse = false
	}

	xoffset := xpos - ope_context.last_x
	yoffset := ypos - ope_context.last_y

	ope_context.last_x = xpos
	ope_context.last_y = ypos

	process_mouse(&ope_context.camera, xoffset, yoffset)
}

joystick_callback :: proc "c" (jid: i32, event: i32) {
	context = runtime.default_context()
	if event == glfw.CONNECTED {
		if ope_context.jid == -1 && glfw.JoystickIsGamepad(jid) {
			ope_context.jid = jid
		}
	} else if event == glfw.DISCONNECTED {
		if jid == ope_context.jid {
			ope_context.jid = -1
		}
	}
}

init_gamepad :: proc() {
	glfw.UpdateGamepadMappings(GAMECONTROLLER_DB)

	ope_context.jid = -1
	glfw.SetJoystickCallback(joystick_callback)

	for jid in glfw.JOYSTICK_1 ..= glfw.JOYSTICK_LAST {
		if glfw.JoystickPresent(i32(jid)) == glfw.TRUE && glfw.JoystickIsGamepad(i32(jid)) {
			ope_context.jid = i32(jid)
			break
		}
	}
}
