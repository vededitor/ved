// vtest vflags: -ownership
module gpuinativeview

import sync.arc

struct NativeHost {
	released arc.Atomic[int]
mut:
	refreshes []u64
	compositions []u64
	next_focus u64 = 10
	focused ?NativeViewId
	gpui_focus u64
	width f32
	height f32
}

fn (mut host NativeHost) attach_native_view(id NativeViewId, view voidptr) !Attachment {
	assert !isnil(view)
	counter := host.released.clone()
	return Attachment{ id: u64(id), release: fn [counter] (id u64) { _ = id; counter.add(1) } }
}
fn (mut host NativeHost) new_focus_handle() u64 { host.next_focus++; return host.next_focus }
fn (mut host NativeHost) request_layout(w f32, h f32) u64 { host.width = w; host.height = h; return 99 }
fn (mut host NativeHost) defer_refresh(window u64) { host.refreshes << window }
fn (mut host NativeHost) defer_end_composition(window u64) { host.compositions << window }
fn (mut host NativeHost) set_focused_native_view(id ?NativeViewId) { host.focused = id }
fn (mut host NativeHost) focus(id u64) { host.gpui_focus = id }
fn (mut host NativeHost) snap_bounds(bounds Bounds) Bounds { return bounds }
fn (mut host NativeHost) snapped_content_mask(bounds Bounds) Bounds { return bounds }

fn scoped_handles(mut host NativeHost) {
	mut window := Window{ handle: 1, content_mask: Bounds{ width: 100, height: 100 } }
	view := new(voidptr(1), mut window, mut host) or { panic(err) }
	other := view.clone()
	assert view.focus_handle() == other.focus_handle()
	element := into_element(other)
	assert element.focus_handle() == view.focus_handle()
	assert element.request_layout(mut host) == 99
	assert host.width == 1 && host.height == 1
	assert host.released.load() == 0
}

fn test_attachment_shared_ownership_and_native_failure() {
	mut host := NativeHost{ released: arc.new_atomic(0) }
	scoped_handles(mut host)
	assert host.released.load() == 1
	mut unsupported := MissingPlatform{}
	mut window := Window{}
	if _ := new(voidptr(1), mut window, mut unsupported) { assert false } else { assert err.msg().contains('cannot show native views') }
	assert window.next_native_view_id == 0
}

fn test_first_visible_occurrence_clipping_and_window_identity() {
	mut host := NativeHost{ released: arc.new_atomic(0) }
	mut window := Window{ handle: 1, content_mask: Bounds{ width: 100, height: 100 } }
	view := new(voidptr(1), mut window, mut host) or { panic(err) }
	element := into_element(view.clone())
	clipped := element.prepaint(Bounds{ x: 200, width: 5, height: 5 }, mut window) or { panic('hitbox') }
	first := element.prepaint(Bounds{ width: 20, height: 20 }, mut window) or { panic('hitbox') }
	second := element.prepaint(Bounds{ width: 20, height: 20 }, mut window) or { panic('hitbox') }
	assert clipped.behavior == .normal && first.behavior == .block_mouse && second.behavior == .normal
	element.paint(first, mut window, mut host)
	assert window.next_frame.native_views.len == 1
	assert window.next_frame.native_views[0].hitbox_id == first.id
	window.next_frame.hitboxes.clear()
	next := element.prepaint(Bounds{ width: 20, height: 20 }, mut window) or { panic('hitbox') }
	assert next.behavior == .block_mouse
	mut other := Window{ handle: 2 }
	assert element.prepaint(Bounds{ width: 20, height: 20 }, mut other) == none
}

fn test_background_focus_and_composition_routes() {
	mut host := NativeHost{ released: arc.new_atomic(0) }
	mut window := Window{ handle: 7 }
	view := new(voidptr(1), mut window, mut host) or { panic(err) }
	view.set_background(Hsla{}, mut host)
	assert host.refreshes.len == 0
	view.set_background(Hsla{ a: 1 }, mut host)
	view.set_background(Hsla{ a: 1 }, mut host)
	assert host.refreshes == [u64(7)]
	window.focus_native_view(view.id(), mut host)
	assert host.gpui_focus == view.focus_handle()
	window.sync_native_view_focus(mut host)
	assert (host.focused or { panic('no native focus') }) == view.id()
	window.end_composition_before_focusing_native_view(999, mut host)
	window.end_composition_before_focusing_native_view(view.focus_handle(), mut host)
	assert host.compositions == [u64(7)]
	window.focus = none
	window.sync_native_view_focus(mut host)
	assert host.focused == none
}

struct Dispatch {
mut:
	pending []string
    has_pending bool
	matched []u64
	next []u64
	continues bool
	flushed int
	dispatched []string
}
fn (mut d Dispatch) dispatch_path(focus u64) []u64 { return [focus] }
fn (mut d Dispatch) pending_input_keystrokes() ?[]string { if d.has_pending { return d.pending.clone() }; return none }
fn (mut d Dispatch) bindings_for_input(input &[]string, path &[]u64) BindingResult {
	assert path.len == 1
	if input.len > 1 { return BindingResult{ is_pending: d.continues } }
	return BindingResult{ actions: d.matched.clone() }
}
fn (mut d Dispatch) possible_next_bindings_for_input(input &[]string, contexts &[]string) []u64 { return d.next.clone() }
fn (mut d Dispatch) flush_pending_input() { d.flushed++ }
fn (mut d Dispatch) dispatch_key_down(event KeyDownEvent) { d.dispatched << event.keystroke }

fn test_key_reservations_pending_prefixes_and_no_double_dispatch() {
	mut host := NativeHost{ released: arc.new_atomic(0) }
	mut window := Window{ handle: 1 }
	view := new(voidptr(1), mut window, mut host) or { panic(err) }
	view.reserve_action(42)
	window.focus = view.focus_handle()
	mut dispatcher := Dispatch{}
	assert !window.dispatch_key_down_before_native_view(KeyDownEvent{ keystroke: 'a' }, mut dispatcher)
	dispatcher.next = [u64(42)]
	assert window.dispatch_key_down_before_native_view(KeyDownEvent{ keystroke: 'ctrl-k' }, mut dispatcher)
	dispatcher.next.clear()
	dispatcher.pending = ['ctrl-k']
    dispatcher.has_pending = true
	dispatcher.continues = true
	assert window.dispatch_key_down_before_native_view(KeyDownEvent{ keystroke: 'ctrl-c' }, mut dispatcher)
	dispatcher.continues = false
	assert !window.dispatch_key_down_before_native_view(KeyDownEvent{ keystroke: 'x' }, mut dispatcher)
	assert dispatcher.flushed == 1
	assert dispatcher.dispatched == ['ctrl-k', 'ctrl-c']
}

struct HitTest { ids []u64 }
fn (h &HitTest) hit_test(frame &Frame, position Point) []u64 { return h.ids.clone() }

fn test_hit_test_requires_topmost_native_hitbox() {
	window := Window{ rendered_frame: Frame{ native_views: [PaintNativeView{ id: NativeViewId(3), hitbox_id: 8 }] } }
	front := HitTest{ ids: [u64(8), 7] }
	covered := HitTest{ ids: [u64(7), 8] }
	assert (window.hit_test_native_view(Point{}, &front) or { panic('no hit') }) == NativeViewId(3)
	assert window.hit_test_native_view(Point{}, &covered) == none
}
