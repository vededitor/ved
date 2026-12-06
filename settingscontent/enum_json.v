module settingscontent

import json2

pub fn (value HideMouseMode) serde_name() string {
	return match value {
		.never { 'never' }
		.on_typing { 'on_typing' }
		.on_typing_and_action { 'on_typing_and_action' }
	}
}

pub fn (value HideMouseMode) to_json() string { return json2.encode(value.serde_name()) }

pub fn hide_mouse_mode_from_json(source &string) !HideMouseMode {
	name := string_from_json(source)!
	return match name {
		'never' { HideMouseMode.never }
		'on_typing' { HideMouseMode.on_typing }
		'on_typing_and_action' { HideMouseMode.on_typing_and_action }
		else { return error('unknown HideMouseMode variant: ' + name) }
	}
}

pub fn hide_mouse_mode_variants() []string { return ['never', 'on_typing', 'on_typing_and_action'] }

pub fn (value ReduceMotionMode) serde_name() string {
	return match value {
		.on { 'on' }
		.off { 'off' }
	}
}

pub fn (value ReduceMotionMode) to_json() string { return json2.encode(value.serde_name()) }

pub fn reduce_motion_mode_from_json(source &string) !ReduceMotionMode {
	name := string_from_json(source)!
	return match name {
		'on' { ReduceMotionMode.on }
		'off' { ReduceMotionMode.off }
		else { return error('unknown ReduceMotionMode variant: ' + name) }
	}
}

pub fn reduce_motion_mode_variants() []string { return ['on', 'off'] }

pub fn (value ProfileBase) serde_name() string {
	return match value {
		.user { 'user' }
		.default_ { 'default' }
	}
}

pub fn (value ProfileBase) to_json() string { return json2.encode(value.serde_name()) }

pub fn profile_base_from_json(source &string) !ProfileBase {
	name := string_from_json(source)!
	return match name {
		'user' { ProfileBase.user }
		'default' { ProfileBase.default_ }
		else { return error('unknown ProfileBase variant: ' + name) }
	}
}

pub fn profile_base_variants() []string { return ['user', 'default'] }

pub fn (value BaseKeymapContent) serde_name() string {
	return match value {
		.zed { 'Zed' }
		.v_s_code { 'VSCode' }
		.jet_brains { 'JetBrains' }
		.sublime_text { 'SublimeText' }
		.atom { 'Atom' }
		.text_mate { 'TextMate' }
		.emacs { 'Emacs' }
		.cursor { 'Cursor' }
		.none_ { 'None' }
	}
}

pub fn (value BaseKeymapContent) to_json() string { return json2.encode(value.serde_name()) }

pub fn base_keymap_content_from_json(source &string) !BaseKeymapContent {
	name := string_from_json(source)!
	return match name {
		'Zed' { BaseKeymapContent.zed }
		'VSCode' { BaseKeymapContent.v_s_code }
		'JetBrains' { BaseKeymapContent.jet_brains }
		'SublimeText' { BaseKeymapContent.sublime_text }
		'Atom' { BaseKeymapContent.atom }
		'TextMate' { BaseKeymapContent.text_mate }
		'Emacs' { BaseKeymapContent.emacs }
		'Cursor' { BaseKeymapContent.cursor }
		'None' { BaseKeymapContent.none_ }
		else { return error('unknown BaseKeymapContent variant: ' + name) }
	}
}

pub fn base_keymap_content_variants() []string {
	return ['Zed', 'VSCode', 'JetBrains', 'SublimeText', 'Atom', 'TextMate', 'Emacs', 'Cursor',
		'None']
}

pub fn base_keymap_display_variants() []string {
	return ['Zed', 'VSCode', 'JetBrains', 'Sublime Text', 'Atom', 'TextMate', 'Emacs', 'Cursor',
		'None']
}

pub fn (value SteppingGranularity) serde_name() string {
	return match value {
		.statement { 'statement' }
		.line { 'line' }
		.instruction { 'instruction' }
	}
}

