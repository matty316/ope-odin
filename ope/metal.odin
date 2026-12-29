#+build darwin
package ope

import ns "core:sys/darwin/Foundation"
import mtl "vendor:darwin/Metal"
import ca "vendor:darwin/QuartzCore"

import sdl "vendor:sdl3"

import "core:fmt"
import "core:os"

SHADER :: #load("../shaders/shader.metal", cstring)

MetalContext :: struct {
	device:                 ^mtl.Device,
	metal_drawable:         ^ca.MetalDrawable,
	metal_view:             sdl.MetalView,
	metal_layer:            ^ca.MetalLayer,
	command_queue:          ^mtl.CommandQueue,
	pipeline:               ^mtl.RenderPipelineState,
	render_command_encoder: ^mtl.RenderCommandEncoder,
	command_buffer:         ^mtl.CommandBuffer,
	render_pass_desc:       ^mtl.RenderPassDescriptor,
	vertex_uniforms:        MetalVertexUniforms,
	depth_texture:          ^mtl.Texture,
	depth_stencil_state:    ^mtl.DepthStencilState,
	skybox_cube:            MetalCube,
	skybox_texture:         MetalTexture,
	skybox_pipeline:        ^mtl.RenderPipelineState,
	skybox_depth_state:     ^mtl.DepthStencilState,
	shadow_pipeline:        ^mtl.RenderPipelineState,
	shadow_depth_texture:   ^mtl.Texture,
	shadow_sampler:         ^mtl.SamplerState,
	light_space_mat:        matrix[4, 4]f32,
	rendering_shadow:       bool,
	point_shadow_pipeline:  ^mtl.RenderPipelineState,
	point_shadow_maps:      [MAX_POINT_SHADOWS]^mtl.Texture,
	rendering_point_shadow: bool,
	point_shadow_mat:       matrix[4, 4]f32,
	point_shadow_light_pos: [3]f32,
	hdr_color_texture:      ^mtl.Texture,
	hdr_bright_texture:     ^mtl.Texture,
	bloom_mips:             [4]^mtl.Texture,
	downsample_pipeline:    ^mtl.RenderPipelineState,
	upsample_pipeline:      ^mtl.RenderPipelineState,
	composite_pipeline:     ^mtl.RenderPipelineState,
	text_pipeline:          ^mtl.RenderPipelineState,
	text_encoder:           ^mtl.RenderCommandEncoder,
}

mtl_context: MetalContext

MetalVertexUniforms :: struct {
	model, vp, normal_mat, light_space_mat: matrix[4, 4]f32,
}

MetalFragmentUniforms :: struct {
	view_pos:            [3]f32,
	color:               Color,
	tiling:              f32,
	shininess:           f32,
	dirLight:            DirLight,
	point_lights:        [MAX_POINT_LIGHTS]PointLight,
	num_of_point_lights: i32,
	point_far_plane:     f32,
	emissive:            f32,
}

MetalShadowUniforms :: struct {
	model:     matrix[4, 4]f32,
	vp:        matrix[4, 4]f32,
	light_pos: [3]f32,
	far_plane: f32,
}

MetalBloomUniforms :: struct {
	filter_radius:       f32,
	bloom_intensity:     f32,
	exposure:            f32,
	is_first_downsample: i32,
}

