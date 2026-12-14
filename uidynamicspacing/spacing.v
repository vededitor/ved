// Zed crates/ui_macros/src/dynamic_spacing.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1188.
module uidynamicspacing

import strconv

// The input for the derive macro is a list of values.
//
// When a single value is provided, the standard spacing formula is
// used to derive the spacing values.
// When a tuple of three values is provided, the values are used as
// the spacing values directly.
pub struct SpacingTuple { pub: compact u32; base u32; comfortable u32 }
pub type DynamicSpacingValue = u32 | SpacingTuple
pub struct DynamicSpacingInput { pub: values []DynamicSpacingValue }
pub enum UiDensity { compact default_density comfortable }

// A dynamic spacing system that adjusts spacing based on UiDensity.
//
// The number following "Base" refers to the base pixel size
// at the default rem size and spacing settings.
//
// When possible, DynamicSpacing should be used over manual
// or built-in spacing values in places dynamic spacing is needed.
pub struct DynamicSpacing {
pub:
	base u32
	compact f32
	comfortable f32
}
pub fn (spacing DynamicSpacing) variant_name() string { return 'Base${spacing.base:02}' }
pub fn (spacing DynamicSpacing) documentation() string {
	return '`${spacing.compact:g}px`|`${spacing.base}px`|`${spacing.comfortable:g}px (@16px/rem)` - Scales with the user\'s rem size.'
}
// Returns the spacing ratio, should only be used internally.
fn (spacing DynamicSpacing) spacing_ratio(density UiDensity) f32 {
	return match density {
		.compact { spacing.compact / 16.0 }
		.default_density { f32(spacing.base) / 16.0 }
		.comfortable { spacing.comfortable / 16.0 }
	}
}
// Returns the spacing value in rems.
pub fn (spacing DynamicSpacing) rems(density UiDensity) f32 { return spacing.spacing_ratio(density) }
// Returns the spacing value in pixels.
pub fn (spacing DynamicSpacing) px(density UiDensity, ui_font_size f32) f32 {
	return ui_font_size * spacing.spacing_ratio(density)
}
// Derives the spacing method for the DynamicSpacing enum.
// V UI consumes runtime value descriptors instead of a Rust procedural macro.
pub fn derive_spacing(input DynamicSpacingInput) []DynamicSpacing {
	mut out := []DynamicSpacing{cap: input.values.len}
	for value in input.values {
		match value {
			u32 {
				n := value
				out << DynamicSpacing{base: n, compact: if n > 4 { f32(n - 4) } else { f32(0) }, comfortable: f32(n) + 4}
			}
			SpacingTuple { out << DynamicSpacing{base: value.base, compact: f32(value.compact), comfortable: f32(value.comfortable)} }
		}
	}
	return out
}
fn parse_integer(text &string, index int) !(u32, int) {
	mut start := index
	for start < text.len && (*text)[start] in [u8(32), 9, 10, 13] { start++ }
	mut end := start
	for end < text.len && (*text)[end] >= 48 && (*text)[end] <= 57 { end++ }
	if start == end { return error('expected integer') }
	value := strconv.parse_uint((*text)[start..end].clone(), 10, 32)!
	return u32(value), end
}
fn skip_space(text &string, index int) int {
	mut i := index
	for i < text.len && (*text)[i] in [u8(32), 9, 10, 13] { i++ }
	return i
}
fn expect(text &string, index int, token u8) !int {
	i := skip_space(text, index)
	if i >= text.len || (*text)[i] != token { return error('expected delimiter') }
	return i + 1
}
pub fn parse_input(text &string) !DynamicSpacingInput {
	mut values := []DynamicSpacingValue{}
	mut i := skip_space(text, 0)
	for i < text.len {
		if (*text)[i] == 40 {
			i++
			a, next_a := parse_integer(text, i)!
			i = next_a
			i = expect(text, i, 44)!
			b, next_b := parse_integer(text, i)!
			i = next_b
			i = expect(text, i, 44)!
			c, next_c := parse_integer(text, i)!
			i = next_c
			i = expect(text, i, 41)!
			values << DynamicSpacingValue(SpacingTuple{compact: a, base: b, comfortable: c})
		} else {
			n, next_n := parse_integer(text, i)!
			i = next_n
			values << DynamicSpacingValue(n)
		}
		i = skip_space(text, i)
		if i < text.len { i = skip_space(text, expect(text, i, 44)!) }
	}
	return DynamicSpacingInput{values: values}
}
