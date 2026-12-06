// SPDX-License-Identifier: GPL-3.0-or-later
module platformtitlebar

import sync.arc

/// With client-side decorations, the title bar is pulled over the window frame's
/// border to avoid a transparent gap in the rounded corners, and a border in the
/// title bar's own color insets its content back by the same amount. Headers that
/// render window controls in place of the title bar use this to apply the same
/// insets as padding, so the controls stay on the same pixel.
///
/// `pad_bottom` should be false when the header already has a bottom border of
/// its own occupying that space.
pub fn apply_title_bar_insets(header Element, left_window_controls bool, right_window_controls bool, pad_bottom bool, inset f32) Element {
	mut result := header
	result.margin_top = -inset
	result.padding_top = inset
	if pad_bottom { result.padding_bottom = inset }
	if left_window_controls { result.padding_left = inset }
	if right_window_controls { result.padding_right = inset }
	return result
}

pub struct SidebarWindowControls implements Copy {
pub:
	traffic_lights bool
	left           bool
	right          bool
}

pub fn new_sidebar_window_controls(side SidebarSide, window &Window, platform PlatformStyle, settings &Settings) SidebarWindowControls {
	visible := !window.fullscreen && !window.simple_fullscreen && settings.title_bar_visible
	is_macos := platform == .mac
	on_left := side == .left
	return SidebarWindowControls{ traffic_lights: visible && is_macos && on_left, left: visible && !is_macos && on_left, right: visible && !is_macos && !on_left }
}

pub struct PlatformTitleBar {
	id             string
	platform_style PlatformStyle
	host_os        HostOs
mut:
	children           []Element
	should_move        bool
	system_window_tabs []SystemTabHandle
	button_layout      ?WindowButtonLayout
	multi_workspace    []arc.Weak[MultiWorkspace]
}

pub fn new_title_bar(id string, platform PlatformStyle, host_os HostOs, host &Host) !PlatformTitleBar {
	tabs := host.new_system_window_tabs()!
	return PlatformTitleBar{ id: id, platform_style: platform, host_os: host_os, system_window_tabs: [tab_handle(tabs)] }
}

pub fn (bar PlatformTitleBar) without_system_window_tabs() PlatformTitleBar {
	mut result := bar
	result.system_window_tabs = []SystemTabHandle{}
	return result
}

pub fn (bar PlatformTitleBar) with_multi_workspace(workspace arc.Weak[MultiWorkspace]) PlatformTitleBar {
	mut result := bar
	result.multi_workspace = [workspace]
	return result
}

pub fn (mut bar PlatformTitleBar) set_multi_workspace(workspace arc.Weak[MultiWorkspace]) {
	bar.multi_workspace = [workspace]
}

pub fn (bar &PlatformTitleBar) title_bar_color(window &Window, theme &Theme) Hsla {
	if bar.host_os in [.linux, .freebsd] {
		if window.active && !bar.should_move { return theme.title_bar_background }
		return theme.title_bar_inactive_background
	}
	return theme.title_bar_background
}

pub fn (mut bar PlatformTitleBar) set_children(children []Element) { bar.children = children }

pub fn (mut bar PlatformTitleBar) set_button_layout(layout ?WindowButtonLayout) {
	bar.button_layout = layout
}

pub fn (bar &PlatformTitleBar) effective_button_layout(decorations Decorations, settings &Settings) ?WindowButtonLayout {
	if bar.platform_style == .linux && decorations == .client {
		if layout := bar.button_layout { return layout }
		return settings.button_layout
	}
	return none
}

pub fn init(host &Host) ! { host.init_system_window_tabs()! }

pub fn (bar &PlatformTitleBar) sidebar_render_state() SidebarRenderState {
	if bar.multi_workspace.len > 0 {
		if owner := bar.multi_workspace[0].upgrade() {
			return SidebarRenderState{ open: owner.get().sidebar.open, side: owner.get().sidebar.side }
		}
	}
	return SidebarRenderState{}
}

pub fn is_multi_workspace_enabled(settings &Settings) bool { return !settings.disable_ai }

/// Renders the platform-appropriate left-side window controls (e.g. Ubuntu/GNOME close button).
///
/// Only relevant on Linux with client-side decorations when the window manager
/// places controls on the left.
pub fn render_left_window_controls(layout ?WindowButtonLayout, close_action Action, window &Window, platform PlatformStyle) ?Element {
	if platform != .linux || window.decorations != .client { return none }
	buttons := layout or { return none }
	if buttons.left[0] == .absent { return none }
	return Element{ kind: 'linux_window_controls', id: 'left-window-controls', controls: buttons.left[..].clone(), close_actions: [close_action] }
}

