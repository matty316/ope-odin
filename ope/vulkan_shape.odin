package ope

import "core:math/linalg"
import vk "vendor:vulkan"

VkTriangle :: struct {
	vertex_buffer: AllocatedBuffer,
	vertex_count:  u32,
}

VkQuad :: struct {
	vertex_buffer: AllocatedBuffer,
	index_buffer:  AllocatedBuffer,
	index_count:   u32,
}

VkCube :: struct {
	vertex_buffer: AllocatedBuffer,
	index_buffer:  AllocatedBuffer,
	index_count:   u32,
}

VkMesh :: struct {
	vertex_buffer: AllocatedBuffer,
	index_buffer:  AllocatedBuffer,
	index_count:   u32,
}


allocate_vertex_buffer :: proc(vertices: []Vertex) -> AllocatedBuffer {
	size := vk.DeviceSize(size_of(Vertex) * len(vertices))
	return upload_gpu_buffer(raw_data(vertices), size, {.VERTEX_BUFFER})
}

allocate_index_buffer :: proc(indices: []u32) -> AllocatedBuffer {
	size := vk.DeviceSize(size_of(u32) * len(indices))
	return upload_gpu_buffer(raw_data(indices), size, {.INDEX_BUFFER})
}

vk_init_triangle :: proc() -> VkTriangle {
	return VkTriangle {
		vertex_buffer = allocate_vertex_buffer(triangle_vertices),
		vertex_count = u32(len(triangle_vertices)),
	}
}

vk_init_quad :: proc() -> VkQuad {
	return VkQuad {
		vertex_buffer = allocate_vertex_buffer(quad_vertices),
		index_buffer = allocate_index_buffer(quad_indices),
		index_count = u32(len(quad_indices)),
	}
}

vk_init_cube :: proc() -> VkCube {
	return VkCube {
		vertex_buffer = allocate_vertex_buffer(cube_vertices),
		index_buffer = allocate_index_buffer(cube_indices),
		index_count = u32(len(cube_indices)),
	}
}

vk_init_mesh :: proc(vertices: []Vertex, indices: []u32) -> VkMesh {
	return VkMesh {
		vertex_buffer = allocate_vertex_buffer(vertices),
		index_buffer = allocate_index_buffer(indices),
		index_count = u32(len(indices)),
	}
}

ObjectPushConstants :: struct {
	model:      matrix[4, 4]f32,
	normal_mat: matrix[4, 4]f32,
	color:      Color,
	tiling:     f32,
	shininess:  f32,
	emissive:   f32,
	_pad:       f32,
}

vk_push_object_data :: proc(
	cmd: vk.CommandBuffer,
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	color: Color,
	tiling: f32,
	shininess: f32,
	emissive: f32,
) {
	model_mat := get_model(position, rotation, angle, scale)
	normal_mat := linalg.matrix4_inverse_transpose_f32(model_mat)

	pc := ObjectPushConstants {
		model      = model_mat,
		normal_mat = normal_mat,
		color      = color,
		tiling     = tiling,
		shininess  = shininess,
		emissive   = emissive,
	}

	vk.CmdPushConstants(
		cmd,
		vk_context.data.pipeline_layout,
		{.VERTEX, .FRAGMENT},
		0,
		size_of(ObjectPushConstants),
		&pc,
	)
}