pub fn (value SteppingGranularity) to_json() string { return json2.encode(value.serde_name()) }

pub fn stepping_granularity_from_json(source &string) !SteppingGranularity {
	name := string_from_json(source)!
	return match name {
		'statement' { SteppingGranularity.statement }
		'line' { SteppingGranularity.line }
		'instruction' { SteppingGranularity.instruction }
		else { return error('unknown SteppingGranularity variant: ' + name) }
	}
}

pub fn stepping_granularity_variants() []string { return ['statement', 'line', 'instruction'] }

pub fn (value DockPosition) serde_name() string {
	return match value {
		.left { 'left' }
		.bottom { 'bottom' }
		.right { 'right' }
	}
}

pub fn (value DockPosition) to_json() string { return json2.encode(value.serde_name()) }

pub fn dock_position_from_json(source &string) !DockPosition {
	name := string_from_json(source)!
	return match name {
		'left' { DockPosition.left }
		'bottom' { DockPosition.bottom }
		'right' { DockPosition.right }
		else { return error('unknown DockPosition variant: ' + name) }
	}
}

pub fn dock_position_variants() []string { return ['left', 'bottom', 'right'] }

pub fn (value GitPanelCommitEditor) serde_name() string {
	return match value {
		.expanded { 'expanded' }
		.collapsed { 'collapsed' }
	}
}

pub fn (value GitPanelCommitEditor) to_json() string { return json2.encode(value.serde_name()) }

pub fn git_panel_commit_editor_from_json(source &string) !GitPanelCommitEditor {
	name := string_from_json(source)!
	return match name {
		'expanded' { GitPanelCommitEditor.expanded }
		'collapsed' { GitPanelCommitEditor.collapsed }
		else { return error('unknown GitPanelCommitEditor variant: ' + name) }
	}
}

pub fn git_panel_commit_editor_variants() []string { return ['expanded', 'collapsed'] }

pub fn (value GitPanelClickBehavior) serde_name() string {
	return match value {
		.project_diff { 'project_diff' }
		.file_diff { 'file_diff' }
		.view_file { 'view_file' }
	}
}

pub fn (value GitPanelClickBehavior) to_json() string { return json2.encode(value.serde_name()) }

pub fn git_panel_click_behavior_from_json(source &string) !GitPanelClickBehavior {
	name := string_from_json(source)!
	return match name {
		'project_diff' { GitPanelClickBehavior.project_diff }
		'file_diff' { GitPanelClickBehavior.file_diff }
		'view_file' { GitPanelClickBehavior.view_file }
		else { return error('unknown GitPanelClickBehavior variant: ' + name) }
	}
}

pub fn git_panel_click_behavior_variants() []string {
	return ['project_diff', 'file_diff', 'view_file']
}

pub fn (value GitPanelSortBy) serde_name() string {
	return match value {
		.path { 'path' }
		.name { 'name' }
	}
}

pub fn (value GitPanelSortBy) to_json() string { return json2.encode(value.serde_name()) }

pub fn git_panel_sort_by_from_json(source &string) !GitPanelSortBy {
	name := string_from_json(source)!
	return match name {
		'path' { GitPanelSortBy.path }
		'name' { GitPanelSortBy.name }
		else { return error('unknown GitPanelSortBy variant: ' + name) }
	}
}

pub fn git_panel_sort_by_variants() []string { return ['path', 'name'] }

pub fn (value GitPanelGroupBy) serde_name() string {
	return match value {
		.none_ { 'none' }
		.status { 'status' }
		.staging { 'staging' }
	}
}

pub fn (value GitPanelGroupBy) to_json() string { return json2.encode(value.serde_name()) }

pub fn git_panel_group_by_from_json(source &string) !GitPanelGroupBy {
	name := string_from_json(source)!
	return match name {
		'none' { GitPanelGroupBy.none_ }
		'status' { GitPanelGroupBy.status }
		'staging' { GitPanelGroupBy.staging }
		else { return error('unknown GitPanelGroupBy variant: ' + name) }
	}
}

