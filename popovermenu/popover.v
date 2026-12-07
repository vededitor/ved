// SPDX-License-Identifier: GPL-3.0-or-later
module popovermenu

import sync.arc

pub enum Anchor {
	top_left
	top_center
	top_right
	bottom_left
	bottom_center
	bottom_right
	left_center
	right_center
}

pub enum DispatchPhase {
	capture
	bubble
}

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Bounds {
pub:
	origin Point
	width  f32
	height f32
}

pub struct NativeOwner implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

pub fn (mut owner NativeOwner) drop() { owner.release(owner.id) }

pub struct NativeMenu {
pub:
	owner arc.Arc[NativeOwner]
	focus arc.Arc[NativeOwner]
}

pub struct MenuBuild {
pub mut:
	menus []arc.Arc[NativeMenu]
}

pub interface MenuBuilder {
	build(mut Platform) !MenuBuild
}

pub interface OpenHook {
	opened(mut Platform) !
}

pub interface ClickHandler {
	click(mut Platform) !
}

pub interface TooltipBuilder {
	build(mut Platform) !arc.Arc[NativeOwner]
}

pub struct MissingTooltipBuilder {}

pub fn (_ &MissingTooltipBuilder) build(mut _ Platform) !arc.Arc[NativeOwner] {
	return error('native tooltip view builder unavailable')
}

pub struct MissingMenuBuilder {}

pub fn (_ &MissingMenuBuilder) build(mut _ Platform) !MenuBuild {
	return error('native managed-view builder unavailable')
}

pub struct FocusChoice {
pub:
	owners []arc.Arc[NativeOwner]
}

pub struct Placement {
pub:
	anchor            Anchor
	attach            ?Anchor
	child_bounds      ?Bounds
	offset            Point
	window_margin     f32  = 8
	deferred_priority int  = 1
	occludes          bool = true
}

pub struct Trigger {
pub mut:
	id               string
	label            string
	tooltip          string
	cursor           string
	selected         bool
	tooltip_enabled  bool
	handlers         []arc.Arc[ClickHandler]
	tooltip_builders []arc.Arc[TooltipBuilder]
	native_elements  []arc.Arc[NativeOwner]
}

pub struct AnimationElement {
pub mut:
	element Trigger
}

pub fn (animation AnimationElement) on_click(handler arc.Arc[ClickHandler]) AnimationElement {
	mut result := animation
	result.element.handlers << handler
	return result
}

pub fn (animation AnimationElement) cursor_style(cursor string) AnimationElement {
	mut result := animation
	result.element.cursor = cursor
	return result
}

pub fn (animation AnimationElement) toggle_state(selected bool) AnimationElement {
	mut result := animation
	result.element.selected = selected
	return result
}

pub interface Platform {
	current_focus() FocusChoice
	contains_focused(focus_id u64) bool
	is_focused(focus_id u64) bool
	is_hovered(hitbox_id u64) bool
	rem_size() f32
	layout_bounds(layout_id u64) Bounds
mut:
	subscribe_dismiss(menu_id u64, callback Dismissal) !
	emit_dismiss(menu_id u64) !
	defer_focus(task DeferredFocus) !
	focus(focus_id u64)
	refresh()
	build_trigger(trigger Trigger, callback TriggerClick) !arc.Arc[NativeOwner]
	build_menu(menu arc.Arc[NativeMenu], placement Placement) !arc.Arc[NativeOwner]
	request_element_layout(element_id u64) !u64
	request_layout(menu_layout ?u64, child_layout ?u64, full_width bool) !u64
	prepaint(element_id u64)
	insert_hitbox(bounds Bounds) u64
	paint(element_id u64)
	on_toggle_mouse(callback ToggleMouse)
	stop_propagation()
}

// Native GPUI operations are mandatory adapter methods. This placeholder
// fails explicitly when a caller attempts to mount or dispatch a popover.
pub struct MissingPlatform {}

pub fn (_ &MissingPlatform) current_focus() FocusChoice { return FocusChoice{} }

pub fn (_ &MissingPlatform) contains_focused(_ u64) bool { return false }

pub fn (_ &MissingPlatform) is_focused(_ u64) bool { return false }

