// Vulkan memory allocator for Skia's Ganesh backend.
//
// Skia's default allocator (skgpu::VulkanMemoryAllocators::Make) is built on
// Vulkan Memory Allocator (VMA). Filament's prebuilt backend contains its own
// VMA, compiled with different options, and both export the same symbols
// (vmaCreateAllocator, VmaAllocator_T::...). The linker keeps one copy, so
// Skia ends up calling Filament's VMA with a VmaVulkanFunctions struct laid
// out for its own build. On Windows that copy then calls the null
// vkGetInstanceProcAddr Skia passes, crashing at address 0 in
// VmaAllocator_T::ImportVulkanFunctions_Dynamic.
//
// This allocator does not use VMA at all. It suballocates buffers and images
// from per-memory-type blocks with a first-fit free list, gives large or
// dedicated-preferring resources their own VkDeviceMemory, and keeps
// host-visible blocks persistently mapped. Skia binds the memory itself.

#pragma once

#include "include/gpu/vk/VulkanMemoryAllocator.h"
#include "include/gpu/vk/VulkanTypes.h"

#include <algorithm>
#include <bit>
#include <cstdint>
#include <functional>
#include <memory>
#include <mutex>
#include <vector>

namespace kine_skia_vk {

struct Procs {
	PFN_vkGetPhysicalDeviceProperties getPhysicalDeviceProperties = nullptr;
	PFN_vkGetPhysicalDeviceMemoryProperties getPhysicalDeviceMemoryProperties = nullptr;
	PFN_vkAllocateMemory allocateMemory = nullptr;
	PFN_vkFreeMemory freeMemory = nullptr;
	PFN_vkMapMemory mapMemory = nullptr;
	PFN_vkUnmapMemory unmapMemory = nullptr;
	PFN_vkFlushMappedMemoryRanges flushMappedMemoryRanges = nullptr;
	PFN_vkInvalidateMappedMemoryRanges invalidateMappedMemoryRanges = nullptr;
	PFN_vkGetBufferMemoryRequirements getBufferMemoryRequirements = nullptr;
	PFN_vkGetImageMemoryRequirements getImageMemoryRequirements = nullptr;
	PFN_vkGetBufferMemoryRequirements2 getBufferMemoryRequirements2 = nullptr;
	PFN_vkGetImageMemoryRequirements2 getImageMemoryRequirements2 = nullptr;

	bool complete() const {
		return getPhysicalDeviceProperties && getPhysicalDeviceMemoryProperties && allocateMemory &&
			freeMemory && mapMemory && unmapMemory && flushMappedMemoryRanges &&
			invalidateMappedMemoryRanges && getBufferMemoryRequirements && getImageMemoryRequirements;
	}
};

class Allocator final : public skgpu::VulkanMemoryAllocator {
public:
	// `getProc` resolves instance-level names when device is VK_NULL_HANDLE.
	using GetProc = std::function<PFN_vkVoidFunction(const char *, VkInstance, VkDevice)>;

