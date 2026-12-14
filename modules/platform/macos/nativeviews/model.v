module nativeviews

pub fn new_placement(bounds Bounds, mask Bounds, scale f64, gpui_frame [4]f64) ?Placement {
	x := if bounds.origin.x > mask.origin.x { bounds.origin.x } else { mask.origin.x }
	y := if bounds.origin.y > mask.origin.y { bounds.origin.y } else { mask.origin.y }
	right := if bounds.origin.x + bounds.size.width < mask.origin.x + mask.size.width {
		bounds.origin.x + bounds.size.width
	} else {
		mask.origin.x + mask.size.width
	}
	bottom := if bounds.origin.y + bounds.size.height < mask.origin.y + mask.size.height {
		bounds.origin.y + bounds.size.height
	} else {
		mask.origin.y + mask.size.height
	}
	if right <= x || bottom <= y { return none }
	visible := Bounds{ origin: Point{ x: x, y: y }, size: Size{ width: right - x, height: bottom - y } }
	container := bounds_to_frame(visible, scale, gpui_frame)
	frame := bounds_to_frame(bounds, scale, gpui_frame)
	return Placement{ container: container, view: [frame[0] - container[0], frame[1] - container[1],
		frame[2], frame[3]]! }
}

fn bounds_to_frame(bounds Bounds, scale f64, gpui [4]f64) [4]f64 {
	height := bounds.size.height / scale
	return [gpui[0] + bounds.origin.x / scale, gpui[1] + gpui[3] - bounds.origin.y / scale - height,
		bounds.size.width / scale, height]!
}

fn (views &NativeViews) shown(id u64) ?int {
	for i in 0 .. views.views.len {
		if views.views[i].id == id && views.views[i].placement != none { return i }
	}
	return none
}

fn (views &NativeViews) focused_view() ?FocusedNativeView {
	id := views.focused or { return none }
	return FocusedNativeView{ id: id, shown: views.shown(id) != none, declined: views.declined == ?u64(id) }
}

pub fn (views &NativeViews) is_showing_any() bool {
	for index in 0 .. views.views.len { if views.views[index].placement != none { return true } }
	return false
}

pub fn (mut views NativeViews) note_button_pressed_in_view(button i64) {
	if !views.buttons_pressed_in_view.contains(button) { views.buttons_pressed_in_view << button }
}

pub fn (mut views NativeViews) take_button_pressed_in_view(button i64) bool {
	count := views.buttons_pressed_in_view.len
	views.buttons_pressed_in_view = views.buttons_pressed_in_view.filter(it != button)
	return views.buttons_pressed_in_view.len != count
}

fn (views &NativeViews) containing(responder u64, runtime &Runtime) !OptionalId {
	if responder == 0 { return OptionalId{} }
	if !(runtime.call(NativeCall{ op: .is_view, target: responder })!).boolean {
		return OptionalId{}
	}
	for index in 0 .. views.views.len {
		if (runtime.call(NativeCall{ op: .is_descendant, target: responder, other: views.views[index].view.get().id() })!).boolean {
			return OptionalId{ value: views.views[index].id }
		}
	}
	return OptionalId{}
}

fn (views &NativeViews) holder(responder u64, native_window u64, gpui_view u64, runtime &Runtime) !InputHolder {
	if responder == 0 || responder == native_window { return InputHolder{ kind: .window } }
	if responder == gpui_view { return InputHolder{ kind: .gpui_view } }
	result := views.containing(responder, runtime)!
	if id := result.value { return InputHolder{ kind: .native_view, id: id } }
	return InputHolder{ kind: .other }
}

pub fn input_target_for_focus(focused ?FocusedNativeView, current InputHolder) OptionalTarget {
	mut target := InputTarget{ kind: .gpui_view }
	mut holder := InputHolder{ kind: .gpui_view }
	if value := focused {
		if value.shown && !value.declined {
			target = InputTarget{ kind: .native_view, id: value.id }
			holder = InputHolder{ kind: .native_view, id: value.id }
		}
	}
	return OptionalTarget{ value: if current.kind != .other && current != holder {
		target
	} else {
		none
	} }
}

pub fn may_take_input(requested InputHolder, current InputHolder, focused ?FocusedNativeView, clicked ?u64, voice_over_reaches_it bool) bool {
	match requested.kind {
		.gpui_view {
			if value := focused {
				if value.shown && current == InputHolder{ kind: .native_view, id: value.id } {
					return false
				}
			}
			return true
		}
		.native_view {
			if value := focused {
				if value.id == requested.id { return true }
			}
			return clicked == ?u64(requested.id) || voice_over_reaches_it
		}
		.window, .other { return true }
	}
}

fn index_of_object(values &[]u64, value u64) ?int {
	for index in 0 .. values.len { if (*values)[index] == value { return index } }
	return none
}

fn optional_position_after(left ?int, right ?int) bool {
	if l := left {
		if r := right { return l > r }
		return true
	}
	return false
}

pub fn (stack &Stacking) rank(view u64) Rank {
	if view == stack.gpui_view { return Rank{ group: 3 } }
	if index := index_of_object(&stack.front_to_back, view) {
		return Rank{ group: 2, position: stack.front_to_back.len - index }
	}
	if stack.attached.contains(view) { return Rank{ group: 1 } }
	place := index_of_object(&stack.current, view)
	if optional_position_after(place, index_of_object(&stack.current, stack.gpui_view)) {
		return Rank{ group: 4, position: place or { 0 } }
	}
	return Rank{ group: 0, position: place or { 0 } }
}

pub fn compare_stacking(first u64, second u64, stack &Stacking) int {
	a := stack.rank(first)
	b := stack.rank(second)
	if a.group != b.group { return if a.group < b.group { -1 } else { 1 } }
	if a.position == b.position { return 0 }
	return if a.position < b.position { -1 } else { 1 }
}