pub fn (_ &MissingPlatform) is_hovered(_ u64) bool { return false }

pub fn (_ &MissingPlatform) rem_size() f32 { return 16 }

pub fn (_ &MissingPlatform) layout_bounds(_ u64) Bounds { return Bounds{} }

pub fn (mut _ MissingPlatform) subscribe_dismiss(_ u64, _ Dismissal) ! {
	return error('GPUI dismiss subscription adapter unavailable')
}

pub fn (mut _ MissingPlatform) emit_dismiss(_ u64) ! {
	return error('GPUI dismiss emitter adapter unavailable')
}

pub fn (mut _ MissingPlatform) defer_focus(_ DeferredFocus) ! {
	return error('GPUI deferred frame adapter unavailable')
}

pub fn (mut _ MissingPlatform) focus(_ u64) { panic('GPUI focus adapter unavailable') }

pub fn (mut _ MissingPlatform) refresh() { panic('GPUI refresh adapter unavailable') }

pub fn (mut _ MissingPlatform) build_trigger(_ Trigger, _ TriggerClick) !arc.Arc[NativeOwner] {
	return error('GPUI trigger adapter unavailable')
}

pub fn (mut _ MissingPlatform) build_menu(_ arc.Arc[NativeMenu], _ Placement) !arc.Arc[NativeOwner] {
	return error('GPUI menu element adapter unavailable')
}

pub fn (mut _ MissingPlatform) request_element_layout(_ u64) !u64 {
	return error('GPUI element layout adapter unavailable')
}

pub fn (mut _ MissingPlatform) request_layout(_ ?u64, _ ?u64, _ bool) !u64 {
	return error('GPUI layout adapter unavailable')
}

pub fn (mut _ MissingPlatform) prepaint(_ u64) { panic('GPUI prepaint adapter unavailable') }

pub fn (mut _ MissingPlatform) insert_hitbox(_ Bounds) u64 {
	panic('GPUI hitbox adapter unavailable')
}

pub fn (mut _ MissingPlatform) paint(_ u64) { panic('GPUI paint adapter unavailable') }

pub fn (mut _ MissingPlatform) on_toggle_mouse(_ ToggleMouse) {
	panic('GPUI mouse dispatch adapter unavailable')
}

pub fn (mut _ MissingPlatform) stop_propagation() {
	panic('GPUI event propagation adapter unavailable')
}

// Rc<RefCell<...>> becomes a retained Arc plus an exclusive runtime borrow.
// No reference into a cell escapes a guarded operation. Source optional owners
// use zero/one-element arrays, allowing explicit moves through pop().
struct MenuCell implements Drop {
mut:
	busy  arc.Atomic[bool]
	menus []arc.Arc[NativeMenu]
}

fn (mut cell MenuCell) drop() {
	for cell.menus.len > 0 { drop_owned(cell.menus.pop()) }
	unsafe { cell.menus.free() }
	cell.busy.drop()
}

fn new_menu_cell() arc.Arc[MenuCell] { return arc.new(MenuCell{ busy: arc.new_atomic(false) }) }

fn acquire_menu(owner &arc.Arc[MenuCell]) &MenuCell {
	mut cell := unsafe { owner.get() }
	if !cell.busy.compare_and_swap(false, true) { panic('popover menu cell already borrowed') }
	return cell
}

struct MenuSnapshot implements Drop {
mut:
	items []arc.Arc[NativeMenu]
}

fn (mut snapshot MenuSnapshot) drop() {
	for snapshot.items.len > 0 { drop_owned(snapshot.items.pop()) }
	unsafe { snapshot.items.free() }
}

fn menu_snapshot(owner &arc.Arc[MenuCell]) MenuSnapshot {
	cell := acquire_menu(owner)
	defer { cell.busy.store(false) }
	mut result := []arc.Arc[NativeMenu]{}
	if cell.menus.len > 0 { result << cell.menus[0].clone() }
	return MenuSnapshot{ items: result }
}

fn replace_menu(owner &arc.Arc[MenuCell], menus []arc.Arc[NativeMenu]) {
	mut cell := acquire_menu(owner)
	defer { cell.busy.store(false) }
	for cell.menus.len > 0 { drop_owned(cell.menus.pop()) }
	cell.menus = menus
}