	static sk_sp<Allocator> Make(
		VkInstance instance,
		VkPhysicalDevice physicalDevice,
		VkDevice device,
		const GetProc &getProc) {
		if (!getProc || instance == VK_NULL_HANDLE || physicalDevice == VK_NULL_HANDLE ||
			device == VK_NULL_HANDLE) {
			return nullptr;
		}
		Procs p;
		auto inst = [&](const char *name) { return getProc(name, instance, VK_NULL_HANDLE); };
		auto dev = [&](const char *name) { return getProc(name, VK_NULL_HANDLE, device); };
		p.getPhysicalDeviceProperties =
			reinterpret_cast<PFN_vkGetPhysicalDeviceProperties>(inst("vkGetPhysicalDeviceProperties"));
		p.getPhysicalDeviceMemoryProperties = reinterpret_cast<PFN_vkGetPhysicalDeviceMemoryProperties>(
			inst("vkGetPhysicalDeviceMemoryProperties"));
		p.allocateMemory = reinterpret_cast<PFN_vkAllocateMemory>(dev("vkAllocateMemory"));
		p.freeMemory = reinterpret_cast<PFN_vkFreeMemory>(dev("vkFreeMemory"));
		p.mapMemory = reinterpret_cast<PFN_vkMapMemory>(dev("vkMapMemory"));
		p.unmapMemory = reinterpret_cast<PFN_vkUnmapMemory>(dev("vkUnmapMemory"));
		p.flushMappedMemoryRanges =
			reinterpret_cast<PFN_vkFlushMappedMemoryRanges>(dev("vkFlushMappedMemoryRanges"));
		p.invalidateMappedMemoryRanges =
			reinterpret_cast<PFN_vkInvalidateMappedMemoryRanges>(dev("vkInvalidateMappedMemoryRanges"));
		p.getBufferMemoryRequirements =
			reinterpret_cast<PFN_vkGetBufferMemoryRequirements>(dev("vkGetBufferMemoryRequirements"));
		p.getImageMemoryRequirements =
			reinterpret_cast<PFN_vkGetImageMemoryRequirements>(dev("vkGetImageMemoryRequirements"));
		// Core in Vulkan 1.1; optional, only used to honour dedicated-allocation hints.
		p.getBufferMemoryRequirements2 =
			reinterpret_cast<PFN_vkGetBufferMemoryRequirements2>(dev("vkGetBufferMemoryRequirements2"));
		if (!p.getBufferMemoryRequirements2) {
			p.getBufferMemoryRequirements2 = reinterpret_cast<PFN_vkGetBufferMemoryRequirements2>(
				dev("vkGetBufferMemoryRequirements2KHR"));
		}
		p.getImageMemoryRequirements2 =
			reinterpret_cast<PFN_vkGetImageMemoryRequirements2>(dev("vkGetImageMemoryRequirements2"));
		if (!p.getImageMemoryRequirements2) {
			p.getImageMemoryRequirements2 = reinterpret_cast<PFN_vkGetImageMemoryRequirements2>(
				dev("vkGetImageMemoryRequirements2KHR"));
		}
		if (!p.complete()) {
			return nullptr;
		}
		return sk_sp<Allocator>(new Allocator(physicalDevice, device, p));
	}

	~Allocator() override {
		std::lock_guard<std::mutex> lock(fMutex);
		for (auto &pool : fPools) {
			for (auto &block : pool.blocks) {
				releaseMemory(block->memory, block->mapped);
			}
		}
		fPools.clear();
	}

	VkResult allocateImageMemory(
		VkImage image,
		uint32_t flags,
		skgpu::VulkanBackendMemory *out) override {
		VkMemoryRequirements req = {};
		bool prefersDedicated = false, requiresDedicated = false;
		if (fProcs.getImageMemoryRequirements2) {
			VkMemoryDedicatedRequirements dedicated = {VK_STRUCTURE_TYPE_MEMORY_DEDICATED_REQUIREMENTS};
			VkMemoryRequirements2 req2 = {VK_STRUCTURE_TYPE_MEMORY_REQUIREMENTS_2, &dedicated};
			VkImageMemoryRequirementsInfo2 info = {VK_STRUCTURE_TYPE_IMAGE_MEMORY_REQUIREMENTS_INFO_2};
			info.image = image;
			fProcs.getImageMemoryRequirements2(fDevice, &info, &req2);
			req = req2.memoryRequirements;
			prefersDedicated = dedicated.prefersDedicatedAllocation == VK_TRUE;
			requiresDedicated = dedicated.requiresDedicatedAllocation == VK_TRUE;
		} else {
			fProcs.getImageMemoryRequirements(fDevice, image, &req);
		}

		VkMemoryPropertyFlags required = VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT;
		VkMemoryPropertyFlags preferred = 0;
		bool lazy = (flags & kLazyAllocation_AllocationPropertyFlag) != 0;
		if (lazy) {
			preferred |= VK_MEMORY_PROPERTY_LAZILY_ALLOCATED_BIT;
		}
		if (flags & kProtected_AllocationPropertyFlag) {
			required |= VK_MEMORY_PROPERTY_PROTECTED_BIT;
		}
		bool dedicated = requiresDedicated || prefersDedicated ||
			(flags & kDedicatedAllocation_AllocationPropertyFlag) != 0;
		Request request;
		request.req = req;
		request.required = required;
		request.preferred = preferred;
		request.avoidHostVisible = true;
		request.allowLazy = lazy;
		request.dedicated = dedicated;
		request.image = image;
		request.kind = Kind::Image;
		return allocate(request, out);
	}

