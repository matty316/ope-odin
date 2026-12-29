package ope

import "core:math"
import "core:os"
import sdl "vendor:sdl3"
import stbtt "vendor:stb/truetype"

FONT_ATLAS_SIZE :: 1024
FONT_FIRST_CHAR :: 32
FONT_CHAR_COUNT :: 95 // ASCII 32..126

TextVertex :: struct {
	pos:   [2]f32,
	uv:    [2]f32,
	color: [4]f32,
}

Font :: struct {
	size:      f32,
	char_data: [FONT_CHAR_COUNT]stbtt.bakedchar,
	texture:   Texture,
}

load_font :: proc(path: string, pixel_height: f32 = 32.0) -> Font {
	ttf_bytes, err := os.read_entire_file(path, context.allocator)
	assert(err == nil, "Failed to load font file")
	defer delete(ttf_bytes)

	dpi_scale := sdl.GetWindowDisplayScale(ope_context.window)
	if dpi_scale <= 0 do dpi_scale = 1.0
	baked_height := pixel_height * dpi_scale

	bitmap := make([]u8, FONT_ATLAS_SIZE * FONT_ATLAS_SIZE)
	defer delete(bitmap)

	font: Font
	font.size = baked_height

	res := stbtt.BakeFontBitmap(
		raw_data(ttf_bytes),
		0,
		baked_height,
		raw_data(bitmap),
		FONT_ATLAS_SIZE,
		FONT_ATLAS_SIZE,
		FONT_FIRST_CHAR,
		FONT_CHAR_COUNT,
		&font.char_data[0],
	)
	assert(res > 0, "Font atlas too small for requested pixel_height")

	font.texture = create_r8_texture(FONT_ATLAS_SIZE, FONT_ATLAS_SIZE, bitmap)
	return font
}

destroy_font :: proc(font: ^Font) {
	destroy_texture(&font.texture)
}

draw_text :: proc(
	text: string,
	x, y: f32,
	font: Font = ope_context.default_font,
	scale: f32 = 1.0,
	color: Color = WHITE,
) {
	if len(text) == 0 do return
	f := font

	// Track active font for the current batch (flush if switching fonts mid-frame)
	if ope_context.has_active_font && ope_context.active_font_texture != f.texture {
		flush_text_batch()
	}
	ope_context.active_font_texture = f.texture
	ope_context.has_active_font = true

	dpi_scale := sdl.GetWindowDisplayScale(ope_context.window)
	if dpi_scale <= 0 do dpi_scale = 1.0

	// Scale relative to baked pixel size; offset baseline down by ascent (~0.8 * size)
	cursor_x := (x * dpi_scale) / scale
	cursor_y := ((y * dpi_scale) / scale) + f.size * 0.8

	for ch in text {
		if ch == '\n' {
			cursor_x = (x * dpi_scale) / scale
			cursor_y += f.size * 1.2
			continue
		}
		if ch < FONT_FIRST_CHAR || ch >= FONT_FIRST_CHAR + FONT_CHAR_COUNT {
			continue
		}

		q: stbtt.aligned_quad
		stbtt.GetBakedQuad(
			&f.char_data[0],
			FONT_ATLAS_SIZE,
			FONT_ATLAS_SIZE,
			i32(ch) - FONT_FIRST_CHAR,
			&cursor_x,
			&cursor_y,
			&q,
			true,
		)

		x0 := math.round(q.x0 * scale)
		y0 := math.round(q.y0 * scale)
		x1 := math.round(q.x1 * scale)
		y1 := math.round(q.y1 * scale)

		base_idx := u32(len(ope_context.text_vertices))
		append(
			&ope_context.text_vertices,
			TextVertex{{x0, y0}, {q.s0, q.t0}, color},
			TextVertex{{x1, y0}, {q.s1, q.t0}, color},
			TextVertex{{x1, y1}, {q.s1, q.t1}, color},
			TextVertex{{x0, y1}, {q.s0, q.t1}, color},
		)
		append(
			&ope_context.text_indices,
			base_idx + 0,
			base_idx + 2,
			base_idx + 1,
			base_idx + 0,
			base_idx + 3,
			base_idx + 2,
		)
	}
}

flush_text_batch :: proc() {
	if len(ope_context.text_indices) == 0 || !ope_context.has_active_font {
		clear(&ope_context.text_vertices)
		clear(&ope_context.text_indices)
		return
	}

	switch ope_context.backend {
	case .OpenGL, .OpenGL3:
		opengl_flush_text_batch()
	case .Vulkan:
		vulkan_flush_text_batch()
	case .Metal:
		when ODIN_OS == .Darwin {
			metal_flush_text_batch()
		}
	}

	clear(&ope_context.text_vertices)
	clear(&ope_context.text_indices)
	ope_context.has_active_font = false
}
