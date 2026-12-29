package ope

import "base:runtime"
import "core:fmt"
import "core:math/linalg"
import "core:os"
import "core:strings"

import sdl "vendor:sdl3"

Backend :: enum {
	OpenGL,
	OpenGL3,
	Vulkan,
	Metal,
}

GAMECONTROLLER_DB :: #load("../gamecontrollerdb.txt", cstring)

OpeContext :: struct {
	backend:                Backend,
	white_texture:          Texture,
	black_texture:          Texture,
	normal_texture:         Texture,
	floor:                  Shape,
	window:                 ^sdl.Window,
	should_close:           bool,
	camera:                 Camera,
	delta_time:             f32,
	last_counter:           u64,
	num_of_point_lights:    i32,
	dir_light:              DirLight,
	point_lights:           [MAX_POINT_LIGHTS]PointLight,
	gamepad:                ^sdl.Gamepad,
	look_sensitvity:        f32,
	active_font_texture:    Texture,
	has_active_font:        bool,
	text_vertices:          [dynamic]TextVertex,
	text_indices:           [dynamic]u32,
	rendering_point_shadow: bool,
	average_interval:       f32,
	num_frames:             u32,
	accumulated_time:       f32,
	current_fps:            f32,
	default_font:           Font,
}

ope_context: OpeContext

init_auto :: proc(title: cstring, w, h: i32, fullscreen: bool) {
	when ODIN_OS == .Darwin {
		init(title, w, h, fullscreen, .Metal)
	} else {
		init(title, w, h, fullscreen, .Vulkan)
	}
}

init :: proc(title: cstring, w, h: i32, fullscreen: bool, backend: Backend) {
	ope_context = {
		backend          = backend,
		camera           = camera(),
		delta_time       = 0,
		look_sensitvity  = 1000,
		average_interval = 0.5,
	}

	when ODIN_OS != .Darwin {
		if backend == .Metal {
			fmt.println("ope, metal is only available on apple platforms. switching to vulkan")
			init_auto(title, w, h, fullscreen)
			return
		}
	}

	when ODIN_OS == .Darwin {
		if backend == .OpenGL {
			fmt.println("ope, opengl 4.6 not supported on apple platforms. switching to metal")
			init_auto(title, w, h, fullscreen)
			return
		}
	}

	window_ok := init_window(title, w, h, fullscreen, backend)
	assert(window_ok)

	ok: bool
	switch backend {
	case .OpenGL:
		fmt.println("Open GL 4.6 Selected")
		when ODIN_OS != .Darwin {
			ok = init_opengl()
		} else {
			fmt.println("ope, opengl 4.6 not supported on apple platforms. try .OpenGL3 or .Metal")
			os.exit(1)
		}
	case .OpenGL3:
		fmt.println("Open GL 3.3 Selected")
		ok = init_opengl()
	case .Vulkan:
		fmt.println("Vulkan Selected")
		ok = init_vulkan(ope_context.window)
	case .Metal:
		fmt.println("Metal Selected")
		when ODIN_OS == .Darwin {
			ok = init_metal()
		} else {
			fmt.println("ope, metal is only available on apple platforms")
			os.exit(1)
		}
	}
	assert(ok)

	ope_context.white_texture = load_texture("../textures/white.png")
	ope_context.black_texture = load_texture("../textures/black.png")
	ope_context.normal_texture = load_texture("../textures/normal.png")
	ope_context.default_font = load_font("../fonts/JetBrainsMonoNLNerdFont-Medium.ttf")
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
		when ODIN_OS == .Darwin {
			if !load_macos_vulkan() {
				fmt.eprintfln("Failed to load Vulkan library: %s", sdl.GetError())
				return false
			}
		}
		flags += {.VULKAN}
	case .Metal:
		flags += {.METAL}
	}

	ope_context.window = sdl.CreateWindow(title, w, h, flags)
	if ope_context.window == nil {
		fmt.eprintfln("SDL_CreateWindow failed: %s", sdl.GetError())
		return false
	}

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
	destroy_texture(&ope_context.white_texture)
	destroy_texture(&ope_context.black_texture)
	destroy_texture(&ope_context.normal_texture)
	destroy_shape(&ope_context.floor)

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

