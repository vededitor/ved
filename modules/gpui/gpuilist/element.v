// SPDX-License-Identifier: Apache-2.0
module gpuilist

pub fn list(state ListState, renderer RenderItem) List {
	return List{ state: state, render_item: renderer }
}

pub fn with_sizing_behavior(value List, behavior ListSizingBehavior) List {
	mut owned := value
	owned.sizing_behavior = behavior
	return owned
}

pub fn element_id(_list &List) ?u64 { return none }

pub fn source_location(_list &List) ?string { return none }

pub fn style(mut list List, refine fn (mut StyleRefinement)) { refine(mut list.style) }

fn inferred_measurement(response LayoutItemsResponse, total_height f32) MeasureLayout {
	return MeasureLayout{ max_item_width: response.max_item_width, total_height: total_height }
}

fn request_inferred_layout(mut list List, style &Style, mut window Window, mut app App) u64 {
	enter_state(&list.state)
	core := list.state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		bounds := core.state.last_layout_bounds or { Bounds{} }
		available_height := if core.state.last_layout_bounds != none {
			bounds.size.height
		} else {
			core.state.overdraw
		}
		padding := content_insets(style, bounds.size, window.rem_size)
		response := layout_items(mut core.state, none, available_height, padding, &list.render_item, mut window, mut app)
		measured := inferred_measurement(response, tree_summary(&core.state.items).height)
		return window.hooks.request_layout(&window.owner, style, measured)
	}
}

pub fn request_layout(mut list List, mut window Window, mut app App) u64 {
	resolved := window.hooks.resolve_style(&window.owner, &list.style, list.sizing_behavior == .infer)
	window.hooks.push_text_style(&window.owner, &resolved)
	defer { window.hooks.pop_text_style(&window.owner) }
	if list.sizing_behavior == .infer {
		return request_inferred_layout(mut list, &resolved, mut window, mut app)
	}
	return window.hooks.request_layout(&window.owner, &resolved, none)
}

fn unwrap_prepaint(result PrepaintResult) LayoutItemsResponse {
	mut owned := result
	assert owned.retry == none && owned.layout.len == 1
	return owned.layout.pop()
}

pub fn prepaint(mut list List, bounds Bounds, mut window Window, mut app App) ListPrepaintState {
	enter_state(&list.state)
	core := list.state.core.get()
	defer { core.borrowed.store(false) }
	lock core.state {
		core.state.reset = false
		resolved := window.hooks.resolve_style(&window.owner, &list.style, false)
		hitbox := window.hooks.insert_hitbox(&window.owner, bounds)
		padding := content_insets(&resolved, bounds.size, window.rem_size)
		mut old_width := ?f32(none)
		if previous_bounds := core.state.last_layout_bounds {
			if previous_padding := core.state.last_padding {
				old_width = previous_bounds.size.width - horizontal_edges(previous_padding)
			}
		}
		new_width := bounds.size.width - horizontal_edges(padding)
		changed := if width := old_width { width != new_width } else { true }
		// Width and content-inset changes invalidate every cached height and size hint.
		if changed {
			previous := core.state.items.core.get()
			mut items := []ListItem{cap: previous.items.len}
			for i in 0 .. previous.items.len {
				items << ListItem{ focus: item_focus_handle(&previous.items[i]) }
			}
			core.state.items = tree_from_items(items)
			core.state.measuring_behavior = reset_measuring(core.state.measuring_behavior)
		}
		mut result := prepaint_items(mut core.state, bounds, padding, true, &list.render_item, mut window, mut app)
		if retry := result.retry {
			set_scroll_anchor(mut core.state, retry)
			result = prepaint_items(mut core.state, bounds, padding, false, &list.render_item, mut window, mut app)
		}
		core.state.last_layout_bounds = bounds
		core.state.last_padding = padding
		return ListPrepaintState{ hitbox: hitbox, layout: unwrap_prepaint(result) }
	}
}

pub fn paint(mut list List, bounds Bounds, mut prepaint_state ListPrepaintState, mut window Window, mut app App) {
	// Registration precedes children; bubble dispatch reverses this order, so a
	// child can stop propagation before the list changes its scroll anchor.
	window.listeners << MouseListener{ state: [clone_state(&list.state)], height: bounds.size.height, scroll_top: prepaint_state.layout.scroll_top, hitbox: prepaint_state.hitbox, current_view: window.current_view }
	window.hooks.push_content_mask(&window.owner, bounds)
	defer { window.hooks.pop_content_mask(&window.owner) }
	for i in 0 .. prepaint_state.layout.item_layouts.len {
		prepaint_state.layout.item_layouts[i].element.paint(&prepaint_state.layout.item_layouts[i].element.owner, mut window, mut app)
	}
}