	VkResult allocateBufferMemory(
		VkBuffer buffer,
		BufferUsage usage,
		uint32_t flags,
		skgpu::VulkanBackendMemory *out) override {
		VkMemoryRequirements req = {};
		bool prefersDedicated = false, requiresDedicated = false;
		if (fProcs.getBufferMemoryRequirements2) {
			VkMemoryDedicatedRequirements dedicated = {VK_STRUCTURE_TYPE_MEMORY_DEDICATED_REQUIREMENTS};
			VkMemoryRequirements2 req2 = {VK_STRUCTURE_TYPE_MEMORY_REQUIREMENTS_2, &dedicated};
			VkBufferMemoryRequirementsInfo2 info = {VK_STRUCTURE_TYPE_BUFFER_MEMORY_REQUIREMENTS_INFO_2};
			info.buffer = buffer;
			fProcs.getBufferMemoryRequirements2(fDevice, &info, &req2);
			req = req2.memoryRequirements;
			prefersDedicated = dedicated.prefersDedicatedAllocation == VK_TRUE;
			requiresDedicated = dedicated.requiresDedicatedAllocation == VK_TRUE;
		} else {
			fProcs.getBufferMemoryRequirements(fDevice, buffer, &req);
		}

		Request request;
		request.req = req;
		request.kind = Kind::Buffer;
		request.buffer = buffer;
		request.dedicated = requiresDedicated || prefersDedicated ||
			(flags & kDedicatedAllocation_AllocationPropertyFlag) != 0;
		// Same memory choices as Skia's VMA-based allocator.
		switch (usage) {
		case BufferUsage::kGpuOnly:
			request.required = VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT;
			request.avoidHostVisible = true;
			break;
		case BufferUsage::kCpuWritesGpuReads:
			request.required = VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
			request.preferred = VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT;
			break;
		case BufferUsage::kTransfersFromCpuToGpu:
			request.required = VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
			break;
		case BufferUsage::kTransfersFromGpuToCpu:
			request.required = VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT;
			request.preferred = VK_MEMORY_PROPERTY_HOST_CACHED_BIT;
			break;
		}
		if (flags & kProtected_AllocationPropertyFlag) {
			request.required |= VK_MEMORY_PROPERTY_PROTECTED_BIT;
		}
		return allocate(request, out);
	}

	void getAllocInfo(const skgpu::VulkanBackendMemory &memory, skgpu::VulkanAlloc *alloc) const override {
		const Allocation *a = reinterpret_cast<const Allocation *>(memory);
		VkMemoryPropertyFlags props = fMemoryProperties.memoryTypes[a->memoryType].propertyFlags;
		uint32_t flags = 0;
		if (props & VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT) {
			flags |= skgpu::VulkanAlloc::kMappable_Flag;
		}
		if ((props & VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT) && !(props & VK_MEMORY_PROPERTY_HOST_COHERENT_BIT)) {
			flags |= skgpu::VulkanAlloc::kNoncoherent_Flag;
		}
		if (props & VK_MEMORY_PROPERTY_LAZILY_ALLOCATED_BIT) {
			flags |= skgpu::VulkanAlloc::kLazilyAllocated_Flag;
		}
		alloc->fMemory = a->memory;
		alloc->fOffset = a->offset;
		alloc->fSize = a->size;
		alloc->fFlags = flags;
		alloc->fBackendMemory = memory;
	}

	VkResult mapMemory(const skgpu::VulkanBackendMemory &memory, void **data) override {
		const Allocation *a = reinterpret_cast<const Allocation *>(memory);
		*data = a->mapped ? static_cast<uint8_t *>(a->mapped) + a->offset : nullptr;
		return *data ? VK_SUCCESS : VK_ERROR_MEMORY_MAP_FAILED;
	}

	// Host-visible memory stays mapped for the life of its block.
	void unmapMemory(const skgpu::VulkanBackendMemory &) override {}

	VkResult flushMemory(const skgpu::VulkanBackendMemory &memory, VkDeviceSize offset, VkDeviceSize size) override {
		VkMappedMemoryRange range;
		if (!mappedRange(memory, offset, size, &range)) {
			return VK_SUCCESS;
		}
		return fProcs.flushMappedMemoryRanges(fDevice, 1, &range);
	}

	VkResult invalidateMemory(const skgpu::VulkanBackendMemory &memory, VkDeviceSize offset, VkDeviceSize size) override {
		VkMappedMemoryRange range;
		if (!mappedRange(memory, offset, size, &range)) {
			return VK_SUCCESS;
		}
		return fProcs.invalidateMappedMemoryRanges(fDevice, 1, &range);
	}

