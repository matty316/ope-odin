#+build darwin
package ope

import "base:runtime"
import ns "core:sys/darwin/Foundation"
import mtl "vendor:darwin/Metal"
import ca "vendor:darwin/QuartzCore"
import "vendor:glfw"

import "core:fmt"
import "core:os"

SHADER :: #load("../shaders/shader.metal", cstring)

MetalContext :: struct {
	window:                 glfw.WindowHandle,
	device:                 ^mtl.Device,
	metal_drawable:         ^ca.MetalDrawable,
	metal_layer:            ^ca.MetalLayer,
	command_queue:          ^mtl.CommandQueue,
	pipeline:               ^mtl.RenderPipelineState,
	render_command_encoder: ^mtl.RenderCommandEncoder,
	command_buffer:         ^mtl.CommandBuffer,
	render_pass_desc:       ^mtl.RenderPassDescriptor,
	camera:                 Camera,
	first_mouse:            bool,
	last_x, last_y:         f32,
	delta_time, last_time:  f32,
	vertex_uniforms:        MetalVertexUniforms,
	depth_texture:          ^mtl.Texture,
	depth_stencil_state:    ^mtl.DepthStencilState,
	dirLight:               DirLight,
	point_lights:           [MAX_POINT_LIGHTS]PointLight,
	num_of_point_lights:    i32,
	skybox_cube:            MetalCube,
	skybox_texture:         MetalTexture,
	skybox_pipeline:        ^mtl.RenderPipelineState,
	skybox_depth_state:     ^mtl.DepthStencilState,
}

mtl_context: MetalContext

MetalVertexUniforms :: struct {
	model, vp, normal_mat: matrix[4, 4]f32,
}

MetalFragmentUniforms :: struct {
	view_pos:            [3]f32,
	color:               Color,
	tiling:              f32,
	shininess:           f32,
	dirLight:            DirLight,
	point_lights:        [MAX_POINT_LIGHTS]PointLight,
	num_of_point_lights: i32,
}

init_metal :: proc(title: cstring, w, h: i32, fullscreen: bool) -> bool {
	mtl_context = {
		camera      = camera(),
		first_mouse = true,
		last_x      = f32(w) / 2,
		last_y      = f32(h) / 2,
		delta_time  = 0,
	}
	mtl_context.device = mtl.CreateSystemDefaultDevice()

	glfw.Init()

	mtl_context.last_time = f32(glfw.GetTime())

	glfw.WindowHint(glfw.CLIENT_API, glfw.NO_API)
	mtl_context.window = glfw.CreateWindow(
		w,
		h,
		title,
		fullscreen ? glfw.GetPrimaryMonitor() : nil,
		nil,
	)
	assert(mtl_context.window != nil)

	w, h := glfw.GetFramebufferSize(mtl_context.window)
	glfw.SetCursorPosCallback(mtl_context.window, mtl_mouse_callback)
	glfw.SetInputMode(mtl_context.window, glfw.CURSOR, glfw.CURSOR_DISABLED)

	metal_window := glfw.GetCocoaWindow(mtl_context.window)
	assert(metal_window != nil)

	mtl_context.metal_layer = ca.MetalLayer.layer()
	mtl_context.metal_layer->setDevice(mtl_context.device)
	mtl_context.metal_layer->setPixelFormat(.BGRA8Unorm)
	mtl_context.metal_layer->setDrawableSize(ns.Size{ns.Float(w), ns.Float(h)})
	metal_window->contentView()->setLayer(mtl_context.metal_layer)
	metal_window->contentView()->setWantsLayer(true)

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
	sb_pipe_desc->setVertexDescriptor(vertex_desc) // Reuses your existing Vertex layout!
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

	return true
}

metal_window_should_close :: proc() -> bool {
	return bool(glfw.WindowShouldClose(mtl_context.window))
}

metal_begin_drawing :: proc() {
	current_time := f32(glfw.GetTime())
	mtl_context.delta_time = current_time - mtl_context.last_time
	mtl_context.last_time = current_time

	metal_process_inputs(mtl_context.window)
	mtl_context.metal_drawable = mtl_context.metal_layer->nextDrawable()

	mtl_context.command_buffer = mtl_context.command_queue->commandBuffer()

	mtl_context.render_pass_desc = mtl.RenderPassDescriptor.alloc()->init()
	color_desc := mtl_context.render_pass_desc->colorAttachments()->object(0)
	color_desc->setTexture(mtl_context.metal_drawable->texture())
	color_desc->setLoadAction(.Clear)
	color_desc->setClearColor(mtl.ClearColor{0.2, 0.3, 0.3, 1.0})
	color_desc->setStoreAction(.Store)

	w, h := glfw.GetFramebufferSize(mtl_context.window)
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

	proj := get_proj(mtl_context.window)
	view := get_view(&mtl_context.camera)

	mtl_context.vertex_uniforms.vp = proj * view
}

metal_end_drawing :: proc() {
	mtl_context.render_command_encoder->endEncoding()

	mtl_context.command_buffer->presentDrawable(mtl_context.metal_drawable)
	mtl_context.command_buffer->commit()
	mtl_context.command_buffer->waitUntilCompleted()

	mtl_context.render_pass_desc->release()

	glfw.PollEvents()
}

metal_process_inputs :: proc(window: glfw.WindowHandle) {
	if glfw.GetKey(window, glfw.KEY_ESCAPE) == glfw.PRESS {
		glfw.SetWindowShouldClose(window, true)
	}

	movement: Movement
	if glfw.GetKey(window, glfw.KEY_W) == glfw.PRESS do movement += {.Forward}
	if glfw.GetKey(window, glfw.KEY_S) == glfw.PRESS do movement += {.Backward}
	if glfw.GetKey(window, glfw.KEY_A) == glfw.PRESS do movement += {.Left}
	if glfw.GetKey(window, glfw.KEY_D) == glfw.PRESS do movement += {.Right}

	process_keyboard(&mtl_context.camera, movement, mtl_context.delta_time)
}

mtl_mouse_callback :: proc "c" (window: glfw.WindowHandle, xposIn, yposIn: f64) {
	context = runtime.default_context()
	xpos := f32(xposIn)
	ypos := f32(yposIn)

	if mtl_context.first_mouse {
		mtl_context.last_x = xpos
		mtl_context.last_y = ypos
		mtl_context.first_mouse = false
	}

	xoffset := xpos - mtl_context.last_x
	yoffset := ypos - mtl_context.last_y

	mtl_context.last_x = xpos
	mtl_context.last_y = ypos

	process_mouse(&mtl_context.camera, xoffset, yoffset)
}
