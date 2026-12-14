// SPDX-License-Identifier: Apache-2.0
// Modified V translation of crates/gpui/src/window.rs (the pinned source is recorded in docs).
module gpuiwindow

import json2

pub fn (mut window Window) mark_view_dirty(view_id u64) {
	path := window.rendered_frame.dispatch_tree.view_path(view_id)
	// Mark ancestors until an already dirty ancestor: its parents are already dirty.
	for i := path.len - 1; i >= 0; i-- {
		id := path[i]
		if id in window.render.dirty_views { break }
		window.render.dirty_views[id] = true
	}
}

pub fn (mut window Window) refresh(mut cx App) {
	if window.invalidator.not_drawing(&cx) {
		window.render.refreshing = true
		window.invalidator.set_dirty(true, mut cx)
	}
}

pub fn (mut window Window) remove_window() { window.state.removed = true }

pub fn (window &Window) window_handle() AnyWindowHandle { return window.state.handle.clone() }

pub fn (window &Window) focused(mut cx App) ?FocusHandle {
	id := window.state.focus or { return none }
	return FocusHandle.for_id(id, mut cx)
}

pub fn (window &Window) focus_lost_restore_target(mut cx App) ?FocusHandle {
	// The final item is the lost leaf; only surviving ancestors can restore focus.
	for i := window.state.focus_lost_path.len - 2; i >= 0; i-- {
		id := window.state.focus_lost_path[i]
		if window.rendered_frame.dispatch_tree.focusable_node_id(id) == none { continue }
		if handle := FocusHandle.for_id(id, mut cx) { return handle }
	}
	return none
}

pub fn (mut window Window) focus(handle &FocusHandle, mut cx App) ! {
	if !window.state.focus_enabled || window.state.focus == ?u64(handle.id) { return }
	window.native_window_operation(HostRequest{ kind: 'native_view.end_composition_before_focusing', entity_id: handle.id }, mut cx)!
	window.state.focus = handle.id
	window.sync_native_focus(mut cx)!
	window.state.focus_generation += u64(1)
	window.clear_pending_keystrokes(mut cx)
	window.refresh(mut cx)
}

fn (mut window Window) sync_native_focus(mut cx App) ! {
	window.native_window_operation(HostRequest{ kind: 'native_view.sync_focus', payload: json2.encode(NativeOptionalId{ value: window.state.focus }) }, mut cx)!
}

pub fn (mut window Window) blur(mut cx App) ! {
	window.clear_pending_keystrokes(mut cx)
	if !window.state.focus_enabled { return }
	if window.state.focus != none { window.state.focus_generation += u64(1) }
	window.state.focus = none
	window.sync_native_focus(mut cx)!
	window.refresh(mut cx)
}

pub fn (mut window Window) disable_focus(mut cx App) ! {
	window.blur(mut cx)!
	window.state.focus_enabled = false
}

pub struct NativeOptionalId {
pub mut:
	value ?u64
}

pub struct NativeTabStopQuery implements IClone {
pub mut:
	tab_stops TabStopMap
	focus     ?u64
}

fn (mut window Window) move_tab_focus(direction string, mut cx App) ! {
	if !window.state.focus_enabled { return }
	result := cx.native_value[NativeOptionalId](HostRequest{ kind: 'tab_stop_map.' + direction, window_id: window.window_id_value(), payload: json2.encode(NativeTabStopQuery{ tab_stops: window.rendered_frame.tab_stops.clone(), focus: window.state.focus }) })!
	if id := result.value {
		if mut handle := FocusHandle.for_id(id, mut cx) {
			defer { handle.release(mut cx) }
			window.focus(&handle, mut cx)!
		}
	}
}

pub fn (mut window Window) focus_next(mut cx App) ! { window.move_tab_focus('next', mut cx)! }

pub fn (mut window Window) focus_prev(mut cx App) ! { window.move_tab_focus('prev', mut cx)! }

pub fn (window &Window) text_system() u64 { return window.state.text_system_id }

pub struct NativeStyleRefinement implements IClone {
pub mut:
	style      TextStyle
	refinement TextStyleRefinement
}

pub fn (window &Window) text_style(mut cx App) !TextStyle {
	mut style := if baseline := (&cx.core).default_text_style {
		baseline.clone()
	} else {
		cx.native_value[TextStyle](HostRequest{ kind: 'text_style.default' })!
	}
	for refinement in window.render.text_style_stack {
		style = cx.native_value[TextStyle](HostRequest{ kind: 'text_style.refine', payload: json2.encode(NativeStyleRefinement{ style: style.clone(), refinement: refinement.clone() }) })!
	}
	return style
}

// The outer presence bit preserves Rust Option<Option<Entity<E>>>: absent
// root and a root of the wrong type are distinct results.
pub struct RootLookup implements IClone {
pub mut:
	has_root bool
	entity   ?NativeEntitySnapshot
}

pub fn (window &Window) root(type_key string, mut cx App) RootLookup {
	id := window.state.root_view or { return RootLookup{} }
	entity := (&cx.core).entity(id) or { return RootLookup{ has_root: true } }
	if entity.type_key != type_key { return RootLookup{ has_root: true } }
	return RootLookup{ has_root: true, entity: entity.retain(mut cx) }
}

pub type RootBuilder = fn (mut window Window, mut cx App) !NativeEntitySnapshot

pub fn (mut window Window) replace_root(build_view RootBuilder, mut cx App) !NativeEntitySnapshot {
	view := build_view(mut window, mut cx)!
	if !view.alive { return error('new root entity has been released') }
	// The builder transfers its App::new lease to the caller. Window.root
	// owns a second strong lease, replacing (and dropping) the previous root.
	cx.emit(HostEffect{ kind: 'entity.retain', entity_id: view.id })
	if old := window.state.root_view {
		cx.emit(HostEffect{ kind: 'entity.release', entity_id: old })
	}
	cx.core.entities[view.id] = view.clone()
	cx.core.window_roots[window.window_id_value()] = view.clone()
	window.state.root_view = view.id
	window.state.root_type_key = view.type_key.clone()
	window.state.root_type_name = view.type_name.clone()
	window.refresh(mut cx)
	return view
}
