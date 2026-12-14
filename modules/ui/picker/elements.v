module picker

pub enum ElementKind {
	div
	hflex
	canvas
	checkbox
	label
	key_binding
	divider
	uniform_list
	list
	native
	button
	icon_button
	popover_menu
	context_menu
	menu_header
	menu_entry
}

pub enum ListSizing {
	auto
	infer
}

pub enum Elevation {
	none
	modal_surface
}

pub struct Style {
pub:
	full_width       bool
	padding_rem      f32
	justify_between  bool
	border_top_1     bool
	accent           bool
	small_icon       bool
	vertical         bool
	margin_x_rem     f32
	key_size_px      f32
	selected_tinted_accent bool
	toggle_at_end    bool
	attach_top_right bool
	anchor_bottom_right bool
	offset_px        Point
	cursor_pointer   bool
	ghost_hover      bool
	gap              int
	full_size        bool
	absolute         bool
	top_zero         bool
	left_zero        bool
	border_variant   bool
	border_bottom_1  bool
	padding_y_px     f32
	padding_y_rem    f32
	padding_y_unit_1 bool
	fill             bool
	elevation        Elevation
	flex_grow_1      bool
	sizing           ListSizing
}

// This owned tree is the typed IntoElement boundary. An application adapter
// turns its primitive nodes into GPUI widgets and routes Binding invocations.
pub struct Element implements IClone {
pub:
	kind     ElementKind
	id       string
	index    int
	text     string
	style    Style
	selected bool
	count    int
pub mut:
	children []Element
	bindings []Binding
	objects  []Object
}

pub enum BindingKind {
	click
	right_mouse_up
	left_mouse_down
	hover
	checkbox_click
	canvas_layout
	canvas_paint
	tooltip
	visible_range
	item_processor
	footer_click
	footer_tooltip
	build_menu
	menu_action
}

pub struct UiEvent {
pub:
	secondary bool
	platform  bool
	hovered   bool
	bounds    Bounds
	index     int
	start     int
	end       int
}

pub struct Binding implements IClone {
pub:
	kind  BindingKind
	index int
	view  WeakPicker
mut:
	action   Action
	items    []PickerAction
	backend  Environment
	trackers []BoundsTracker
	focus    []Object
}

fn (view &Picker) binding(kind BindingKind, index int) Binding {
	return Binding{ kind: kind, index: index, view: view.downgrade(), backend: view.owner.get().backend.clone() }
}

pub fn (binding &Binding) dispatch(event UiEvent) ![]Element {
	match binding.kind {
		.canvas_layout {
			if binding.trackers.len != 1 {
				return error('picker canvas binding lost its bounds owner')
			}
			binding.trackers[0].set_item_bounds(binding.index, event.bounds)
			return []Element{}
		}
		.canvas_paint { return []Element{} }
		.left_mouse_down {
			binding.backend.call(NativeCall{ op: .prevent_default })!
			return []Element{}
		}
		.tooltip { return [binding.render_tooltip()!] }
		.footer_tooltip { return [binding.footer_tooltip()!] }
		.build_menu { return [binding.build_menu()!] }
		.menu_action {
			binding.dispatch_menu_action()!
			return []Element{}
		}
		else {}
	}
	if view := binding.view.upgrade() {
		defer { drop_owned(view) }
		match binding.kind {
			.footer_click { view.dispatch_action(binding.action, false)! }
			.click { view.handle_click(binding.index, event.secondary)! }
			.right_mouse_up { view.handle_click(binding.index, event.platform)! }
			.hover {
				if event.hovered {
					view.set_hovered_index(binding.index)!
					view.notify()!
				}
			}
			.checkbox_click {
				// Stop the containing row from toggling this item a second time.
				view.native(NativeCall{ op: .stop_propagation })!
				view.delegate().toggle_item_selected(&view, binding.index)!
				view.notify()!
			}
			.visible_range {
				mut result := []Element{}
				for index in event.start .. event.end { result << view.render_element(index)! }
				return result
			}
			.item_processor { return [view.render_element(event.index)!] }
			else {}
		}
	}
	return []Element{}
}

