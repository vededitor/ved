// SPDX-License-Identifier: Apache-2.0
module gpuilist

fn item_available_size(width ?f32) AvailableSize {
	return AvailableSize{
		width:  if value := width {
			AvailableSpace{ kind: .definite, value: value }
		} else {
			AvailableSpace{ kind: .max_content }
		}
		height: AvailableSpace{ kind: .min_content }
	}
}

fn render_layout_item(renderer &RenderItem, index int, available AvailableSize, mut window Window, mut app App) ItemLayout {
	element := renderer.call(&renderer.owner, index, mut window, mut app)
	size := element.layout(&element.owner, available, mut window, mut app)
	return ItemLayout{ index: index, size: size, element: element }
}

fn measure_rendered_item(item ItemLayout) Size {
	// Consuming the temporary element releases its native owner after measurement.
	return item.size
}

fn measure_item(renderer &RenderItem, index int, available AvailableSize, mut window Window, mut app App) Size {
	return measure_rendered_item(render_layout_item(renderer, index, available, mut window, mut app))
}

fn layout_all_items(mut state StateInner, available_width f32, renderer &RenderItem, mut window Window, mut app App) {
	if state.measuring_behavior != .measure_pending { return }
	state.measuring_behavior = .measure_complete
	old := state.items.core.get()
	available := item_available_size(available_width)
	mut measured := []ListItem{cap: old.items.len}
	for i in 0 .. old.items.len {
		size := item_size(&old.items[i]) or { measure_item(renderer, i, available, mut window, mut app) }
		measured << item_with_measurement(&old.items[i], size, is_item_ready(&state, i, &app))
	}
	state.items = tree_from_items(measured)
	state.measuring_behavior = if tree_summary(&state.items).unrendered_count == 0 {
		.measure_complete
	} else {
		.measure_pending
	}
}

fn accept_forward_item(item ItemLayout, ready bool, first bool, visible bool, mut state StateInner, mut top ListOffset, mut layouts []ItemLayout) Size {
	size := item.size
	if first && ready {
		if mut anchor := state.scroll_anchor {
			if pending := anchor.pending {
				top.offset_in_item = if pending.kind == .absolute {
					px_min(pending.value, size.height)
				} else {
					size.height * pending.value
				}
				anchor.pending = none
				anchor.position = top
				state.scroll_anchor = anchor
			}
		}
	}
	if visible { layouts << item } else { drop_owned(item) }
	return size
}

fn layout_items(mut state StateInner, available_width ?f32, available_height f32, padding Edges, renderer &RenderItem, mut window Window, mut app App) LayoutItemsResponse {
	old_tree := clone_tree(&state.items)
	old := old_tree.core.get()
	mut measured := []ListItem{}
	mut layouts := []ItemLayout{}
	mut rendered_height := padding.top
	mut max_width := f32(0)
	mut top := inner_logical_scroll_top(&state)
	pending_end := if anchor := state.scroll_anchor { anchor.pending_end } else { false }
	if follow_is_following(state.follow_state) || pending_end {
		top = ListOffset{ item_ix: old.items.len }
		set_scroll_anchor(mut state, top)
	}
	preserve_anchor := top.item_ix < old.items.len
	if !preserve_anchor { state.follow_state = follow_start(state.follow_state) }
	mut provisional := false
	mut rendered_focused := false
	available := item_available_size(available_width)
	first_index := if top.item_ix < old.items.len { top.item_ix } else { old.items.len }
	for index in first_index .. old.items.len {
		visible_height := rendered_height - top.offset_in_item
		if visible_height >= available_height + state.overdraw { break }
		mut size := Size{}
		mut ready := false
		cached := item_size(&old.items[index])
		if visible_height >= available_height && cached != none {
			size = cached
			ready = is_item_ready(&state, index, &app)
		} else {
			item := render_layout_item(renderer, index, available, mut window, mut app)
			ready = is_item_ready(&state, index, &app)
			size = accept_forward_item(item, ready, index == first_index, visible_height < available_height, mut state, mut top, mut layouts)
			if visible_height < available_height && item_contains_focused(&old.items[index], &window, &app) {
				rendered_focused = true
			}
		}
		rendered_height += size.height
		max_width = px_max(max_width, size.width)
		provisional = provisional || !ready
		measured << item_with_measurement(&old.items[index], size, ready)
		if !ready && visible_height >= available_height { break }
	}
	rendered_height += padding.bottom
	mut cursor_index := first_index
	if !provisional && rendered_height - top.offset_in_item < available_height {
		forward_count := layouts.len
		forward_focused := rendered_focused
		for rendered_height < available_height {
			if cursor_index == 0 { break }
			cursor_index--
			item := render_layout_item(renderer, cursor_index, available, mut window, mut app)
			ready := is_item_ready(&state, cursor_index, &app)
			provisional = provisional || !ready
			rendered_height += item.size.height
			measured.insert(0, item_with_measurement(&old.items[cursor_index], item.size, ready))
			layouts.insert(0, item)
			if item_contains_focused(&old.items[cursor_index], &window, &app) {
				rendered_focused = true
			}
			if preserve_anchor && provisional { break }
		}
		if preserve_anchor && provisional {
			// Preserve the anchor while an earlier item is provisional. The measurements
			// remain cached; only the backfilled visible elements are discarded.
			layouts.delete_many(0, layouts.len - forward_count)
			rendered_focused = forward_focused
		} else {
			top = ListOffset{ item_ix: cursor_index, offset_in_item: rendered_height - available_height }
			if state.alignment == .top {
				top.offset_in_item = px_max(top.offset_in_item, 0)
				set_scroll_anchor(mut state, top)
			} else {
				set_scroll_anchor(mut state, none)
			}
		}
	}
	if mut anchor := state.scroll_anchor {
		anchor.provisional = preserve_anchor && provisional
		anchor.pending_end = !preserve_anchor && provisional
		state.scroll_anchor = anchor
	}
	if !provisional {
		mut leading_height := top.offset_in_item
		for leading_height < state.overdraw {
			if cursor_index == 0 { break }
			cursor_index--
			size := item_size(&old.items[cursor_index]) or { measure_item(renderer, cursor_index, available, mut window, mut app) }
			leading_height += size.height
			ready := is_item_ready(&state, cursor_index, &app)
			measured.insert(0, item_with_measurement(&old.items[cursor_index], size, ready))
			if !ready { break }
		}
	}
	measured_end := cursor_index + measured.len
	state.items = tree_replace(&old_tree, cursor_index, measured_end, measured)
	if !provisional && follow_has_stopped(state.follow_state) {
		previous_padding := state.last_padding or { Edges{} }
		total_height := tree_summary(&state.items).height + previous_padding.top + previous_padding.bottom
		if inner_scroll_top(&state, top) + available_height >= total_height - 1 {
			state.follow_state = follow_start(state.follow_state)
		}
	}
	if !rendered_focused {
		if index := focused_item_index(&state.items, &window, &app) {
			layouts << render_layout_item(renderer, index, available, mut window, mut app)
		}
	}
	return LayoutItemsResponse{ max_item_width: max_width, scroll_top: top, item_layouts: layouts }
}

