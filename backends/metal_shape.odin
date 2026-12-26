#+build darwin
package backends

import mtl "vendor:darwin/Metal"

MetalTriangle :: struct {
	vertex_buffer: ^mtl.Buffer,
}

metal_init_triangle :: proc() -> MetalTriangle {
	triangle: MetalTriangle
	//odinfmt: disable
	vertices: []f32 = {
		-0.5, -0.5, 0.0,
		 0.5, -0.5, 0.0,
		 0.0,  0.5, 0.0,
	}
	//odinfmt: enable

	triangle.vertex_buffer = mtl_context.device->newBufferWithSlice(
		vertices[:],
		{.StorageModeManaged},
	)
	return triangle
}

metal_draw_triangle :: proc(triangle: ^MetalTriangle) {
	mtl_context.render_command_encoder->setVertexBuffer(triangle.vertex_buffer, 0, 0)
	mtl_context.render_command_encoder->drawPrimitives(.Triangle, 0, 3)
}
