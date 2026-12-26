#+build darwin
package backends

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
	metal_drawable:         ^ca.MetalDrawable,
	metal_layer:            ^ca.MetalLayer,
	command_queue:          ^mtl.CommandQueue,
	pipeline:               ^mtl.RenderPipelineState,
	render_command_encoder: ^mtl.RenderCommandEncoder,
	command_buffer:         ^mtl.CommandBuffer,
	render_pass_desc:       ^mtl.RenderPassDescriptor,
	vertex_buffer:          ^mtl.Buffer,
}

mtl_context: MetalContext

init_metal :: proc() -> bool {
	mtl_context = {}
	device := mtl.CreateSystemDefaultDevice()

	glfw.Init()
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

	metal_window := glfw.GetCocoaWindow(mtl_context.window)
	assert(metal_window != nil)

	mtl_context.metal_layer = ca.MetalLayer.layer()
	mtl_context.metal_layer->setDevice(device)
	mtl_context.metal_layer->setPixelFormat(.BGRA8Unorm)
	mtl_context.metal_layer->setDrawableSize(ns.Size{ns.Float(w), ns.Float(h)})
	metal_window->contentView()->setLayer(mtl_context.metal_layer)
	metal_window->contentView()->setWantsLayer(true)
	
	//odinfmt: disable
	vertices: []f32 = {
		-0.5, -0.5, 0.0,
		 0.5, -0.5, 0.0,
		 0.0,  0.5, 0.0,
	}
	//odinfmt: enable

	mtl_context.vertex_buffer = device->newBufferWithSlice(vertices[:], {.StorageModeManaged})

	library, err := device->newLibraryWithSource(ns.AT(SHADER), nil)
	if err != nil {
		fmt.printfln("%s", err)
		os.exit(1)
	}
	assert(library != nil)

	mtl_context.command_queue = device->newCommandQueue()
	assert(mtl_context.command_queue != nil)

	vertex_func := library->newFunctionWithName(ns.AT("vertex_main"))
	fragment_func := library->newFunctionWithName(ns.AT("fragment_main"))

	render_pipeline_desc := mtl.RenderPipelineDescriptor.alloc()->init()
	render_pipeline_desc->setLabel(ns.AT("OpeMetal Pipeline"))
	render_pipeline_desc->setVertexFunction(vertex_func)
	render_pipeline_desc->setFragmentFunction(fragment_func)

	pixel_format := mtl_context.metal_layer->pixelFormat()
	render_pipeline_desc->colorAttachments()->object(0)->setPixelFormat(pixel_format)
	pipeline_err: ^ns.Error
	mtl_context.pipeline, pipeline_err = device->newRenderPipelineStateWithDescriptor(
		render_pipeline_desc,
	)
	if pipeline_err != nil {
		fmt.printfln("%s", pipeline_err)
		os.exit(1)
	}
	assert(mtl_context.pipeline != nil)

	return true
}

metal_window_should_close :: proc() -> bool {
	return bool(glfw.WindowShouldClose(mtl_context.window))
}

metal_begin_drawing :: proc() {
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
}

metal_draw :: proc() {
	mtl_context.render_command_encoder->setVertexBuffer(mtl_context.vertex_buffer, 0, 0)
	mtl_context.render_command_encoder->drawPrimitives(.Triangle, 0, 3)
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
}