init_metal :: proc() -> bool {
	mtl_context.device = mtl.CreateSystemDefaultDevice()

	fb_w, fb_h: i32
	sdl.GetWindowSizeInPixels(ope_context.window, &fb_w, &fb_h)

	mtl_context.metal_view = sdl.Metal_CreateView(ope_context.window)
	mtl_context.metal_layer = (^ca.MetalLayer)(sdl.Metal_GetLayer(mtl_context.metal_view))
	mtl_context.metal_layer->setDevice(mtl_context.device)
	mtl_context.metal_layer->setPixelFormat(.BGRA8Unorm)
	mtl_context.metal_layer->setDrawableSize(ns.Size{ns.Float(fb_w), ns.Float(fb_h)})

	library, err := mtl_context.device->newLibraryWithSource(ns.AT(SHADER), nil)
	if err != nil {
		fmt.printfln("%s", err->localizedDescription()->odinString())
		os.exit(1)
	}
	assert(library != nil)

	mtl_context.command_queue = mtl_context.device->newCommandQueue()
	assert(mtl_context.command_queue != nil)

	vertex_func := library->newFunctionWithName(ns.AT("vertex_main"))
	fragment_func := library->newFunctionWithName(ns.AT("fragment_main"))

	render_pipeline_desc := mtl.RenderPipelineDescriptor.alloc()->init()
	render_pipeline_desc->setLabel(ns.AT("OpeMetal Pipeline"))
	render_pipeline_desc->setVertexFunction(vertex_func)
	render_pipeline_desc->setFragmentFunction(fragment_func)

	vertex_desc := mtl.VertexDescriptor.vertexDescriptor()

	attr0 := vertex_desc->attributes()->object(0)
	attr0->setFormat(.Float3)
	attr0->setOffset(ns.UInteger(offset_of(Vertex, pos)))
	attr0->setBufferIndex(0)

	attr1 := vertex_desc->attributes()->object(1)
	attr1->setFormat(.Float3)
	attr1->setOffset(ns.UInteger(offset_of(Vertex, norm)))
	attr1->setBufferIndex(0)

	attr2 := vertex_desc->attributes()->object(2)
	attr2->setFormat(.Float2)
	attr2->setOffset(ns.UInteger(offset_of(Vertex, uv)))
	attr2->setBufferIndex(0)

	layout0 := vertex_desc->layouts()->object(0)
	layout0->setStride(size_of(Vertex))
	layout0->setStepFunction(.PerVertex)

	render_pipeline_desc->setVertexDescriptor(vertex_desc)

	// MRT HDR color attachments (0 = HDR color, 1 = Bright color)
	render_pipeline_desc->colorAttachments()->object(0)->setPixelFormat(.RGBA16Float)
	render_pipeline_desc->colorAttachments()->object(1)->setPixelFormat(.RGBA16Float)

	depth_desc := mtl.DepthStencilDescriptor.alloc()->init()
	depth_desc->setDepthCompareFunction(.Less)
	depth_desc->setDepthWriteEnabled(true)
	mtl_context.depth_stencil_state = mtl_context.device->newDepthStencilStateWithDescriptor(
		depth_desc,
	)

	render_pipeline_desc->setDepthAttachmentPixelFormat(.Depth32Float)

	pipeline_err: ^ns.Error
	mtl_context.pipeline, pipeline_err = mtl_context.device->newRenderPipelineStateWithDescriptor(
		render_pipeline_desc,
	)
	if pipeline_err != nil {
		fmt.printfln("%s", pipeline_err->localizedDescription()->odinString())
		os.exit(1)
	}
	assert(mtl_context.pipeline != nil)

	// 1. Skybox Pipeline (MRT HDR outputs)
	sb_vert_func := library->newFunctionWithName(ns.AT("skybox_vertex"))
	sb_frag_func := library->newFunctionWithName(ns.AT("skybox_fragment"))

	sb_pipe_desc := mtl.RenderPipelineDescriptor.alloc()->init()
	sb_pipe_desc->setLabel(ns.AT("OpeMetal Skybox Pipeline"))
	sb_pipe_desc->setVertexFunction(sb_vert_func)
	sb_pipe_desc->setFragmentFunction(sb_frag_func)
	sb_pipe_desc->setVertexDescriptor(vertex_desc)
	sb_pipe_desc->colorAttachments()->object(0)->setPixelFormat(.RGBA16Float)
	sb_pipe_desc->colorAttachments()->object(1)->setPixelFormat(.RGBA16Float)
	sb_pipe_desc->setDepthAttachmentPixelFormat(.Depth32Float)

	sb_err: ^ns.Error
	mtl_context.skybox_pipeline, sb_err = mtl_context.device->newRenderPipelineStateWithDescriptor(
		sb_pipe_desc,
	)
	assert(sb_err == nil && mtl_context.skybox_pipeline != nil)

	// 2. Skybox Depth-Stencil State (LessEqual + Depth Write OFF)
	sb_depth_desc := mtl.DepthStencilDescriptor.alloc()->init()
	sb_depth_desc->setDepthCompareFunction(.LessEqual)
	sb_depth_desc->setDepthWriteEnabled(false)
	mtl_context.skybox_depth_state = mtl_context.device->newDepthStencilStateWithDescriptor(
		sb_depth_desc,
	)

	// 3. Directional Shadow Pipeline
	sh_vert := library->newFunctionWithName(ns.AT("shadow_vertex"))
	sh_desc := mtl.RenderPipelineDescriptor.alloc()->init()
	sh_desc->setVertexFunction(sh_vert)
	sh_desc->setFragmentFunction(nil)
	sh_desc->setVertexDescriptor(vertex_desc)
	sh_desc->setDepthAttachmentPixelFormat(.Depth32Float)
	sh_err: ^ns.Error
	mtl_context.shadow_pipeline, sh_err = mtl_context.device->newRenderPipelineStateWithDescriptor(
		sh_desc,
	)
	assert(sh_err == nil && mtl_context.shadow_pipeline != nil)

	// 4. Point Shadow Pipeline
	pt_vert := library->newFunctionWithName(ns.AT("point_shadow_vertex"))
	pt_frag := library->newFunctionWithName(ns.AT("point_shadow_fragment"))
	pt_desc := mtl.RenderPipelineDescriptor.alloc()->init()
	pt_desc->setVertexFunction(pt_vert)
	pt_desc->setFragmentFunction(pt_frag)
	pt_desc->setVertexDescriptor(vertex_desc)
	pt_desc->setDepthAttachmentPixelFormat(.Depth32Float)
	pt_err: ^ns.Error
	mtl_context.point_shadow_pipeline, pt_err = mtl_context.device->newRenderPipelineStateWithDescriptor(
		pt_desc,
	)
	assert(pt_err == nil && mtl_context.point_shadow_pipeline != nil)

	// 5. Shadow Depth Textures & Sampler
	dir_td := mtl.TextureDescriptor.texture2DDescriptorWithPixelFormat(
		.Depth32Float,
		SHADOW_WIDTH,
		SHADOW_HEIGHT,
		false,
	)
	dir_td->setUsage({.RenderTarget, .ShaderRead})
	dir_td->setStorageMode(.Private)
	mtl_context.shadow_depth_texture = mtl_context.device->newTextureWithDescriptor(dir_td)

	cube_td := mtl.TextureDescriptor.textureCubeDescriptorWithPixelFormat(
		.Depth32Float,
		SHADOW_WIDTH,
		false,
	)
	cube_td->setUsage({.RenderTarget, .ShaderRead})
	cube_td->setStorageMode(.Private)
	for i in 0 ..< MAX_POINT_SHADOWS {
		mtl_context.point_shadow_maps[i] = mtl_context.device->newTextureWithDescriptor(cube_td)
	}

	samp_desc := mtl.SamplerDescriptor.alloc()->init()
	samp_desc->setMinFilter(.Nearest)
	samp_desc->setMagFilter(.Nearest)
	samp_desc->setSAddressMode(.ClampToBorderColor)
	samp_desc->setTAddressMode(.ClampToBorderColor)
	samp_desc->setBorderColor(.OpaqueWhite)
	mtl_context.shadow_sampler = mtl_context.device->newSamplerStateWithDescriptor(samp_desc)

	// 6. Bloom Downsample, Upsample (Additive), and Composite Pipelines
	bloom_vert := library->newFunctionWithName(ns.AT("bloom_vertex"))
	down_frag := library->newFunctionWithName(ns.AT("bloom_downsample"))
	up_frag := library->newFunctionWithName(ns.AT("bloom_upsample"))
	comp_frag := library->newFunctionWithName(ns.AT("bloom_composite"))

	down_desc := mtl.RenderPipelineDescriptor.alloc()->init()
	down_desc->setVertexFunction(bloom_vert)
	down_desc->setFragmentFunction(down_frag)
	down_desc->colorAttachments()->object(0)->setPixelFormat(.RGBA16Float)
	down_err: ^ns.Error
	mtl_context.downsample_pipeline, down_err = mtl_context.device->newRenderPipelineStateWithDescriptor(
		down_desc,
	)
	assert(down_err == nil && mtl_context.downsample_pipeline != nil)

	up_desc := mtl.RenderPipelineDescriptor.alloc()->init()
	up_desc->setVertexFunction(bloom_vert)
	up_desc->setFragmentFunction(up_frag)
	up_att := up_desc->colorAttachments()->object(0)
	up_att->setPixelFormat(.RGBA16Float)
	up_att->setBlendingEnabled(true)
	up_att->setRgbBlendOperation(.Add)
	up_att->setAlphaBlendOperation(.Add)
	up_att->setSourceRGBBlendFactor(.One)
	up_att->setDestinationRGBBlendFactor(.One)
	up_att->setSourceAlphaBlendFactor(.One)
	up_att->setDestinationAlphaBlendFactor(.One)
	up_err: ^ns.Error
	mtl_context.upsample_pipeline, up_err = mtl_context.device->newRenderPipelineStateWithDescriptor(
		up_desc,
	)
	assert(up_err == nil && mtl_context.upsample_pipeline != nil)

	comp_desc := mtl.RenderPipelineDescriptor.alloc()->init()
	comp_desc->setVertexFunction(bloom_vert)
	comp_desc->setFragmentFunction(comp_frag)
	comp_desc->colorAttachments()->object(0)->setPixelFormat(
		mtl_context.metal_layer->pixelFormat(),
	)
	comp_err: ^ns.Error
	mtl_context.composite_pipeline, comp_err = mtl_context.device->newRenderPipelineStateWithDescriptor(
		comp_desc,
	)
	assert(comp_err == nil && mtl_context.composite_pipeline != nil)

	// 7. 2D Text Pipeline (Alpha-blended onto swapchain)
	text_vert := library->newFunctionWithName(ns.AT("text_vertex"))
	text_frag := library->newFunctionWithName(ns.AT("text_fragment"))

	text_vdesc := mtl.VertexDescriptor.vertexDescriptor()
	t_attr0 := text_vdesc->attributes()->object(0)
	t_attr0->setFormat(.Float2)
	t_attr0->setOffset(ns.UInteger(offset_of(TextVertex, pos)))
	t_attr0->setBufferIndex(0)

	t_attr1 := text_vdesc->attributes()->object(1)
	t_attr1->setFormat(.Float2)
	t_attr1->setOffset(ns.UInteger(offset_of(TextVertex, uv)))
	t_attr1->setBufferIndex(0)

	t_attr2 := text_vdesc->attributes()->object(2)
	t_attr2->setFormat(.Float4)
	t_attr2->setOffset(ns.UInteger(offset_of(TextVertex, color)))
	t_attr2->setBufferIndex(0)

	t_layout0 := text_vdesc->layouts()->object(0)
	t_layout0->setStride(size_of(TextVertex))
	t_layout0->setStepFunction(.PerVertex)

	text_desc := mtl.RenderPipelineDescriptor.alloc()->init()
	text_desc->setVertexFunction(text_vert)
	text_desc->setFragmentFunction(text_frag)
	text_desc->setVertexDescriptor(text_vdesc)

	text_att := text_desc->colorAttachments()->object(0)
	text_att->setPixelFormat(mtl_context.metal_layer->pixelFormat())
	text_att->setBlendingEnabled(true)
	text_att->setRgbBlendOperation(.Add)
	text_att->setAlphaBlendOperation(.Add)
	text_att->setSourceRGBBlendFactor(.SourceAlpha)
	text_att->setDestinationRGBBlendFactor(.OneMinusSourceAlpha)
	text_att->setSourceAlphaBlendFactor(.One)
	text_att->setDestinationAlphaBlendFactor(.OneMinusSourceAlpha)

	text_err: ^ns.Error
	mtl_context.text_pipeline, text_err = mtl_context.device->newRenderPipelineStateWithDescriptor(
		text_desc,
	)
	assert(text_err == nil && mtl_context.text_pipeline != nil)

	return true
}

