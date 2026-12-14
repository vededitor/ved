// Zed crates/settings_content/src/title_bar.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module titlebarsettings

// The layout of window control buttons as represented by user settings.
//
// Custom layout strings use the GNOME button-layout format (e.g.
// "close:minimize,maximize").
pub enum LayoutKind {
	// Follow the system/desktop configuration.
	platform_default
	// Use Zed's built-in standard layout, regardless of system config.
	standard
	// A raw GNOME-style layout string.
	custom
}

pub struct WindowButtonLayoutContent implements IClone {
pub:
	kind LayoutKind
	custom_layout string
}

// V UI window-decoration adapter. The sibling window host provides parsing
// and the standard Linux layout; there is no Rust UI dependency.
pub struct WindowButtonLayout {
pub:
	left []string
	right []string
}

pub interface WindowLayoutHost {
	linux_default() WindowButtonLayout
	parse(layout &string) !WindowButtonLayout
	log_error(message &string)
}

pub fn (content WindowButtonLayoutContent) into_layout(host &WindowLayoutHost) ?WindowButtonLayout {
	$if linux || freebsd {
		match content.kind {
			.platform_default { return none }
			.standard { return host.linux_default() }
			.custom {
				return host.parse(&content.custom_layout) or {
					message := err.msg()
					host.log_error(&message)
					return none
				}
			}
		}
	} $else {
		return none
	}
}

pub fn window_button_layout_schema() string {
	return '{"anyOf":[{"enum":["platform_default","standard"]},{"type":"string"}]}'
}

pub fn (content WindowButtonLayoutContent) into_string() string {
	return match content.kind {
		.platform_default { 'platform_default'.to_owned() }
		.standard { 'standard'.to_owned() }
		.custom { content.custom_layout }
	}
}

pub fn from_string(layout_string string) WindowButtonLayoutContent {
	return match layout_string {
		'platform_default' { WindowButtonLayoutContent{kind: .platform_default} }
		'standard' { WindowButtonLayoutContent{kind: .standard} }
		else { WindowButtonLayoutContent{kind: .custom, custom_layout: layout_string} }
	}
}

pub enum TitleBarVisibility {
	// Always show the title bar.
	always
	// Never show the title bar.
	never
	// Show the title bar, but hide it while the window is in full screen.
	hide_in_full_screen
}

pub struct TitleBarSettingsContent {
pub mut:
	// When to show the title bar.
	//
	// Default: always
	show ?TitleBarVisibility
	// Whether to show git status indicators on the branch icon in the title bar.
	// When enabled, the branch icon changes to reflect the current repository
	// status (e.g. modified, added, deleted, or conflict).
	//
	// Default: false
	show_branch_status_icon ?bool
	// Whether to show onboarding banners in the title bar.
	//
	// Default: true
	show_onboarding_banner ?bool
	// Whether to show user avatar in the title bar.
	//
	// Default: true
	show_user_picture ?bool
	// Whether to show the branch name button in the titlebar.
	//
	// Default: true
	show_branch_name ?bool
	// Whether to show the worktree name button in the titlebar.
	//
	// Default: true
	show_worktree_name ?bool
	// Whether to show the project host and name in the titlebar.
	//
	// Default: true
	show_project_items ?bool
	// Whether to show the sign in button in the title bar.
	//
	// Default: true
	show_sign_in ?bool
	// Whether to show the user menu button in the title bar.
	//
	// Default: true
	show_user_menu ?bool
	// Whether to show the menus in the title bar.
	//
	// Default: false
	show_menus ?bool
	// Whether to automatically open the menus in the title bar on hover.
	//
	// Default: false
	open_menus_on_hover ?bool
	// The layout of window control buttons in the title bar (Linux only).
	//
	// This can be set to "platform_default" to follow the system configuration, or
	// "standard" to use Zed's built-in layout. For custom layouts, use a
	// GNOME-style layout string like "close:minimize,maximize".
	// Default: "platform_default"
	button_layout ?WindowButtonLayoutContent
}

// Explicit merge in place of the Rust MergeFrom derive. The incoming settings
// are owned by the caller until moved into this function.
pub fn (mut target TitleBarSettingsContent) merge_from(source TitleBarSettingsContent) {
	if v := source.show { target.show = v }
	if v := source.show_branch_status_icon { target.show_branch_status_icon = v }
	if v := source.show_onboarding_banner { target.show_onboarding_banner = v }
	if v := source.show_user_picture { target.show_user_picture = v }
	if v := source.show_branch_name { target.show_branch_name = v }
	if v := source.show_worktree_name { target.show_worktree_name = v }
	if v := source.show_project_items { target.show_project_items = v }
	if v := source.show_sign_in { target.show_sign_in = v }
	if v := source.show_user_menu { target.show_user_menu = v }
	if v := source.show_menus { target.show_menus = v }
	if v := source.open_menus_on_hover { target.open_menus_on_hover = v }
	if v := source.button_layout { target.button_layout = v }
}