vk_bind_material_textures :: proc(cmd: vk.CommandBuffer, diffuse, specular, normal: VkTexture) {
	data := &vk_context.data
	pool := data.frame_desc_pools[data.current_frame]

	alloc_info := vk.DescriptorSetAllocateInfo {
		sType              = .DESCRIPTOR_SET_ALLOCATE_INFO,
		descriptorPool     = pool,
		descriptorSetCount = 1,
		pSetLayouts        = &data.material_set_layout,
	}
	mat_set: vk.DescriptorSet
	assert(vk.AllocateDescriptorSets(vk_device(), &alloc_info, &mat_set) == .SUCCESS)

	img_infos := [3]vk.DescriptorImageInfo {
		{
			sampler = diffuse.sampler,
			imageView = diffuse.img.view,
			imageLayout = .SHADER_READ_ONLY_OPTIMAL,
		},
		{
			sampler = specular.sampler,
			imageView = specular.img.view,
			imageLayout = .SHADER_READ_ONLY_OPTIMAL,
		},
		{
			sampler = normal.sampler,
			imageView = normal.img.view,
			imageLayout = .SHADER_READ_ONLY_OPTIMAL,
		},
	}

	writes := [3]vk.WriteDescriptorSet {
		{
			sType = .WRITE_DESCRIPTOR_SET,
			dstSet = mat_set,
			dstBinding = 0,
			descriptorCount = 1,
			descriptorType = .COMBINED_IMAGE_SAMPLER,
			pImageInfo = &img_infos[0],
		},
		{
			sType = .WRITE_DESCRIPTOR_SET,
			dstSet = mat_set,
			dstBinding = 1,
			descriptorCount = 1,
			descriptorType = .COMBINED_IMAGE_SAMPLER,
			pImageInfo = &img_infos[1],
		},
		{
			sType = .WRITE_DESCRIPTOR_SET,
			dstSet = mat_set,
			dstBinding = 2,
			descriptorCount = 1,
			descriptorType = .COMBINED_IMAGE_SAMPLER,
			pImageInfo = &img_infos[2],
		},
	}
	vk.UpdateDescriptorSets(vk_device(), 3, &writes[0], 0, nil)
	vk.CmdBindDescriptorSets(cmd, .GRAPHICS, data.pipeline_layout, 1, 1, &mat_set, 0, nil)
}

vk_draw_shadow_common :: proc(
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
) -> (
	cmd: vk.CommandBuffer,
	is_shadow: bool,
) {
	data := &vk_context.data
	if !data.rendering_shadow && !data.rendering_point_shadow {
		return nil, false
	}

	cmd = data.shadow_cmd_buffers[data.current_frame]
	model_mat := get_model(position, rotation, angle, scale)
	pc := ShadowPushConstants {
		model     = model_mat,
		vp        = data.rendering_shadow ? data.light_space_mat : data.point_shadow_mat,
		light_pos = data.point_shadow_light_pos,
		far_plane = POINT_SHADOW_FAR,
	}
	vk.CmdPushConstants(
		cmd,
		data.shadow_pipeline_layout,
		{.VERTEX, .FRAGMENT},
		0,
		size_of(ShadowPushConstants),
		&pc,
	)
	return cmd, true
}

vk_draw_triangle :: proc(
	triangle: ^VkTriangle,
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	diffuse: VkTexture,
	specular: VkTexture,
	normal: VkTexture,
	color: Color,
	tiling: f32,
	shininess: f32,
	emissive: f32,
) {
	if shadow_cmd, ok := vk_draw_shadow_common(position, rotation, angle, scale); ok {
		offsets := [1]vk.DeviceSize{0}
		vk.CmdBindVertexBuffers(shadow_cmd, 0, 1, &triangle.vertex_buffer.buffer, &offsets[0])
		vk.CmdDraw(shadow_cmd, triangle.vertex_count, 1, 0, 0)
		return
	}

	if !vk_context.data.frame_active do return
	cmd := vk_context.data.command_buffers[vk_context.data.current_image_index]

	vk_push_object_data(cmd, position, rotation, angle, scale, color, tiling, shininess, emissive)
	vk_bind_material_textures(cmd, diffuse, specular, normal)

	offsets := [1]vk.DeviceSize{0}
	vk.CmdBindVertexBuffers(cmd, 0, 1, &triangle.vertex_buffer.buffer, &offsets[0])
	vk.CmdDraw(cmd, triangle.vertex_count, 1, 0, 0)
}