mtl_resize_hdr_targets :: proc(w, h: i32) {
	if mtl_context.hdr_color_texture != nil &&
	   mtl_context.hdr_color_texture->width() == ns.UInteger(w) &&
	   mtl_context.hdr_color_texture->height() == ns.UInteger(h) {
		return
	}

	if mtl_context.depth_texture != nil {mtl_context.depth_texture->release()}
	if mtl_context.hdr_color_texture != nil {mtl_context.hdr_color_texture->release()}
	if mtl_context.hdr_bright_texture != nil {mtl_context.hdr_bright_texture->release()}
	for i in 0 ..< 4 {
		if mtl_context.bloom_mips[i] != nil {mtl_context.bloom_mips[i]->release()}
	}

	mtl_context.metal_layer->setDrawableSize(ns.Size{ns.Float(w), ns.Float(h)})

	depth_td := mtl.TextureDescriptor.texture2DDescriptorWithPixelFormat(
		.Depth32Float,
		ns.UInteger(w),
		ns.UInteger(h),
		false,
	)
	depth_td->setUsage({.RenderTarget})
	depth_td->setStorageMode(.Private)
	mtl_context.depth_texture = mtl_context.device->newTextureWithDescriptor(depth_td)
	depth_td->release()

	hdr_td := mtl.TextureDescriptor.texture2DDescriptorWithPixelFormat(
		.RGBA16Float,
		ns.UInteger(w),
		ns.UInteger(h),
		false,
	)
	hdr_td->setUsage({.RenderTarget, .ShaderRead})
	hdr_td->setStorageMode(.Private)
	mtl_context.hdr_color_texture = mtl_context.device->newTextureWithDescriptor(hdr_td)
	mtl_context.hdr_bright_texture = mtl_context.device->newTextureWithDescriptor(hdr_td)
	hdr_td->release()

	mw := w
	mh := h
	for i in 0 ..< 4 {
		mw = max(1, mw / 2)
		mh = max(1, mh / 2)
		mip_td := mtl.TextureDescriptor.texture2DDescriptorWithPixelFormat(
			.RGBA16Float,
			ns.UInteger(mw),
			ns.UInteger(mh),
			false,
		)
		mip_td->setUsage({.RenderTarget, .ShaderRead})
		mip_td->setStorageMode(.Private)
		mtl_context.bloom_mips[i] = mtl_context.device->newTextureWithDescriptor(mip_td)
		mip_td->release()
	}
}

