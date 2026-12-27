#+build darwin
package backends

import stb "vendor:stb/image"

import ns "core:sys/darwin/Foundation"
import mtl "vendor:darwin/Metal"

MetalTexture :: struct {
	texture: ^mtl.Texture,
}

mtl_load_texture :: proc(path: cstring) -> MetalTexture {
	stb.set_flip_vertically_on_load(1)
	w, h: i32
	pixels := stb.load(path, &w, &h, nil, 4)
	assert(pixels != nil)

	texture_desc := mtl.TextureDescriptor.alloc()->init()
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

	texture_desc->release()
	stb.image_free(pixels)

	return MetalTexture{texture = texture}
}
