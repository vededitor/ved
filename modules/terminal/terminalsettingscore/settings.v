// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/terminal/src/terminal_settings.rs.
module terminalsettingscore

import modules.tasks.taskcore
import modules.settings.terminalsettings

// Typed GPUI/settings-store boundary records. The already translated settings
// module supplies the wire types and all nested MergeFrom implementations.
pub struct Pixels { pub: value f32 }
pub struct FontWeight { pub: value f32 }
pub struct FontFallbacks implements IClone { pub: families []string }
pub struct FontFeatures implements IClone { pub: values map[string]u32 }

pub struct ProjectSettingsContent implements IClone {
pub:
	terminal ?terminalsettings.ProjectTerminalSettingsContent
}

pub struct SettingsContent implements IClone {
pub:
	terminal ?terminalsettings.TerminalSettingsContent
	project ProjectSettingsContent
}

pub struct Toolbar { pub: breadcrumbs bool }

pub struct ScrollbarSettings {
pub:
	/// When to show the scrollbar in the terminal.
	///
	/// Default: inherits editor scrollbar settings
	show ?terminalsettings.ShowScrollbar
}

pub struct TerminalSettings implements IClone {
pub:
	shell taskcore.Shell
	working_directory terminalsettings.WorkingDirectory
	font_size ?Pixels // todo(settings_refactor) can be non-optional...
	font_family ?string
	font_fallbacks ?FontFallbacks
	font_features ?FontFeatures
	font_weight ?FontWeight
	line_height terminalsettings.TerminalLineHeight
	env map[string]string
	cursor_shape CursorShape
	blinking terminalsettings.TerminalBlink
	alternate_scroll terminalsettings.AlternateScroll
	option_as_meta bool
	copy_on_select bool
	keep_selection_on_copy bool
	open_links_in_mouse_mode bool
	button bool
	dock terminalsettings.TerminalDockPosition
	starts_open bool
	flexible bool
	default_width Pixels
	default_height Pixels
	detect_venv terminalsettings.VenvSettings
	max_scroll_history_lines ?u64
	scroll_multiplier f32
	toolbar Toolbar
	scrollbar ScrollbarSettings
	minimum_contrast f32
	path_hyperlink_regexes []string
	path_hyperlink_timeout_ms u64
	show_count_badge bool
	bell terminalsettings.TerminalBell
}

pub fn settings_shell_to_task_shell(shell terminalsettings.Shell) taskcore.Shell {
	return match shell.kind {
		.system { taskcore.Shell{kind: .system} }
		.program { taskcore.Shell{kind: .program, program: shell.program} }
		.with_arguments { taskcore.Shell{kind: .with_arguments, program: shell.program, args: shell.args, title_override: shell.title_override} }
	}
}

pub fn from_settings(content &SettingsContent) TerminalSettings {
	user := (content.terminal or { panic('terminal settings are missing defaults') }).clone()
	// Note: we allow a subset of "terminal" settings in the project files.
	mut project := user.project.clone()
	if local := content.project.terminal { project.merge_from(&local) }
	shell := project.shell or { panic('terminal.shell is missing') }
	working_directory := project.working_directory or { panic('terminal.working_directory is missing') }
	env := (project.env or { panic('terminal.env is missing') }).clone()
	venv := project.detect_venv or { panic('terminal.detect_venv is missing') }
	regexes := project.path_hyperlink_regexes or { panic('terminal.path_hyperlink_regexes is missing') }
	mut paths := []string{}
	for regex in regexes.entries { paths << regex.regex_text() }
	toolbar := user.toolbar or { panic('terminal.toolbar is missing') }
	scrollbar := user.scrollbar or { panic('terminal.scrollbar is missing') }
	return TerminalSettings{
		shell: settings_shell_to_task_shell(shell.clone())
		working_directory: working_directory.clone()
		font_size: pixels_option(user.font_size)
		font_family: string_option_copy(user.font_family)
		font_fallbacks: fallbacks_option(user.font_fallbacks)
		font_features: features_option(user.font_features)
		font_weight: weight_option(user.font_weight)
		line_height: user.line_height or { panic('terminal.line_height is missing') }
		env: env.clone()
		cursor_shape: cursor_shape_from(user.cursor_shape or { panic('terminal.cursor_shape is missing') })
		blinking: user.blinking or { panic('terminal.blinking is missing') }
		alternate_scroll: user.alternate_scroll or { panic('terminal.alternate_scroll is missing') }
		option_as_meta: user.option_as_meta or { panic('terminal.option_as_meta is missing') }
		copy_on_select: user.copy_on_select or { panic('terminal.copy_on_select is missing') }
		keep_selection_on_copy: user.keep_selection_on_copy or { panic('terminal.keep_selection_on_copy is missing') }
		open_links_in_mouse_mode: user.open_links_in_mouse_mode or { panic('terminal.open_links_in_mouse_mode is missing') }
		button: user.button or { panic('terminal.button is missing') }
		dock: user.dock or { panic('terminal.dock is missing') }
		starts_open: user.starts_open or { panic('terminal.starts_open is missing') }
		default_width: Pixels{user.default_width or { panic('terminal.default_width is missing') }}
		default_height: Pixels{user.default_height or { panic('terminal.default_height is missing') }}
		flexible: user.flexible or { panic('terminal.flexible is missing') }
		detect_venv: venv.clone()
		scroll_multiplier: user.scroll_multiplier or { panic('terminal.scroll_multiplier is missing') }
		max_scroll_history_lines: user.max_scroll_history_lines
		toolbar: Toolbar{toolbar.breadcrumbs or { panic('terminal.toolbar.breadcrumbs is missing') }}
		scrollbar: ScrollbarSettings{scrollbar.show}
		minimum_contrast: user.minimum_contrast or { panic('terminal.minimum_contrast is missing') }
		path_hyperlink_regexes: paths
		path_hyperlink_timeout_ms: project.path_hyperlink_timeout_ms or { panic('terminal.path_hyperlink_timeout_ms is missing') }
		show_count_badge: user.show_count_badge or { panic('terminal.show_count_badge is missing') }
		bell: user.bell or { panic('terminal.bell is missing') }
	}
}

pub enum CursorShape {
	/// Cursor is a block like `█`.
	block
	/// Cursor is an underscore like `_`.
	underline
	/// Cursor is a vertical bar like `⎸`.
	bar
	/// Cursor is a hollow box like `▯`.
	hollow
}

pub fn cursor_shape_from(value terminalsettings.CursorShapeContent) CursorShape {
	return match value { .block { .block } .underline { .underline } .bar { .bar } .hollow { .hollow } }
}

fn pixels_option(value ?f32) ?Pixels {
	if number := value { return Pixels{number} }
	return none
}

fn weight_option(value ?f32) ?FontWeight {
	if number := value { return FontWeight{number} }
	return none
}

fn string_option_copy(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}

fn fallbacks_option(value ?[]string) ?FontFallbacks {
	if families := value { return FontFallbacks{families.clone()} }
	return none
}

fn features_option(value ?map[string]terminalsettings.FontFeature) ?FontFeatures {
	if entries := value { return convert_features(&entries) }
	return none
}

fn convert_features(entries &map[string]terminalsettings.FontFeature) FontFeatures {
	mut values := map[string]u32{}
	for key, feature in *entries {
		values[key.clone()] = match feature { bool { if feature { u32(1) } else { u32(0) } } u32 { feature } }
	}
	return FontFeatures{values}
}