metal_begin_drawing :: proc() {
	now := sdl.GetPerformanceCounter()
	ope_context.delta_time =
		f32(now - ope_context.last_counter) / f32(sdl.GetPerformanceFrequency())
	ope_context.last_counter = now

	process_inputs()
	mtl_context.metal_drawable = mtl_context.metal_layer->nextDrawable()

	if mtl_context.command_buffer == nil {
		mtl_context.command_buffer = mtl_context.command_queue->commandBuffer()
	}

	w, h: i32
	sdl.GetWindowSizeInPixels(ope_context.window, &w, &h)
	if w == 0 || h == 0 do return
	mtl_resize_hdr_targets(w, h)

	mtl_context.render_pass_desc = mtl.RenderPassDescriptor.alloc()->init()

	color0 := mtl_context.render_pass_desc->colorAttachments()->object(0)
	color0->setTexture(mtl_context.hdr_color_texture)
	color0->setLoadAction(.Clear)
	color0->setClearColor(mtl.ClearColor{0.2, 0.3, 0.3, 1.0})
	color0->setStoreAction(.Store)

	color1 := mtl_context.render_pass_desc->colorAttachments()->object(1)
	color1->setTexture(mtl_context.hdr_bright_texture)
	color1->setLoadAction(.Clear)
	color1->setClearColor(mtl.ClearColor{0.0, 0.0, 0.0, 1.0})
	color1->setStoreAction(.Store)

	da := mtl_context.render_pass_desc->depthAttachment()
	da->setTexture(mtl_context.depth_texture)
	da->setLoadAction(.Clear)
	da->setClearDepth(1.0)
	da->setStoreAction(.DontCare)

	mtl_context.render_command_encoder = mtl_context.command_buffer->renderCommandEncoderWithDescriptor(
		mtl_context.render_pass_desc,
	)

	mtl_context.render_command_encoder->setDepthStencilState(mtl_context.depth_stencil_state)
	mtl_context.render_command_encoder->setRenderPipelineState(mtl_context.pipeline)
	mtl_context.render_command_encoder->setCullMode(.Back)
	mtl_context.render_command_encoder->setFrontFacingWinding(.CounterClockwise)

	proj := get_proj(ope_context.window)
	view := get_view(&ope_context.camera)

	mtl_context.vertex_uniforms.vp = proj * view
	mtl_context.vertex_uniforms.light_space_mat = mtl_context.light_space_mat

	mtl_context.render_command_encoder->setFragmentTexture(mtl_context.shadow_depth_texture, 2)
	for i in 0 ..< MAX_POINT_SHADOWS {
		mtl_context.render_command_encoder->setFragmentTexture(
			mtl_context.point_shadow_maps[i],
			ns.UInteger(3 + i),
		)
	}
	mtl_context.render_command_encoder->setFragmentSamplerState(mtl_context.shadow_sampler, 1)
}

