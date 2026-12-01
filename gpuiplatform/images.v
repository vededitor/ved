// SPDX-License-Identifier: Apache-2.0
module gpuiplatform

// The image crate's codec implementations and SvgRenderer are missing sibling
// dependencies. Their typed adapters decode bytes; all source-local ordering,
// orientation, animation filtering, and RGBA-to-BGRA conversion remain here.
pub enum ImageOrientation {
	no_transforms
	rotate90
	rotate180
	rotate270
	flip_horizontal
	flip_vertical
	rotate90_flip_h
	rotate270_flip_h
}

pub struct FrameResult {
pub mut:
	frames []Frame
pub:
	error_message string
}

pub interface ImageDecoder {
mut:
	orientation() !ImageOrientation
	decode_rgba() !Frame
}

pub interface AnimationDecoder {
mut:
	next_frame() ?FrameResult
}

pub interface WebpDecoder {
	has_animation() bool
mut:
	set_background_color(r u8, g u8, b u8, a u8) !
	orientation() !ImageOrientation
	decode_rgba() !Frame
	next_frame() ?FrameResult
}

pub interface ImageDecoderFactory {
mut:
	static_decoder(bytes &[]u8, format ImageFormat) !ImageDecoder
	gif_decoder(bytes &[]u8) !AnimationDecoder
	webp_decoder(bytes &[]u8) !WebpDecoder
}

pub interface SvgRenderer {
	render_single_frame(bytes &[]u8, scale f32) !SharedRenderImage
}

pub struct MissingImageDecoderFactory {}

pub fn (mut factory MissingImageDecoderFactory) static_decoder(bytes &[]u8, format ImageFormat) !ImageDecoder {
	return error('image codec adapter is not installed for ${format}')
}

pub fn (mut factory MissingImageDecoderFactory) gif_decoder(bytes &[]u8) !AnimationDecoder {
	return error('GIF codec adapter is not installed')
}

pub fn (mut factory MissingImageDecoderFactory) webp_decoder(bytes &[]u8) !WebpDecoder {
	return error('WebP codec adapter is not installed')
}

pub fn decode_static_image(bytes &[]u8, format ImageFormat, mut factory ImageDecoderFactory) ![]Frame {
	mut decoder := factory.static_decoder(bytes, format) or { return error('creating image decoder: ${err.msg()}') }
	return decode_static_image_from_decoder(mut decoder)
}

pub fn decode_static_image_from_decoder[D](mut decoder D) ![]Frame {
	orientation := decoder.orientation() or { return error("reading decoder's orientation: ${err.msg()}") }
	mut frame := decoder.decode_rgba() or { return error('decoding image: ${err.msg()}') }
	apply_image_orientation(mut frame, orientation)!
	convert_frame_bgra(mut frame)
	return [Frame{ width: frame.width, height: frame.height, bytes: frame.bytes }]
}

pub fn decode_animated_frames[D](mut decoder D, format_name &string, log fn (&string)) ![]Frame {
	mut frames := []Frame{}
	for {
		mut decoded := decoder.next_frame() or { break }
		if decoded.error_message.len > 0 {
			message := 'Skipping ${*format_name} frame due to decode error: ${decoded.error_message}'
			log(&message)
			continue
		}
		if decoded.frames.len == 0 { continue }
		mut frame := decoded.frames.pop()
		convert_frame_bgra(mut frame)
		frames << frame
	}
	if frames.len == 0 { return error('${*format_name} could not be decoded: all frames failed') }
	return frames
}

pub fn decode_gif_image(bytes &[]u8, mut factory ImageDecoderFactory, log fn (&string)) ![]Frame {
	mut decoder := factory.gif_decoder(bytes)!
	format_name := 'GIF'
	return decode_animated_frames(mut decoder, &format_name, log)
}

pub fn decode_webp_image(bytes &[]u8, mut factory ImageDecoderFactory, log fn (&string)) ![]Frame {
	mut decoder := factory.webp_decoder(bytes)!
	if decoder.has_animation() {
		decoder.set_background_color(0, 0, 0, 0) or {}
		format_name := 'WebP'
		return decode_animated_frames(mut decoder, &format_name, log)
	}
	return decode_static_image_from_decoder(mut decoder)
}

pub fn image_to_data(image &Image, mut factory ImageDecoderFactory, svg &SvgRenderer, log fn (&string)) !SharedRenderImage {
	if image.format == .svg { return svg.render_single_frame(&image.bytes, 1) }
	frames := match image.format {
		.gif { decode_gif_image(&image.bytes, mut factory, log)! }
		.webp { decode_webp_image(&image.bytes, mut factory, log)! }
		.svg { []Frame{} }
		else { decode_static_image(&image.bytes, image.format, mut factory)! }
	}
	return share_render_image(RenderImage{ frames: frames })
}

fn convert_frame_bgra(mut frame Frame) {
	mut i := 0
	for i + 3 < frame.bytes.len {
		red := frame.bytes[i]
		frame.bytes[i] = frame.bytes[i + 2]
		frame.bytes[i + 2] = red
		i += 4
	}
}

pub fn apply_image_orientation(mut frame Frame, orientation ImageOrientation) ! {
	if orientation == .no_transforms { return }
	if u64(frame.width) * u64(frame.height) * 4 != u64(frame.bytes.len) {
		return error('invalid RGBA dimensions supplied by decoder')
	}
	width := int(frame.width)
	height := int(frame.height)
	swaps := orientation in [.rotate90, .rotate270, .rotate90_flip_h, .rotate270_flip_h]
	new_width := if swaps { height } else { width }
	new_height := if swaps { width } else { height }
	mut output := []u8{len: frame.bytes.len}
	for y in 0 .. height {
		for x in 0 .. width {
			nx, ny := match orientation {
				.no_transforms { x, y }
				.rotate90 { height - 1 - y, x }
				.rotate180 { width - 1 - x, height - 1 - y }
				.rotate270 { y, width - 1 - x }
				.flip_horizontal { width - 1 - x, y }
				.flip_vertical { x, height - 1 - y }
				.rotate90_flip_h { y, x }
				.rotate270_flip_h { height - 1 - y, width - 1 - x }
			}
			source := (y * width + x) * 4
			target := (ny * new_width + nx) * 4
			for channel in 0 .. 4 { output[target + channel] = frame.bytes[source + channel] }
		}
	}
	frame.width = u32(new_width)
	frame.height = u32(new_height)
	frame.bytes = output
}

// A loaded asset and a pending/error asset are different. These callbacks match
// use_data/get_data/remove_asset and consume the strong image capture.
pub struct ImageAssetResult {
pub:
	image         []SharedRenderImage
	error_message string
}

pub interface ImageAssetHost {
mut:
	use_data(image SharedImage) ?ImageAssetResult
	get_data(image SharedImage) ?ImageAssetResult
	remove_asset(image SharedImage)
}

pub fn use_render_image(image SharedImage, mut host ImageAssetHost) []SharedRenderImage {
	if result := host.use_data(image) {
		if result.error_message.len == 0 { return result.image }
	}
	return []SharedRenderImage{}
}

pub fn get_render_image(image SharedImage, mut host ImageAssetHost) []SharedRenderImage {
	if result := host.get_data(image) {
		if result.error_message.len == 0 { return result.image }
	}
	return []SharedRenderImage{}
}

pub fn remove_image_asset(image SharedImage, mut host ImageAssetHost) { host.remove_asset(image) }