pub fn git_panel_group_by_variants() []string { return ['none', 'status', 'staging'] }

pub fn (value StatusStyle) serde_name() string {
	return match value {
		.icon { 'icon' }
		.label_color { 'label_color' }
	}
}

pub fn (value StatusStyle) to_json() string { return json2.encode(value.serde_name()) }

pub fn status_style_from_json(source &string) !StatusStyle {
	name := string_from_json(source)!
	return match name {
		'icon' { StatusStyle.icon }
		'label_color' { StatusStyle.label_color }
		else { return error('unknown StatusStyle variant: ' + name) }
	}
}

pub fn status_style_variants() []string { return ['icon', 'label_color'] }

pub fn (value IncludeIgnoredContent) serde_name() string {
	return match value {
		.all { 'all' }
		.indexed { 'indexed' }
		.smart { 'smart' }
	}
}

pub fn (value IncludeIgnoredContent) to_json() string { return json2.encode(value.serde_name()) }

pub fn include_ignored_content_from_json(source &string) !IncludeIgnoredContent {
	name := string_from_json(source)!
	return match name {
		'all' { IncludeIgnoredContent.all }
		'indexed' { IncludeIgnoredContent.indexed }
		'smart' { IncludeIgnoredContent.smart }
		else { return error('unknown IncludeIgnoredContent variant: ' + name) }
	}
}

pub fn include_ignored_content_variants() []string { return ['all', 'indexed', 'smart'] }

pub fn (value ModalWidthContent) serde_name() string {
	return match value {
		.small { 'small' }
		.medium { 'medium' }
		.large { 'large' }
		.x_large { 'xlarge' }
		.full { 'full' }
	}
}

pub fn (value ModalWidthContent) to_json() string { return json2.encode(value.serde_name()) }

pub fn modal_width_content_from_json(source &string) !ModalWidthContent {
	name := string_from_json(source)!
	return match name {
		'small' { ModalWidthContent.small }
		'medium' { ModalWidthContent.medium }
		'large' { ModalWidthContent.large }
		'xlarge' { ModalWidthContent.x_large }
		'full' { ModalWidthContent.full }
		else { return error('unknown ModalWidthContent variant: ' + name) }
	}
}

pub fn modal_width_content_variants() []string {
	return ['small', 'medium', 'large', 'xlarge', 'full']
}

pub fn (value ModeContent) serde_name() string {
	return match value {
		.normal { 'normal' }
		.insert { 'insert' }
	}
}

pub fn (value ModeContent) to_json() string { return json2.encode(value.serde_name()) }

pub fn mode_content_from_json(source &string) !ModeContent {
	name := string_from_json(source)!
	return match name {
		'normal' { ModeContent.normal }
		'insert' { ModeContent.insert }
		else { return error('unknown ModeContent variant: ' + name) }
	}
}

pub fn mode_content_variants() []string { return ['normal', 'insert'] }

pub fn (value UseSystemClipboard) serde_name() string {
	return match value {
		.never { 'never' }
		.always { 'always' }
		.on_yank { 'on_yank' }
	}
}

pub fn (value UseSystemClipboard) to_json() string { return json2.encode(value.serde_name()) }

pub fn use_system_clipboard_from_json(source &string) !UseSystemClipboard {
	name := string_from_json(source)!
	return match name {
		'never' { UseSystemClipboard.never }
		'always' { UseSystemClipboard.always }
		'on_yank' { UseSystemClipboard.on_yank }
		else { return error('unknown UseSystemClipboard variant: ' + name) }
	}
}

pub fn use_system_clipboard_variants() []string { return ['never', 'always', 'on_yank'] }

pub fn (value VimInsertModeCursorShape) serde_name() string {
	return match value {
		.inherit { 'inherit' }
		.bar { 'bar' }
		.block { 'block' }
		.underline { 'underline' }
		.hollow { 'hollow' }
	}
}