struct Binding {
	menu arc.Arc[MenuCell]
mut:
	builder arc.Arc[MenuBuilder]
	on_open []arc.Arc[OpenHook]
}

fn (binding &Binding) clone() Binding {
	return Binding{ menu: binding.menu.clone(), builder: binding.builder.clone(), on_open: clone_hooks(&binding.on_open) }
}

struct HandleCell implements Drop {
mut:
	busy     arc.Atomic[bool]
	bindings []Binding
}

fn (mut cell HandleCell) drop() {
	for cell.bindings.len > 0 { drop_owned(cell.bindings.pop()) }
	unsafe { cell.bindings.free() }
	cell.busy.drop()
}

pub struct PopoverMenuHandle {
	inner arc.Arc[HandleCell]
}

pub fn default_handle() PopoverMenuHandle {
	return PopoverMenuHandle{ inner: arc.new(HandleCell{ busy: arc.new_atomic(false) }) }
}

pub fn (handle &PopoverMenuHandle) clone() PopoverMenuHandle {
	return PopoverMenuHandle{ inner: handle.inner.clone() }
}

fn acquire_handle(handle &PopoverMenuHandle) &HandleCell {
	mut cell := unsafe { handle.inner.get() }
	if !cell.busy.compare_and_swap(false, true) { panic('popover handle cell already borrowed') }
	return cell
}

struct Bindings implements Drop {
mut:
	items []Binding
}

fn (mut bindings Bindings) drop() {
	for bindings.items.len > 0 { drop_owned(bindings.items.pop()) }
	unsafe { bindings.items.free() }
}

fn (handle &PopoverMenuHandle) bindings() Bindings {
	cell := acquire_handle(handle)
	defer { cell.busy.store(false) }
	mut result := []Binding{}
	if cell.bindings.len > 0 { result << cell.bindings[0].clone() }
	return Bindings{ items: result }
}

fn (handle &PopoverMenuHandle) bind(binding Binding) {
	mut cell := acquire_handle(handle)
	defer { cell.busy.store(false) }
	for cell.bindings.len > 0 { drop_owned(cell.bindings.pop()) }
	cell.bindings << binding
}

pub fn (handle &PopoverMenuHandle) show(mut platform Platform) ! {
	mut bindings := handle.bindings()
	defer { bindings.drop() }
	if bindings.items.len > 0 {
		show_menu(&bindings.items[0].builder, &bindings.items[0].menu, &bindings.items[0].on_open, mut platform)!
	}
}

pub fn (handle &PopoverMenuHandle) hide(mut platform Platform) ! {
	mut bindings := handle.bindings()
	defer { bindings.drop() }
	if bindings.items.len > 0 {
		mut menus := menu_snapshot(&bindings.items[0].menu)
		defer { menus.drop() }
		if menus.items.len > 0 { platform.emit_dismiss(menus.items[0].get().owner.get().id)! }
	}
}

pub fn (handle &PopoverMenuHandle) toggle(mut platform Platform) ! {
	if handle.is_deployed() { handle.hide(mut platform)! } else { handle.show(mut platform)! }
}

pub fn (handle &PopoverMenuHandle) is_deployed() bool {
	mut bindings := handle.bindings()
	defer { bindings.drop() }
	if bindings.items.len == 0 { return false }
	mut menus := menu_snapshot(&bindings.items[0].menu)
	defer { menus.drop() }
	return menus.items.len > 0
}

pub fn (handle &PopoverMenuHandle) is_focused(platform &Platform) bool {
	mut bindings := handle.bindings()
	defer { bindings.drop() }
	if bindings.items.len > 0 {
		mut menus := menu_snapshot(&bindings.items[0].menu)
		defer { menus.drop() }
		if menus.items.len > 0 { return platform.is_focused(menus.items[0].get().focus.get().id) }
	}
	return false
}

pub fn (handle &PopoverMenuHandle) refresh_menu(builder arc.Arc[MenuBuilder], mut platform Platform) ! {
	mut incoming := builder
	defer { incoming.drop() }
	mut cell := acquire_handle(handle)
	mut deployed := false
	if cell.bindings.len > 0 {
		cell.bindings[0].builder = incoming.clone()
		mut menus := menu_snapshot(&cell.bindings[0].menu)
		defer { menus.drop() }
		deployed = menus.items.len > 0
	}
	cell.busy.store(false)
	if deployed { handle.show(mut platform)! }
}

