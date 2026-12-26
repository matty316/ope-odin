#+build darwin
package backends

import mtl "vendor:darwin/Metal"

import "../utils"

MetalTriangle :: struct {
	vertex_buffer: ^mtl.Buffer,
}

MetalQuad :: struct {
	vertex_buffer: ^mtl.Buffer,
	index_buffer:  ^mtl.Buffer,
}

metal_init_triangle :: proc() -> MetalTriangle {
	triangle: MetalTriangle

	triangle.vertex_buffer = mtl_context.device->newBufferWithSlice(
		utils.triangle_vertices[:],
		{.StorageModeManaged},
	)
	return triangle
}

metal_init_quad :: proc() -> MetalQuad {
	quad: MetalQuad

	quad.vertex_buffer = mtl_context.device->newBufferWithSlice(
		utils.quad_vertices[:],
		{.StorageModeManaged},
	)
	quad.index_buffer = mtl_context.device->newBufferWithSlice(
		utils.quad_indices[:],
		{.StorageModeManaged},
	)
	return quad
}

metal_draw_triangle :: proc(triangle: ^MetalTriangle) {
	mtl_context.render_command_encoder->setVertexBuffer(triangle.vertex_buffer, 0, 0)
	mtl_context.render_command_encoder->drawPrimitives(.Triangle, 0, 3)
}

metal_draw_quad :: proc(quad: ^MetalQuad) {
	mtl_context.render_command_encoder->setVertexBuffer(quad.vertex_buffer, 0, 0)
	mtl_context.render_command_encoder->drawIndexedPrimitives(
		.Triangle,
		6,
		.UInt32,
		quad.index_buffer,
		0,
	)
}