when ODIN_OS == .Darwin {
	load_macos_vulkan :: proc() -> bool {
		// 1. Default system/rpath search
		if sdl.Vulkan_LoadLibrary(nil) do return true

		// 2. Bundled next to the executable (portable app distribution)
		if base_path := sdl.GetBasePath(); base_path != nil {
			exe_dir := string(base_path)
			bundled_lib := strings.concatenate(
				{exe_dir, "libvulkan.1.dylib"},
				context.temp_allocator,
			)
			if os.exists(bundled_lib) {
				bundled_icd := strings.concatenate(
					{exe_dir, "MoltenVK_icd.json"},
					context.temp_allocator,
				)
				if os.exists(bundled_icd) &&
				   os.get_env("VK_DRIVER_FILES", context.temp_allocator) == "" {
					os.set_env("VK_DRIVER_FILES", bundled_icd)
				}
				if sdl.Vulkan_LoadLibrary(
					strings.clone_to_cstring(bundled_lib, context.temp_allocator),
				) {
					return true
				}
			}
		}

		// 3. VULKAN_SDK environment variable (standard LunarG SDK setup)
		if sdk := os.get_env("VULKAN_SDK", context.temp_allocator); sdk != "" {
			sdk_lib := strings.concatenate({sdk, "/lib/libvulkan.1.dylib"}, context.temp_allocator)
			if sdl.Vulkan_LoadLibrary(strings.clone_to_cstring(sdk_lib, context.temp_allocator)) {
				return true
			}
		}

		// 4. Standard global install locations (install_vulkan.py & Homebrew)
		fallback_paths := [?]cstring {
			"/usr/local/lib/libvulkan.1.dylib",
			"/opt/homebrew/lib/libvulkan.1.dylib",
		}
		for path in fallback_paths {
			if sdl.Vulkan_LoadLibrary(path) do return true
		}

		return false
	}
}

destroy_texture :: proc(tex: ^Texture) {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
	// gl.DeleteTextures(1, &tex.gl.id)
	case .Vulkan:
		vk_destroy_texture(&tex.(VkTexture))
	case .Metal:
	// ...
	}
}

destroy_shape :: proc(shape: ^Shape) {
	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
	// ...
	case .Vulkan:
		switch &s in shape {
		case Triangle:
			tri := &s.(VkTriangle)
			vk_destroy_buffer(vk_context.allocator, &tri.vertex_buffer)
		case Quad:
			quad := &s.(VkQuad)
			vk_destroy_buffer(vk_context.allocator, &quad.vertex_buffer)
			vk_destroy_buffer(vk_context.allocator, &quad.index_buffer)
		case Cube:
			cube := &s.(VkCube)
			vk_destroy_buffer(vk_context.allocator, &cube.vertex_buffer)
			vk_destroy_buffer(vk_context.allocator, &cube.index_buffer)
		case Mesh:
			mesh := &s.(VkMesh)
			vk_destroy_buffer(vk_context.allocator, &mesh.vertex_buffer)
			vk_destroy_buffer(vk_context.allocator, &mesh.index_buffer)
		}
	case .Metal:
	// ...
	}
}

num_of_point_lights :: proc() -> i32 {
	return ope_context.num_of_point_lights
}

tick :: proc(print_fps: bool = false, frame_rendered: bool = true) -> bool {
	if frame_rendered do ope_context.num_frames += 1
	ope_context.accumulated_time += ope_context.delta_time

	if ope_context.accumulated_time > ope_context.average_interval {
		ope_context.current_fps = f32(ope_context.num_frames) / ope_context.accumulated_time
		if print_fps do fmt.printfln("FPS: %.1f", ope_context.current_fps)
		ope_context.num_frames = 0
		ope_context.accumulated_time = 0
		return true
	}
	return false
}

get_fps :: proc() -> f32 {
	return ope_context.current_fps
}

draw_fps :: proc(w: f32 = 50, h: f32 = 50) {
	tick()
	fps_string := fmt.tprintf("FPS: %.1f", ope_context.current_fps)
	draw_text(fps_string, w, h)
}