/// Renders the platform-appropriate right-side window controls (close, minimize, maximize).
///
/// Returns `None` on Mac or when the platform doesn't need custom controls
/// (e.g. Linux with server-side decorations).
pub fn render_right_window_controls(layout ?WindowButtonLayout, close_action Action, window &Window, platform PlatformStyle) ?Element {
	match platform {
		.linux {
			if window.decorations != .client { return none }
			buttons := layout or { return none }
			if buttons.right[0] == .absent { return none }
			return Element{ kind: 'linux_window_controls', id: 'right-window-controls', controls: buttons.right[..].clone(), close_actions: [close_action] }
		}
		.windows { return Element{ kind: 'windows_window_controls', height: window.title_bar_height } }
		.mac { return none }
	}
}

pub fn (mut bar PlatformTitleBar) handle_event(event Event, window &Window, host &Host) ! {
	match event.kind {
		.mouse_down_out, .left_mouse_up { bar.should_move = false }
		.left_mouse_down { bar.should_move = true }
		.mouse_move {
			if bar.should_move {
				bar.should_move = false
				host.dispatch(WindowCommand{ kind: .start_move })!
			}
		}
		.click {
			if event.click_count == 2 {
				if bar.platform_style == .mac {
					host.dispatch(WindowCommand{ kind: .titlebar_double_click })!
				} else if bar.platform_style == .linux && window.controls.maximize && window.resizable {
					host.dispatch(WindowCommand{ kind: .zoom })!
				}
			}
		}
		.right_mouse_down {
			if !window.fullscreen && !window.simple_fullscreen && bar.platform_style == .linux && window.decorations == .client && window.controls.window_menu {
				host.dispatch(WindowCommand{ kind: .show_window_menu, x: event.x, y: event.y })!
			}
		}
	}
}

pub fn (mut bar PlatformTitleBar) render(window &Window, settings &Settings, theme &Theme) Element {
	color := bar.title_bar_color(window, theme)
	layout := bar.effective_button_layout(window.decorations, settings)
	sidebar := bar.sidebar_render_state()
	mut content := []Element{}
	for bar.children.len > 0 { content << bar.children.pop_left() }
	mut title := Element{ kind: 'h_flex', id: bar.id.clone(), height: window.title_bar_height, styles: [
		'window_control_area:drag',
		'w_full',
		'content_stretch',
	], background: color, events: [.mouse_down_out, .left_mouse_up, .left_mouse_down, .mouse_move] }
	// Note: On Windows the title bar behavior is handled by the platform implementation.
	if bar.platform_style == .mac || (bar.platform_style == .linux && window.controls.maximize && window.resizable) {
		title.events << .click
	}
	show_left := !(sidebar.open && sidebar.side == .left)
	if window.fullscreen || window.simple_fullscreen {
		title.styles << 'pl_2'
	} else if bar.platform_style == .mac && show_left {
		title.padding_left = theme.traffic_light_padding
	} else if show_left {
		if controls := render_left_window_controls(layout, Action{ kind: .close }, window, bar.platform_style) {
			title.children << controls
		} else {
			title.styles << 'pl_2'
		}
	} else {
		title.styles << 'pl_2'
	}
	if window.decorations == .client {
		title.rounded_top_right = !(window.tiling.top || window.tiling.right) && !(sidebar.open && sidebar.side == .right)
		title.rounded_top_left = !(window.tiling.top || window.tiling.left) && !(sidebar.open && sidebar.side == .left)
		title.corner_radius = theme.rounding
		// Keep in sync with `apply_title_bar_insets`.
		title.margin_top = -theme.border
		title.margin_bottom = -theme.border
		title.border_width = theme.border
		title.border_color = color
	}
	title.children << Element{ kind: 'div', id: bar.id.clone(), styles: ['flex', 'flex_row',
		'items_center', 'justify_between', 'overflow_x_hidden', 'w_full'], children: content }
	if !window.fullscreen && !window.simple_fullscreen {
		if !(sidebar.open && sidebar.side == .right) {
			if controls := render_right_window_controls(layout, Action{ kind: .close }, window, bar.platform_style) {
				title.children << controls
			}
		}
		if bar.platform_style == .linux && window.decorations == .client && window.controls.window_menu {
			title.events << .right_mouse_down
		}
	}
	mut tabs := []SystemTabHandle{}
	for i in 0 .. bar.system_window_tabs.len { tabs << bar.system_window_tabs[i].clone() }
	return Element{ kind: 'v_flex', styles: ['w_full'], children: [title], tabs: tabs }
}

pub fn (mut bar PlatformTitleBar) extend(elements []Element) {
	mut incoming := elements
	for incoming.len > 0 { bar.children << incoming.pop_left() }
}
