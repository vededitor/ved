// vtest vflags: -ownership
module gpuicolor

import math

fn near(a f32, b f32) bool { return math.abs(a - b) < 0.000001 }

fn test_integer_encoding_and_rounding_are_distinct() {
	assert rgb(0xabcdef12) == Rgba{f32(0xcd) / 255, f32(0xef) / 255, f32(0x12) / 255, 1}
	assert rgba(0x11223344).to_u32() == 0x11223344
	assert rgba(0x11223344).str() == 'rgba(0x11223344)'
	color := Rgba{0.5, 0.5, 0.5, 0.5}
	assert color.to_u32() == 0x7f7f7f7f
	assert color.serialize().value == '#80808080'
	assert Rgba{-1, 2, f32(math.nan()), 1}.serialize().value == '#00ff00ff'
	assert rust_u32(f32(math.inf(1))) == u32(0xffffffff)
	assert rust_u32(f32(math.nan())) == 0
}

fn test_hex_forms_unicode_whitespace_and_original_input_errors() {
	for value in ['#f09', '#f09f', '#ff0099', '#ff0099ff', '  #fF0099Ff  ', '\u2003#ff0099ff\u00a0'] {
		assert parse_rgba(&value) or { panic(err) } == rgba(0xff0099ff)
	}
	plus := '#+f+0+9'
	assert parse_rgba(&plus) or { panic(err) } == rgba(0x0f0009ff)
	for value in ['fff', 'x#fff', '#12', '#12345', '#123456789', ''] {
		if _ := parse_rgba(&value) {
			assert false
		} else {
			assert err.msg().contains('Expected #rgb, #rgba, #rrggbb, or #rrggbbaa')
			assert err.msg().contains("'${value}'")
		}
	}
	invalid := '#12z'
	if _ := parse_rgba(&invalid) {
		assert false
	} else {
		assert err.msg() == 'invalid digit found in string'
	}
	unicode := '#é0'
	if _ := parse_rgba(&unicode) {
		assert false
	} else {
		assert err.msg().contains('invalid unicode characters in color: r component of #rgb/#rgba')
	}
}

fn test_pixel_swizzle_and_premultiplication() {
	mut pixel := [u8(64), 32, 16, 128, 99]
	swap_rgba_pa_to_bgra(mut pixel)
	assert pixel == [u8(31), 63, 127, 128, 99]
	mut zero := [u8(1), 2, 3, 0]
	swap_rgba_pa_to_bgra(mut zero)
	assert zero == [u8(3), 2, 1, 0]
	mut saturating := [u8(250), 250, 250, 1]
	swap_rgba_pa_to_bgra(mut saturating)
	assert saturating == [u8(255), 255, 255, 1]
}

fn test_rgba_blend_retains_base_alpha_and_clamps_modifiers() {
	base := Rgba{0.2, 0.4, 0.6, 0.3}
	assert base.blend(Rgba{1, 0, 0, 0}) == base
	assert base.blend(Rgba{1, 0, 0, 2}) == Rgba{1, 0, 0, 2}
	blended := base.blend(Rgba{1, 0, 0, 0.5})
	assert near(blended.r, 0.6) && near(blended.g, 0.2) && near(blended.b, 0.3)
	assert blended.a == base.a
	assert base.alpha(4).a == 1 && base.alpha(-1).a == 0
	assert base.opacity(4).a == base.a && base.opacity(-1).a == 0
}

fn test_hsla_rgb_sectors_and_round_trips() {
	for i, packed in [u32(0xff0000ff), 0xffff00ff, 0x00ff00ff, 0x00ffffff, 0x0000ffff, 0xff00ffff,
		0xff0000ff] {
		converted := hsla(f32(i) / 6, 1, 0.5, 1).to_rgb()
		expected := rgba(packed)
		assert near(converted.r, expected.r) && near(converted.g, expected.g) && near(converted.b, expected.b)
	}
	for packed in [u32(0x00000000), 0xffffffff, 0x80808080, 0x0395b3d0, 0xff00a877, 0x117722aa] {
		input := rgba(packed)
		result := hsla_from_rgba(input).to_rgb()
		assert near(input.r, result.r) && near(input.g, result.g) && near(input.b, result.b)
		assert result.a == input.a
	}
	assert hsla_from_rgba(rgb(0x333333)).s == 0
	assert hsla_from_rgba(rgb(0xff0001)).h > 0.99
}

fn test_total_order_distinguishes_signed_zero_and_nan_payloads() {
	negative_zero := math.f32_from_bits(0x80000000)
	assert Hsla{ h: negative_zero }.cmp(Hsla{}) < 0
	assert !Hsla{ h: negative_zero }.equals(Hsla{})
	positive_nan := math.f32_from_bits(0x7fc00002)
	negative_nan := math.f32_from_bits(0xffc00002)
	assert Hsla{ h: positive_nan } == Hsla{ h: positive_nan }
	assert Hsla{ h: positive_nan }.cmp(Hsla{ h: math.f32_from_bits(0x7fc00001) }) > 0
	assert Hsla{ h: positive_nan }.cmp(Hsla{ h: f32(math.inf(1)) }) > 0
	assert Hsla{ h: negative_nan }.cmp(Hsla{ h: f32(math.inf(-1)) }) < 0
	assert Hsla{ h: 1, s: 1, l: 1, a: 0 }.cmp(Hsla{ h: 1, s: 1, l: 1, a: 1 }) == -1
	assert Hsla{}.partial_cmp(Hsla{}) or { 99 } == 0
}

