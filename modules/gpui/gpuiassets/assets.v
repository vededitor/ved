// SPDX-License-Identifier: Apache-2.0
module gpuiassets

import sync.arc

// A source of assets for this app to use.
// Result<Option<Cow<[u8]>>> is expressed as a result with optional owned bytes.
pub struct LoadedAsset {
pub:
	bytes ?[]u8
}

pub interface AssetSource {
	// Load the given asset from the source path.
	load(path &string) !LoadedAsset
	// List the assets at the given path.
	list(path &string) ![]string
}

pub struct EmptySource {}
pub fn (_ &EmptySource) load(_ &string) !LoadedAsset { return LoadedAsset{} }
pub fn (_ &EmptySource) list(_ &string) ![]string { return []string{} }

// A unique identifier for the image cache.
pub type ImageId = u64

pub struct RenderImageParams {
pub:
	image_id ImageId
	frame_index int
}

pub struct PixelSize {
pub:
	width u32
	height u32
}

pub struct DisplaySize {
pub:
	width f32
	height f32
}

pub struct Delay {
pub:
	numer_ms u32 = 100
	denom_ms u32 = 1
}

pub struct Frame implements IClone {
pub:
	bytes []u8
	size PixelSize
	delay Delay
}

// The app holds and shares one allocator to match Rust's static atomic counter.
pub struct ImageIdAllocator {
	counter arc.Atomic[u64] @[required]
}

pub fn new_allocator() ImageIdAllocator {
	return ImageIdAllocator{counter: arc.new_atomic(u64(0))}
}

pub fn (allocator &ImageIdAllocator) clone() ImageIdAllocator {
	return ImageIdAllocator{counter: allocator.counter.clone()}
}

// A cached and processed image, in BGRA format.
pub struct RenderImage {
pub:
	// The ID associated with this image.
	id ImageId
pub mut:
	// The scale factor of this image on render.
	scale_factor f32 = 1.0
mut:
	data []Frame
}

// Create a new image from the given data.
pub fn new(allocator &ImageIdAllocator, data []Frame) RenderImage {
	// Atomic add in sync.arc returns the previous value.
	id := allocator.counter.add(u64(1))
	return RenderImage{id: ImageId(id), data: data}
}

pub fn (image &RenderImage) equals(other &RenderImage) bool {
	return image.id == other.id
}

// Convert this image into a byte slice.
// V callers receive an independently owned byte array.
pub fn (image &RenderImage) as_bytes(frame_index int) ?[]u8 {
	if frame_index < 0 || frame_index >= image.data.len { return none }
	return image.data[frame_index].bytes.clone()
}

// Get the size of this image, in pixels.
pub fn (image &RenderImage) size(frame_index int) PixelSize {
	if frame_index < 0 || frame_index >= image.data.len { return PixelSize{} }
	return image.data[frame_index].size
}

// Get the size of this image, in pixels for display, adjusted for the scale factor.
pub fn (image &RenderImage) render_size(frame_index int) DisplaySize {
	size := image.size(frame_index)
	return DisplaySize{width: f32(size.width) / image.scale_factor, height: f32(size.height) / image.scale_factor}
}

// Get the delay of this frame from the previous.
pub fn (image &RenderImage) delay(frame_index int) Delay {
	if frame_index < 0 || frame_index >= image.data.len { return Delay{} }
	return image.data[frame_index].delay
}

// Get the number of frames for this image.
pub fn (image &RenderImage) frame_count() int {
	return image.data.len
}

pub fn (image &RenderImage) str() string {
	return 'ImageData { id: ${u64(image.id)}, size: ${image.size(0)} }'
}