vk_draw_quad :: proc(
	quad: ^VkQuad,
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	diffuse: VkTexture,
	specular: VkTexture,
	normal: VkTexture,
	color: Color,
	tiling: f32,
	shininess: f32,
	emissive: f32,
) {
	if shadow_cmd, ok := vk_draw_shadow_common(position, rotation, angle, scale); ok {
		offsets := [1]vk.DeviceSize{0}
		vk.CmdBindVertexBuffers(shadow_cmd, 0, 1, &quad.vertex_buffer.buffer, &offsets[0])
		vk.CmdBindIndexBuffer(shadow_cmd, quad.index_buffer.buffer, 0, .UINT32)
		vk.CmdDrawIndexed(shadow_cmd, quad.index_count, 1, 0, 0, 0)
		return
	}

	if !vk_context.data.frame_active do return
	cmd := vk_context.data.command_buffers[vk_context.data.current_image_index]

	vk_push_object_data(cmd, position, rotation, angle, scale, color, tiling, shininess, emissive)
	vk_bind_material_textures(cmd, diffuse, specular, normal)

	offsets := [1]vk.DeviceSize{0}
	vk.CmdBindVertexBuffers(cmd, 0, 1, &quad.vertex_buffer.buffer, &offsets[0])
	vk.CmdBindIndexBuffer(cmd, quad.index_buffer.buffer, 0, .UINT32)
	vk.CmdDrawIndexed(cmd, quad.index_count, 1, 0, 0, 0)
}

vk_draw_cube :: proc(
	cube: ^VkCube,
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	diffuse: VkTexture,
	specular: VkTexture,
	normal: VkTexture,
	color: Color,
	tiling: f32,
	shininess: f32,
	emissive: f32,
) {
	if shadow_cmd, ok := vk_draw_shadow_common(position, rotation, angle, scale); ok {
		offsets := [1]vk.DeviceSize{0}
		vk.CmdBindVertexBuffers(shadow_cmd, 0, 1, &cube.vertex_buffer.buffer, &offsets[0])
		vk.CmdBindIndexBuffer(shadow_cmd, cube.index_buffer.buffer, 0, .UINT32)
		vk.CmdDrawIndexed(shadow_cmd, cube.index_count, 1, 0, 0, 0)
		return
	}

	if !vk_context.data.frame_active do return
	cmd := vk_context.data.command_buffers[vk_context.data.current_image_index]

	vk_push_object_data(cmd, position, rotation, angle, scale, color, tiling, shininess, emissive)
	vk_bind_material_textures(cmd, diffuse, specular, normal)

	offsets := [1]vk.DeviceSize{0}
	vk.CmdBindVertexBuffers(cmd, 0, 1, &cube.vertex_buffer.buffer, &offsets[0])
	vk.CmdBindIndexBuffer(cmd, cube.index_buffer.buffer, 0, .UINT32)
	vk.CmdDrawIndexed(cmd, cube.index_count, 1, 0, 0, 0)
}

vk_draw_mesh :: proc(
	mesh: ^VkMesh,
	position: [3]f32,
	rotation: [3]f32,
	angle: f32,
	scale: [3]f32,
	diffuse: VkTexture,
	specular: VkTexture,
	normal: VkTexture,
	color: Color,
	tiling: f32,
	shininess: f32,
	emissive: f32,
) {
	if shadow_cmd, ok := vk_draw_shadow_common(position, rotation, angle, scale); ok {
		offsets := [1]vk.DeviceSize{0}
		vk.CmdBindVertexBuffers(shadow_cmd, 0, 1, &mesh.vertex_buffer.buffer, &offsets[0])
		vk.CmdBindIndexBuffer(shadow_cmd, mesh.index_buffer.buffer, 0, .UINT32)
		vk.CmdDrawIndexed(shadow_cmd, mesh.index_count, 1, 0, 0, 0)
		return
	}

	if !vk_context.data.frame_active do return
	cmd := vk_context.data.command_buffers[vk_context.data.current_image_index]

	vk_push_object_data(cmd, position, rotation, angle, scale, color, tiling, shininess, emissive)
	vk_bind_material_textures(cmd, diffuse, specular, normal)

	offsets := [1]vk.DeviceSize{0}
	vk.CmdBindVertexBuffers(cmd, 0, 1, &mesh.vertex_buffer.buffer, &offsets[0])
	vk.CmdBindIndexBuffer(cmd, mesh.index_buffer.buffer, 0, .UINT32)
	vk.CmdDrawIndexed(cmd, mesh.index_count, 1, 0, 0, 0)
}