pub struct Dismissal {
	menu           arc.Arc[MenuCell]
	previous_focus FocusChoice
	menu_focus     arc.Arc[NativeOwner]
}

pub fn (callback &Dismissal) emit(mut platform Platform) {
	if platform.contains_focused(callback.menu_focus.get().id) && callback.previous_focus.owners.len > 0 {
		platform.focus(callback.previous_focus.owners[0].get().id)
	}
	replace_menu(&callback.menu, []arc.Arc[NativeMenu]{})
	platform.refresh()
}

pub struct DeferredFocus {
	focus arc.Arc[NativeOwner]
pub mut:
	frames_left int = 2
}

pub fn (mut task DeferredFocus) next_frame(mut platform Platform) bool {
	if task.frames_left <= 0 { return true }
	task.frames_left--
	if task.frames_left > 0 { return false }
	platform.focus(task.focus.get().id)
	return true
}

fn show_menu(builder &arc.Arc[MenuBuilder], menu &arc.Arc[MenuCell], on_open &[]arc.Arc[OpenHook], mut platform Platform) ! {
	previous := platform.current_focus()
	mut built := builder.get().build(mut platform)!
	if built.menus.len == 0 { return }
	assert built.menus.len == 1
	new_menu := built.menus.pop()
	platform.subscribe_dismiss(new_menu.get().owner.get().id, Dismissal{ menu: menu.clone(), previous_focus: previous, menu_focus: new_menu.get().focus.clone() })!
	// Since menus are rendered in a deferred fashion, their focus handles are
	// not linked in the dispatch tree until after the deferred draw callback
	// runs. We need to wait for that to happen before focusing it, so that
	// calling `contains_focused` on the parent's focus handle returns `true`
	// when the menu is focused. This prevents the pane's tab bar buttons from
	// flickering when opening popover menus.
	platform.defer_focus(DeferredFocus{ focus: new_menu.get().focus.clone() })!
	replace_menu(menu, [new_menu])
	platform.refresh()
	for i in 0 .. on_open.len { on_open[i].get().opened(mut platform)! }
}

fn clone_hooks(hooks &[]arc.Arc[OpenHook]) []arc.Arc[OpenHook] {
	mut result := []arc.Arc[OpenHook]{}
	for i in 0 .. hooks.len { result << hooks[i].clone() }
	return result
}

struct ChildBuilder implements Drop {
mut:
	triggers     []Trigger
	on_open      []arc.Arc[OpenHook]
	with_tooltip bool
}

fn (mut child ChildBuilder) drop() {
	for child.triggers.len > 0 { drop_owned(child.triggers.pop()) }
	for child.on_open.len > 0 { drop_owned(child.on_open.pop()) }
	unsafe {
		child.triggers.free()
		child.on_open.free()
	}
}

pub struct PopoverMenu {
mut:
	element_id      string
	child_builders  []ChildBuilder
	menu_builders   []arc.Arc[MenuBuilder]
	anchor_corner   Anchor
	attach_corner   ?Anchor
	content_offset  ?Point
	trigger_handles []PopoverMenuHandle
	open_hooks      []arc.Arc[OpenHook]
	is_full_width   bool
}

pub fn new(id string) PopoverMenu { return PopoverMenu{ element_id: id } }

pub fn (popover PopoverMenu) full_width(value bool) PopoverMenu {
	mut result := popover
	result.is_full_width = value
	return result
}

pub fn (popover PopoverMenu) menu(builder arc.Arc[MenuBuilder]) PopoverMenu {
	mut result := popover
	result.menu_builders = [builder]
	return result
}

pub fn (popover PopoverMenu) with_handle(handle PopoverMenuHandle) PopoverMenu {
	mut result := popover
	result.trigger_handles = [handle]
	return result
}

pub fn (popover PopoverMenu) trigger(trigger Trigger) PopoverMenu {
	mut result := popover
	result.child_builders = [ChildBuilder{ triggers: [trigger], on_open: clone_hooks(&result.open_hooks) }]
	return result
}

