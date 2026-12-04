module nativeviews

import sync.arc

pub fn background_color(color ?Color) Color {
	value := color or { Color{} }
	return Color{ r: value.r, g: value.g, b: value.b, a: 1 }
}

pub fn update_background(mut state WindowState, scene &Scene, runtime &Runtime) ! {
	if state.background_appearance != .opaque { return }
	mut background := ?Color(none)
	for i := scene.native_views.len - 1; i >= 0; i-- {
		if scene.native_views[i].background.a > 0 {
			background = scene.native_views[i].background
			break
		}
	}
	if state.native_views.background == background { return }
	state.native_views.background = background
	_ := runtime.call(NativeCall{ op: .set_background_color, target: state.native_window.get().id(), color: background_color(background) })!
}

pub fn plan_layout(state &WindowState, scene &Scene, runtime &Runtime) !Layout {
	if state.native_views.views.len == 0 { return Layout{} }
	frame := (runtime.call(NativeCall{ op: .frame, target: state.native_view.get().id() })!).frame
	mut placements := []PlacementChange{}
	for index in 0 .. state.native_views.views.len {
		attached := &state.native_views.views[index]
		mut placement := ?Placement(none)
		for primitive in scene.native_views {
			if primitive.id == attached.id {
				placement = new_placement(primitive.bounds, primitive.content_mask, state.scale_factor, frame)
				break
			}
		}
		if attached.placement != placement {
			placements << PlacementChange{ id: attached.id, placement: placement }
		}
	}
	mut stacking := []u64{}
	for primitive in scene.native_views {
		if !stacking.contains(primitive.id) { stacking << primitive.id }
	}
	return Layout{ placements: placements, stacking: if stacking != state.native_views.stacking {
		stacking
	} else {
		none
	} }
}

struct AppliedPlacement {
	view      arc.Arc[nativeviews.NativeObject]
	container arc.Arc[nativeviews.NativeObject]
	placement ?Placement
}

struct LayoutSnapshot {
	native_window u64
	gpui_view     u64
	placements    []AppliedPlacement
	stacking      ?Stacking
}

fn (snapshot &LayoutSnapshot) stacking_plan() ?Stacking {
	if stack := snapshot.stacking { return stack.clone() }
	return none
}

fn prepare_layout(mut state WindowState, layout Layout) LayoutSnapshot {
	mut placements := []AppliedPlacement{}
	for change in layout.placements {
		for index in 0 .. state.native_views.views.len {
			if state.native_views.views[index].id == change.id {
				state.native_views.views[index].placement = change.placement
				placements << AppliedPlacement{ view: state.native_views.views[index].view.clone(), container: state.native_views.views[index].container.clone(), placement: change.placement }
				break
			}
		}
	}
	mut stacking := ?Stacking(none)
	if order := layout.stacking {
		mut front := []u64{}
		for i := order.len - 1; i >= 0; i-- {
			for index in 0 .. state.native_views.views.len {
				if state.native_views.views[index].id == order[i] {
					front << state.native_views.views[index].container.get().id()
					break
				}
			}
		}
		mut attached := []u64{}
		for index in 0 .. state.native_views.views.len {
			attached << state.native_views.views[index].container.get().id()
		}
		state.native_views.stacking = order.clone()
		stacking = Stacking{ gpui_view: state.native_view.get().id(), front_to_back: front, attached: attached }
	}
	return LayoutSnapshot{ native_window: state.native_window.get().id(), gpui_view: state.native_view.get().id(), placements: placements, stacking: stacking }
}

pub fn apply_layout(window &WindowRef, layout Layout) ! {
	if layout.placements.len == 0 && layout.stacking == none { return }
	mut guard := window.state.get().borrow_mut()
	snapshot := prepare_layout(mut guard.data, layout)
	drop_owned(guard)
	defer { drop_owned(snapshot) }
	apply_placements(window, &snapshot)!
	if mut stacking := snapshot.stacking_plan() {
		if stacking.front_to_back.len > 1 {
			content := (window.call(NativeCall{ op: .superview, target: snapshot.gpui_view })!).raw_object
			if content != 0 {
				stacking.current = (window.call(NativeCall{ op: .subviews, target: content })!).objects
				mut ordered := stacking.current.clone()
				// Stable insertion sorting keeps equal-ranked hidden views in order.
				for i in 1 .. ordered.len {
					mut j := i
					for j > 0 && compare_stacking(ordered[j - 1], ordered[j], &stacking) > 0 {
						temp := ordered[j]
						ordered[j] = ordered[j - 1]
						ordered[j - 1] = temp
						j--
					}
				}
				_ := window.call(NativeCall{ op: .sort_subviews, target: content, ordered: ordered })!
			}
		}
	}
	reconcile_first_responder(window)!
}

fn apply_placements(window &WindowRef, snapshot &LayoutSnapshot) ! {
	for index in 0 .. snapshot.placements.len {
		entry := &snapshot.placements[index]
		if placement := entry.placement {
			_ := window.call(NativeCall{ op: .set_frame, target: entry.container.get().id(), frame: placement.container })!
			_ := window.call(NativeCall{ op: .set_frame, target: entry.view.get().id(), frame: placement.view })!
			_ := window.call(NativeCall{ op: .set_hidden, target: entry.container.get().id(), boolean: false })!
		} else {
			give_up_first_responder(&window.runtime, snapshot.native_window, snapshot.gpui_view, entry.view.get().id())!
			_ := window.call(NativeCall{ op: .set_hidden, target: entry.container.get().id(), boolean: true })!
		}
	}
}

pub fn scene_drawn(mut state WindowState, scene &Scene) {
	state.native_views.drew_since_pointer_check = state.native_views.pointer_over_view || scene.native_views.len > 0
}

pub fn native_view_sets_cursor(state &WindowState) bool {
	return state.native_views.pointer_over_view && state.native_views.is_showing_any()
}
