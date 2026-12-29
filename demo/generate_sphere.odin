package demo

import "core:math"

import "../ope"

generate_sphere :: proc(
	radius: f32 = 1.0,
	sectors: u32 = 36,
	stacks: u32 = 18,
	allocator := context.allocator,
) -> (
	vertices: [dynamic]ope.Vertex,
	indices: [dynamic]u32,
) {
	vertices = make([dynamic]ope.Vertex, 0, (stacks + 1) * (sectors + 1), allocator)
	indices = make([dynamic]u32, 0, stacks * sectors * 6, allocator)

	inv_radius := 1.0 / radius
	sector_step := 2.0 * math.PI / f32(sectors)
	stack_step := math.PI / f32(stacks)

	for i in 0 ..= stacks {
		stack_angle := math.PI / 2.0 - f32(i) * stack_step // +pi/2 (top) to -pi/2 (bottom)
		xy := radius * math.cos(stack_angle)
		z := radius * math.sin(stack_angle)

		for j in 0 ..= sectors {
			sector_angle := f32(j) * sector_step

			x := xy * math.cos(sector_angle)
			y := xy * math.sin(sector_angle)

			// Map to Y-up world space (x, z_up, y) so poles align with +Y / -Y
			pos := [3]f32{x, z, y}
			norm := pos * inv_radius
			uv := [2]f32{f32(j) / f32(sectors), f32(i) / f32(stacks)}

			append(&vertices, ope.Vertex{pos = pos, norm = norm, uv = uv})
		}
	}

	// Counter-clockwise triangle indices
	for i in 0 ..< stacks {
		k1 := i * (sectors + 1)
		k2 := k1 + sectors + 1

		for j in 0 ..< sectors {
			if i != 0 {
				append(&indices, k1, k1 + 1, k2)
			}
			if i != stacks - 1 {
				append(&indices, k1 + 1, k2 + 1, k2)
			}
			k1 += 1
			k2 += 1
		}
	}

	return vertices, indices
}