fn prepaint_items(mut state StateInner, bounds Bounds, padding Edges, autoscroll bool, renderer &RenderItem, mut window Window, mut app App) PrepaintResult {
	transaction := window.hooks.begin_transaction(&window.owner)
	result := prepaint_items_transaction(mut state, bounds, padding, autoscroll, renderer, mut window, mut app)
	window.hooks.end_transaction(&window.owner, transaction, result.retry == none)
	return result
}

fn prepaint_items_transaction(mut state StateInner, bounds Bounds, padding Edges, autoscroll bool, renderer &RenderItem, mut window Window, mut app App) PrepaintResult {
	item_width := bounds.size.width - horizontal_edges(padding)
	if state.measuring_behavior == .measure_pending {
		layout_all_items(mut state, item_width, renderer, mut window, mut app)
	}
	mut response := layout_items(mut state, item_width, bounds.size.height, padding, renderer, mut window, mut app)
	// Discard an autoscroll request made by something other than this list's children.
	_ = take_autoscroll(mut window)
	if bounds.size.height > padding.top + padding.bottom {
		mut origin := Point{ x: bounds.origin.x + padding.left, y: bounds.origin.y + padding.top - response.scroll_top.offset_in_item }
		for i in 0 .. response.item_layouts.len {
			window.hooks.push_content_mask(&window.owner, bounds)
			response.item_layouts[i].element.prepaint(&response.item_layouts[i].element.owner, origin, mut window, mut app)
			window.hooks.pop_content_mask(&window.owner)
			request := take_autoscroll(mut window)
			if requested := request {
				if autoscroll {
					if requested.origin.y < bounds.origin.y {
						mut index := response.item_layouts[i].index
						mut offset := requested.origin.y - origin.y
						// Negative offsets walk into earlier items; reaching the start clamps to zero.
						if offset < 0 {
							old := state.items.core.get()
							for offset < 0 {
								if index == 0 {
									offset = 0
									break
								}
								index--
								size := item_size(&old.items[index]) or { measure_item(renderer, index, item_available_size(item_width), mut window, mut app) }
								offset += size.height
							}
						}
						return PrepaintResult{ retry: ListOffset{ item_ix: index, offset_in_item: offset } }
					} else if bounds_bottom(requested) > bounds_bottom(bounds) {
						mut index := response.item_layouts[i].index
						mut height := bounds.size.height - padding.top - padding.bottom
						height -= bounds_bottom(requested) - origin.y
						old := state.items.core.get()
						for height > 0 {
							if index == 0 { break }
							index--
							size := item_size(&old.items[index]) or { measure_item(renderer, index, item_available_size(item_width), mut window, mut app) }
							height -= size.height
						}
						return PrepaintResult{
							retry: ListOffset{
								item_ix:        index
								offset_in_item: if height < 0 {
									-height
								} else {
									0
								}
							}
						}
					}
				}
			}
			origin.y += response.item_layouts[i].size.height
		}
	} else {
		response.item_layouts.clear()
	}
	return PrepaintResult{ layout: [response] }
}