pub fn (popover PopoverMenu) trigger_with_tooltip(trigger Trigger, tooltip_builder arc.Arc[TooltipBuilder]) PopoverMenu {
	mut result := popover
	mut child_trigger := trigger
	child_trigger.tooltip_builders = [tooltip_builder]
	result.child_builders = [ChildBuilder{ triggers: [child_trigger], on_open: clone_hooks(&result.open_hooks), with_tooltip: true }]
	return result
}

pub fn (popover PopoverMenu) anchor(anchor Anchor) PopoverMenu {
	mut result := popover
	result.anchor_corner = anchor
	return result
}

pub fn (popover PopoverMenu) attach(attach Anchor) PopoverMenu {
	mut result := popover
	result.attach_corner = attach
	return result
}

pub fn (popover PopoverMenu) offset(offset Point) PopoverMenu {
	mut result := popover
	result.content_offset = offset
	return result
}

pub fn (popover PopoverMenu) on_open(hook arc.Arc[OpenHook]) PopoverMenu {
	mut result := popover
	result.open_hooks = [hook]
	return result
}

pub fn (popover &PopoverMenu) resolved_attach() Anchor {
	if corner := popover.attach_corner { return corner }
	return match popover.anchor_corner {
		.top_left { .bottom_left }
		.top_center { .bottom_center }
		.top_right { .bottom_right }
		.bottom_left { .top_left }
		.bottom_center { .top_center }
		.bottom_right { .top_right }
		.left_center { .left_center }
		.right_center { .right_center }
	}
}

pub fn (popover &PopoverMenu) resolved_offset(rem_size f32) Point {
	if offset := popover.content_offset { return offset }
	// Default offset = 4px padding + 1px border
	offset := f32(5) / 16 * rem_size
	return match popover.anchor_corner {
		.top_right, .bottom_right, .right_center { Point{offset, 0} }
		.top_left, .bottom_left, .left_center { Point{-offset, 0} }
		.top_center, .bottom_center { Point{} }
	}
}

pub fn (popover &PopoverMenu) id() string { return popover.element_id.clone() }

pub fn (popover &PopoverMenu) source_location() ?string { return none }

pub struct PopoverMenuElementState {
	menu arc.Arc[MenuCell]
pub mut:
	child_bounds ?Bounds
}

pub fn default_element_state() PopoverMenuElementState {
	return PopoverMenuElementState{ menu: new_menu_cell() }
}

pub fn (state &PopoverMenuElementState) clone() PopoverMenuElementState {
	return PopoverMenuElementState{ menu: state.menu.clone(), child_bounds: state.child_bounds }
}

pub struct TriggerClick {
	menu     arc.Arc[MenuCell]
	builders []arc.Arc[MenuBuilder]
	on_open  []arc.Arc[OpenHook]
}

pub fn (click &TriggerClick) run(mut platform Platform) ! {
	if click.builders.len > 0 {
		show_menu(&click.builders[0], &click.menu, &click.on_open, mut platform)!
	}
}

pub struct PopoverMenuFrameState {
pub:
	layout_id       u64
	child_layout_id ?u64
	placement       ?Placement
mut:
	child_elements []arc.Arc[NativeOwner]
	menu_elements  []arc.Arc[NativeOwner]
	menu_handle    arc.Arc[MenuCell]
}

struct NativeElements implements Drop {
mut:
	items []arc.Arc[NativeOwner]
}

fn (mut elements NativeElements) drop() {
	for elements.items.len > 0 { drop_owned(elements.items.pop()) }
	unsafe { elements.items.free() }
}

fn (mut elements NativeElements) take() []arc.Arc[NativeOwner] {
	mut result := []arc.Arc[NativeOwner]{}
	for elements.items.len > 0 { result << elements.items.pop() }
	return result
}