fn (binding &Binding) render_tooltip() !Element {
	if binding.focus.len != 1 { return error('picker tooltip requires its captured focus handle') }
	mut select_reply := binding.backend.call(NativeCall{ op: .key_binding, object: binding.focus[0].raw(), action: .multi_select_next })!
	select_key := take_object(mut select_reply, 'KeyBinding(MultiSelectNext)')!
	mut open_reply := binding.backend.call(NativeCall{ op: .key_binding, object: binding.focus[0].raw(), action: .confirm })!
	open_key := take_object(mut open_reply, 'KeyBinding(Confirm)')!
	return Element{
		kind:     .hflex
		style:    Style{ gap: 2 }
		children: [
			Element{
				kind:     .hflex
				style:    Style{ gap: 1 }
				children: [
					Element{ kind: .key_binding, objects: [select_key] },
					Element{ kind: .label, text: 'Select' },
				]
			},
			Element{ kind: .divider, id: 'vertical' },
			Element{
				kind:     .hflex
				style:    Style{ gap: 1 }
				children: [
					Element{ kind: .key_binding, objects: [open_key] },
					Element{ kind: .label, text: 'Open' },
				]
			},
		]
	}
}

pub fn (view &Picker) render_element(index int) !Element {
	selectable := index < view.delegate().match_count(view)! && view.delegate().can_select(view, index)!
	supports := view.delegate().supports_multi_select(view)!
	selected := supports && view.delegate().is_item_selected(view, index)!
	active := supports && view.snapshot().select_instead_of_open
	mut checkbox_item := []Element{}
	if active && selectable {
		checkbox := view.render_multi_select_indicator(index, selected)
		checkbox_item = view.delegate().render_match_with_checkbox(view, index, index == view.delegate().selected_index(view)!, checkbox)!
	}
	fallback := active && selectable && checkbox_item.len == 0
	focus := view.focus_handle()!
	defer { drop_owned(focus) }
	mut bindings := []Binding{}
	if active && selectable {
		mut tooltip := view.binding(.tooltip, index)
		tooltip.focus << focus.clone()
		bindings << tooltip
	}
	mut canvas := view.binding(.canvas_layout, index)
	canvas.trackers << view.bounds_tracker()
	mut children := [Element{
		kind:     .canvas
		style:    Style{ full_size: true, absolute: true, top_zero: true, left_zero: true }
		bindings: [
			canvas,
			view.binding(.canvas_paint, index),
		]
	}]
	if !view.delegate().select_on_hover(view)! { bindings << view.binding(.left_mouse_down, index) }
	bindings << view.binding(.click, index)
	// macOS maps Ctrl-click to right-button events. This alternate route uses
	// the platform modifier, allowing the Ctrl-held tab switcher to be clicked.
	bindings << view.binding(.right_mouse_up, index)
	if view.delegate().select_on_hover(view)! { bindings << view.binding(.hover, index) }
	if checkbox_item.len > 0 {
		children << checkbox_item.pop()
	} else {
		mut items := []Element{}
		if supports && fallback { items << view.render_multi_select_indicator(index, selected) }
		mut matches := view.delegate().render_match(view, index, index == view.delegate().selected_index(view)!)!
		if matches.len > 0 { items << matches.pop() }
		if supports {
			children << Element{ kind: .hflex, children: items }
		} else if items.len > 0 {
			children << items.pop()
		}
	}
	separators := view.delegate().separators_after_indices(view)!
	has_separator := index in separators
	return Element{
		kind:     .div
		id:       'item'
		index:    index
		style:    Style{
			cursor_pointer:  selectable
			ghost_hover:     fallback
			border_variant:  has_separator
			border_bottom_1: has_separator
			padding_y_px:    if has_separator { f32(-1) } else { f32(0) }
		}
		children: children
		bindings: bindings
	}
}

pub fn (view &Picker) render_multi_select_indicator(index int, selected bool) Element {
	return Element{
		kind:     .checkbox
		id:       'picker-multi-select-checkbox'
		index:    index
		selected: selected
		style:    Style{ fill: true, elevation: .modal_surface }
		bindings: [view.binding(.checkbox_click, index)]
	}
}

pub fn (view &Picker) render_element_container() !Element {
	sizing := if view.fill_height() { ListSizing.auto } else { ListSizing.infer }
	container := view.container_object()
	if view.snapshot().container_kind == .uniform_list {
		return Element{
			kind:     .uniform_list
			id:       'candidates'
			count:    view.delegate().match_count(view)!
			style:    Style{ sizing: sizing, flex_grow_1: true, padding_y_unit_1: true }
			objects:  [container]
			bindings: [view.binding(.visible_range, 0)]
		}
	}
	spacing := (view.native(NativeCall{ op: .spacing_base_04_rem })!).scalar
	return Element{
		kind:     .list
		style:    Style{ sizing: sizing, flex_grow_1: true, padding_y_rem: spacing }
		objects:  [container]
		bindings: [view.binding(.item_processor, 0)]
	}
}