	void freeMemory(const skgpu::VulkanBackendMemory &memory) override {
		Allocation *a = reinterpret_cast<Allocation *>(memory);
		if (!a) {
			return;
		}
		std::lock_guard<std::mutex> lock(fMutex);
		fUsed -= a->size;
		if (a->block) {
			Block *block = a->block;
			block->release(a->offset + a->size - a->paddedSize, a->paddedSize);
			if (block->used == 0) {
				releaseEmptyBlock(block);
			}
		} else {
			fAllocated -= a->memorySize;
			releaseMemory(a->memory, a->mapped);
		}
		delete a;
	}

	std::pair<uint64_t, uint64_t> totalAllocatedAndUsedMemory() const override {
		std::lock_guard<std::mutex> lock(fMutex);
		return {fAllocated, fUsed};
	}

private:
	enum class Kind { Buffer, Image };

	struct Request {
		VkMemoryRequirements req = {};
		VkMemoryPropertyFlags required = 0;
		VkMemoryPropertyFlags preferred = 0;
		bool avoidHostVisible = false;
		bool allowLazy = false;
		bool dedicated = false;
		Kind kind = Kind::Buffer;
		VkImage image = VK_NULL_HANDLE;
		VkBuffer buffer = VK_NULL_HANDLE;
	};

	struct Range {
		VkDeviceSize offset;
		VkDeviceSize size;
	};

	struct Block {
		VkDeviceMemory memory = VK_NULL_HANDLE;
		VkDeviceSize size = 0;
		VkDeviceSize used = 0;
		void *mapped = nullptr;
		// Sorted, non-adjacent free ranges.
		std::vector<Range> free;

		bool take(VkDeviceSize size, VkDeviceSize alignment, VkDeviceSize *offset, VkDeviceSize *padded) {
			for (size_t i = 0; i < free.size(); ++i) {
				Range r = free[i];
				VkDeviceSize start = (r.offset + alignment - 1) / alignment * alignment;
				VkDeviceSize end = start + size;
				if (end > r.offset + r.size) {
					continue;
				}
				// The alignment gap before `start` stays with the allocation so
				// freeing it restores the original range exactly.
				*offset = start;
				*padded = end - r.offset;
				VkDeviceSize remaining = r.offset + r.size - end;
				if (remaining > 0) {
					free[i] = {end, remaining};
				} else {
					free.erase(free.begin() + static_cast<std::ptrdiff_t>(i));
				}
				used += *padded;
				return true;
			}
			return false;
		}

		// `start` is where take() found the range, before any alignment gap.
		void release(VkDeviceSize start, VkDeviceSize padded) {
			Range r = {start, padded};
			used -= padded;
			auto it = std::lower_bound(free.begin(), free.end(), r.offset,
				[](const Range &a, VkDeviceSize o) { return a.offset < o; });
			it = free.insert(it, r);
			// Merge with the next range.
			auto next = it + 1;
			if (next != free.end() && it->offset + it->size == next->offset) {
				it->size += next->size;
				free.erase(next);
			}
			// Merge with the previous range.
			if (it != free.begin()) {
				auto prev = it - 1;
				if (prev->offset + prev->size == it->offset) {
					prev->size += it->size;
					free.erase(it);
				}
			}
		}
	};

	struct Pool {
		uint32_t memoryType;
		Kind kind;
		std::vector<std::unique_ptr<Block>> blocks;
	};

	struct Allocation {
		Block *block = nullptr; // null for a dedicated allocation
		VkDeviceMemory memory = VK_NULL_HANDLE;
		VkDeviceSize offset = 0;     // aligned offset in `memory`
		VkDeviceSize size = 0;       // requested size
		VkDeviceSize paddedSize = 0; // bytes taken from the block, including alignment
		VkDeviceSize memorySize = 0; // dedicated allocations only
		uint32_t memoryType = 0;
		void *mapped = nullptr; // base pointer of `memory` when host visible
	};

	Allocator(VkPhysicalDevice physicalDevice, VkDevice device, const Procs &procs)
		: fDevice(device), fProcs(procs) {
		fProcs.getPhysicalDeviceMemoryProperties(physicalDevice, &fMemoryProperties);
		VkPhysicalDeviceProperties properties = {};
		fProcs.getPhysicalDeviceProperties(physicalDevice, &properties);
		fAtomSize = std::max<VkDeviceSize>(properties.limits.nonCoherentAtomSize, 1);
	}