metal_end_drawing :: proc() {
	// End main 3D HDR scene encoder
	mtl_context.render_command_encoder->endEncoding()
	mtl_context.render_pass_desc->release()

	w := i32(mtl_context.hdr_color_texture->width())
	h := i32(mtl_context.hdr_color_texture->height())

	if w > 0 && h > 0 {
		// 1. Downsample chain (hdr_bright_texture -> bloom_mips[0..3])
		mw := w
		mh := h
		mip_sizes: [4][2]i32

		for i in 0 ..< 4 {
			mw = max(1, mw / 2)
			mh = max(1, mh / 2)
			mip_sizes[i] = {mw, mh}

			rpd := mtl.RenderPassDescriptor.renderPassDescriptor()
			ca0 := rpd->colorAttachments()->object(0)
			ca0->setTexture(mtl_context.bloom_mips[i])
			ca0->setLoadAction(.DontCare)
			ca0->setStoreAction(.Store)

			enc := mtl_context.command_buffer->renderCommandEncoderWithDescriptor(rpd)
			enc->setViewport(mtl.Viewport{0, 0, f64(mw), f64(mh), 0, 1})
			enc->setRenderPipelineState(mtl_context.downsample_pipeline)

			src_tex := i == 0 ? mtl_context.hdr_bright_texture : mtl_context.bloom_mips[i - 1]
			enc->setFragmentTexture(src_tex, 0)

			u := MetalBloomUniforms {
				is_first_downsample = i == 0 ? 1 : 0,
			}
			enc->setFragmentBytes(&u, size_of(MetalBloomUniforms), 11)
			enc->drawPrimitives(.Triangle, 0, 3)
			enc->endEncoding()
		}

		// 2. Additive upsample chain (mip 3 -> 2 -> 1 -> 0)
		for i := 3; i > 0; i -= 1 {
			dst_idx := i - 1
			dw := mip_sizes[dst_idx][0]
			dh := mip_sizes[dst_idx][1]

			rpd := mtl.RenderPassDescriptor.renderPassDescriptor()
			ca0 := rpd->colorAttachments()->object(0)
			ca0->setTexture(mtl_context.bloom_mips[dst_idx])
			ca0->setLoadAction(.Load)
			ca0->setStoreAction(.Store)

			enc := mtl_context.command_buffer->renderCommandEncoderWithDescriptor(rpd)
			enc->setViewport(mtl.Viewport{0, 0, f64(dw), f64(dh), 0, 1})
			enc->setRenderPipelineState(mtl_context.upsample_pipeline)
			enc->setFragmentTexture(mtl_context.bloom_mips[i], 0)

			u := MetalBloomUniforms {
				filter_radius = 1.5,
			}
			enc->setFragmentBytes(&u, size_of(MetalBloomUniforms), 11)
			enc->drawPrimitives(.Triangle, 0, 3)
			enc->endEncoding()
		}

		// 3. Tone-map & composite onto swapchain drawable
		comp_rpd := mtl.RenderPassDescriptor.renderPassDescriptor()
		comp_ca := comp_rpd->colorAttachments()->object(0)
		comp_ca->setTexture(mtl_context.metal_drawable->texture())
		comp_ca->setLoadAction(.DontCare)
		comp_ca->setStoreAction(.Store)

		comp_enc := mtl_context.command_buffer->renderCommandEncoderWithDescriptor(comp_rpd)
		comp_enc->setViewport(mtl.Viewport{0, 0, f64(w), f64(h), 0, 1})
		comp_enc->setRenderPipelineState(mtl_context.composite_pipeline)
		comp_enc->setFragmentTexture(mtl_context.hdr_color_texture, 0)
		comp_enc->setFragmentTexture(mtl_context.bloom_mips[0], 1)

		cu := MetalBloomUniforms {
			bloom_intensity = 0.45,
			exposure        = 1.1,
		}
		comp_enc->setFragmentBytes(&cu, size_of(MetalBloomUniforms), 11)
		comp_enc->drawPrimitives(.Triangle, 0, 3)

		mtl_context.text_encoder = comp_enc
		flush_text_batch()
		mtl_context.text_encoder = nil

		comp_enc->endEncoding()
	}

	mtl_context.command_buffer->presentDrawable(mtl_context.metal_drawable)
	mtl_context.command_buffer->commit()
	mtl_context.command_buffer->waitUntilCompleted()
	mtl_context.command_buffer = nil

	poll_events()
}

MetalTextUniforms :: struct {
	screen_size: [2]f32,
}

metal_flush_text_batch :: proc() {
	enc := mtl_context.text_encoder
	if enc == nil do return

	num_indices := len(ope_context.text_indices)
	if num_indices == 0 do return

	w := f32(mtl_context.hdr_color_texture->width())
	h := f32(mtl_context.hdr_color_texture->height())
	if w <= 0 || h <= 0 do return

	// Expand indexed quads into non-indexed triangles in temp_allocator so setVertexBytes copies directly into the command buffer
	expanded := make([]TextVertex, num_indices, context.temp_allocator)
	for idx, i in ope_context.text_indices {
		expanded[i] = ope_context.text_vertices[idx]
	}

	enc->setRenderPipelineState(mtl_context.text_pipeline)

	u := MetalTextUniforms {
		screen_size = {w, h},
	}
	enc->setVertexBytes(&u, size_of(MetalTextUniforms), 11)
	enc->setVertexBytes(raw_data(expanded), ns.UInteger(len(expanded) * size_of(TextVertex)), 0)
	enc->setFragmentTexture(ope_context.active_font_texture.(MetalTexture).texture, 0)
	enc->drawPrimitives(.Triangle, 0, ns.UInteger(len(expanded)))
}
