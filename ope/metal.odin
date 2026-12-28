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
	point_shadow_maps:      [MAX_POINT_LIGHTS]^mtl.Texture,
	rendering_point_shadow: bool,
	point_shadow_mat:       matrix[4, 4]f32,
	point_shadow_light_pos: [3]f32,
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
}

MetalShadowUniforms :: struct {
	model:     matrix[4, 4]f32,
	vp:        matrix[4, 4]f32,
	light_pos: [3]f32,
	far_plane: f32,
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

	pixel_format := mtl_context.metal_layer->pixelFormat()
	render_pipeline_desc->colorAttachments()->object(0)->setPixelFormat(pixel_format)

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

	// 1. Skybox Pipeline
	sb_vert_func := library->newFunctionWithName(ns.AT("skybox_vertex"))
	sb_frag_func := library->newFunctionWithName(ns.AT("skybox_fragment"))

	sb_pipe_desc := mtl.RenderPipelineDescriptor.alloc()->init()
	sb_pipe_desc->setLabel(ns.AT("OpeMetal Skybox Pipeline"))
	sb_pipe_desc->setVertexFunction(sb_vert_func)
	sb_pipe_desc->setFragmentFunction(sb_frag_func)
	sb_pipe_desc->setVertexDescriptor(vertex_desc)
	sb_pipe_desc->colorAttachments()->object(0)->setPixelFormat(pixel_format)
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
	for i in 0 ..< MAX_POINT_LIGHTS {
		mtl_context.point_shadow_maps[i] = mtl_context.device->newTextureWithDescriptor(cube_td)
	}

	samp_desc := mtl.SamplerDescriptor.alloc()->init()
	samp_desc->setMinFilter(.Nearest)
	samp_desc->setMagFilter(.Nearest)
	samp_desc->setSAddressMode(.ClampToBorderColor)
	samp_desc->setTAddressMode(.ClampToBorderColor)
	samp_desc->setBorderColor(.OpaqueWhite)
	mtl_context.shadow_sampler = mtl_context.device->newSamplerStateWithDescriptor(samp_desc)

	return true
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

	mtl_context.render_pass_desc = mtl.RenderPassDescriptor.alloc()->init()
	color_desc := mtl_context.render_pass_desc->colorAttachments()->object(0)
	color_desc->setTexture(mtl_context.metal_drawable->texture())
	color_desc->setLoadAction(.Clear)
	color_desc->setClearColor(mtl.ClearColor{0.2, 0.3, 0.3, 1.0})
	color_desc->setStoreAction(.Store)

	w, h: i32
	sdl.GetWindowSizeInPixels(ope_context.window, &w, &h)
	if w == 0 || h == 0 do return
	if mtl_context.depth_texture == nil ||
	   mtl_context.depth_texture->width() != ns.UInteger(w) ||
	   mtl_context.depth_texture->height() != ns.UInteger(h) {
		if mtl_context.depth_texture != nil {mtl_context.depth_texture->release()}
		mtl_context.metal_layer->setDrawableSize(ns.Size{ns.Float(w), ns.Float(h)})
		td := mtl.TextureDescriptor.texture2DDescriptorWithPixelFormat(
			.Depth32Float,
			ns.UInteger(w),
			ns.UInteger(h),
			false,
		)
		td->setUsage({.RenderTarget}); td->setStorageMode(.Private)
		mtl_context.depth_texture = mtl_context.device->newTextureWithDescriptor(td); td->release()
	}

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
	for i in 0 ..< MAX_POINT_LIGHTS {
		mtl_context.render_command_encoder->setFragmentTexture(
			mtl_context.point_shadow_maps[i],
			ns.UInteger(3 + i),
		)
	}
	mtl_context.render_command_encoder->setFragmentSamplerState(mtl_context.shadow_sampler, 1)
}

metal_end_drawing :: proc() {
	mtl_context.render_command_encoder->endEncoding()

	mtl_context.command_buffer->presentDrawable(mtl_context.metal_drawable)
	mtl_context.command_buffer->commit()
	mtl_context.command_buffer->waitUntilCompleted()

	mtl_context.render_pass_desc->release()
	mtl_context.command_buffer = nil

	poll_events()
}
