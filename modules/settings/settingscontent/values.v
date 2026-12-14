// SPDX-License-Identifier: GPL-3.0-or-later
module settingscontent

import json2
import math
import strconv
import modules.settings.themecontent

pub struct PixelSetting implements Copy {
pub:
	value f32
}

pub fn pixel_setting(value f32) PixelSetting { return PixelSetting{ value: value } }

pub fn (value PixelSetting) str() string {
	rounded := f32(math.round(f64(f32(value.value * 100.0)))) / f32(100.0)
	if math.is_nan(rounded) { return 'NaN' }
	if math.is_inf(rounded, 1) { return 'inf' }
	if math.is_inf(rounded, -1) { return '-inf' }
	text := rounded.str()
	if text.contains('e') { return expand_exponent(&text) }
	return if text.ends_with('.0') { text[..text.len - 2] } else { text }
}

fn expand_exponent(text &string) string {
	parts := text.split('e')
	negative := parts[0].starts_with('-')
	mantissa := parts[0].trim_string_left('-')
	digits := mantissa.replace('.', '')
	dot := mantissa.index('.') or { mantissa.len }
	point := dot + parts[1].int()
	sign := if negative { '-' } else { '' }
	if point <= 0 { return sign + '0.' + '0'.repeat(-point) + digits }
	if point >= digits.len { return sign + digits + '0'.repeat(point - digits.len) }
	return sign + digits[..point] + '.' + digits[point..]
}

pub fn (value PixelSetting) to_json() string {
	return themecontent.font_size(value.value).to_json()
}

pub fn (mut value PixelSetting) merge_from(other &PixelSetting) { value = *other }

pub fn (value PixelSetting) < (other PixelSetting) bool {
	return value.value < other.value
}

pub fn parse_pixel_setting(source &string) !PixelSetting {
	if source.len != source.trim_space().len { return error('invalid float literal') }
	return pixel_setting(f32(strconv.atof64(*source, allow_extra_chars: false)!))
}

pub fn pixel_setting_from_json(source &string) !PixelSetting {
	return pixel_setting(themecontent.font_size_from_json(source)!.value)
}

pub enum ParseStatusKind {
	success
	unchanged
	failed
}

pub struct ParseStatus implements IClone {
pub:
	kind  ParseStatusKind
	error string
}

pub struct Parsed[T] implements Owned {
pub:
	status ParseStatus
mut:
	payload []T
}

pub fn (result &Parsed[T]) has_value[T]() bool { return result.payload.len > 0 }

pub fn (result &Parsed[T]) clone_value[T]() ?T {
	if result.payload.len == 0 { return none }
	mut copy := result.payload.clone()
	return copy.pop()
}

pub fn (mut result Parsed[T]) take_value[T]() ?T {
	if result.payload.len == 0 { return none }
	return result.payload.pop()
}

pub struct FeatureFlagsMap implements IClone, Drop {
pub mut:
	values map[string]string
}

pub fn feature_flags_map(values map[string]string) FeatureFlagsMap {
	return FeatureFlagsMap{ values: values }
}

pub fn feature_flags_schema_name() string { return 'FeatureFlagsMap' }

pub fn feature_flags_json_schema() string {
	return '{"type":"object","additionalProperties":{"type":"string"}}'
}

pub fn (value &'a FeatureFlagsMap) deref['a]() &'a map[string]string { return &value.values }

pub fn (mut value FeatureFlagsMap) deref_mut() &map[string]string { return &value.values }

pub fn (mut value FeatureFlagsMap) merge_from(other &FeatureFlagsMap) {
	for key, text in &other.values { value.values[key.clone()] = text.clone() }
}

pub fn (value &FeatureFlagsMap) to_json() string { return string_map_to_json(&value.values, false) }

pub fn feature_flags_map_from_json(source &string) !FeatureFlagsMap {
	return feature_flags_map(string_map_from_json(source)!)
}

@[markused]
pub fn (mut value FeatureFlagsMap) drop() { value.values = map[string]string{} }