pub fn (mut popover PopoverMenu) request_layout(global_id ?u64, mut state PopoverMenuElementState, mut platform Platform) !PopoverMenuFrameState {
	if global_id == none { return error('popover requires a global element id') }
	mut menu_elements := NativeElements{}
	defer { menu_elements.drop() }
	mut child_elements := NativeElements{}
	defer { child_elements.drop() }
	mut menu_layout := ?u64(none)
	mut child_layout := ?u64(none)
	mut placement := ?Placement(none)
	mut menus := menu_snapshot(&state.menu)
	defer { menus.drop() }
	open := menus.items.len > 0
	if open {
		offset := popover.resolved_offset(platform.rem_size())
		// The offset is doubled on purpose. This used to add it twice, and
		// callers picked their offsets with that in mind.
		position := if state.child_bounds != none {
			Placement{ anchor: popover.anchor_corner, attach: popover.resolved_attach(), child_bounds: state.child_bounds, offset: Point{offset.x * 2, offset.y * 2} }
		} else {
			Placement{ anchor: popover.anchor_corner, offset: offset }
		}
		menu_elements.items << platform.build_menu(menus.items[0].clone(), position)!
		menu_layout = platform.request_element_layout(menu_elements.items[0].get().id)!
		placement = position
	}
	if popover.child_builders.len > 0 {
		mut child := popover.child_builders.pop()
		defer { child.drop() }
		mut trigger := child.triggers.pop()
		trigger.selected = open
		if child.with_tooltip { trigger.tooltip_enabled = !open && popover.menu_builders.len > 0 }
		mut builders := []arc.Arc[MenuBuilder]{}
		if popover.menu_builders.len > 0 { builders << popover.menu_builders[0].clone() }
		child_elements.items << platform.build_trigger(trigger, TriggerClick{ menu: state.menu.clone(), builders: builders, on_open: clone_hooks(&child.on_open) })!
		child_layout = platform.request_element_layout(child_elements.items[0].get().id)!
	}
	if popover.trigger_handles.len > 0 {
		handle := popover.trigger_handles.pop()
		if popover.menu_builders.len > 0 {
			handle.bind(Binding{ menu: state.menu.clone(), builder: popover.menu_builders[0].clone(), on_open: clone_hooks(&popover.open_hooks) })
		}
		drop_owned(handle)
	}
	layout_id := platform.request_layout(menu_layout, child_layout, popover.is_full_width)!
	return PopoverMenuFrameState{ layout_id: layout_id, child_layout_id: child_layout, placement: placement, child_elements: child_elements.take(), menu_elements: menu_elements.take(), menu_handle: state.menu.clone() }
}

pub struct PrepaintState {
pub:
	hitbox ?u64
}

pub fn (mut popover PopoverMenu) prepaint(global_id ?u64, mut state PopoverMenuElementState, frame &PopoverMenuFrameState, mut platform Platform) !PrepaintState {
	if global_id == none { return error('popover requires a global element id') }
	for i in 0 .. frame.child_elements.len { platform.prepaint(frame.child_elements[i].get().id) }
	for i in 0 .. frame.menu_elements.len { platform.prepaint(frame.menu_elements[i].get().id) }
	if layout := frame.child_layout_id {
		bounds := platform.layout_bounds(layout)
		state.child_bounds = bounds
		return PrepaintState{ hitbox: platform.insert_hitbox(bounds) }
	}
	return PrepaintState{}
}

pub struct ToggleMouse {
	menu   arc.Arc[MenuCell]
	hitbox u64
}

pub fn (callback &ToggleMouse) dispatch(phase DispatchPhase, mut platform Platform) ! {
	if phase == .bubble && platform.is_hovered(callback.hitbox) {
		mut menus := menu_snapshot(&callback.menu)
		defer { menus.drop() }
		if menus.items.len > 0 { platform.emit_dismiss(menus.items[0].get().owner.get().id)! }
		platform.stop_propagation()
	}
}

pub fn (mut popover PopoverMenu) paint(mut frame PopoverMenuFrameState, child_hitbox ?u64, mut platform Platform) {
	for frame.child_elements.len > 0 {
		mut element := frame.child_elements.pop()
		platform.paint(element.get().id)
		element.drop()
	}
	if frame.menu_elements.len > 0 {
		mut element := frame.menu_elements.pop()
		platform.paint(element.get().id)
		element.drop()
		if hitbox := child_hitbox {
			// Mouse-downing outside the menu dismisses it, so we don't
			// want a click on the toggle to re-open it.
			platform.on_toggle_mouse(ToggleMouse{ menu: frame.menu_handle.clone(), hitbox: hitbox })
		}
	}
}
