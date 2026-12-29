package ope

import vma "../libs/vma"
import "core:math"
import "core:mem"
import stb "vendor:stb/image"
import vk "vendor:vulkan"

AllocatedImage :: struct {
	image:      vk.Image,
	view:       vk.ImageView,
	allocation: vma.Allocation,
	extent:     vk.Extent3D,
	format:     vk.Format,
}

VkTexture :: struct {
	img:     AllocatedImage,
	sampler: vk.Sampler,
}

vk_create_image :: proc(
	width, height: u32,
	format: vk.Format,
	usage: vk.ImageUsageFlags,
	mip_levels: u32 = 1,
	samples: vk.SampleCountFlags = {._1},
	array_layers: u32 = 1,
	flags: vk.ImageCreateFlags = {},
) -> AllocatedImage {
	img_info := vk.ImageCreateInfo {
		sType         = .IMAGE_CREATE_INFO,
		flags         = flags,
		imageType     = .D2,
		format        = format,
		extent        = {width, height, 1},
		mipLevels     = mip_levels,
		arrayLayers   = array_layers,
		samples       = samples,
		tiling        = .OPTIMAL,
		usage         = usage,
		sharingMode   = .EXCLUSIVE,
		initialLayout = .UNDEFINED,
	}

	alloc_info := vma.AllocationCreateInfo {
		usage = .AUTO,
	}

	out: AllocatedImage
	out.extent = {width, height, 1}
	out.format = format
	assert(
		vma.CreateImage(
			vk_context.allocator,
			&img_info,
			&alloc_info,
			&out.image,
			&out.allocation,
			nil,
		) ==
		.SUCCESS,
	)

	aspect: vk.ImageAspectFlags = {.DEPTH} if format == .D32_SFLOAT else {.COLOR}
	view_type: vk.ImageViewType = .CUBE if .CUBE_COMPATIBLE in flags else .D2

	view_info := vk.ImageViewCreateInfo {
		sType = .IMAGE_VIEW_CREATE_INFO,
		image = out.image,
		viewType = view_type,
		format = format,
		subresourceRange = {
			aspectMask = aspect,
			baseMipLevel = 0,
			levelCount = mip_levels,
			baseArrayLayer = 0,
			layerCount = array_layers,
		},
	}
	assert(vk.CreateImageView(vk_device(), &view_info, nil, &out.view) == .SUCCESS)

	return out
}

vk_destroy_image :: proc(img: ^AllocatedImage) {
	if img.view != 0 {
		vk.DestroyImageView(vk_device(), img.view, nil)
	}
	if img.image != 0 {
		vma.DestroyImage(vk_context.allocator, img.image, img.allocation)
	}
	img^ = {}
}

