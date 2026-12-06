// SPDX-License-Identifier: GPL-3.0-or-later
module platformtitlebar

import sync.arc

pub enum PlatformStyle {
	linux
	windows
	mac
}

pub enum HostOs {
	linux
	freebsd
	other
}

pub enum SidebarSide {
	left
	right
}

pub enum Decorations {
	server
	client
}

pub enum WindowButton {
	absent
	close
	minimize
	maximize
}

pub enum EventKind {
	mouse_down_out
	left_mouse_up
	left_mouse_down
	mouse_move
	click
	right_mouse_down
}

pub enum WindowCommandKind {
	start_move
	titlebar_double_click
	zoom
	show_window_menu
	close
}

pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct Tiling implements Copy {
pub:
	top    bool
	bottom bool
	left   bool
	right  bool
}

pub struct SupportedControls implements Copy {
pub:
	maximize    bool
	window_menu bool
}

pub struct WindowButtonLayout implements Copy {
pub:
	left  [3]WindowButton
	right [3]WindowButton
}

pub struct SidebarRenderState implements Copy {
pub:
	open bool
	side SidebarSide
}

pub struct MultiWorkspace implements Owned {
pub mut:
	sidebar SidebarRenderState
}

pub struct SystemWindowTabs implements Owned {
pub:
	id u64
}

pub struct SystemTabHandle implements Drop {
	owner arc.Arc[SystemWindowTabs]
}

pub fn tab_handle(owner arc.Arc[SystemWindowTabs]) SystemTabHandle {
	return SystemTabHandle{ owner: owner }
}

pub fn (mut handle SystemTabHandle) drop() { handle.owner.drop() }

pub fn (handle &SystemTabHandle) clone() SystemTabHandle {
	return SystemTabHandle{ owner: handle.owner.clone() }
}

pub fn (handle &'a SystemTabHandle) get['a]() &'a SystemWindowTabs { return handle.owner.get() }

pub fn (handle &SystemTabHandle) downgrade() arc.Weak[SystemWindowTabs] {
	return handle.owner.downgrade()
}

pub struct Window implements Owned {
pub:
	active            bool
	fullscreen        bool
	simple_fullscreen bool
	resizable         bool
	decorations       Decorations
	tiling            Tiling
	controls          SupportedControls
	title_bar_height  f32
}

pub struct Theme implements Copy {
pub:
	border                        f32
	rounding                      f32
	title_bar_background          Hsla
	title_bar_inactive_background Hsla
	traffic_light_padding         f32
}

pub struct Settings implements Copy {
pub:
	title_bar_visible bool
	disable_ai        bool
	button_layout     ?WindowButtonLayout
}

pub struct Action implements Owned {
pub:
	kind WindowCommandKind
}

pub fn (action &Action) clone() Action { return Action{ kind: action.kind } }

pub struct WindowCommand implements Owned {
pub:
	kind WindowCommandKind
	x    f32
	y    f32
}

pub struct Event implements Copy {
pub:
	kind        EventKind
	click_count uint
	x           f32
	y           f32
}

// Owned GPUI element descriptor. Native rendering consumes the tree and its
// real shared SystemWindowTabs owners; event bindings dispatch to handle_event.
pub struct Element {
pub mut:
	kind              string
	id                string
	styles            []string
	height            f32
	padding_top       f32
	padding_bottom    f32
	padding_left      f32
	padding_right     f32
	margin_top        f32
	margin_bottom     f32
	border_width      f32
	background        ?Hsla
	border_color      ?Hsla
	rounded_top_left  bool
	rounded_top_right bool
	corner_radius     f32
	controls          []WindowButton
	close_actions     []Action
	events            []EventKind
	children          []Element
	tabs              []SystemTabHandle
}

// Missing sibling/native services are explicit fallible boundaries.
pub interface Host {
	new_system_window_tabs() !arc.Arc[SystemWindowTabs]
	init_system_window_tabs() !
	dispatch(command WindowCommand) !
	render(element Element) !
}

pub struct MissingHost {}

pub fn (_ &MissingHost) new_system_window_tabs() !arc.Arc[SystemWindowTabs] {
	return error('SystemWindowTabs entity adapter unavailable')
}

pub fn (_ &MissingHost) init_system_window_tabs() ! {
	return error('SystemWindowTabs initialization adapter unavailable')
}

pub fn (_ &MissingHost) dispatch(_ WindowCommand) ! {
	return error('native window command adapter unavailable')
}

pub fn (_ &MissingHost) render(_ Element) ! { return error('GPUI renderer adapter unavailable') }