	VkDeviceSize blockSizeFor(uint32_t memoryType) const {
		uint32_t heap = fMemoryProperties.memoryTypes[memoryType].heapIndex;
		VkDeviceSize heapSize = fMemoryProperties.memoryHeaps[heap].size;
		// Same rule as VMA: 1/8 of small heaps, otherwise 32 MiB.
		constexpr VkDeviceSize kLargeBlock = 32ull * 1024 * 1024;
		if (heapSize <= 1024ull * 1024 * 1024) {
			return std::max<VkDeviceSize>(heapSize / 8, 1024 * 1024);
		}
		return kLargeBlock;
	}

	// Candidate memory types, best first.
	std::vector<uint32_t> candidates(const Request &r) const {
		struct Scored {
			uint32_t index;
			int score;
		};
		std::vector<Scored> list;
		for (uint32_t i = 0; i < fMemoryProperties.memoryTypeCount; ++i) {
			if (!(r.req.memoryTypeBits & (1u << i))) {
				continue;
			}
			VkMemoryPropertyFlags props = fMemoryProperties.memoryTypes[i].propertyFlags;
			if ((props & r.required) != r.required) {
				continue;
			}
			if ((props & VK_MEMORY_PROPERTY_PROTECTED_BIT) && !(r.required & VK_MEMORY_PROPERTY_PROTECTED_BIT)) {
				continue;
			}
			if ((props & VK_MEMORY_PROPERTY_LAZILY_ALLOCATED_BIT) && !r.allowLazy) {
				continue;
			}
			int score = 0;
			score += 4 * std::popcount(static_cast<uint32_t>(props & r.preferred));
			if (r.avoidHostVisible && (props & VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT)) {
				score -= 2;
			}
			list.push_back({i, score});
		}
		std::stable_sort(list.begin(), list.end(), [](const Scored &a, const Scored &b) { return a.score > b.score; });
		std::vector<uint32_t> out;
		out.reserve(list.size());
		for (const Scored &s : list) {
			out.push_back(s.index);
		}
		return out;
	}

	bool hostVisible(uint32_t memoryType) const {
		return (fMemoryProperties.memoryTypes[memoryType].propertyFlags & VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT) != 0;
	}

	VkResult allocateMemory(
		uint32_t memoryType,
		VkDeviceSize size,
		const Request *dedicatedFor,
		VkDeviceMemory *memory,
		void **mapped) {
		VkMemoryAllocateInfo info = {VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO};
		info.allocationSize = size;
		info.memoryTypeIndex = memoryType;
		VkMemoryDedicatedAllocateInfo dedicated = {VK_STRUCTURE_TYPE_MEMORY_DEDICATED_ALLOCATE_INFO};
		if (dedicatedFor && (fProcs.getImageMemoryRequirements2 || fProcs.getBufferMemoryRequirements2)) {
			dedicated.image = dedicatedFor->kind == Kind::Image ? dedicatedFor->image : VK_NULL_HANDLE;
			dedicated.buffer = dedicatedFor->kind == Kind::Buffer ? dedicatedFor->buffer : VK_NULL_HANDLE;
			info.pNext = &dedicated;
		}
		VkResult result = fProcs.allocateMemory(fDevice, &info, nullptr, memory);
		if (result != VK_SUCCESS) {
			return result;
		}
		*mapped = nullptr;
		if (hostVisible(memoryType)) {
			result = fProcs.mapMemory(fDevice, *memory, 0, VK_WHOLE_SIZE, 0, mapped);
			if (result != VK_SUCCESS) {
				fProcs.freeMemory(fDevice, *memory, nullptr);
				*memory = VK_NULL_HANDLE;
				return result;
			}
		}
		return VK_SUCCESS;
	}

	void releaseMemory(VkDeviceMemory memory, void *mapped) {
		if (memory == VK_NULL_HANDLE) {
			return;
		}
		if (mapped) {
			fProcs.unmapMemory(fDevice, memory);
		}
		fProcs.freeMemory(fDevice, memory, nullptr);
	}

	Pool &poolFor(uint32_t memoryType, Kind kind) {
		for (Pool &pool : fPools) {
			if (pool.memoryType == memoryType && pool.kind == kind) {
				return pool;
			}
		}
		fPools.push_back({memoryType, kind, {}});
		return fPools.back();
	}