vk_transition_image :: proc(
	cmd: vk.CommandBuffer,
	image: vk.Image,
	old_layout, new_layout: vk.ImageLayout,
	aspect: vk.ImageAspectFlags = {.COLOR},
	mip_levels: u32 = 1,
	layer_count: u32 = 1,
) {
	src_stage: vk.PipelineStageFlags2
	src_access: vk.AccessFlags2
	dst_stage: vk.PipelineStageFlags2
	dst_access: vk.AccessFlags2

	switch {
	case old_layout == .UNDEFINED && new_layout == .COLOR_ATTACHMENT_OPTIMAL:
		src_stage = {.COLOR_ATTACHMENT_OUTPUT}
		src_access = {}
		dst_stage = {.COLOR_ATTACHMENT_OUTPUT}
		dst_access = {.COLOR_ATTACHMENT_WRITE}

	case old_layout == .UNDEFINED && new_layout == .DEPTH_ATTACHMENT_OPTIMAL:
		src_stage = {.EARLY_FRAGMENT_TESTS, .LATE_FRAGMENT_TESTS}
		src_access = {}
		dst_stage = {.EARLY_FRAGMENT_TESTS, .LATE_FRAGMENT_TESTS}
		dst_access = {.DEPTH_STENCIL_ATTACHMENT_WRITE}

	case old_layout == .COLOR_ATTACHMENT_OPTIMAL && new_layout == .PRESENT_SRC_KHR:
		src_stage = {.COLOR_ATTACHMENT_OUTPUT}
		src_access = {.COLOR_ATTACHMENT_WRITE}
		dst_stage = {.BOTTOM_OF_PIPE}
		dst_access = {}

	case old_layout == .UNDEFINED && new_layout == .TRANSFER_DST_OPTIMAL:
		src_stage = {.TOP_OF_PIPE}
		src_access = {}
		dst_stage = {.TRANSFER}
		dst_access = {.TRANSFER_WRITE}

	case old_layout == .TRANSFER_DST_OPTIMAL && new_layout == .SHADER_READ_ONLY_OPTIMAL:
		src_stage = {.TRANSFER}
		src_access = {.TRANSFER_WRITE}
		dst_stage = {.FRAGMENT_SHADER}
		dst_access = {.SHADER_READ}

	case old_layout == .COLOR_ATTACHMENT_OPTIMAL && new_layout == .SHADER_READ_ONLY_OPTIMAL:
		src_stage = {.COLOR_ATTACHMENT_OUTPUT}
		src_access = {.COLOR_ATTACHMENT_WRITE}
		dst_stage = {.FRAGMENT_SHADER}
		dst_access = {.SHADER_READ}

	case old_layout == .SHADER_READ_ONLY_OPTIMAL && new_layout == .COLOR_ATTACHMENT_OPTIMAL:
		src_stage = {.FRAGMENT_SHADER}
		src_access = {.SHADER_READ}
		dst_stage = {.COLOR_ATTACHMENT_OUTPUT}
		dst_access = {.COLOR_ATTACHMENT_WRITE, .COLOR_ATTACHMENT_READ}
	}


	barrier := vk.ImageMemoryBarrier2 {
		sType = .IMAGE_MEMORY_BARRIER_2,
		srcStageMask = src_stage,
		srcAccessMask = src_access,
		dstStageMask = dst_stage,
		dstAccessMask = dst_access,
		oldLayout = old_layout,
		newLayout = new_layout,
		srcQueueFamilyIndex = vk.QUEUE_FAMILY_IGNORED,
		dstQueueFamilyIndex = vk.QUEUE_FAMILY_IGNORED,
		image = image,
		subresourceRange = {
			aspectMask = aspect,
			baseMipLevel = 0,
			levelCount = mip_levels,
			baseArrayLayer = 0,
			layerCount = layer_count,
		},
	}

	dep := vk.DependencyInfo {
		sType                   = .DEPENDENCY_INFO,
		imageMemoryBarrierCount = 1,
		pImageMemoryBarriers    = &barrier,
	}
	vk.CmdPipelineBarrier2(cmd, &dep)
}

vk_generate_mipmaps :: proc(
	cmd: vk.CommandBuffer,
	image: vk.Image,
	width, height: i32,
	mip_levels: u32,
) {
	barrier := vk.ImageMemoryBarrier2 {
		sType = .IMAGE_MEMORY_BARRIER_2,
		srcQueueFamilyIndex = vk.QUEUE_FAMILY_IGNORED,
		dstQueueFamilyIndex = vk.QUEUE_FAMILY_IGNORED,
		image = image,
		subresourceRange = {
			aspectMask = {.COLOR},
			levelCount = 1,
			baseArrayLayer = 0,
			layerCount = 1,
		},
	}

	mip_w := width
	mip_h := height

	for i in 1 ..< mip_levels {
		// Transition level i - 1 from TRANSFER_DST to TRANSFER_SRC
		barrier.subresourceRange.baseMipLevel = i - 1
		barrier.oldLayout = .TRANSFER_DST_OPTIMAL
		barrier.newLayout = .TRANSFER_SRC_OPTIMAL
		barrier.srcStageMask = {.TRANSFER}
		barrier.srcAccessMask = {.TRANSFER_WRITE}
		barrier.dstStageMask = {.TRANSFER}
		barrier.dstAccessMask = {.TRANSFER_READ}

		dep := vk.DependencyInfo {
			sType                   = .DEPENDENCY_INFO,
			imageMemoryBarrierCount = 1,
			pImageMemoryBarriers    = &barrier,
		}
		vk.CmdPipelineBarrier2(cmd, &dep)

		next_w := max(mip_w / 2, 1)
		next_h := max(mip_h / 2, 1)

		blit := vk.ImageBlit {
			srcSubresource = {
				aspectMask = {.COLOR},
				mipLevel = i - 1,
				baseArrayLayer = 0,
				layerCount = 1,
			},
			srcOffsets = {{0, 0, 0}, {mip_w, mip_h, 1}},
			dstSubresource = {
				aspectMask = {.COLOR},
				mipLevel = i,
				baseArrayLayer = 0,
				layerCount = 1,
			},
			dstOffsets = {{0, 0, 0}, {next_w, next_h, 1}},
		}

		vk.CmdBlitImage(
			cmd,
			image,
			.TRANSFER_SRC_OPTIMAL,
			image,
			.TRANSFER_DST_OPTIMAL,
			1,
			&blit,
			.LINEAR,
		)

		// Transition level i - 1 to SHADER_READ_ONLY_OPTIMAL
		barrier.oldLayout = .TRANSFER_SRC_OPTIMAL
		barrier.newLayout = .SHADER_READ_ONLY_OPTIMAL
		barrier.srcStageMask = {.TRANSFER}
		barrier.srcAccessMask = {.TRANSFER_READ}
		barrier.dstStageMask = {.FRAGMENT_SHADER}
		barrier.dstAccessMask = {.SHADER_READ}
		vk.CmdPipelineBarrier2(cmd, &dep)

		mip_w = next_w
		mip_h = next_h
	}

	// Transition the final mip level (mip_levels - 1) to SHADER_READ_ONLY_OPTIMAL
	barrier.subresourceRange.baseMipLevel = mip_levels - 1
	barrier.oldLayout = .TRANSFER_DST_OPTIMAL
	barrier.newLayout = .SHADER_READ_ONLY_OPTIMAL
	barrier.srcStageMask = {.TRANSFER}
	barrier.srcAccessMask = {.TRANSFER_WRITE}
	barrier.dstStageMask = {.FRAGMENT_SHADER}
	barrier.dstAccessMask = {.SHADER_READ}

	dep := vk.DependencyInfo {
		sType                   = .DEPENDENCY_INFO,
		imageMemoryBarrierCount = 1,
		pImageMemoryBarriers    = &barrier,
	}
	vk.CmdPipelineBarrier2(cmd, &dep)
}

