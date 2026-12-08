// SPDX-License-Identifier: GPL-3.0-or-later
module editorsettingscontent

import json2
import math
import strconv

pub fn (value RelativeLineNumbers) is_enabled() bool {
	return value == .enabled || value == .wrapped
}

pub fn (value RelativeLineNumbers) is_wrapped() bool {
	return value == .wrapped
}

pub fn (value CodeLens) enabled() bool { return value != .off }

pub fn (value CodeLens) inline() bool { return value == .on }

pub fn (value CodeLens) show_in_menu() bool { return value == .menu }

// These transparent numeric wrappers retain Rust's Copy contract. The documented
// ranges inform schemas and UI; From<f32> does not clamp or validate its input.
pub struct MinimumContrast implements Copy {
pub:
	value f32
}

pub fn minimum_contrast(value f32) MinimumContrast { return MinimumContrast{value} }

pub fn (value MinimumContrast) str() string { return '${value.value:.1f}' }

pub fn (value MinimumContrast) to_json() string { return two_decimal_json(value.value) }

pub fn (value MinimumContrast) < (other MinimumContrast) bool {
	return value.value < other.value
}

pub fn (mut value MinimumContrast) merge_from(other &MinimumContrast) { value = *other }

pub fn minimum_contrast_from_json(source &string) !MinimumContrast {
	return minimum_contrast(f32_json(source)!)
}

pub fn parse_minimum_contrast(source &string) !MinimumContrast {
	return minimum_contrast(float_from_str(source)!)
}

pub struct InactiveOpacity implements Copy {
pub:
	value f32
}

pub fn inactive_opacity(value f32) InactiveOpacity { return InactiveOpacity{value} }

pub fn (value InactiveOpacity) str() string { return '${value.value:.1f}' }

pub fn (value InactiveOpacity) to_json() string { return two_decimal_json(value.value) }

pub fn (value InactiveOpacity) < (other InactiveOpacity) bool {
	return value.value < other.value
}

pub fn (mut value InactiveOpacity) merge_from(other &InactiveOpacity) { value = *other }

pub fn inactive_opacity_from_json(source &string) !InactiveOpacity {
	return inactive_opacity(f32_json(source)!)
}

pub fn parse_inactive_opacity(source &string) !InactiveOpacity {
	return inactive_opacity(float_from_str(source)!)
}

pub const min_padding = f32(0.0)
// This is an f64 so serde_json can give a type hint without random numbers in the back
pub const default_padding = f64(0.2)
pub const max_padding = f32(0.4)

pub struct CenteredPaddingSettings implements Copy {
pub:
	value f32 = f32(default_padding)
}

pub fn centered_padding_settings(value f32) CenteredPaddingSettings {
	return CenteredPaddingSettings{value}
}

pub fn default_centered_padding_settings() CenteredPaddingSettings {
	return centered_padding_settings(f32(default_padding))
}

pub fn (value CenteredPaddingSettings) str() string { return '${value.value:.2f}' }

pub fn (value CenteredPaddingSettings) to_json() string { return two_decimal_json(value.value) }

pub fn (value CenteredPaddingSettings) < (other CenteredPaddingSettings) bool {
	return value.value < other.value
}

pub fn (mut value CenteredPaddingSettings) merge_from(other &CenteredPaddingSettings) {
	value = *other
}

pub fn centered_padding_settings_from_json(source &string) !CenteredPaddingSettings {
	return centered_padding_settings(f32_json(source)!)
}

pub fn parse_centered_padding_settings(source &string) !CenteredPaddingSettings {
	return centered_padding_settings(float_from_str(source)!)
}

pub fn centered_padding_schema_name() string { return 'CenteredPaddingSettings' }

pub fn centered_padding_json_schema() string {
	return '{"type":"number","minimum":0.0,"maximum":0.4,"default":0.2,"description":"Centered layout related setting (left/right)."}'
}

pub enum GitGutterWidthKind {
	default_
	custom
}

pub struct GitGutterWidth implements Copy {
pub:
	kind   GitGutterWidthKind
	pixels f32
}

pub fn default_git_gutter_width() GitGutterWidth { return GitGutterWidth{} }

pub fn custom_git_gutter_width(pixels f32) GitGutterWidth {
	return GitGutterWidth{ kind: .custom, pixels: pixels }
}

pub fn git_gutter_width_variants() []GitGutterWidthKind { return [.default_, .custom] }

pub fn git_gutter_width_variant_names() []string { return ['Default', 'Custom'] }

pub fn git_gutter_width_from_repr(value int) ?GitGutterWidthKind {
	return match value {
		0 { .default_ }
		1 { .custom }
		else { none }
	}
}

pub fn (mut value GitGutterWidth) merge_from(other &GitGutterWidth) { value = *other }

pub fn (value GitGutterWidth) to_json() string {
	if value.kind == .default_ { return '"default"' }
	return '{"custom":' + two_decimal_json(value.pixels) + '}'
}

pub fn git_gutter_width_from_json(source &string) !GitGutterWidth {
	root := json_root_span(source)!
	if (*source)[root.start] == `"` {
		if unit_variant(source)! == 'default' { return default_git_gutter_width() }
		return error('unknown GitGutterWidth variant')
	}
	members := json_members(source, root)!
	if members.len != 1 { return error('expected one GitGutterWidth variant') }
	member := &members[0]
	value := &(*source)[member.value.start..member.value.end]
	if member.name == 'default' && *value == 'null' { return default_git_gutter_width() }
	if member.name != 'custom' { return error('unknown GitGutterWidth variant') }
	return custom_git_gutter_width(f32_json(value)!)
}

// strum::Display uses the Rust variant spelling, while serde uses snake_case.
pub fn (value DiffViewStyle) display() string {
	return if value == .split { 'Split' } else { 'Unified' }
}

fn float_from_str(source &string) !f32 {
	if source.len == 0 || source.trim_space().len != source.len {
		return error('invalid float literal')
	}
	return f32(strconv.atof64(*source, allow_extra_chars: false)!)
}

fn f32_json(source &string) !f32 {
	json_validate(source)!
	if *source in ['null', 'true', 'false'] || source.starts_with('"') || source.starts_with('{') || source.starts_with('[') {
		return error('expected floating point number')
	}
	return f32(strconv.atof64(*source, allow_extra_chars: false)!)
}

fn float_json(value f32) string {
	if math.is_nan(value) || math.is_inf(value, 0) { return 'null' }
	return json2.encode(value)
}

// Match the sibling serde helper: round in f32, format to two places, then
// serialize an f64 so intermediate f32 digits do not leak into settings JSON.
fn two_decimal_json(value f32) string {
	if math.is_nan(value) || math.is_inf(value, 0) { return 'null' }
	rounded := f32(math.round(f64(f32(value * f32(100.0))))) / f32(100.0)
	text := '${rounded:.2f}'
	return json2.encode(strconv.atof64(text) or { f64(rounded) })
}
