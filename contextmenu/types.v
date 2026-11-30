// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Translated from context_menu.rs at the recorded pin.
module contextmenu

import sync.arc

pub const context_menu_min_width = f32(200)

pub enum ItemKind {
	separator
	header
	label
	entry
	custom_entry
	embedded_view
	submenu
}

pub enum IconPosition {
	start
	end
}

pub enum IconSize {
	small
	x_small
	medium
	large
}

pub enum Color {
	default_color
	muted
	disabled
	accent
}

pub enum DocumentationSide {
	left
	right
}

pub enum Spacing {
	dense
	extra_dense
	sparse
}

pub enum HoverTarget {
	none
	main_menu
	submenu
}

pub enum SubmenuOpenTrigger {
	pointer
	keyboard
}

pub enum HandleKind {
	focus
	subscription
	action
	callback
	view
}

pub enum SubscriptionKind {
	blur
	inert_blur
	focus_in
	submenu_dismiss
}

pub enum HandlerKind {
	external_callback
	dispatch
	link
}

pub enum EffectKind {
	refresh
	notify
	dismiss
	focus
	dispatch
	propagate
}

pub enum TaskKind {
	dispatch_after_cancel
	rebuild_parent
	leave_empty_submenu
}

pub enum NodeKind {
	div
	h_flex
	v_flex
	list
	list_item
	separator
	sub_header
	label
	icon
	key_binding
	icon_button
	canvas
	native_view
	entity
	anchored
	deferred
	with_rem_size
}

pub enum Role {
	none
	menu
	menu_item
	menu_item_check_box
}

pub enum EventKind {
	click
	hover
	mouse_down
	mouse_up
	mouse_down_out
	layout
	select_first
	select_last
	select_next
	select_previous
	select_submenu_child
	select_submenu_parent
	confirm
	secondary_confirm
	cancel
	end_slot
	action_dispatch
	blur
	focus_in
	dismiss
}

pub enum CallbackKind {
	menu_action
	custom_click
	entry_click
	end_slot_click
	documentation_hover
	root_entry_hover
	child_entry_hover
	submenu_trigger_hover
	submenu_trigger_click
	submenu_mouse_down
	submenu_mouse_up
	submenu_container_hover
	menu_hover
	mouse_down_out
	measure_menu
	measure_aside
	measure_trigger
	measure_submenu
}

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Size {
pub:
	width  f32
	height f32
}

pub struct Bounds {
pub:
	origin Point
	size   Size
}

pub struct Toggle {
pub:
	position IconPosition
	checked  bool
}

pub enum LengthUnit {
	pixels
	rems
	fraction
}

pub struct DefiniteLength {
pub:
	unit  LengthUnit
	value f32
}

pub struct Action implements Owned, IClone {
pub:
	name       string
	payload    string
	leases     []NativeHandle
	partial_eq fn (&Action, &Action) bool = canonical_action_equal
}

pub struct Handler implements Owned, IClone {
pub:
	kind     HandlerKind
	callback fn (u64, ?u64, mut Host) ! = noop_handler
	captures []NativeHandle
	actions  []Action
}

pub struct Renderer implements Owned, IClone {
pub:
	callback fn (u64, mut Host) !Element = missing_renderer
	captures []NativeHandle
}

pub struct Builder implements Owned, IClone {
pub:
	callback fn (ContextMenu, &Builder, mut Host) !ContextMenu = missing_builder
	captures []NativeHandle
	data     string
}

pub struct DocumentationAside implements Owned, IClone {
pub:
	side   DocumentationSide
	render Renderer
}

pub struct ContextMenuEntry implements Owned, IClone {
pub mut:
	toggle                 ?Toggle
	label                  string
	icon                   string
	custom_icon_path       string
	custom_icon_svg        string
	has_custom_icon_path   bool
	has_custom_icon_svg    bool
	icon_position          IconPosition
	icon_size              IconSize = .small
	icon_color             ?Color
	handler                Handler
	secondary_handler      []Handler
	action                 []Action
	disabled               bool
	documentation_aside    []DocumentationAside
	end_slot_icon          string
	end_slot_title         string
	end_slot_handler       []Handler
	show_end_slot_on_hover bool
}

pub struct ContextMenuSubmenu implements Owned, IClone {
pub mut:
	id             string
	has_id         bool
	label          string
	trigger_render []Renderer
	icon           string
	icon_color     ?Color
	disabled       bool
	builder        Builder
}

pub struct ContextMenuItem implements Owned, IClone {
pub:
	kind ItemKind
pub mut:
	text                string
	entry               ContextMenuEntry
	submenu             ContextMenuSubmenu
	entry_render        Renderer
	handler             Handler
	selectable          bool
	documentation_aside []DocumentationAside
	view                []NativeHandle
}

pub struct NativeHandle implements Owned, IClone, Drop {
	resource arc.Arc[NativeResource]
pub:
	id   u64
	kind HandleKind
}

struct NativeResource implements Owned, Drop {
	id      u64
	kind    HandleKind
	release fn (HandleKind, u64) @[required]
}

pub struct MenuRef implements Owned, IClone, Drop {
	core arc.Arc[MenuCore]
pub:
	id u64
}

pub struct WeakMenu implements Owned, IClone, Drop {
	core arc.Weak[MenuCore]
pub:
	id u64
}

