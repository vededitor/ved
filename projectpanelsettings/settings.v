// Zed crates/project_panel/src/project_panel_settings.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module projectpanelsettings

pub enum ShowScrollbar {
	auto
	system
	always
	never
}
pub struct IndentGuidesSettings {
pub:
	show int
}
pub struct ScrollbarSettings {
pub:
	// When to show the scrollbar in the project panel.
	//
	// Default: inherits editor scrollbar settings
	show ?ShowScrollbar
	// Whether to allow horizontal scrolling in the project panel.
	// When false, the view is locked to the leftmost position and long file names are clipped.
	//
	// Default: true
	horizontal_scroll bool = true
}
pub struct AutoOpenSettings {
pub:
	on_create bool
	on_paste bool
	on_drop bool
}
pub fn (s AutoOpenSettings) should_open_on_create() bool { return s.on_create }
pub fn (s AutoOpenSettings) should_open_on_paste() bool { return s.on_paste }
pub fn (s AutoOpenSettings) should_open_on_drop() bool { return s.on_drop }

// The settings loader resolves required options and translates sibling enum
// discriminants before handing over this copyable V UI settings snapshot.
pub struct ProjectPanelSettings {
pub mut:
	button bool
	hide_gitignore bool
	default_width f64
	title_tooltip_delay int
	dock int
	entry_spacing int
	file_icons bool
	folder_indicator int
	git_status bool
	indent_size f32
	indent_guides IndentGuidesSettings
	sticky_scroll bool
	auto_reveal_entries bool
	auto_fold_dirs bool
	bold_folder_labels bool
	starts_open bool
	scrollbar ScrollbarSettings
	show_diagnostics int
	hide_root bool
	hide_hidden bool
	drag_and_drop bool
	auto_open AutoOpenSettings
	sort_mode int
	sort_order int
	diagnostic_badges bool
	git_status_indicator bool
}
pub struct SettingsContent {
pub:
	project_panel ?ProjectPanelSettings
	git_status_enabled ?bool
}
pub fn from_settings(content &SettingsContent) !ProjectPanelSettings {
	mut settings := content.project_panel or { return error('missing project_panel settings') }
	git_enabled := content.git_status_enabled or { return error('missing git enabled settings') }
	settings.git_status = settings.git_status && git_enabled
	return settings
}
pub struct ProjectPanelScrollbarProxy {}
pub interface SettingsHost {
	project_panel() ProjectPanelSettings
	editor_scrollbar() ShowScrollbar
}
pub fn (p ProjectPanelScrollbarProxy) visibility(host &SettingsHost) ShowScrollbar {
	settings := host.project_panel()
	return settings.scrollbar.show or { host.editor_scrollbar() }
}