struct BitHasher {
mut:
	words []u32
}

fn (mut sink BitHasher) write_u32(value u32) { sink.words << value }

fn test_hash_preserves_channel_bits_in_source_order() {
	mut sink := BitHasher{}
	Hsla{0.1, 0.2, 0.3, math.f32_from_bits(0x80000000)}.hash(mut sink)
	assert sink.words == [math.f32_bits(f32(0.1)), math.f32_bits(f32(0.2)), math.f32_bits(f32(0.3)),
		u32(0x80000000)]
}

fn test_hsla_colors_and_modifiers() {
	assert Hsla.red() == red() && Hsla.green() == green() && Hsla.blue() == blue()
	assert Hsla.black() == black() && Hsla.white() == white()
	assert Hsla.transparent_black() == transparent_black()
	assert green().to_rgb().g == 0.5
	assert transparent_white().is_transparent() && white().is_opaque()
	assert opaque_grey(2, -1) == Hsla{0, 0, 1, 0}
	assert hsla(-1, 4, 0.25, 2) == Hsla{0, 1, 0.25, 1}
	mut faded := hsla(0.4, 0.6, 0.8, 0.75)
	faded.fade_out(0.5)
	assert faded.a == 0.375 && faded.grayscale().s == 0
	assert faded.opacity(2).a == faded.a && faded.alpha(-1).a == 0
	assert faded.blend(white()) == white()
	assert faded.blend(transparent_white()) == faded
	assert near(black().blend(red().alpha(0.5)).to_rgb().r, 0.5)
	assert red().str() == 'hsla(0.00, 100.00%, 50.00%, 1.00)'
}

fn test_background_variants_layout_and_all_gradient_stops() {
	assert sizeof(Rgba) == 16 && sizeof(Hsla) == 16
	assert sizeof(LinearColorStop) == 20 && sizeof(Background) == 72
	assert default_background().is_transparent()
	solid := background_from_rgba(rgb(0xff0000))
	assert solid.as_solid() or { panic('missing solid') } == red()
	assert solid.opacity(0).is_transparent() && !solid.is_transparent()
	from := linear_color_stop(red(), -0.25)
	to := linear_color_stop(transparent_black(), 2)
	gradient := linear_gradient(-90, from, to).with_color_space(.oklab)
	assert gradient.space == .oklab && gradient.colors[0].percentage == -0.25
	assert gradient.gradient_angle_or_pattern_height == -90
	assert gradient.as_solid() == none && !gradient.is_transparent()
	assert gradient.opacity(0).is_transparent()
	assert gradient.opacity(0.5).colors[0].color.a == 0.5
	assert pattern_slash(red(), 1, 2).gradient_angle_or_pattern_height == f32(u32(255) * 65535 + 510)
	assert pattern_slash(transparent_black(), 1, 2).is_transparent()
	assert checkerboard(red(), 3).tag == .checkerboard && checkerboard(transparent_white(), 3).is_transparent()
	assert solid_background(red()) == background_from_hsla(red())
	assert ColorSpace.srgb.str() == 'sRGB' && ColorSpace.oklab.str() == 'Oklab'
}

struct Reader {
	value string
	fail  bool
}

fn (mut reader Reader) read_string() !string {
	if reader.fail { return error('reader error') }
	return reader.value.clone()
}

struct Writer {
mut:
	value string
}

fn (mut writer Writer) write_string(value &string) ! { writer.value = value.clone() }

fn test_serialization_boundaries_and_schema() {
	mut reader := Reader{ value: '#f09'.clone() }
	color := deserialize_rgba(mut reader) or { panic(err) }
	assert color == rgba(0xff0099ff)
	mut reader2 := Reader{ value: '#f00'.clone() }
	assert deserialize_hsla(mut reader2) or { panic(err) } == red()
	mut writer := Writer{}
	color.serialize_to(mut writer) or { panic(err) }
	assert writer.value == '#ff0099ff'
	red().serialize_to(mut writer) or { panic(err) }
	assert writer.value == '#ff0000ff'
	mut broken := Reader{ fail: true }
	if _ := deserialize_rgba(mut broken) {
		assert false
	} else {
		assert err.msg() == 'reader error'
	}
	assert rgba_schema_name() == hsla_schema_name() && rgba_schema_name() == 'Rgba'
	assert rgba_json_schema() == hsla_json_schema()
	assert rgba_json_schema().contains('[0-9a-fA-F]{8}')
	visitor := RgbaVisitor{}
	value := '#f00'.clone()
	assert visitor.visit_str(&value) or { panic(err) } == rgb(0xff0000)
	assert visitor.expecting() == 'a string in the format #rrggbb or #rrggbbaa'
	assert value == '#f00'
}

struct Sampler {
mut:
	n int
}

fn (mut sampler Sampler) next_inclusive() f32 {
	sampler.n++
	return f32(sampler.n) / 4
}

fn test_property_strategy_keeps_alpha_policy() {
	mut opaque := Sampler{}
	assert opaque_strategy().sample(mut opaque) == Hsla{0.25, 0.5, 0.75, 1}
	assert opaque.n == 3
	mut arbitrary := Sampler{}
	assert arbitrary_with().sample(mut arbitrary) == Hsla{0.25, 0.5, 0.75, 1}
	assert arbitrary.n == 4
}