vk_create_sampler :: proc(
	address_mode: vk.SamplerAddressMode,
	max_lod: f32 = 1.0,
	aniso: bool = true,
) -> vk.Sampler {
	sampler_info := vk.SamplerCreateInfo {
		sType            = .SAMPLER_CREATE_INFO,
		magFilter        = .LINEAR,
		minFilter        = .LINEAR,
		mipmapMode       = .LINEAR,
		addressModeU     = address_mode,
		addressModeV     = address_mode,
		addressModeW     = address_mode,
		anisotropyEnable = b32(aniso),
		maxAnisotropy    = 8.0 if aniso else 1.0,
		minLod           = 0.0,
		maxLod           = max_lod,
	}
	sampler: vk.Sampler
	assert(vk.CreateSampler(vk_device(), &sampler_info, nil, &sampler) == .SUCCESS)
	return sampler
}

vk_load_texture :: proc(path: cstring) -> VkTexture {
	w, h, pixels := load_image(path, true)
	defer stb.image_free(pixels)

	mip_levels := u32(math.floor(math.log2(f32(max(w, h))))) + 1
	byte_size := vk.DeviceSize(w * h * 4)

	staging, res := vk_create_buffer(
		byte_size,
		{.TRANSFER_SRC},
		{.HOST_ACCESS_SEQUENTIAL_WRITE, .MAPPED},
	)
	assert(res == .SUCCESS)
	defer vk_destroy_buffer(vk_context.allocator, &staging)
	mem.copy(staging.info.pMappedData, pixels, int(byte_size))

	// TRANSFER_SRC is required because vk_generate_mipmaps blits from level i - 1
	img := vk_create_image(
		u32(w),
		u32(h),
		.R8G8B8A8_UNORM,
		{.TRANSFER_SRC, .TRANSFER_DST, .SAMPLED},
		mip_levels = mip_levels,
	)

	UploadPayload :: struct {
		src:        vk.Buffer,
		dst:        vk.Image,
		w, h:       i32,
		mip_levels: u32,
	}
	payload := UploadPayload{staging.buffer, img.image, w, h, mip_levels}

	immediate_submit(&payload, proc(cmd: vk.CommandBuffer, ptr: rawptr) {
		p := cast(^UploadPayload)ptr
		vk_transition_image(
			cmd,
			p.dst,
			.UNDEFINED,
			.TRANSFER_DST_OPTIMAL,
			mip_levels = p.mip_levels,
		)

		region := vk.BufferImageCopy {
			imageSubresource = {aspectMask = {.COLOR}, layerCount = 1},
			imageExtent = {u32(p.w), u32(p.h), 1},
		}
		vk.CmdCopyBufferToImage(cmd, p.src, p.dst, .TRANSFER_DST_OPTIMAL, 1, &region)
		vk_generate_mipmaps(cmd, p.dst, p.w, p.h, p.mip_levels)
	})

	return VkTexture{img = img, sampler = vk_create_sampler(.REPEAT, f32(mip_levels), true)}
}

