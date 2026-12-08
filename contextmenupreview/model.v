// SPDX-License-Identifier: GPL-3.0-or-later
module contextmenupreview

import sync.arc

pub struct PreviewAction implements Owned, IClone {}

pub fn (action &PreviewAction) name() string { return 'context_menu_preview::PreviewAction' }

pub enum Example {
	standard
	persistent
	submenu
	removal
	parent_refresh
	nested
	content
	placement
}

pub const all_examples = [Example.standard, .persistent, .submenu, .removal, .parent_refresh, .nested,
	.content, .placement]!

pub fn (example Example) title() string {
	return match example {
		.standard { 'Standard menus' }
		.persistent { 'Persistent menus' }
		.submenu { 'Persistent submenus' }
		.removal { 'Removing submenu entries' }
		.parent_refresh { 'Refreshing the parent' }
		.nested { 'Nested menus' }
		.content { 'Content, width, and spacing' }
		.placement { 'Placement and right-click menus' }
	}
}

pub enum TriggerState {
	enabled
	disabled
	removed
}

pub struct ExampleValues implements Owned, IClone {
pub mut:
	archived      bool
	confirmations u64
	filters       []string
	trigger_moved bool
	trigger_state TriggerState
}

pub fn default_values() ExampleValues {
	return ExampleValues{ filters: ['Assigned to me', 'In progress', 'Updated today'] }
}

struct FocusData implements Drop {
	id      u64
	release fn (u64) @[required]
}

@[markused]
fn (mut data FocusData) drop() { data.release(data.id) }

pub struct FocusHandle implements Owned, IClone, Drop {
mut:
	owner arc.Arc[FocusData]
}

pub fn new_focus(id u64, release fn (u64)) FocusHandle {
	return FocusHandle{ owner: arc.new(FocusData{ id: id, release: release }) }
}

pub fn (focus &FocusHandle) clone() FocusHandle { return FocusHandle{ owner: focus.owner.clone() } }

pub fn (focus &FocusHandle) id() u64 { return focus.owner.get().id }

@[markused]
pub fn (mut focus FocusHandle) drop() { focus.owner.drop() }

struct PreviewState {
mut:
	values ExampleValues
}

struct PreviewCore {
	example Example
	focus   FocusHandle
mut:
	state shared PreviewState
}

pub struct MenuPreview implements Owned, IClone, Drop {
mut:
	core arc.Arc[PreviewCore]
}

pub struct WeakPreview implements Owned, IClone, Drop {
mut:
	core arc.Weak[PreviewCore]
}

pub struct Host implements Owned {
pub:
	create_focus fn () !FocusHandle = missing_focus
	notify       fn (u64) !         = missing_notify
}

fn missing_focus() !FocusHandle { return error('missing GPUI focus_handle adapter') }

fn missing_notify(_ u64) ! { return error('missing GPUI notify adapter') }

pub fn new_preview(example Example, host &Host) !MenuPreview {
	focus := host.create_focus()!
	return MenuPreview{ core: arc.new(PreviewCore{ example: example, focus: focus, state: PreviewState{ values: default_values() } }) }
}

pub fn (preview &MenuPreview) clone() MenuPreview {
	return MenuPreview{ core: preview.core.clone() }
}

pub fn (preview &MenuPreview) example() Example { return preview.core.get().example }

pub fn (preview &MenuPreview) focus() FocusHandle { return preview.core.get().focus.clone() }

pub fn (preview &MenuPreview) values() ExampleValues {
	core := preview.core.get()
	rlock core.state {
		return core.state.values.clone()
	}
}

pub fn (preview &MenuPreview) strong_count() u64 { return preview.core.strong_count() }

pub fn (preview &MenuPreview) downgrade() WeakPreview {
	return WeakPreview{ core: preview.core.downgrade() }
}

pub fn (weak &WeakPreview) expired() bool {
	if owner := weak.core.upgrade() { return !consume_upgraded_owner(owner) }
	return true
}

fn consume_upgraded_owner(owner arc.Arc[PreviewCore]) bool { return owner.strong_count() > 0 }

pub fn (weak &WeakPreview) clone() WeakPreview { return WeakPreview{ core: weak.core.clone() } }

@[markused]
pub fn (mut preview MenuPreview) drop() { preview.core.drop() }

@[markused]
pub fn (mut weak WeakPreview) drop() { weak.core.drop() }

pub enum Operation {
	no_op
	toggle_archived
	remove_filter
	move_trigger
	disable_trigger
	remove_trigger
}

pub struct Handler implements Owned, IClone {
	preview   MenuPreview
	operation Operation
	filter    string
}

pub fn handler(preview &MenuPreview, operation Operation, filter string) Handler {
	return Handler{ preview: preview.clone(), operation: operation, filter: filter }
}

pub fn (callback &Handler) run(host &Host) ! {
	core := callback.preview.core.get()
	lock core.state {
		apply_update(mut core.state.values, callback.operation, &callback.filter)
		core.state.values.confirmations++
	}
	host.notify(core.focus.id())!
}

