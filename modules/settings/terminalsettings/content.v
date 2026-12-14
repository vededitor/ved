module terminalsettings

import json2

// Equivalent expansion of serde flattening and field-by-field fallible options.
pub struct DecodedTerminalSettings {
pub:
	settings TerminalSettingsContent
	issues   []string
}

pub fn project_from_json(source &string) !ProjectTerminalSettingsContent {
	fields := json_object(source)!
	mut result := ProjectTerminalSettingsContent{}
	if raw := field_json(&fields, 'shell') { result.shell = shell_from_json(&raw)! }
	if raw := field_json(&fields, 'working_directory') {
		result.working_directory = working_directory_from_json(&raw)!
	}
	if raw := field_json(&fields, 'env') { result.env = decode_value[map[string]string](&raw)! }
	if raw := field_json(&fields, 'detect_venv') { result.detect_venv = venv_from_json(&raw)! }
	if raw := field_json(&fields, 'path_hyperlink_regexes') {
		result.path_hyperlink_regexes = regexes_from_json(&raw)!
	}
	if raw := field_json(&fields, 'path_hyperlink_timeout_ms') {
		result.path_hyperlink_timeout_ms = decode_value[u64](&raw)!
	}
	return result
}

pub fn terminal_from_json(source &string) !DecodedTerminalSettings {
	fields := json_object(source)!
	mut result := TerminalSettingsContent{ project: project_from_json(source)! }
	mut issues := []string{}
	if raw := field_json(&fields, 'font_size') {
		if value := decode_value[f32](&raw) {
			result.font_size = value
		} else {
			issues << 'font_size: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'font_family') {
		if value := decode_value[string](&raw) {
			result.font_family = value
		} else {
			issues << 'font_family: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'font_fallbacks') {
		if value := decode_value[[]string](&raw) {
			result.font_fallbacks = value
		} else {
			issues << 'font_fallbacks: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'line_height') {
		if value := line_height_from_json(&raw) {
			result.line_height = value
		} else {
			issues << 'line_height: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'font_features') {
		if value := decode_value[map[string]FontFeature](&raw) {
			result.font_features = value
		} else {
			issues << 'font_features: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'font_weight') {
		if value := decode_value[f32](&raw) {
			result.font_weight = value
		} else {
			issues << 'font_weight: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'cursor_shape') {
		if value := decode_value[CursorShapeContent](&raw) {
			result.cursor_shape = value
		} else {
			issues << 'cursor_shape: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'blinking') {
		if value := decode_value[TerminalBlink](&raw) {
			result.blinking = value
		} else {
			issues << 'blinking: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'alternate_scroll') {
		if value := decode_value[AlternateScroll](&raw) {
			result.alternate_scroll = value
		} else {
			issues << 'alternate_scroll: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'option_as_meta') {
		if value := decode_value[bool](&raw) {
			result.option_as_meta = value
		} else {
			issues << 'option_as_meta: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'copy_on_select') {
		if value := decode_value[bool](&raw) {
			result.copy_on_select = value
		} else {
			issues << 'copy_on_select: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'keep_selection_on_copy') {
		if value := decode_value[bool](&raw) {
			result.keep_selection_on_copy = value
		} else {
			issues << 'keep_selection_on_copy: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'open_links_in_mouse_mode') {
		if value := decode_value[bool](&raw) {
			result.open_links_in_mouse_mode = value
		} else {
			issues << 'open_links_in_mouse_mode: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'button') {
		if value := decode_value[bool](&raw) {
			result.button = value
		} else {
			issues << 'button: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'dock') {
		if value := decode_value[TerminalDockPosition](&raw) {
			result.dock = value
		} else {
			issues << 'dock: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'starts_open') {
		if value := decode_value[bool](&raw) {
			result.starts_open = value
		} else {
			issues << 'starts_open: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'flexible') {
		if value := decode_value[bool](&raw) {
			result.flexible = value
		} else {
			issues << 'flexible: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'default_width') {
		if value := decode_value[f32](&raw) {
			result.default_width = value
		} else {
			issues << 'default_width: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'default_height') {
		if value := decode_value[f32](&raw) {
			result.default_height = value
		} else {
			issues << 'default_height: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'max_scroll_history_lines') {
		if value := decode_value[u64](&raw) {
			result.max_scroll_history_lines = value
		} else {
			issues << 'max_scroll_history_lines: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'scroll_multiplier') {
		if value := decode_value[f32](&raw) {
			result.scroll_multiplier = value
		} else {
			issues << 'scroll_multiplier: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'toolbar') {
		if value := toolbar_from_json(&raw, mut issues) {
			result.toolbar = value
		} else {
			issues << 'toolbar: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'scrollbar') {
		if value := scrollbar_from_json(&raw, mut issues) {
			result.scrollbar = value
		} else {
			issues << 'scrollbar: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'minimum_contrast') {
		if value := decode_value[f32](&raw) {
			result.minimum_contrast = value
		} else {
			issues << 'minimum_contrast: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'show_count_badge') {
		if value := decode_value[bool](&raw) {
			result.show_count_badge = value
		} else {
			issues << 'show_count_badge: ' + err.msg()
		}
	}
	if raw := field_json(&fields, 'bell') {
		if value := decode_value[TerminalBell](&raw) {
			result.bell = value
		} else {
			issues << 'bell: ' + err.msg()
		}
	}
	return DecodedTerminalSettings{ settings: result, issues: issues }
}

pub fn (settings &ProjectTerminalSettingsContent) to_json() string {
	mut members := []string{}
	if value := settings.shell {
		members << '"shell":' + value.to_json()
	} else {
		members << '"shell":null'
	}
	if value := settings.working_directory {
		members << '"working_directory":' + value.to_json()
	} else {
		members << '"working_directory":null'
	}
	if value := settings.env {
		members << '"env":' + json2.encode(value)
	} else {
		members << '"env":null'
	}
	if value := settings.detect_venv {
		members << '"detect_venv":' + value.to_json()
	} else {
		members << '"detect_venv":null'
	}
	if value := settings.path_hyperlink_regexes {
		members << '"path_hyperlink_regexes":' + value.to_json()
	} else {
		members << '"path_hyperlink_regexes":null'
	}
	if value := settings.path_hyperlink_timeout_ms {
		members << '"path_hyperlink_timeout_ms":' + json2.encode(value)
	} else {
		members << '"path_hyperlink_timeout_ms":null'
	}
	return '{' + members.join(',') + '}'
}

pub fn (settings &TerminalSettingsContent) to_json() string {
	mut members := []string{}
	project := settings.project.to_json()
	if project.len > 2 { members << project[1..project.len - 1] }
	if value := settings.font_size {
		members << '"font_size":' + two_decimal(value)
	} else {
		members << '"font_size":null'
	}
	if value := settings.font_family {
		members << '"font_family":' + json2.encode(value)
	} else {
		members << '"font_family":null'
	}
	if value := settings.font_fallbacks {
		members << '"font_fallbacks":' + json2.encode(value)
	} else {
		members << '"font_fallbacks":null'
	}
	if value := settings.line_height {
		members << '"line_height":' + value.to_json()
	} else {
		members << '"line_height":null'
	}
	if value := settings.font_features {
		members << '"font_features":' + json2.encode(value)
	} else {
		members << '"font_features":null'
	}
	if value := settings.font_weight {
		members << '"font_weight":' + json2.encode(value)
	} else {
		members << '"font_weight":null'
	}
	if value := settings.cursor_shape {
		members << '"cursor_shape":' + json2.encode(value)
	} else {
		members << '"cursor_shape":null'
	}
	if value := settings.blinking {
		members << '"blinking":' + json2.encode(value)
	} else {
		members << '"blinking":null'
	}
	if value := settings.alternate_scroll {
		members << '"alternate_scroll":' + json2.encode(value)
	} else {
		members << '"alternate_scroll":null'
	}
	if value := settings.option_as_meta {
		members << '"option_as_meta":' + json2.encode(value)
	} else {
		members << '"option_as_meta":null'
	}
	if value := settings.copy_on_select {
		members << '"copy_on_select":' + json2.encode(value)
	} else {
		members << '"copy_on_select":null'
	}
	if value := settings.keep_selection_on_copy {
		members << '"keep_selection_on_copy":' + json2.encode(value)
	} else {
		members << '"keep_selection_on_copy":null'
	}
	if value := settings.open_links_in_mouse_mode {
		members << '"open_links_in_mouse_mode":' + json2.encode(value)
	} else {
		members << '"open_links_in_mouse_mode":null'
	}
	if value := settings.button {
		members << '"button":' + json2.encode(value)
	} else {
		members << '"button":null'
	}
	if value := settings.dock {
		members << '"dock":' + json2.encode(value)
	} else {
		members << '"dock":null'
	}
	if value := settings.starts_open {
		members << '"starts_open":' + json2.encode(value)
	} else {
		members << '"starts_open":null'
	}
	if value := settings.flexible {
		members << '"flexible":' + json2.encode(value)
	} else {
		members << '"flexible":null'
	}
	if value := settings.default_width {
		members << '"default_width":' + two_decimal(value)
	} else {
		members << '"default_width":null'
	}
	if value := settings.default_height {
		members << '"default_height":' + two_decimal(value)
	} else {
		members << '"default_height":null'
	}
	if value := settings.max_scroll_history_lines {
		members << '"max_scroll_history_lines":' + json2.encode(value)
	} else {
		members << '"max_scroll_history_lines":null'
	}
	if value := settings.scroll_multiplier {
		members << '"scroll_multiplier":' + json2.encode(value)
	} else {
		members << '"scroll_multiplier":null'
	}
	if value := settings.toolbar {
		members << '"toolbar":' + value.to_json()
	} else {
		members << '"toolbar":null'
	}
	if value := settings.scrollbar {
		members << '"scrollbar":' + value.to_json()
	} else {
		members << '"scrollbar":null'
	}
	if value := settings.minimum_contrast {
		members << '"minimum_contrast":' + two_decimal(value)
	} else {
		members << '"minimum_contrast":null'
	}
	if value := settings.show_count_badge {
		members << '"show_count_badge":' + json2.encode(value)
	} else {
		members << '"show_count_badge":null'
	}
	if value := settings.bell {
		members << '"bell":' + json2.encode(value)
	} else {
		members << '"bell":null'
	}
	return '{' + members.join(',') + '}'
}

pub fn (mut current ProjectTerminalSettingsContent) merge_from(other &ProjectTerminalSettingsContent) {
	if incoming := other.shell {
		if existing := current.shell {
			mut merged := existing.clone()
			merged.merge_from(&incoming)
			current.shell = merged
		} else {
			current.shell = incoming.clone()
		}
	}
	if incoming := other.working_directory { current.working_directory = incoming.clone() }
	if incoming := other.env {
		mut merged := if existing := current.env { existing.clone() } else { map[string]string{} }
		for k, v in incoming { merged[k.clone()] = v.clone() }
		current.env = merged
	}
	if incoming := other.detect_venv {
		if existing := current.detect_venv {
			mut merged := existing.clone()
			merged.merge_from(&incoming)
			current.detect_venv = merged
		} else {
			current.detect_venv = incoming.clone()
		}
	}
	if incoming := other.path_hyperlink_regexes {
		if existing := current.path_hyperlink_regexes {
			mut merged := existing.clone()
			merged.merge_from(&incoming)
			current.path_hyperlink_regexes = merged
		} else {
			current.path_hyperlink_regexes = incoming.clone()
		}
	}
	if incoming := other.path_hyperlink_timeout_ms { current.path_hyperlink_timeout_ms = incoming }
}

pub fn (mut current TerminalSettingsContent) merge_from(other &TerminalSettingsContent) {
	current.project.merge_from(&other.project)
	if incoming := other.font_size { current.font_size = incoming }
	if incoming := other.font_family { current.font_family = incoming.clone() }
	if incoming := other.font_fallbacks { current.font_fallbacks = incoming.clone() }
	if incoming := other.line_height { current.line_height = incoming }
	if incoming := other.font_features {
		mut merged := if existing := current.font_features {
			existing.clone()
		} else {
			map[string]FontFeature{}
		}
		for k, v in incoming { merged[k.clone()] = v }
		current.font_features = merged
	}
	if incoming := other.font_weight { current.font_weight = incoming }
	if incoming := other.cursor_shape { current.cursor_shape = incoming }
	if incoming := other.blinking { current.blinking = incoming }
	if incoming := other.alternate_scroll { current.alternate_scroll = incoming }
	if incoming := other.option_as_meta { current.option_as_meta = incoming }
	if incoming := other.copy_on_select { current.copy_on_select = incoming }
	if incoming := other.keep_selection_on_copy { current.keep_selection_on_copy = incoming }
	if incoming := other.open_links_in_mouse_mode { current.open_links_in_mouse_mode = incoming }
	if incoming := other.button { current.button = incoming }
	if incoming := other.dock { current.dock = incoming }
	if incoming := other.starts_open { current.starts_open = incoming }
	if incoming := other.flexible { current.flexible = incoming }
	if incoming := other.default_width { current.default_width = incoming }
	if incoming := other.default_height { current.default_height = incoming }
	if incoming := other.max_scroll_history_lines { current.max_scroll_history_lines = incoming }
	if incoming := other.scroll_multiplier { current.scroll_multiplier = incoming }
	if incoming := other.toolbar {
		if existing := current.toolbar {
			mut merged := existing
			merged.merge_from(&incoming)
			current.toolbar = merged
		} else {
			current.toolbar = incoming
		}
	}
	if incoming := other.scrollbar {
		if existing := current.scrollbar {
			mut merged := existing
			merged.merge_from(&incoming)
			current.scrollbar = merged
		} else {
			current.scrollbar = incoming
		}
	}
	if incoming := other.minimum_contrast { current.minimum_contrast = incoming }
	if incoming := other.show_count_badge { current.show_count_badge = incoming }
	if incoming := other.bell { current.bell = incoming }
}

// Nested with_fallible_options keeps the containing Some value even when one
// field cannot be decoded; the rejected field is None and contributes a warning.
fn toolbar_from_json(source &string, mut issues []string) !TerminalToolbarContent {
	fields := json_object(source)!
	mut result := TerminalToolbarContent{}
	if raw := field_json(&fields, 'breadcrumbs') {
		if value := decode_value[bool](&raw) {
			result.breadcrumbs = value
		} else {
			issues << 'toolbar.breadcrumbs: ' + err.msg()
		}
	}
	return result
}

fn scrollbar_from_json(source &string, mut issues []string) !ScrollbarSettingsContent {
	fields := json_object(source)!
	mut result := ScrollbarSettingsContent{}
	if raw := field_json(&fields, 'show') {
		if value := decode_value[ShowScrollbar](&raw) {
			result.show = value
		} else {
			issues << 'scrollbar.show: ' + err.msg()
		}
	}
	return result
}

pub fn (toolbar &TerminalToolbarContent) to_json() string {
	if value := toolbar.breadcrumbs { return '{"breadcrumbs":' + json2.encode(value) + '}' }
	return '{"breadcrumbs":null}'
}

pub fn (scrollbar &ScrollbarSettingsContent) to_json() string {
	if value := scrollbar.show { return '{"show":' + json2.encode(value) + '}' }
	return '{"show":null}'
}