vk_load_cubemap :: proc(paths: [6]cstring) -> VkTexture {
	w, h, first_pixels := load_image(paths[0], false)
	face_size := vk.DeviceSize(w * h * 4)
	total_size := face_size * 6

	staging, res := vk_create_buffer(
		total_size,
		{.TRANSFER_SRC},
		{.HOST_ACCESS_SEQUENTIAL_WRITE, .MAPPED},
	)
	assert(res == .SUCCESS)
	defer vk_destroy_buffer(vk_context.allocator, &staging)

	dst_bytes := cast([^]u8)staging.info.pMappedData
	mem.copy(dst_bytes, first_pixels, int(face_size))
	stb.image_free(first_pixels)

	for i in 1 ..< 6 {
		fw, fh, pixels := load_image(paths[i], false)
		assert(fw == w && fh == h)
		mem.copy(dst_bytes[int(face_size) * i:], pixels, int(face_size))
		stb.image_free(pixels)
	}

	img := vk_create_image(
		u32(w),
		u32(h),
		.R8G8B8A8_UNORM,
		{.TRANSFER_DST, .SAMPLED},
		array_layers = 6,
		flags = {.CUBE_COMPATIBLE},
	)

	CubePayload :: struct {
		src:       vk.Buffer,
		dst:       vk.Image,
		w, h:      u32,
		face_size: vk.DeviceSize,
	}
	payload := CubePayload{staging.buffer, img.image, u32(w), u32(h), face_size}

	immediate_submit(&payload, proc(cmd: vk.CommandBuffer, ptr: rawptr) {
		p := cast(^CubePayload)ptr
		vk_transition_image(cmd, p.dst, .UNDEFINED, .TRANSFER_DST_OPTIMAL, layer_count = 6)

		regions: [6]vk.BufferImageCopy
		for i in 0 ..< 6 {
			regions[i] = vk.BufferImageCopy {
				bufferOffset = p.face_size * vk.DeviceSize(i),
				imageSubresource = {
					aspectMask = {.COLOR},
					baseArrayLayer = u32(i),
					layerCount = 1,
				},
				imageExtent = {p.w, p.h, 1},
			}
		}
		vk.CmdCopyBufferToImage(cmd, p.src, p.dst, .TRANSFER_DST_OPTIMAL, 6, &regions[0])
		vk_transition_image(
			cmd,
			p.dst,
			.TRANSFER_DST_OPTIMAL,
			.SHADER_READ_ONLY_OPTIMAL,
			layer_count = 6,
		)
	})

	return VkTexture{img = img, sampler = vk_create_sampler(.CLAMP_TO_EDGE, 1.0, false)}
}

vk_destroy_texture :: proc(tex: ^VkTexture) {
	vk.DeviceWaitIdle(vk_device())

	if tex.sampler != 0 {
		vk.DestroySampler(vk_device(), tex.sampler, nil)
	}
	vk_destroy_image(&tex.img)
	tex^ = {}
}

vk_create_r8_texture :: proc(w, h: i32, pixels: []u8) -> VkTexture {
	byte_size := vk.DeviceSize(w * h)
	staging, res := vk_create_buffer(
		byte_size,
		{.TRANSFER_SRC},
		{.HOST_ACCESS_SEQUENTIAL_WRITE, .MAPPED},
	)
	assert(res == .SUCCESS)
	defer vk_destroy_buffer(vk_context.allocator, &staging)
	mem.copy(staging.info.pMappedData, raw_data(pixels), int(byte_size))

	img := vk_create_image(u32(w), u32(h), .R8_UNORM, {.TRANSFER_DST, .SAMPLED})

	R8Payload :: struct {
		src:  vk.Buffer,
		dst:  vk.Image,
		w, h: i32,
	}
	payload := R8Payload{staging.buffer, img.image, w, h}

	immediate_submit(&payload, proc(cmd: vk.CommandBuffer, ptr: rawptr) {
		p := cast(^R8Payload)ptr
		vk_transition_image(cmd, p.dst, .UNDEFINED, .TRANSFER_DST_OPTIMAL)

		region := vk.BufferImageCopy {
			imageSubresource = {aspectMask = {.COLOR}, layerCount = 1},
			imageExtent = {u32(p.w), u32(p.h), 1},
		}
		vk.CmdCopyBufferToImage(cmd, p.src, p.dst, .TRANSFER_DST_OPTIMAL, 1, &region)
		vk_transition_image(cmd, p.dst, .TRANSFER_DST_OPTIMAL, .SHADER_READ_ONLY_OPTIMAL)
	})

	return VkTexture{img = img, sampler = vk_create_sampler(.CLAMP_TO_EDGE, 1.0, false)}
}