fn apply_update(mut values ExampleValues, operation Operation, filter &string) {
	match operation {
		.no_op {}
		.toggle_archived { values.archived = !values.archived }
		.remove_filter {
			mut remaining := []string{}
			for item in &values.filters { if *item != *filter { remaining << item.clone() } }
			values.filters = remaining
		}
		.move_trigger { values.trigger_moved = !values.trigger_moved }
		.disable_trigger { values.trigger_state = .disabled }
		.remove_trigger { values.trigger_state = .removed }
	}
}

pub fn (preview &MenuPreview) dispatch_preview_action(host &Host) ! {
	core := preview.core.get()
	lock core.state {
		core.state.values.confirmations++
	}
	host.notify(core.focus.id())!
}

pub enum Spacing {
	dense
	extra_dense
	sparse
}

pub enum Anchor {
	top_left
	top_right
	bottom_left
	bottom_right
}

pub enum IconPosition {
	start
	end
}

pub enum Color {
	default_
	muted
	disabled
	accent
	success
}

pub enum DocumentationSide {
	left
	right
}

pub enum ElementKind {
	div
	h_flex
	v_flex
	label
	icon
	popover
	button
	right_click_surface
	example_group
	single_example
}

pub struct Style implements Copy {
pub:
	width_full      bool
	flex            bool
	self_start      bool
	wrap            bool
	justify_between bool
	items_center    bool
	justify_center  bool
	height_pixels   f32
	border_width    f32
	theme_border    bool
	rounded_medium  bool
	gap             f32
	padding         f32
	color           Color
	small           bool
	outlined        bool
}

pub struct Element implements Owned {
pub:
	kind           ElementKind
	id             string
	text           string
	debug_selector string
	style          Style
	children       []Element
	triggers       []Trigger
	focus_owners   []FocusHandle
	action_owners  []MenuPreview
}

pub struct Documentation implements Owned {
pub:
	side    DocumentationSide
	element Element
}

pub enum ItemKind {
	header
	label
	separator
	entry
	submenu
	custom_row
	custom_entry
	action
}

pub struct Toggle implements Copy {
pub:
	position IconPosition
	checked  bool
}

pub struct MenuItem implements Owned {
pub mut:
	kind              ItemKind
	text              string
	disabled          bool
	toggle            ?Toggle
	icon              string
	icon_position     IconPosition
	icon_color        Color
	handlers          []Handler
	submenus          []Builder
	custom_trigger    []Element
	custom_content    []Element
	documentation     []Documentation
	id                string
	end_slot_icon     string
	end_slot_title    string
	end_slot_handlers []Handler
	end_slot_on_hover bool
	action_name       string
}

pub enum BuilderKind {
	main
	filters
	ordinary
	disabled
	removal
	parent_filters
	nested_status
	placement
}

pub struct Builder implements Owned, IClone {
	preview    MenuPreview
	kind       BuilderKind
	spacing    Spacing
	width      ?f32
	persistent bool
}

pub struct Menu implements Owned {
pub mut:
	items                     []MenuItem
	persistent                bool
	keep_open_on_confirm      bool
	rebuild_parent_on_confirm bool
	spacing                   Spacing
	width                     ?f32
	focus_owners              []FocusHandle
	end_slot_action           bool
pub:
	builder Builder
}

pub fn (builder &Builder) build() Menu {
	menu := Menu{ builder: builder.clone(), spacing: builder.spacing, width: builder.width, persistent: builder.persistent }
	return match builder.kind {
		.main { build_menu(menu, &builder.preview) }
		.filters { filter_entries(menu, &builder.preview) }
		else { build_submenu(menu, builder) }
	}
}

pub fn (item &MenuItem) open_submenu() !Menu {
	if item.disabled || item.submenus.len == 0 { return error('submenu is unavailable') }
	return item.submenus[0].build()
}

pub fn (item &MenuItem) confirm(host &Host) ! {
	if item.disabled || item.handlers.len == 0 { return error('entry is not selectable') }
	item.handlers[0].run(host)!
}

pub fn open_menu(preview &MenuPreview, spacing Spacing, width ?f32) Menu {
	builder := Builder{
		preview:    preview.clone()
		kind:       .main
		spacing:    spacing
		width:      width
		persistent: preview.example() in [
			.persistent,
			.parent_refresh,
		]
	}
	mut menu := builder.build()
	set_menu_options(mut menu, preview.example() in [.persistent, .parent_refresh], spacing, width)
	return menu
}

fn set_menu_options(mut menu Menu, persistent bool, spacing Spacing, width ?f32) {
	menu.persistent = persistent
	menu.spacing = spacing
	menu.width = width
}

pub struct Trigger implements Owned {
pub:
	label       string
	spacing     Spacing
	width       ?f32
	anchor      Anchor
	attach      Anchor
	preview     MenuPreview
	right_click bool
}

pub fn trigger(label string, spacing Spacing, width ?f32, anchor Anchor, preview &MenuPreview) Trigger {
	return Trigger{
		label:   label
		spacing: spacing
		width:   width
		anchor:  anchor
		attach:  if anchor == .top_right {
			Anchor.bottom_right
		} else {
			Anchor.bottom_left
		}
		preview: preview.clone()
	}
}

pub fn (trigger &Trigger) open() Menu {
	return open_menu(&trigger.preview, trigger.spacing, trigger.width)
}
