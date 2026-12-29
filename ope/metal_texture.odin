#+build darwin
package ope

import stb "vendor:stb/image"

import ns "core:sys/darwin/Foundation"
import mtl "vendor:darwin/Metal"

MetalTexture :: struct {
	texture: ^mtl.Texture,
}

mtl_load_texture :: proc(path: cstring) -> MetalTexture {
	w, h, pixels := load_image(path, true)

	texture_desc := mtl.TextureDescriptor.texture2DDescriptorWithPixelFormat(
		.RGBA8Unorm,
		ns.UInteger(w),
		ns.UInteger(h),
		true,
	)
	texture_desc->setPixelFormat(.RGBA8Unorm)
	texture_desc->setWidth(ns.UInteger(w))
	texture_desc->setHeight(ns.UInteger(h))

	texture := mtl_context.device->newTextureWithDescriptor(texture_desc)

	region := mtl.Region {
		origin = {0, 0, 0},
		size   = {ns.UInteger(w), ns.UInteger(h), 1},
	}

	bytes_per_row := 4 * w

	texture->replaceRegion(region, 0, pixels, ns.UInteger(bytes_per_row))

	cmd_buf := mtl_context.command_queue->commandBuffer()
	blit := cmd_buf->blitCommandEncoder()
	blit->generateMipmapsForTexture(texture)
	blit->endEncoding()
	cmd_buf->commit()
	cmd_buf->waitUntilCompleted()

	texture_desc->release()
	stb.image_free(pixels)

	return MetalTexture{texture = texture}
}

mtl_load_cubemap :: proc(paths: [6]cstring) -> MetalTexture {
	w, h, first_pixels := load_image(paths[0], false)

	texture_desc := mtl.TextureDescriptor.alloc()->init()
	texture_desc->setTextureType(.Cube)
	texture_desc->setPixelFormat(.RGBA8Unorm)
	texture_desc->setWidth(ns.UInteger(w))
	texture_desc->setHeight(ns.UInteger(h))

	texture := mtl_context.device->newTextureWithDescriptor(texture_desc)

	region := mtl.Region {
		origin = {0, 0, 0},
		size   = {ns.UInteger(w), ns.UInteger(h), 1},
	}

	bytes_per_row := 4 * w
	bytes_per_image := bytes_per_row * h

	texture->replaceRegion(
		region,
		0,
		0,
		first_pixels,
		ns.UInteger(bytes_per_row),
		ns.UInteger(bytes_per_image),
	)

	stb.image_free(first_pixels)

	for i in 1 ..< 6 {
		path := paths[i]
		width, height, data := load_image(path, false)
		assert(width == w && height == h)

		texture->replaceRegion(
			region,
			0,
			ns.UInteger(i),
			data,
			ns.UInteger(bytes_per_row),
			ns.UInteger(bytes_per_image),
		)
		stb.image_free(data)
	}

	return MetalTexture{texture = texture}
}

mtl_create_r8_texture :: proc(w, h: i32, pixels: []u8) -> MetalTexture {
	texture_desc := mtl.TextureDescriptor.texture2DDescriptorWithPixelFormat(
		.R8Unorm,
		ns.UInteger(w),
		ns.UInteger(h),
		false,
	)
	texture_desc->setUsage({.ShaderRead})
	texture_desc->setStorageMode(.Shared)
	texture := mtl_context.device->newTextureWithDescriptor(texture_desc)

	region := mtl.Region {
		origin = {0, 0, 0},
		size   = {ns.UInteger(w), ns.UInteger(h), 1},
	}
	texture->replaceRegion(region, 0, raw_data(pixels), ns.UInteger(w))
	texture_desc->release()

	return MetalTexture{texture = texture}
}
