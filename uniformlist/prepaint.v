// SPDX-License-Identifier: Apache-2.0
module uniformlist

import math

pub fn (mut list UniformList) prepaint(bounds Bounds, mut frame UniformListFrameState, mut host Host) ?u64 {
	style := list.interactivity_value.base_style
	border := style.border
	padding := style.padding
	padded := Bounds{
		origin: Point{ x: bounds.origin.x + border.left + padding.left, y: bounds.origin.y + border.top + padding.top }
		size:   Size{ width: bounds.size.width - border.left - padding.left - border.right - padding.right, height: bounds.size.height - border.top - padding.top - border.bottom - padding.bottom }
	}
	can_scroll_horizontally := list.horizontal_sizing_behavior == .unconstrained
	longest := list.measure_item(none, mut host)
	content := Size{
		width:  if can_scroll_horizontally {
			maxf(padded.size.width, longest.width)
		} else {
			padded.size.width
		}
		height: longest.height * list.item_count
	}
	item_height := longest.height
	handle := list.scroll()
	core := handle.core.get()
	mut pending := ?DeferredScrollToItem(none)
	lock core.state {
		if list.tracked_scroll.len > 0 {
			core.state.last_item_size = ItemSize{ item: padded.size, contents: content }
			pending = core.state.deferred_scroll_to_item
			core.state.deferred_scroll_to_item = none
		}
		core.state.max_offset = Point{ x: maxf(content.width - padded.size.width, 0), y: maxf(content.height - padded.size.height, 0) }
	}
	hitbox := host.prepaint_interactivity(bounds, content)
	if list.item_count == 0 { return hitbox }
	mut scroll_offset := handle.snapshot().offset
	y_flipped := list.tracked_scroll.len > 0 && handle.y_flipped()
	max_scroll_offset := padded.size.height - content.height
	if scroll_offset.y != 0 && scroll_offset.y < max_scroll_offset {
		scroll_offset = Point{ x: scroll_offset.x, y: max_scroll_offset }
		handle.set_offset(scroll_offset)
	}
	if can_scroll_horizontally && scroll_offset.x != 0 && content.width + padding.left + padding.right <= padded.size.width {
		scroll_offset = Point{ x: 0, y: scroll_offset.y }
		handle.set_offset(scroll_offset)
	}
	if request := pending {
		mut item_index := request.item_index
		if y_flipped {
			item_index = if item_index >= u64(list.item_count) {
				0
			} else {
				u64(list.item_count) - item_index - 1
			}
		}
		item_top := item_height * f32(item_index)
		item_bottom := item_top + item_height
		scroll_top := -scroll_offset.y
		offset_pixels := item_height * f32(request.offset)
		// is the selected item above/below currently visible items
		is_above := item_top < scroll_top + offset_pixels
		is_below := item_bottom > scroll_top + padded.size.height
		if request.scroll_strict || is_above || is_below {
			mut strategy := request.strategy
			if strategy == .nearest {
				if is_above {
					strategy = .top
				} else if is_below {
					strategy = .bottom
				}
			}
			maximum := maxf(content.height - padded.size.height, 0)
			mut updated := scroll_offset.y
			match strategy {
				.top { updated = -clampf(item_top - offset_pixels, 0, maximum) }
				.center {
					item_center := item_top + item_height / 2
					viewport_height := padded.size.height - offset_pixels
					viewport_center := offset_pixels + viewport_height / 2
					updated = -clampf(item_center - viewport_center, 0, maximum)
				}
				.bottom { updated = -clampf(item_bottom - padded.size.height, 0, maximum) }
				.nearest {
					// Nearest, but the item is visible -> no scroll is required
				}
			}
			scroll_offset = Point{ x: scroll_offset.x, y: updated }
			handle.set_offset(scroll_offset)
		}
	}
	scroll_top := -f64(scroll_offset.y)
	// Rust's float-to-usize casts saturate, including NaN -> zero.
	first := usize_cast(math.floor((scroll_top - f64(padding.top)) / f64(item_height)))
	last := usize_cast(math.ceil((scroll_top + f64(padded.size.height)) / f64(item_height)))
	visible := IndexRange{ start: first, end: mini(last, list.item_count) }
	render_range := if y_flipped {
		IndexRange{ start: maxi(list.item_count - visible.end, 0), end: maxi(list.item_count - visible.start, 0) }
	} else {
		visible
	}
	mut items := list.render_items.render_range(render_range, mut host)
	if y_flipped { items.reverse_in_place() }
	host.begin_mask(bounds)
	mut index := visible.start
	for items.len > 0 && index < visible.end {
		mut item := items.pop_left()
		item_top := f64(item_height) * f64(index) - scroll_top
		origin := Point{ x: padded.origin.x + scroll_offset.x, y: padded.origin.y + f32(item_top) }
		available_width := if can_scroll_horizontally {
			padded.size.width + math.abs(scroll_offset.x)
		} else {
			padded.size.width
		}
		host.layout(mut item, AvailableSpace{ kind: .definite, value: available_width }, AvailableSpace{ kind: .definite, value: item_height })
		host.prepaint_element(mut item, origin)
		frame.items << item
		index++
	}
	decoration_bounds := Bounds{ origin: Point{ x: padded.origin.x + scroll_offset.x, y: padded.origin.y + scroll_offset.y }, size: padded.size }
	for decoration_index in 0 .. list.decorations.len {
		decoration := &list.decorations[decoration_index]
		mut element := decoration.compute(visible, decoration_bounds, scroll_offset, item_height, list.item_count, mut host)
		host.layout(mut element, AvailableSpace{ kind: .definite, value: decoration_bounds.size.width }, AvailableSpace{ kind: .definite, value: decoration_bounds.size.height })
		host.prepaint_element(mut element, decoration_bounds.origin)
		frame.decorations << element
	}
	host.end_mask()
	return hitbox
}
