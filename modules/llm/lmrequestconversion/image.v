// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/language_model/src/request.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module lmrequestconversion

import encoding.base64
import math
import sync.arc

// Anthropic requires both image dimensions to fit within this bound.
pub const anthropic_size_limit = f32(1568)
// The hard limit applies to encoded PNG bytes, before base64 adds its overhead.
pub const default_image_max_bytes = 5 * 1024 * 1024
pub const max_image_downscale_passes = 8
pub enum ImageFormat { png jpeg webp gif bmp tiff ico pnm svg tga dds hdr openexr avif qoi pcx }
pub struct ImageSize { pub: width int height int }
pub struct DeviceSize { pub: width int height int }
pub struct EncodedImage { pub: format ImageFormat bytes []u8 }
pub struct DynamicImage { pub: width u32 height u32 pixels []u8 }
pub struct LanguageModelImage { pub: source arc.Arc[string] }
pub struct Conversion { pub: image ?LanguageModelImage }
// The codec boundary replaces image::DynamicImage, not the local resizing
// policy. resize must preserve aspect ratio and use the Triangle filter.
pub interface ImageCodec {
 format_from_mime(mime &string) ?ImageFormat
 decode(bytes &[]u8, format ImageFormat) !DynamicImage
 resize(image &DynamicImage, width u32, height u32) !DynamicImage
 encode_png(image &DynamicImage) ![]u8
}
pub struct MissingImageCodec {}
pub fn (_ MissingImageCodec) format_from_mime(_ &string) ?ImageFormat { return none }
pub fn (_ MissingImageCodec) decode(_ &[]u8, _ ImageFormat) !DynamicImage { return error('UI2 image decoder is not attached') }
pub fn (_ MissingImageCodec) resize(_ &DynamicImage, _ u32, _ u32) !DynamicImage { return error('UI2 Triangle image resizer is not attached') }
pub fn (_ MissingImageCodec) encode_png(_ &DynamicImage) ![]u8 { return error('UI2 PNG encoder is not attached') }
// The UI2 background executor consumes this task. Its Arc retains source image
// bytes for the full asynchronous decode, exactly as the Rust move closure does.
pub struct ImageTask { data arc.Arc[EncodedImage] }
pub fn from_image(data arc.Arc[EncodedImage]) ImageTask { return ImageTask{data: data} }
pub fn (task &ImageTask) run(codec &ImageCodec) ?LanguageModelImage {
 source := task.data.get()
 if source.format == .svg { return none }
 decoded := codec.decode(&source.bytes, source.format) or { return none }
 converted := language_model_image_from_dynamic_image(decoded, codec) or { return none }
 return converted.image
}
pub fn from_base64_image(data &string, mime_type &string, codec &ImageCodec) !Conversion {
 format := codec.format_from_mime(mime_type) or { return error('unsupported image MIME type `${*mime_type}`') }
 bytes := base64.decode_strict(*data)!
 dynamic_image := codec.decode(&bytes, format)!
 return language_model_image_from_dynamic_image(dynamic_image, codec)
}
pub fn language_model_image_from_dynamic_image(image DynamicImage, codec &ImageCodec) !Conversion {
 // Apply the known provider dimension constraint before considering byte size.
 mut processed := image
 if int(processed.width) > int(anthropic_size_limit) || int(processed.height) > int(anthropic_size_limit) {
  factor := f32(anthropic_size_limit / math.max(f32(processed.width), f32(processed.height)))
  resized := codec.resize(&processed, u32(f32(processed.width) * factor), u32(f32(processed.height) * factor))!
  processed = resized
 }
 mut png := encode_png_bytes(&processed, codec)!
 for _ in 0 .. max_image_downscale_passes {
  if png.len <= default_image_max_bytes { break }
  if processed.width <= 1 || processed.height <= 1 { break }
  // Geometric 15% shrinking balances speed and preserving image detail. PNG
  // compressibility is unknown, so every pass re-encodes before checking size.
  width := u32(math.max(math.round(f32(processed.width) * f32(0.85)), 1.0))
  height := u32(math.max(math.round(f32(processed.height) * f32(0.85)), 1.0))
  resized := codec.resize(&processed, width, height)!
  processed = resized
  png = encode_png_bytes(&processed, codec)!
 }
 if png.len > default_image_max_bytes {
  // Still too large: the source intentionally treats it as non-convertible.
  return Conversion{}
 }
 encoded := encode_bytes_as_base64(&png)
 // Base64 only contains ASCII, so the returned V string is valid UTF-8.
 return Conversion{image: LanguageModelImage{source: arc.new(encoded)}}
}
pub fn encode_png_bytes(image &DynamicImage, codec &ImageCodec) ![]u8 { return codec.encode_png(image) }
pub fn encode_bytes_as_base64(bytes &[]u8) string { return base64.encode(*bytes) }
// The native rendering boundary is UI2; the legacy names preserve the source API.
pub fn image_size_to_gpui(size ImageSize) DeviceSize { return DeviceSize{width: size.width, height: size.height} }
pub fn gpui_size_to_image_size(size DeviceSize) ImageSize { return ImageSize{width: size.width, height: size.height} }