pub struct AudioInputDeviceName implements IClone, Drop {
mut:
	value ?string
}

pub struct AudioOutputDeviceName implements IClone, Drop {
mut:
	value ?string
}

pub fn audio_input_device_name(value ?string) AudioInputDeviceName {
	return AudioInputDeviceName{ value: value }
}

pub fn audio_output_device_name(value ?string) AudioOutputDeviceName {
	return AudioOutputDeviceName{ value: value }
}

pub fn (value &'a AudioInputDeviceName) as_ref['a]() ?&'a string { return &value.value? }

pub fn (value &'a AudioOutputDeviceName) as_ref['a]() ?&'a string { return &value.value? }

pub fn (value &AudioInputDeviceName) to_json() string {
	if text := value.value { return json2.encode(text) }
	return 'null'
}

pub fn (value &AudioOutputDeviceName) to_json() string {
	if text := value.value { return json2.encode(text) }
	return 'null'
}

pub fn audio_input_device_name_from_json(source &string) !AudioInputDeviceName {
	return audio_input_device_name(if *source == 'null' {
		none
	} else {
		?string(json2.decode[string](*source, strict: true)!)
	})
}

pub fn audio_output_device_name_from_json(source &string) !AudioOutputDeviceName {
	return audio_output_device_name(if *source == 'null' {
		none
	} else {
		?string(json2.decode[string](*source, strict: true)!)
	})
}

pub fn (mut value AudioInputDeviceName) merge_from(other &AudioInputDeviceName) {
	if text := other.value { value.value = text.clone() }
}

pub fn (mut value AudioOutputDeviceName) merge_from(other &AudioOutputDeviceName) {
	if text := other.value { value.value = text.clone() }
}

@[markused]
pub fn (mut value AudioInputDeviceName) drop() { value.value = none }

@[markused]
pub fn (mut value AudioOutputDeviceName) drop() { value.value = none }

pub fn default_telemetry_settings_content() TelemetrySettingsContent {
	return TelemetrySettingsContent{ diagnostics: true, metrics: true, anthropic_retention: false }
}

pub fn (value ModalWidthContent) to_pixels(base_width f32, window_width f32) f32 {
	return match value {
		.small { base_width }
		.full { window_width }
		.x_large { f32(math.max(f64(window_width - 512.0), f64(base_width))) }
		.large { f32(math.max(f64(window_width - 768.0), f64(base_width))) }
		.medium { f32(math.max(f64(window_width - 1024.0), f64(base_width))) }
	}
}

pub struct SaturatingBool implements Copy {
pub:
	value bool
}

pub fn saturating_bool(value bool) SaturatingBool { return SaturatingBool{ value: value } }

pub fn (value SaturatingBool) into_bool() bool { return value.value }

pub fn (value SaturatingBool) to_json() string { return value.value.str() }

pub fn saturating_bool_from_json(source &string) !SaturatingBool {
	return saturating_bool(bool_from_json(source)!)
}

pub fn (mut value SaturatingBool) merge_from(other &SaturatingBool) {
	value = SaturatingBool{ value: value.value || other.value }
}

pub struct DelayMs implements Copy {
pub:
	value u64
}

pub fn delay_ms(value u64) DelayMs { return DelayMs{ value: value } }

pub fn (value DelayMs) str() string { return '${value.value}ms' }

pub fn (value DelayMs) < (other DelayMs) bool {
	return value.value < other.value
}

pub fn (value DelayMs) to_json() string { return value.value.str() }

pub fn (mut value DelayMs) merge_from(other &DelayMs) { value = *other }

pub fn delay_ms_from_str(source &string) !DelayMs {
	text := source.trim_space().trim_string_right('ms')
	number := parse_rust_u64(&text) or { return error('failed to parse delay duration: ${*source}') }
	return delay_ms(number)
}

pub fn delay_ms_from_json(source &string) !DelayMs { return delay_ms(u64_from_json(source)!) }
