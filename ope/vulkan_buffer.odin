package ope

import "core:fmt"
import "core:mem"
import "core:os"

import vma "../libs/vma"
import vk "vendor:vulkan"

AllocatedBuffer :: struct {
	buffer:     vk.Buffer,
	allocation: vma.Allocation,
	info:       vma.AllocationInfo,
}


immediate_submit :: proc(user_data: rawptr, record_fn: proc(cmd: vk.CommandBuffer, data: rawptr)) {
	alloc_info := vk.CommandBufferAllocateInfo {
		sType              = .COMMAND_BUFFER_ALLOCATE_INFO,
		commandPool        = vk_context.data.command_pool,
		level              = .PRIMARY,
		commandBufferCount = 1,
	}

	cmd: vk.CommandBuffer
	assert(vk.AllocateCommandBuffers(vk_device(), &alloc_info, &cmd) == .SUCCESS)

	begin_info := vk.CommandBufferBeginInfo {
		sType = .COMMAND_BUFFER_BEGIN_INFO,
		flags = {.ONE_TIME_SUBMIT},
	}
	assert(vk.BeginCommandBuffer(cmd, &begin_info) == .SUCCESS)

	record_fn(cmd, user_data)

	assert(vk.EndCommandBuffer(cmd) == .SUCCESS)

	submit_info := vk.SubmitInfo {
		sType              = .SUBMIT_INFO,
		commandBufferCount = 1,
		pCommandBuffers    = &cmd,
	}

	assert(vk.QueueSubmit(vk_context.data.graphics_queue, 1, &submit_info, 0) == .SUCCESS)
	assert(vk.QueueWaitIdle(vk_context.data.graphics_queue) == .SUCCESS)

	vk.FreeCommandBuffers(vk_device(), vk_context.data.command_pool, 1, &cmd)
}


vk_create_buffer :: proc(
	alloc_size: vk.DeviceSize,
	buffer_usage: vk.BufferUsageFlags,
	alloc_flags: vma.AllocationCreateFlags = {},
) -> (
	AllocatedBuffer,
	vk.Result,
) {
	buffer_info := vk.BufferCreateInfo {
		sType       = .BUFFER_CREATE_INFO,
		size        = alloc_size,
		usage       = buffer_usage,
		sharingMode = .EXCLUSIVE,
	}

	alloc_info := vma.AllocationCreateInfo {
		usage = .AUTO,
		flags = alloc_flags,
	}

	out: AllocatedBuffer
	res := vma.CreateBuffer(
		vk_context.allocator,
		&buffer_info,
		&alloc_info,
		&out.buffer,
		&out.allocation,
		&out.info, // Optional; pass nil if you don't need mapped ptr/offset info
	)
	return out, res
}

vk_destroy_buffer :: proc(allocator: vma.Allocator, buf: ^AllocatedBuffer) {
	vk.DeviceWaitIdle(vk_device())

	if buf.buffer != 0 {
		vma.DestroyBuffer(allocator, buf.buffer, buf.allocation)
		buf^ = {}
	}
}

upload_gpu_buffer :: proc(
	data: rawptr,
	size: vk.DeviceSize,
	usage: vk.BufferUsageFlags,
) -> AllocatedBuffer {
	// 1. Create CPU-writable staging buffer
	staging, stage_res := vk_create_buffer(
		size,
		{.TRANSFER_SRC},
		{.HOST_ACCESS_SEQUENTIAL_WRITE, .MAPPED},
	)
	assert(stage_res == .SUCCESS)
	defer vk_destroy_buffer(vk_context.allocator, &staging)

	mem.copy(staging.info.pMappedData, data, int(size))

	// 2. Create fast GPU-only destination buffer
	gpu_buf, gpu_res := vk_create_buffer(size, usage | {.TRANSFER_DST})
	assert(gpu_res == .SUCCESS)

	// 3. Copy staging -> GPU buffer
	CopyPayload :: struct {
		src, dst: vk.Buffer,
		size:     vk.DeviceSize,
	}
	payload := CopyPayload{staging.buffer, gpu_buf.buffer, size}

	immediate_submit(&payload, proc(cmd: vk.CommandBuffer, ptr: rawptr) {
		p := cast(^CopyPayload)ptr
		region := vk.BufferCopy {
			size = p.size,
		}
		vk.CmdCopyBuffer(cmd, p.src, p.dst, 1, &region)
	})

	return gpu_buf
}
