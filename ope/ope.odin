package ope

import "base:runtime"
import "core:fmt"
import "core:math/linalg"
import "core:os"
import sdl "vendor:sdl3"

Backend :: enum {
	OpenGL,
	OpenGL3,
	Vulkan,
	Metal,
}

GAMECONTROLLER_DB :: #load("../gamecontrollerdb.txt", cstring)

OpeContext :: struct {
	backend:             Backend,
	white_texture:       Texture,
	black_texture:       Texture,
	floor:               Shape,
	window:              ^sdl.Window,
	should_close:        bool,
	camera:              Camera,
	delta_time:          f32,
	last_counter:        u64,
	num_of_point_lights: i32,
	dir_light:           DirLight,
	point_lights:        [MAX_POINT_LIGHTS]PointLight,
	gamepad:             ^sdl.Gamepad,
	look_sensitvity:     f32,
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
		backend         = backend,
		camera          = camera(),
		delta_time      = 0,
		look_sensitvity = 1000,
	}

	window_ok := init_window(title, w, h, fullscreen, backend)
	assert(window_ok)

	ok: bool
	switch backend {
	case .OpenGL:
		fmt.println("Open GL 4.6 Selected")
		when ODIN_OS != .Darwin {
			ok = init_opengl(title, w, h, fullscreen)
		} else {
			fmt.println("ope, opengl 4.6 not supported on apple platforms. try .OpenGL3 or .Metal")
			os.exit(1)
		}
	case .OpenGL3:
		fmt.println("Open GL 3.3 Selected")
		ok = init_opengl(title, w, h, fullscreen)
	case .Vulkan:
		fmt.println("Vulkan Selected")
		ok = init_vulkan(ope_context.window)
	case .Metal:
		fmt.println("Metal Selected")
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
}


init_window :: proc(title: cstring, w, h: i32, fullscreen: bool, backend: Backend) -> bool {
	if !sdl.Init({.VIDEO, .GAMEPAD}) {
		fmt.printfln("SDL_Init failed: %s", sdl.GetError())
		return false
	}

	flags: sdl.WindowFlags = {.RESIZABLE, .HIGH_PIXEL_DENSITY}
	if fullscreen do flags += {.FULLSCREEN}

	switch backend {
	case .OpenGL, .OpenGL3:
		if backend == .OpenGL {
			sdl.GL_SetAttribute(.CONTEXT_MAJOR_VERSION, 4)
			sdl.GL_SetAttribute(.CONTEXT_MINOR_VERSION, 6)
		} else {
			sdl.GL_SetAttribute(.CONTEXT_MAJOR_VERSION, 3)
			sdl.GL_SetAttribute(.CONTEXT_MINOR_VERSION, 3)
		}
		sdl.GL_SetAttribute(.CONTEXT_PROFILE_MASK, i32(sdl.GL_CONTEXT_PROFILE_CORE))
		when ODIN_OS == .Darwin {
			sdl.GL_SetAttribute(.CONTEXT_FLAGS, i32(sdl.GL_CONTEXT_FORWARD_COMPATIBLE_FLAG))
		}
		flags += {.OPENGL}
	case .Vulkan:
		flags += {.VULKAN}
	case .Metal:
		flags += {.METAL}
	}

	ope_context.window = sdl.CreateWindow(title, w, h, flags)
	if ope_context.window == nil do return false

	ok := sdl.SetWindowRelativeMouseMode(ope_context.window, true)
	assert(ok)

	ope_context.last_counter = sdl.GetPerformanceCounter()
	return true
}


window_should_close :: proc() -> bool {
	return ope_context.should_close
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

poll_events :: proc() {
	event: sdl.Event
	for sdl.PollEvent(&event) {
		#partial switch event.type {
		case .QUIT:
			ope_context.should_close = true
		case .KEY_DOWN:
			if event.key.key == sdl.K_ESCAPE {
				ope_context.should_close = true
			}
		case .MOUSE_MOTION:
			process_mouse(&ope_context.camera, event.motion.xrel, event.motion.yrel)
		case .GAMEPAD_ADDED:
			if ope_context.gamepad == nil {
				ope_context.gamepad = sdl.OpenGamepad(event.gdevice.which)
			}
		case .GAMEPAD_REMOVED:
			if ope_context.gamepad != nil &&
			   sdl.GetGamepadID(ope_context.gamepad) == event.gdevice.which {
				sdl.CloseGamepad(ope_context.gamepad)
				ope_context.gamepad = nil
			}
		}
	}
}

process_inputs :: proc() {
	keys := sdl.GetKeyboardState(nil)
	movement: Movement
	if keys[sdl.Scancode.W] do movement += {.Forward}
	if keys[sdl.Scancode.S] do movement += {.Backward}
	if keys[sdl.Scancode.A] do movement += {.Left}
	if keys[sdl.Scancode.D] do movement += {.Right}

	if pad := ope_context.gamepad; pad != nil {
		if sdl.GetGamepadButton(pad, .DPAD_UP) do movement += {.Forward}
		if sdl.GetGamepadButton(pad, .DPAD_DOWN) do movement += {.Backward}
		if sdl.GetGamepadButton(pad, .DPAD_LEFT) do movement += {.Left}
		if sdl.GetGamepadButton(pad, .DPAD_RIGHT) do movement += {.Right}

		DEADZONE :: 0.15
		lx := f32(sdl.GetGamepadAxis(pad, .LEFTX)) / 32767.0
		ly := f32(sdl.GetGamepadAxis(pad, .LEFTY)) / 32767.0
		if ly < -DEADZONE do movement += {.Forward}
		if ly > DEADZONE do movement += {.Backward}
		if lx < -DEADZONE do movement += {.Left}
		if lx > DEADZONE do movement += {.Right}

		rx := f32(sdl.GetGamepadAxis(pad, .RIGHTX)) / 32767.0
		ry := f32(sdl.GetGamepadAxis(pad, .RIGHTY)) / 32767.0

		mag := linalg.length([2]f32{rx, ry})
		if mag > DEADZONE {
			scale := (mag - DEADZONE) / (1.0 - DEADZONE) / mag
			rx *= scale
			ry *= scale

			xoffset := rx * ope_context.look_sensitvity * ope_context.delta_time
			yoffset := ry * ope_context.look_sensitvity * ope_context.delta_time
			process_mouse(&ope_context.camera, xoffset, yoffset)
		}
	}

	process_keyboard(&ope_context.camera, movement, ope_context.delta_time)
}
