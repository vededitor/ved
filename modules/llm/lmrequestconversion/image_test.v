// vtest vflags: -ownership
module lmrequestconversion

import sync.arc
import encoding.base64

struct FixtureCodec { width u32 height u32 oversized bool over_until u32 fail bool }
fn (_ &FixtureCodec) format_from_mime(mime &string) ?ImageFormat {
 return match *mime {
 'image/png' { ImageFormat.png }
 'image/jpeg' { ImageFormat.jpeg }
 else { return none }
 }
}
fn (c &FixtureCodec) decode(_ &[]u8, _ ImageFormat) !DynamicImage {
 if c.fail { return error('decode failed') }
 return DynamicImage{width: c.width, height: c.height}
}
fn (_ &FixtureCodec) resize(_ &DynamicImage, width u32, height u32) !DynamicImage { return DynamicImage{width: width, height: height} }
fn (c &FixtureCodec) encode_png(image &DynamicImage) ![]u8 {
 if c.oversized || image.width > c.over_until && c.over_until > 0 { return []u8{len: default_image_max_bytes + 1} }
 // The adapter makes each encoded byte deterministic, exposing resulting size.
 return '${image.width}x${image.height}'.bytes()
}
fn test_dimension_constraint_and_owned_task() {
 codec := ImageCodec(FixtureCodec{width: 4096, height: 2048})
 shared := arc.new(EncodedImage{format: .png, bytes: [u8(1)]})
 task := from_image(shared.clone())
 result := task.run(&codec)?
 assert base64.decode_str(*result.source.get()) == '1568x784'
 assert shared.strong_count() == 2
}
fn test_cap_empty_result_svg_and_decode_errors() {
 codec := ImageCodec(FixtureCodec{width: 1, height: 1, oversized: true})
 input := 'YQ=='
 mime := 'image/png'
 assert from_base64_image(&input, &mime, &codec)!.image == none
 svg := from_image(arc.new(EncodedImage{format: .svg}))
 assert svg.run(&codec) == none
 broken := ImageCodec(FixtureCodec{fail: true})
 task := from_image(arc.new(EncodedImage{format: .jpeg}))
 assert task.run(&broken) == none
 invalid := '!!'
 if _ := from_base64_image(&invalid, &mime, &codec) { assert false }
 unsupported := 'image/svg+xml'
 if _ := from_base64_image(&input, &unsupported, &codec) { assert false }
}
fn test_size_conversion_and_base64() {
 size := ImageSize{width: 30, height: 20}
 assert gpui_size_to_image_size(image_size_to_gpui(size)) == size
 bytes := 'hello'.bytes()
 assert encode_bytes_as_base64(&bytes) == 'aGVsbG8='
}

fn test_geometric_reencoding_rechecks_binary_size() {
 codec := ImageCodec(FixtureCodec{width:100,height:100,over_until:80})
 result := language_model_image_from_dynamic_image(DynamicImage{width:100,height:100},&codec)!
 image := result.image?
 assert base64.decode_str(*image.source.get()) == '72x72'
}
