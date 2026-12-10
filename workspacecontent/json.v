// SPDX-License-Identifier: GPL-3.0-or-later
module workspacecontent

import json2
import strconv
import math

pub enum ParseStatus {
	success
	unchanged
	failed
}

pub struct ParseResult[T] implements Owned {
	payload ?T
pub:
	status ParseStatus
	issues []string
}

// Keep the optional owner private: reading a parsed result must either borrow
// it to clone the value, or consume the complete result through into_value.
pub fn (result &ParseResult[T]) has_value[T]() bool { return result.payload != none }

pub fn (result &ParseResult[T]) clone_value[T]() ?T {
	if value := result.payload { return value.clone() }
	return none
}

pub fn (result ParseResult[T]) into_value[T]() ?T {
	issues := result.issues
	value := result.payload
	drop_owned(issues)
	return value
}

struct ParseContext implements Owned {
mut:
	recover bool
	issues  []string
}

fn json_validate(source &string) ! {
	// Reject invalid string tokens before the external decoder allocates them.
	_ = json_root_span(source)!
	value := json2.decode[json2.Any](*source, strict: true)!
	drop_owned(value)
}

fn unit_variant(source &string) !string {
	json_validate(source)!
	root := json_root_span(source)!
	if (*source)[root.start] == `"` { return json2.decode[string](*source, strict: true)! }
	members := json_members(source, root)!
	if members.len != 1 { return error('expected one enum variant') }
	if (*source)[members[0].value.start..members[0].value.end] != 'null' {
		return error('unit variant payload must be null')
	}
	return members[0].name.clone()
}

fn unsigned_json(source &string) !u64 {
	if source.len == 0 { return error('expected unsigned integer') }
	for byte in source.bytes() {
		if byte < `0` || byte > `9` { return error('expected unsigned integer') }
	}
	return strconv.parse_uint(*source, 10, 64)!
}

fn bool_json(source &string) !bool {
	if *source == 'true' { return true }
	if *source == 'false' { return false }
	return error('expected boolean')
}

fn float_json(source &string) !f32 {
	if source.len == 0 || ((*source)[0] !in [`-`, `0`, `1`, `2`, `3`, `4`, `5`, `6`, `7`, `8`,
		`9`]) {
		return error('expected number')
	}
	return f32(strconv.atof64(*source)!)
}

fn rounded_float_json(value f32) string {
	if math.is_nan(f64(value)) || math.is_inf(f64(value), 0) { return 'null' }
	rounded := f32(math.round(f64(value * f32(100)))) / f32(100)
	if math.is_inf(f64(rounded), 0) { return 'null' }
	formatted := '${rounded:.2f}'
	clean := formatted.f64()
	return clean.strlong()
}

fn dock_positions_json(values &[]DockPosition) string {
	mut parts := []string{}
	for value in values { parts << value.to_json() }
	return '[' + parts.join(',') + ']'
}

fn dock_positions_from_json(source &string) ![]DockPosition {
	mut values := []DockPosition{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		raw := &(*source)[span.start..span.end]
		values << dock_position_from_json(raw)!
	}
	return values
}

fn aliases_json(values &map[string]CommandAliasTarget) string {
	mut parts := []string{}
	for key, value in values { parts << json2.encode(key) + ':' + json2.encode(value.value) }
	return '{' + parts.join(',') + '}'
}

// Populate through an exclusive borrow before returning the owning map. Keeping
// decoding separate avoids reusing a moved loop accumulator during ownership
// return inference in upstream V, without cloning or weakening ownership.
fn aliases_from_json(source &string) !map[string]CommandAliasTarget {
	mut values := map[string]CommandAliasTarget{}
	decode_aliases_into(source, mut values)!
	return values
}

fn decode_aliases_into(source &string, mut values map[string]CommandAliasTarget) ! {
	for member in json_members(source, json_root_span(source)!)! {
		raw := (*source)[member.value.start..member.value.end]
		values[member.name.clone()] = new_command_alias(json2.decode[string](raw, strict: true)!)
	}
}

pub fn (value AutosaveSetting) to_json() string {
	return match value.kind {
		.off { '"off"' }
		.on_focus_change { '"on_focus_change"' }
		.on_window_change { '"on_window_change"' }
		.after_delay { '{"after_delay":{"milliseconds":' + u64(value.milliseconds).str() + '}}' }
	}
}