pub fn (value VimInsertModeCursorShape) to_json() string { return json2.encode(value.serde_name()) }

pub fn vim_insert_mode_cursor_shape_from_json(source &string) !VimInsertModeCursorShape {
	name := string_from_json(source)!
	return match name {
		'inherit' { VimInsertModeCursorShape.inherit }
		'bar' { VimInsertModeCursorShape.bar }
		'block' { VimInsertModeCursorShape.block }
		'underline' { VimInsertModeCursorShape.underline }
		'hollow' { VimInsertModeCursorShape.hollow }
		else { return error('unknown VimInsertModeCursorShape variant: ' + name) }
	}
}

pub fn vim_insert_mode_cursor_shape_variants() []string {
	return ['inherit', 'bar', 'block', 'underline', 'hollow']
}

pub fn (value HourFormat) serde_name() string {
	return match value {
		.hour12 { 'hour12' }
		.hour24 { 'hour24' }
	}
}

pub fn (value HourFormat) to_json() string { return json2.encode(value.serde_name()) }

pub fn hour_format_from_json(source &string) !HourFormat {
	name := string_from_json(source)!
	return match name {
		'hour12' { HourFormat.hour12 }
		'hour24' { HourFormat.hour24 }
		else { return error('unknown HourFormat variant: ' + name) }
	}
}

pub fn hour_format_variants() []string { return ['hour12', 'hour24'] }

pub fn (value DockSide) serde_name() string {
	return match value {
		.left { 'left' }
		.right { 'right' }
	}
}

pub fn (value DockSide) to_json() string { return json2.encode(value.serde_name()) }

pub fn dock_side_from_json(source &string) !DockSide {
	name := string_from_json(source)!
	return match name {
		'left' { DockSide.left }
		'right' { DockSide.right }
		else { return error('unknown DockSide variant: ' + name) }
	}
}

pub fn dock_side_variants() []string { return ['left', 'right'] }

pub fn (value ShowIndentGuides) serde_name() string {
	return match value {
		.always { 'always' }
		.never { 'never' }
	}
}

pub fn (value ShowIndentGuides) to_json() string { return json2.encode(value.serde_name()) }

pub fn show_indent_guides_from_json(source &string) !ShowIndentGuides {
	name := string_from_json(source)!
	return match name {
		'always' { ShowIndentGuides.always }
		'never' { ShowIndentGuides.never }
		else { return error('unknown ShowIndentGuides variant: ' + name) }
	}
}

pub fn show_indent_guides_variants() []string { return ['always', 'never'] }

pub fn (value LineIndicatorFormat) serde_name() string {
	return match value {
		.short { 'short' }
		.long { 'long' }
	}
}

pub fn (value LineIndicatorFormat) to_json() string { return json2.encode(value.serde_name()) }

pub fn line_indicator_format_from_json(source &string) !LineIndicatorFormat {
	name := string_from_json(source)!
	return match name {
		'short' { LineIndicatorFormat.short }
		'long' { LineIndicatorFormat.long }
		else { return error('unknown LineIndicatorFormat variant: ' + name) }
	}
}

pub fn line_indicator_format_variants() []string { return ['short', 'long'] }

pub fn (value ImageFileSizeUnit) serde_name() string {
	return match value {
		.binary { 'binary' }
		.decimal { 'decimal' }
	}
}

pub fn (value ImageFileSizeUnit) to_json() string { return json2.encode(value.serde_name()) }

pub fn image_file_size_unit_from_json(source &string) !ImageFileSizeUnit {
	name := string_from_json(source)!
	return match name {
		'binary' { ImageFileSizeUnit.binary }
		'decimal' { ImageFileSizeUnit.decimal }
		else { return error('unknown ImageFileSizeUnit variant: ' + name) }
	}
}

pub fn image_file_size_unit_variants() []string { return ['binary', 'decimal'] }
