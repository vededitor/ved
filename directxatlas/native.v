// SPDX-License-Identifier: Apache-2.0
module directxatlas

import sync.arc

pub enum TextureKind {
	monochrome
	polychrome
	subpixel
}

pub enum PixelFormat {
	r8_unorm
	bgra8_unorm
	rgba8_unorm
}

pub struct Size {
pub:
	width  int
	height int
}

pub struct Point {
pub:
	x int
	y int
}

pub struct Bounds {
pub:
	origin Point
	size   Size
}

pub struct TextureId {
pub:
	index u32
	kind  TextureKind
}

pub struct AtlasTile {
pub:
	texture_id TextureId
	tile_id    u32
	bounds     Bounds
	padding    int
}

pub struct AtlasKey implements IClone {
pub:
	kind     TextureKind
	identity string
}

pub struct AtlasBuild {
pub:
	size  Size
	bytes []u8
}

pub interface Builder {
mut:
	build() ![]AtlasBuild
}

pub struct NativeLease implements Drop {
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub struct NativeHandle implements Drop {
	lease arc.Arc[NativeLease]
}

pub fn native_handle(id u64, release fn (u64)) NativeHandle {
	return NativeHandle{arc.new(NativeLease{id, release})}
}

pub fn (handle &NativeHandle) clone() NativeHandle { return NativeHandle{handle.lease.clone()} }

pub fn (handle &NativeHandle) id() u64 { return handle.lease.get().id }

pub fn (mut handle NativeHandle) drop() { handle.lease.drop() }

pub struct Allocation {
pub:
	id     u32
	origin Point
}

pub struct AllocatorApi {
pub:
	allocate   fn (u64, Size) ?Allocation = unavailable_allocate
	deallocate fn (u64, u32)              = unavailable_deallocate
}

fn unavailable_allocate(_ u64, _ Size) ?Allocation { return none }

fn unavailable_deallocate(_ u64, _ u32) { panic('etagere deallocate adapter is not connected') }

pub struct Allocator implements Drop {
	native NativeHandle
	api    AllocatorApi
}

pub fn allocator(native NativeHandle, api AllocatorApi) Allocator { return Allocator{native, api} }

pub fn (mut allocator Allocator) drop() { allocator.native.drop() }
