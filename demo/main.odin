package demo

import "../ope"

shape: ope.Shape
diffuse: ope.Texture
specular: ope.Texture
floor_diff: ope.Texture
floor_spec: ope.Texture
floor_norm: ope.Texture
mesh: ope.Shape

HEIGHT :: 6
lightPos: [3]f32 = {0, HEIGHT - 1, 0}
NUM_LIGHTS_PER_ROW :: 4
DISTANCE_BETWEEN_LIGHTS :: 20

main :: proc() {
	// ope.init_auto("ope window", 1280, 720, false) // auto picks backend based os. apple == .Metal, everything else == .Vulkan
	ope.init("ope window", 1280, 720, false, .Vulkan) // .OpenGL3 == OpenGL 3.3, .OpenGL == OpenGL 4.6, .Metal == Metal, .Vulkan == Vulkan

	shape = ope.create_cube()
	diffuse = ope.load_texture("../textures/container2.png")
	specular = ope.load_texture("../textures/container2_specular.png")
	floor_diff = ope.load_texture("../textures/BrokenTile_BaseColor.png")
	floor_spec = ope.load_texture("../textures/BrokenTile_Metallic.png")
	floor_norm = ope.load_texture("../textures/BrokenTile_Normal.png")

	vertices, indices := generate_sphere()
	mesh = ope.create_mesh(vertices[:], indices[:])

	font := ope.load_font("../fonts/JetBrainsMonoNLNerdFont-Medium.ttf")

	// ope.add_dir_light()
	for i in 0 ..< NUM_LIGHTS_PER_ROW {
		for j in 0 ..< NUM_LIGHTS_PER_ROW {
			l := lightPos
			l.x += f32(i * DISTANCE_BETWEEN_LIGHTS)
			l.z += f32(j * DISTANCE_BETWEEN_LIGHTS)
			ope.add_point_light(l)
		}
	}

	ope.create_skybox(
		{
			"../textures/skybox/right.jpg",
			"../textures/skybox/left.jpg",
			"../textures/skybox/top.jpg",
			"../textures/skybox/bottom.jpg",
			"../textures/skybox/front.jpg",
			"../textures/skybox/back.jpg",
		},
	)

	for !ope.window_should_close() {
		ope.begin_render_shadow()
		render_scene()
		ope.end_render_shadow()

		for i in 0 ..< ope.num_of_point_lights() {
			for face in 0 ..< 6 {
				ope.begin_render_point_shadow(i, face)
				render_scene()
				ope.end_render_point_shadow()
			}
		}

		ope.begin_drawing()
		render_scene()
		for i in 0 ..< NUM_LIGHTS_PER_ROW {
			for j in 0 ..< NUM_LIGHTS_PER_ROW {
				l := lightPos
				l.x += f32(i * DISTANCE_BETWEEN_LIGHTS)
				l.z += f32(j * DISTANCE_BETWEEN_LIGHTS)
				ope.draw_shape(&mesh, l, scale = 0.1, emissive = 1000.0)
			}
		}
		ope.draw_skybox()

		ope.draw_text(font, "ope, here's some text", 100, 100)
		ope.end_drawing()
	}

	ope.destroy_shape(&mesh)
	ope.destroy_shape(&shape)
	ope.destroy_texture(&diffuse)
	ope.destroy_texture(&specular)
	ope.destroy_texture(&floor_diff)
	ope.destroy_texture(&floor_spec)
	ope.destroy_texture(&floor_norm)
	ope.destroy_font(&font)

	ope.cleanup()
}

render_scene :: proc() {
	ope.draw_shape(
		&shape,
		position = {0, 0, -3},
		scale = 1,
		diffuse = diffuse,
		specular = specular,
	)
	ope.draw_shape(&mesh, position = {5, 1, -3}, scale = 1, color = ope.RED)
	// ope.draw_ceiling(floor_diff, floor_spec, floor_norm, height = HEIGHT)
	// ope.draw_walls(floor_diff, floor_spec, floor_norm)
	ope.draw_floor(floor_diff, floor_spec, floor_norm)
}
