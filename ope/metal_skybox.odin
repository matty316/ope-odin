#+build darwin
package ope

mtl_create_skybox :: proc(paths: [6]cstring) {
	mtl_context.skybox_texture = mtl_load_cubemap(paths)
	mtl_context.skybox_cube = metal_init_cube()
}

mtl_draw_skybox :: proc() {
	enc := mtl_context.render_command_encoder

	view := get_view(&mtl_context.camera)
	view[3] = {0, 0, 0, 1}
	proj := get_proj(mtl_context.window)

	uniforms := mtl_context.vertex_uniforms
	uniforms.vp = proj * view

	enc->setRenderPipelineState(mtl_context.skybox_pipeline)
	enc->setDepthStencilState(mtl_context.skybox_depth_state)
	enc->setCullMode(.None)

	enc->setVertexBytes(&uniforms, size_of(MetalVertexUniforms), 11)
	enc->setFragmentTexture(mtl_context.skybox_texture.texture, 0)

	enc->setVertexBuffer(mtl_context.skybox_cube.vertex_buffer, 0, 0)
	enc->drawIndexedPrimitives(.Triangle, 36, .UInt32, mtl_context.skybox_cube.index_buffer, 0)

	// Restore main pipeline state
	enc->setRenderPipelineState(mtl_context.pipeline)
	enc->setDepthStencilState(mtl_context.depth_stencil_state)
	enc->setCullMode(.Back)
}
