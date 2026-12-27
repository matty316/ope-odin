#+build darwin
package backends

import "base:runtime"
import ns "core:sys/darwin/Foundation"
import mtl "vendor:darwin/Metal"
import ca "vendor:darwin/QuartzCore"
import "vendor:glfw"

import "core:fmt"
import "core:os"

import utils "../utils"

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
	camera:                 utils.Camera,
	first_mouse:            bool,
	last_x, last_y:         f32,
	delta_time, last_time:  f32,
	uniforms:               MetalUniforms,
}

mtl_context: MetalContext

MetalUniforms :: struct {
	model, vp: matrix[4, 4]f32,
}

init_metal :: proc() -> bool {
	mtl_context = {
		camera      = utils.camera(),
		first_mouse = true,
		last_x      = utils.SCREEN_WIDTH / 2,
		last_y      = utils.SCREEN_HEIGHT / 2,
		delta_time  = 0,
	}
	mtl_context.device = mtl.CreateSystemDefaultDevice()

	glfw.Init()

	mtl_context.last_time = f32(glfw.GetTime())

	glfw.WindowHint(glfw.CLIENT_API, glfw.NO_API)
	mtl_context.window = glfw.CreateWindow(
		utils.SCREEN_WIDTH,
		utils.SCREEN_HEIGHT,
		"OpeMetal",
		nil,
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
	attr0->setOffset(ns.UInteger(offset_of(utils.Vertex, pos)))
	attr0->setBufferIndex(0)

	attr1 := vertex_desc->attributes()->object(1)
	attr1->setFormat(.Float2)
	attr1->setOffset(ns.UInteger(offset_of(utils.Vertex, uv)))
	attr1->setBufferIndex(0)

	layout0 := vertex_desc->layouts()->object(0)
	layout0->setStride(size_of(utils.Vertex))
	layout0->setStepFunction(.PerVertex)

	render_pipeline_desc->setVertexDescriptor(vertex_desc)

	pixel_format := mtl_context.metal_layer->pixelFormat()
	render_pipeline_desc->colorAttachments()->object(0)->setPixelFormat(pixel_format)
	pipeline_err: ^ns.Error
	mtl_context.pipeline, pipeline_err = mtl_context.device->newRenderPipelineStateWithDescriptor(
		render_pipeline_desc,
	)
	if pipeline_err != nil {
		fmt.printfln("%s", pipeline_err->localizedDescription()->odinString())
		os.exit(1)
	}
	assert(mtl_context.pipeline != nil)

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

	mtl_context.render_command_encoder = mtl_context.command_buffer->renderCommandEncoderWithDescriptor(
		mtl_context.render_pass_desc,
	)

	mtl_context.render_command_encoder->setRenderPipelineState(mtl_context.pipeline)

	proj := utils.get_proj(mtl_context.window)
	view := utils.get_view(&mtl_context.camera)

	mtl_context.uniforms.vp = proj * view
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

	movement: utils.Movement
	if glfw.GetKey(window, glfw.KEY_W) == glfw.PRESS do movement += {.Forward}
	if glfw.GetKey(window, glfw.KEY_S) == glfw.PRESS do movement += {.Backward}
	if glfw.GetKey(window, glfw.KEY_A) == glfw.PRESS do movement += {.Left}
	if glfw.GetKey(window, glfw.KEY_D) == glfw.PRESS do movement += {.Right}

	utils.process_keyboard(&mtl_context.camera, movement, mtl_context.delta_time)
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

	utils.process_mouse(&mtl_context.camera, xoffset, yoffset)
}
