module themecontent

import json2

struct ParseContext {
mut:
	recover bool
	issues  []string
}

pub struct ParseResult[T] {
pub:
	value  T
	issues []string
}

fn raw_fields(source &string, members &[]JsonMember) map[string]JsonSpan {
	mut result := map[string]JsonSpan{}
	for member in members { result[member.name.clone()] = member.value }
	return result
}

pub struct AccentContent implements IClone {
pub mut:
	value ?ThemeColor
}

pub fn accent_content_from_json(source &string) !AccentContent {
	return if source.trim_space() == 'null' {
		AccentContent{}
	} else {
		AccentContent{ value: theme_color_from_json(source)! }
	}
}

pub fn (value &AccentContent) to_json() string {
	if color := value.value { return color.to_json() }
	return 'null'
}

pub fn (mut value AccentContent) merge_from(other &AccentContent) {
	if color := other.value { value.value = color.clone() }
}

pub struct SyntaxEntry implements IClone {
pub mut:
	name  string
	style HighlightStyleContent
}

pub struct SyntaxStyles implements IClone {
pub mut:
	entries []SyntaxEntry
}

pub fn (mut value SyntaxStyles) set(name string, style HighlightStyleContent) {
	for index in 0 .. value.entries.len {
		if value.entries[index].name == name {
			value.entries[index] = SyntaxEntry{ name: name, style: style }
			return
		}
	}
	value.entries << SyntaxEntry{ name: name, style: style }
}

pub fn syntax_styles_from_json(source &string) !SyntaxStyles {
	mut result := SyntaxStyles{}
	for member in json_members(source, json_root_span(source)!)! {
		result.set(member.name.clone(), highlight_style_content_from_json(&(*source)[member.value.start..member.value.end])!)
	}
	return result
}

pub fn (value &SyntaxStyles) to_json() string {
	mut fields := []string{}
	for entry in value.entries { fields << json2.encode(entry.name) + ':' + entry.style.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn (mut value SyntaxStyles) merge_from(other &SyntaxStyles) {
	for incoming in other.entries {
		mut found := false
		for index in 0 .. value.entries.len {
			if value.entries[index].name == incoming.name {
				value.entries[index].style.merge_from(&incoming.style)
				found = true
				break
			}
		}
		if !found { value.entries << incoming.clone() }
	}
}

pub fn (value &HighlightStyleContent) is_empty() bool {
	return value.color == none && value.background_color == none && value.font_style == none && value.font_weight == none
}

fn font_family_array_from_json(source &string) ![]FontFamilyName {
	mut values := []FontFamilyName{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		values << font_family_name_from_json(&(*source)[span.start..span.end])!
	}
	return values
}

fn font_family_array_to_json(values &[]FontFamilyName) string {
	mut result := []string{}
	for value in values { result << value.to_json() }
	return '[' + result.join(',') + ']'
}

fn accents_from_json(source &string) ![]AccentContent {
	mut values := []AccentContent{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		values << accent_content_from_json(&(*source)[span.start..span.end])!
	}
	return values
}

fn accents_to_json(values &[]AccentContent) string {
	mut result := []string{}
	for value in values { result << value.to_json() }
	return '[' + result.join(',') + ']'
}

fn players_from_json(source &string) ![]PlayerColorContent {
	mut values := []PlayerColorContent{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		values << player_color_content_from_json(&(*source)[span.start..span.end])!
	}
	return values
}

fn players_to_json(values &[]PlayerColorContent) string {
	mut result := []string{}
	for value in values { result << value.to_json() }
	return '[' + result.join(',') + ']'
}

fn theme_style_map_from_json(source &string) !map[string]ThemeStyleContent {
	mut result := map[string]ThemeStyleContent{}
	for member in json_members(source, json_root_span(source)!)! {
		result[member.name.clone()] = theme_style_content_from_json(&(*source)[member.value.start..member.value.end])!
	}
	return result
}

fn theme_style_map_to_json(values &map[string]ThemeStyleContent) string {
	mut fields := []string{}
	for key, value in values { fields << json2.encode(key) + ':' + value.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn theme_appearance_mode_from_json(source &string) !ThemeAppearanceMode {
	name := json2.decode[string](*source, strict: true)!
	return match name {
		'light' { .light }
		'dark' { .dark }
		'system' { .system }
		else { return error('unknown theme appearance mode') }
	}
}

pub fn (value ThemeAppearanceMode) to_json() string { return json2.encode(value.str()) }

pub fn ui_density_from_json(source &string) !UiDensity {
	name := json2.decode[string](*source, strict: true)!
	return match name {
		'compact' { .compact }
		'default' { .default_ }
		'comfortable' { .comfortable }
		else { return error('unknown UI density') }
	}
}

pub fn (value UiDensity) to_json() string {
	return json2.encode(if value == .default_ { 'default' } else { value.str() })
}

pub fn window_background_content_from_json(source &string) !WindowBackgroundContent {
	name := json2.decode[string](*source, strict: true)!
	return match name {
		'opaque' { .opaque }
		'transparent' { .transparent }
		'blurred' { .blurred }
		'mica_backdrop' { .mica_backdrop }
		'mica_alt_backdrop' { .mica_alt_backdrop }
		else { return error('unknown background appearance') }
	}
}

pub fn (value WindowBackgroundContent) to_json() string { return json2.encode(value.str()) }

pub fn font_style_content_from_json(source &string) !FontStyleContent {
	name := json2.decode[string](*source, strict: true)!
	return match name {
		'normal' { .normal }
		'italic' { .italic }
		'oblique' { .oblique }
		else { return error('unknown font style') }
	}
}

pub fn (value FontStyleContent) to_json() string { return json2.encode(value.str()) }