pub fn autosave_setting_from_json(source &string) !AutosaveSetting {
	json_validate(source)!
	root := json_root_span(source)!
	if (*source)[root.start] == `{` {
		members := json_members(source, root)!
		if members.len != 1 { return error('expected one autosave variant') }
		if members[0].name == 'after_delay' {
			raw := &(*source)[members[0].value.start..members[0].value.end]
			fields := ['milliseconds']
			normalized := json_struct_text(raw, &fields)!
			properties := json_members(&normalized, json_root_span(&normalized)!)!
			reject_known_duplicates(&properties, &fields)!
			for property in &properties {
				if property.name == 'milliseconds' {
					text := &normalized[property.value.start..property.value.end]
					return AutosaveSetting{ kind: .after_delay, milliseconds: DelayMs(unsigned_json(text)!) }
				}
			}
			return error('missing milliseconds')
		}
	}
	name := unit_variant(source)!
	return match name {
		'off' { AutosaveSetting{ kind: .off } }
		'on_focus_change' { AutosaveSetting{ kind: .on_focus_change } }
		'on_window_change' { AutosaveSetting{ kind: .on_window_change } }
		else { return error('unknown autosave variant') }
	}
}

pub fn (value ProjectPanelTitleTooltipDelay) to_json() string {
	return match value.kind {
		.default_ { '"default"' }
		.disabled { '"disabled"' }
		.custom { '{"custom":' + u64(value.milliseconds).str() + '}' }
	}
}

pub fn project_panel_title_tooltip_delay_from_json(source &string) !ProjectPanelTitleTooltipDelay {
	json_validate(source)!
	root := json_root_span(source)!
	if (*source)[root.start] == `{` {
		members := json_members(source, root)!
		if members.len != 1 { return error('expected one tooltip delay variant') }
		if members[0].name == 'custom' {
			raw := &(*source)[members[0].value.start..members[0].value.end]
			return ProjectPanelTitleTooltipDelay{ kind: .custom, milliseconds: DelayMs(unsigned_json(raw)!) }
		}
	}
	name := unit_variant(source)!
	return match name {
		'default' { ProjectPanelTitleTooltipDelay{} }
		'disabled' { ProjectPanelTitleTooltipDelay{ kind: .disabled } }
		else { return error('unknown tooltip delay variant') }
	}
}

// The sibling parser accepts comments and trailing commas. Preserve source bytes
// inside strings, and remove only comments/commas outside JSON strings.
fn lenient_json(source &string) !string {
	mut out := []u8{}
	mut index := 0
	mut quoted := false
	for index < source.len {
		byte := (*source)[index]
		if quoted {
			out << byte
			index++
			if byte == `\\` && index < source.len {
				out << (*source)[index]
				index++
			} else if byte == `"` {
				quoted = false
			}
			continue
		}
		if byte == `"` {
			quoted = true
			out << byte
			index++
			continue
		}
		if byte == `/` && index + 1 < source.len {
			if (*source)[index + 1] == `/` {
				index += 2
				for index < source.len && (*source)[index] != `\n` { index++ }
				out << ` `
				continue
			}
			if (*source)[index + 1] == `*` {
				index += 2
				for index + 1 < source.len && !((*source)[index] == `*` && (*source)[index + 1] == `/`) {
					index++
				}
				if index + 1 >= source.len { return error('unterminated JSON comment') }
				index += 2
				out << ` `
				continue
			}
		}
		out << byte
		index++
	}
	clean := out.bytestr()
	mut result := []u8{}
	index = 0
	quoted = false
	for index < clean.len {
		byte := clean[index]
		if quoted {
			result << byte
			index++
			if byte == `\\` && index < clean.len {
				result << clean[index]
				index++
			} else if byte == `"` {
				quoted = false
			}
			continue
		}
		if byte == `"` { quoted = true }
		if byte == `,` {
			next := json_skip_space(&clean, index + 1)
			if next < clean.len && clean[next] in [`}`, `]`] {
				index++
				continue
			}
		}
		result << byte
		index++
	}
	return result.bytestr()
}

fn pixel_setting_from_json(source &string) !PixelSetting {
	return PixelSetting{ value: float_json(source)! }
}

fn inactive_opacity_from_json(source &string) !InactiveOpacity {
	return InactiveOpacity{ value: float_json(source)! }
}

fn centered_padding_settings_from_json(source &string) !CenteredPaddingSettings {
	return CenteredPaddingSettings{ value: float_json(source)! }
}

fn nonzero_usize_from_json(source &string) !NonZeroUsize {
	return nonzero_usize(unsigned_json(source)!)
}