	VkResult allocate(const Request &r, skgpu::VulkanBackendMemory *out) {
		*out = 0;
		std::vector<uint32_t> types = candidates(r);
		if (types.empty()) {
			return VK_ERROR_FEATURE_NOT_PRESENT;
		}
		std::lock_guard<std::mutex> lock(fMutex);
		VkResult last = VK_ERROR_OUT_OF_DEVICE_MEMORY;
		for (uint32_t type : types) {
			VkDeviceSize alignment = std::max<VkDeviceSize>(r.req.alignment, 1);
			if (hostVisible(type)) {
				// Keep non-coherent flush ranges from touching neighbours.
				alignment = (std::max)(alignment, fAtomSize);
			}
			VkDeviceSize blockSize = blockSizeFor(type);
			bool dedicated = r.dedicated || r.req.size > blockSize / 2;

			auto a = std::make_unique<Allocation>();
			a->memoryType = type;
			a->size = r.req.size;

			if (dedicated) {
				VkResult result = allocateMemory(type, r.req.size, &r, &a->memory, &a->mapped);
				if (result != VK_SUCCESS) {
					last = result;
					continue;
				}
				a->memorySize = r.req.size;
				a->paddedSize = r.req.size;
				fAllocated += r.req.size;
			} else {
				Pool &pool = poolFor(type, r.kind);
				Block *chosen = nullptr;
				VkDeviceSize offset = 0, padded = 0;
				for (auto &block : pool.blocks) {
					if (block->take(r.req.size, alignment, &offset, &padded)) {
						chosen = block.get();
						break;
					}
				}
				if (!chosen) {
					auto block = std::make_unique<Block>();
					VkResult result = allocateMemory(type, blockSize, nullptr, &block->memory, &block->mapped);
					if (result != VK_SUCCESS) {
						last = result;
						continue;
					}
					block->size = blockSize;
					block->free.push_back({0, blockSize});
					fAllocated += blockSize;
					if (!block->take(r.req.size, alignment, &offset, &padded)) {
						releaseMemory(block->memory, block->mapped);
						fAllocated -= blockSize;
						continue;
					}
					chosen = block.get();
					pool.blocks.push_back(std::move(block));
				}
				a->block = chosen;
				a->memory = chosen->memory;
				a->mapped = chosen->mapped;
				// paddedSize covers the alignment gap before `offset`, so
				// freeing returns the whole range taken from the block.
				a->offset = offset;
				a->paddedSize = padded;
			}
			fUsed += a->size;
			*out = reinterpret_cast<skgpu::VulkanBackendMemory>(a.release());
			return VK_SUCCESS;
		}
		return last;
	}

	void releaseEmptyBlock(Block *block) {
		for (Pool &pool : fPools) {
			for (size_t i = 0; i < pool.blocks.size(); ++i) {
				if (pool.blocks[i].get() != block) {
					continue;
				}
				// Keep one empty block per pool to avoid churn.
				size_t empty = 0;
				for (auto &b : pool.blocks) {
					empty += b->used == 0 ? 1 : 0;
				}
				if (empty <= 1) {
					return;
				}
				fAllocated -= block->size;
				releaseMemory(block->memory, block->mapped);
				pool.blocks.erase(pool.blocks.begin() + static_cast<std::ptrdiff_t>(i));
				return;
			}
		}
	}

	bool mappedRange(
		const skgpu::VulkanBackendMemory &memory,
		VkDeviceSize offset,
		VkDeviceSize size,
		VkMappedMemoryRange *range) const {
		const Allocation *a = reinterpret_cast<const Allocation *>(memory);
		VkMemoryPropertyFlags props = fMemoryProperties.memoryTypes[a->memoryType].propertyFlags;
		if (!(props & VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT) || (props & VK_MEMORY_PROPERTY_HOST_COHERENT_BIT)) {
			return false;
		}
		VkDeviceSize memorySize = a->block ? a->block->size : a->memorySize;
		VkDeviceSize start = a->offset + offset;
		VkDeviceSize end = size == VK_WHOLE_SIZE ? a->offset + a->size : start + size;
		start = start / fAtomSize * fAtomSize;
		end = (end + fAtomSize - 1) / fAtomSize * fAtomSize;
		*range = {VK_STRUCTURE_TYPE_MAPPED_MEMORY_RANGE};
		range->memory = a->memory;
		range->offset = start;
		range->size = end >= memorySize ? VK_WHOLE_SIZE : end - start;
		return true;
	}

	VkDevice fDevice;
	Procs fProcs;
	VkPhysicalDeviceMemoryProperties fMemoryProperties = {};
	VkDeviceSize fAtomSize = 1;
	mutable std::mutex fMutex;
	std::vector<Pool> fPools;
	uint64_t fAllocated = 0;
	uint64_t fUsed = 0;
};

} // namespace kine_skia_vk
