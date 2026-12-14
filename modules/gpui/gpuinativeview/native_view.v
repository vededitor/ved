// SPDX-License-Identifier: Apache-2.0
// Translation of crates/gpui/src/window/native_view.rs.
module gpuinativeview

import sync
import sync.arc

pub type NativeViewId = u64

pub struct NativeView {
	state arc.Arc[NativeViewState]
}

pub struct NativeViewState {
	id NativeViewId
	window u64
	focus_handle u64
mut:
	mutex MutexOwner
	background Hsla
	shown_hitbox ?u64
	reserved_actions map[u64]bool
	attachment Attachment
}

struct MutexOwner implements Drop {
mut:
    ptr &sync.Mutex = sync.new_mutex()
}
fn (mut mutex MutexOwner) drop() { mutex.ptr.destroy(); unsafe { free(mutex.ptr) } }


pub fn new(view voidptr, mut window Window, mut host PlatformHost) !NativeView {
	if isnil(view) { return error('native view pointer must not be null') }
	id := NativeViewId(window.next_native_view_id)
	// SAFETY: The caller upholds the platform's requirements for `view`.
	attachment := host.attach_native_view(id, view) or { return error('this platform cannot show native views: ${err.msg()}') }
	window.next_native_view_id++
	state := arc.new(NativeViewState{
		id: id
		window: window.handle
		focus_handle: host.new_focus_handle()
		attachment: attachment
	})
	window.native_views << state.downgrade()
	return NativeView{ state: state }
}

pub fn (view &NativeView) clone() NativeView { return NativeView{ state: view.state.clone() } }

pub fn (view &NativeView) id() NativeViewId { return view.state.get().id }

pub fn (view &NativeView) set_background(color Hsla, mut host PlatformHost) {
	state := view.state.get()
	// Interior mutation is serialized, the same role as the source Cell/RefCell.
	mut writable := unsafe { state }
	writable.mutex.ptr.lock()
	old := writable.background
	writable.background = color
	writable.mutex.ptr.unlock()
	if old == color { return }
	// The color is part of what the element paints.
	host.defer_refresh(state.window)
}

pub fn (view &NativeView) reserve_action(action_type_id u64) {
	mut state := unsafe { view.state.get() }
	state.mutex.ptr.lock()
	state.reserved_actions[action_type_id] = true
	state.mutex.ptr.unlock()
}

pub fn (view &NativeView) focus_handle() u64 { return view.state.get().focus_handle }

pub fn into_element(view NativeView) NativeViewElement {
	return NativeViewElement{ view: view }
}

pub struct NativeViewElement {
	view NativeView
pub:
	width_relative f32 = 1
	height_relative f32 = 1
}

pub fn (element &NativeViewElement) id() ?string { return none }
pub fn (element &NativeViewElement) source_location() ?string { return none }
pub fn (element &NativeViewElement) focus_handle() u64 { return element.view.focus_handle() }

pub fn (element &NativeViewElement) request_layout(mut host PlatformHost) u64 {
	return host.request_layout(1, 1)
}

pub fn (element &NativeViewElement) prepaint(bounds Bounds, mut window Window) ?Hitbox {
	mut state := unsafe { element.view.state.get() }
	if state.window != window.handle { return none }
	// The view is only where it is painted first, so a later occurrence
	// must not keep mouse input from what is behind it. It still has a
	// hitbox, which becomes the view's if a frame reuses this occurrence
	// after the first one has gone. An occurrence that is clipped away
	// paints nothing, and doesn't count as the first.
	is_visible := !bounds.intersect(window.content_mask).is_empty()
	state.mutex.ptr.lock()
	mut is_shown_elsewhere := false
	if shown := state.shown_hitbox {
		for hitbox in window.next_frame.hitboxes {
			if hitbox.id == shown { is_shown_elsewhere = true; break }
		}
	}
	shows_view := is_visible && !is_shown_elsewhere
	hitbox := window.insert_hitbox(bounds, if shows_view { HitboxBehavior.block_mouse } else { HitboxBehavior.normal })
	if shows_view { state.shown_hitbox = hitbox.id }
	state.mutex.ptr.unlock()
	return hitbox
}

