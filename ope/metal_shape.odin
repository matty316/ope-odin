#+build darwin
package ope

import "core:math/linalg"
import mtl "vendor:darwin/Metal"

MetalTriangle :: struct {
	vertex_buffer: ^mtl.Buffer,
}

MetalQuad :: struct {
	vertex_buffer: ^mtl.Buffer,
	index_buffer:  ^mtl.Buffer,
}

MetalCube :: struct {
	vertex_buffer: ^mtl.Buffer,
	index_buffer:  ^mtl.Buffer,
}

metal_init_triangle :: proc() -> MetalTriangle {
	triangle: MetalTriangle

	triangle.vertex_buffer = mtl_context.device->newBufferWithSlice(
		triangle_vertices[:],
		{.StorageModeManaged},
	)
	return triangle
}

metal_init_quad :: proc() -> MetalQuad {
	quad: MetalQuad

	quad.vertex_buffer = mtl_context.device->newBufferWithSlice(
		quad_vertices[:],
		{.StorageModeManaged},
	)
	quad.index_buffer = mtl_context.device->newBufferWithSlice(
		quad_indices[:],
		{.StorageModeManaged},
	)
	return quad
}

metal_init_cube :: proc() -> MetalCube {
	cube: MetalCube

	cube.vertex_buffer = mtl_context.device->newBufferWithSlice(
		cube_vertices[:],
		{.StorageModeManaged},
	)
	cube.index_buffer = mtl_context.device->newBufferWithSlice(
		cube_indices[:],
		{.StorageModeManaged},
	)

	return cube
}

metal_draw_triangle :: proc(
	triangle: ^MetalTriangle,
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	texture: MetalTexture,
	color: Color,
	tiling: f32,
) {
	model_mat := get_model(position, rotation, angle, scale)
	mtl_context.vertex_uniforms.model = model_mat
	mtl_context.render_command_encoder->setVertexBytes(
		&mtl_context.vertex_uniforms,
		size_of(MetalVertexUniforms),
		1,
	)

	fragment_uniforms := MetalFragmentUniforms {
		color  = color,
		tiling = tiling,
	}

	mtl_context.render_command_encoder->setFragmentBytes(
		&fragment_uniforms,
		size_of(MetalFragmentUniforms),
		1,
	)

	mtl_context.render_command_encoder->setFragmentTexture(texture.texture, 0)

	mtl_context.render_command_encoder->setVertexBuffer(triangle.vertex_buffer, 0, 0)
	mtl_context.render_command_encoder->drawPrimitives(.Triangle, 0, 3)
}

metal_draw_quad :: proc(
	quad: ^MetalQuad,
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	texture: MetalTexture,
	color: Color,
	tiling: f32,
) {
	model_mat := get_model(position, rotation, angle, scale)
	mtl_context.vertex_uniforms.model = model_mat
	mtl_context.render_command_encoder->setVertexBytes(
		&mtl_context.vertex_uniforms,
		size_of(MetalVertexUniforms),
		1,
	)

	fragment_uniforms := MetalFragmentUniforms {
		color  = color,
		tiling = tiling,
	}

	mtl_context.render_command_encoder->setFragmentBytes(
		&fragment_uniforms,
		size_of(MetalFragmentUniforms),
		1,
	)

	mtl_context.render_command_encoder->setFragmentTexture(texture.texture, 0)

	mtl_context.render_command_encoder->setVertexBuffer(quad.vertex_buffer, 0, 0)
	mtl_context.render_command_encoder->drawIndexedPrimitives(
		.Triangle,
		6,
		.UInt32,
		quad.index_buffer,
		0,
	)
}

metal_draw_cube :: proc(
	cube: ^MetalCube,
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	texture: MetalTexture,
	color: Color,
	tiling: f32,
) {
	model_mat := get_model(position, rotation, angle, scale)
	mtl_context.vertex_uniforms.model = model_mat
	mtl_context.render_command_encoder->setVertexBytes(
		&mtl_context.vertex_uniforms,
		size_of(MetalVertexUniforms),
		1,
	)

	fragment_uniforms := MetalFragmentUniforms {
		color  = color,
		tiling = tiling,
	}

	mtl_context.render_command_encoder->setFragmentBytes(
		&fragment_uniforms,
		size_of(MetalFragmentUniforms),
		1,
	)

	mtl_context.render_command_encoder->setFragmentTexture(texture.texture, 0)

	mtl_context.render_command_encoder->setVertexBuffer(cube.vertex_buffer, 0, 0)
	mtl_context.render_command_encoder->drawIndexedPrimitives(
		.Triangle,
		36,
		.UInt32,
		cube.index_buffer,
		0,
	)
}