struct MenuCore implements Owned, Drop {
mut:
	state shared MenuStorage
}

struct MenuStorage {
mut:
	values []ContextMenu
}

struct OpenSubmenu implements Owned {
mut:
	item_index   int
	entity       MenuRef
	subscription NativeHandle
}

struct SelectedAside implements Owned {
	index int
	aside DocumentationAside
}

struct Geometry implements Owned, IClone, Drop {
	core arc.Arc[GeometryCore]
}

struct GeometryCore implements Owned, Drop {
mut:
	state shared GeometryData
}

struct GeometryData {
mut:
	menu     ?Bounds
	submenu  ?Bounds
	aside    map[int]Bounds
	triggers map[int]Bounds
}

pub struct ContextMenu implements Owned {
pub mut:
	builder                    []Builder
	items                      []ContextMenuItem
	focus_handle               []NativeHandle
	action_context             []NativeHandle
	selected_index             ?int
	delayed                    bool
	clicked                    bool
	end_slot_action            []Action
	key_context                string = 'menu'
	on_blur_subscription       []NativeHandle
	keep_open_on_confirm       bool
	rebuild_parent_on_confirm  bool
	fixed_width                ?DefiniteLength
	spacing                    Spacing
	main_menu                  []WeakMenu
	documentation_aside        []SelectedAside
	submenu_state              []OpenSubmenu
	hover_target               HoverTarget = .main_menu
	submenu_depth              int
	submenu_trigger_mouse_down bool
	content_focus_handle       []NativeHandle
	ignore_blur_until          ?i64
	suppress_focus_selection   bool
	identity                   []WeakMenu
	geometry                   []Geometry
}

pub struct SubscriptionRequest implements Owned {
pub:
	kind   SubscriptionKind
	target u64
	menu   WeakMenu
}

pub struct Effect implements Owned {
pub:
	kind   EffectKind
	target u64
	action []Action
}

pub struct DeferredTask implements Owned {
pub:
	kind     TaskKind
	due_ms   i64
	menu     WeakMenu
	child_id u64
	action   []Action
}

pub struct Host implements Owned {
pub:
	create         fn (HandleKind) !NativeHandle          = missing_create
	subscribe      fn (SubscriptionRequest) !NativeHandle = missing_subscribe
	effect         fn (Effect) !              = missing_effect
	binding        fn (&Action, ?u64) !string = missing_binding
	contains_focus fn (u64, u64) bool         = same_focus
pub mut:
	now_ms                  i64
	a11y_enabled            bool
	focused                 u64
	mouse_position          Point
	viewport_size           Size   = Size{ width: 1280, height: 800 }
	rem_size                f32    = 16
	ui_font_size            f32    = 14
	ui_font_family          string = 'system-ui'
	comfortable_line_height f32    = 1.3
	tasks                   []DeferredTask
	detached_subscriptions  []NativeHandle
	next_entity_id          u64 = 1
}

pub struct Event implements Owned {
pub:
	kind        EventKind
	hovered     bool
	left_button bool
	position    Point
	bounds      Bounds
	action      []Action
}

pub struct Style implements Owned {
pub mut:
	inset                      bool
	spacing                    Spacing
	disabled                   bool
	selectable                 bool = true
	selected                   bool
	role                       Role
	active_descendant          bool
	aria_checked               ?bool
	aria_label                 string
	keyboard_shortcut          string
	group                      string
	visible_on_hover           string
	color                      Color
	icon_size                  IconSize
	invisible                  bool
	truncate                   bool
	occlude                    bool
	relative                   bool
	absolute                   bool
	top                        ?f32
	left                       ?f32
	width                      ?f32
	definite_width             ?DefiniteLength
	height                     ?f32
	min_width                  ?f32
	max_width_rem              ?f32
	max_height                 ?f32
	gap                        f32
	margin_left                f32
	margin_right               f32
	padding                    f32
	full_width                 bool
	full_size                  bool
	flex_none                  bool
	flex_one                   bool
	flex_row                   bool
	shrink_zero                bool
	justify_between            bool
	justify_end                bool
	overflow_hidden            bool
	overflow_x_hidden          bool
	overflow_y_scroll          bool
	input_modality_independent bool
	right_full                 bool
	left_full                  bool
	font_size                  f32
	font_family                string
	line_height                f32
	elevation                  int
	debug_selector             string
	key_context                string
	button_square              bool
	button_subtle              bool
	anchor_local               bool
	attach_top_right           bool
	anchor_top_left            bool
	attach_bounds              Bounds
	offset                     Point
	window_margin              f32
	priority                   int
}

pub struct EventBinding implements Owned {
pub:
	kind     CallbackKind
	event    EventKind
	index    int
	menu     []WeakMenu
	handler  []Handler
	context  []NativeHandle
	aside    []DocumentationAside
	geometry []Geometry
	action   []Action
	disabled bool
}

pub struct Element implements Owned {
pub mut:
	kind            NodeKind
	id              string
	index           int
	text            string
	icon_source     string
	style           Style
	children        []Element
	start_slot      []Element
	end_slot        []Element
	bindings        []EventBinding
	native          []NativeHandle
	menus           []MenuRef
	tooltip_title   string
	tooltip_action  []Action
	tooltip_context []NativeHandle
}