pub fn (element &NativeViewElement) paint(hitbox ?Hitbox, mut window Window, mut host PlatformHost) {
	box := hitbox or { return }
	mut state := unsafe { element.view.state.get() }
	state.mutex.ptr.lock()
	background := state.background
	state.mutex.ptr.unlock()
	window.next_frame.native_views << PaintNativeView{
		id: state.id
		hitbox_id: box.id
		bounds: host.snap_bounds(box.bounds)
		content_mask: host.snapped_content_mask(window.content_mask)
		background: background
	}
}

pub fn (mut window Window) sync_native_view_focus(mut host PlatformHost) {
	count := window.native_views.len
	for _ in 0 .. count {
		weak := window.native_views.pop_left()
		if retained := weak.upgrade() {
            _ = retained.get().id
            window.native_views << weak
        }
	}
	if window.native_views.len == 0 { return }
	mut focused := ?NativeViewId(none)
	if focus := window.focus { focused = window.native_view_for_focus(focus) }
	host.set_focused_native_view(focused)
}

pub fn (window &Window) end_composition_before_focusing_native_view(focus u64, mut host PlatformHost) {
	window.native_view_for_focus(focus) or { return }
	// This adapter schedules take_input_handler/unmark_text_during_update/
	// set_input_handler after the current GPUI update has returned.
	host.defer_end_composition(window.handle)
}

fn (window &Window) native_view_for_focus(focus u64) ?NativeViewId {
	for i in 0 .. window.native_views.len {
		if view := window.native_views[i].upgrade() {
			if view.get().focus_handle == focus { return view.get().id }
		}
	}
	return none
}

pub fn (window &Window) hit_test_native_view(position Point, host &HitTestHost) ?NativeViewId {
	hits := host.hit_test(&window.rendered_frame, position)
	if hits.len == 0 { return none }
	topmost := hits[0]
	for primitive in window.rendered_frame.native_views {
		if primitive.hitbox_id == topmost { return primitive.id }
	}
	return none
}

pub fn (mut window Window) dispatch_key_down_before_native_view(event KeyDownEvent, mut host DispatchHost) bool {
	focus := window.focus or { return false }
    for i in 0 .. window.native_views.len {
        if owner := window.native_views[i].upgrade() {
            if owner.get().focus_handle == focus {
                return dispatch_key_for_view(owner.get(), focus, event, mut host)
            }
        }
    }
    return false
}

fn dispatch_key_for_view(state &NativeViewState, focus u64, event KeyDownEvent, mut host DispatchHost) bool {
    mut view := unsafe { state }
	dispatch_path := host.dispatch_path(focus)
	pending := host.pending_input_keystrokes()
	is_pending := pending != none
	mut continues_pending := false
	if keys := pending {
		mut input := keys.clone()
		input << event.keystroke.clone()
		bindings := host.bindings_for_input(&input, &dispatch_path)
		continues_pending = bindings.is_pending || bindings.actions.len > 0
	}
	mut is_reserved := false
	if !continues_pending {
		input := [event.keystroke.clone()]
		bindings := host.bindings_for_input(&input, &dispatch_path)
		view.mutex.ptr.lock()
		if bindings.actions.len > 0 { is_reserved = bindings.actions[0] in view.reserved_actions }
		view.mutex.ptr.unlock()
		// The first key of a longer binding is reserved too, or the view
		// could keep that key and the binding would never begin.
		if !is_reserved {
			next := host.possible_next_bindings_for_input(&input, &bindings.context_stack)
			view.mutex.ptr.lock()
			for action in next { if action in view.reserved_actions { is_reserved = true; break } }
			view.mutex.ptr.unlock()
		}
	}
	if is_pending && !continues_pending {
		// The pending binding ends here, as it would in the window's own
		// content. Left pending, it would be completed by a later key even
		// after the view had used this one.
		host.flush_pending_input()
	}
	if !continues_pending && !is_reserved {
		// The key is left for the view like any other. Dispatching it here
		// as well would dispatch it twice when the view then leaves it.
		return false
	}
	// The key is GPUI's whether or not anything acts on it. Leaving it to
	// the view as well would have it dispatched again when the view left it.
	host.dispatch_key_down(event)
	return true
}

pub fn (mut window Window) focus_native_view(id NativeViewId, mut host PlatformHost) {
	for i in 0 .. window.native_views.len {
		if view := window.native_views[i].upgrade() {
			if view.get().id == id {
				focus := view.get().focus_handle
				window.focus = focus
				host.focus(focus)
				return
			}
		}
	}
}
