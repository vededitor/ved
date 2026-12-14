// SPDX-License-Identifier: Apache-2.0
module gpuilist

import sync.arc
import math
import strconv

enum Bias {
	left
	right
}

struct SeekResult {
	index int
	start ListItemSummary
	end   ListItemSummary
}

fn item_with_measurement(item &ListItem, size Size, ready bool) ListItem {
	return ListItem{ measured: ready, size_hint: size, focus: item.focus.clone() }
}

fn item_size(item &ListItem) ?Size {
	if item.measured { return item.size_hint }
	return none
}

fn item_size_hint(item &ListItem) ?Size { return item.size_hint }

fn item_focus_handle(item &ListItem) []FocusHandle { return item.focus.clone() }

fn item_contains_focused(item &ListItem, window &Window, app &App) bool {
	if item.focus.len == 0 { return false }
	return item.focus[0].contains(&item.focus[0].owner, window, app)
}

fn item_debug(item &ListItem) string {
	if !item.measured { return 'Unrendered' }
	size := item.size_hint or { Size{} }
	return 'Rendered { size: Size { ${pixel_debug(size.width)} × ${pixel_debug(size.height)} } }'
}

fn pixel_debug(value f32) string {
	if value != value { return 'NaNpx' }
	text := strconv.f32_to_str_l(value)
	compact := text.trim_string_right('.0').trim_string_left('+')
	return '${compact}px'
}

fn item_summary(item &ListItem) ListItemSummary {
	size := item.size_hint or { Size{} }
	return ListItemSummary{
		count:              1
		rendered_count:     if item.measured { 1 } else { 0 }
		unrendered_count:   if item.measured {
			0
		} else {
			1
		}
		height:             size.height
		has_focus_handles:  item.focus.len != 0
		has_unknown_height: item.size_hint == none
	}
}

fn summary_zero() ListItemSummary { return ListItemSummary{} }

fn add_summary(mut total ListItemSummary, summary ListItemSummary) {
	total.count += summary.count
	total.rendered_count += summary.rendered_count
	total.unrendered_count += summary.unrendered_count
	total.height += summary.height
	total.has_focus_handles = total.has_focus_handles || summary.has_focus_handles
	total.has_unknown_height = total.has_unknown_height || summary.has_unknown_height
}

fn count_zero() int { return 0 }

fn count_add_summary(count int, summary ListItemSummary) int { return count + summary.count }

fn height_zero() f32 { return 0 }

fn height_add_summary(height f32, summary ListItemSummary) f32 { return height + summary.height }

fn count_cmp(count int, summary ListItemSummary) int {
	return if count < summary.count {
		-1
	} else if count > summary.count {
		1
	} else {
		0
	}
}

fn height_cmp(height f32, summary ListItemSummary) int { return pixel_cmp(height, summary.height) }

fn pixel_cmp(a f32, b f32) int {
	if a < b { return -1 }
	if a > b { return 1 }
	if a == b { return 0 }
	// Pixels::Ord uses partial_cmp, falling back to IEEE total_cmp for NaNs.
	mut lhs := i32(math.f32_bits(a))
	mut rhs := i32(math.f32_bits(b))
	lhs ^= i32(u32(lhs >> 31) >> 1)
	rhs ^= i32(u32(rhs >> 31) >> 1)
	return if lhs < rhs {
		-1
	} else if lhs > rhs {
		1
	} else {
		0
	}
}

fn px_min(a f32, b f32) f32 { return if pixel_cmp(a, b) <= 0 { a } else { b } }

fn px_max(a f32, b f32) f32 { return if pixel_cmp(a, b) >= 0 { a } else { b } }

fn clamp_fraction(value f32) f32 {
	return if value < 0 {
		0
	} else if value > 1 {
		1
	} else {
		value
	}
}

// Immutable snapshots share this Arc. Rebuilds preserve item ownership and use
// the same 12-entry fan-out and summary aggregation as upstream from_iter.
fn tree_from_items(items []ListItem) ItemTree {
	mut nodes := []SummaryNode{}
	for start := 0; start < items.len; start += 12 {
		end := if start + 12 < items.len { start + 12 } else { items.len }
		mut summary := summary_zero()
		for i in start .. end { add_summary(mut summary, item_summary(&items[i])) }
		nodes << SummaryNode{ summary: summary, start: start, end: end, leaf: true }
	}
	if nodes.len == 0 { nodes << SummaryNode{ leaf: true } }
	mut level_start := 0
	mut level_end := nodes.len
	for level_end - level_start > 1 {
		next_start := nodes.len
		for start := level_start; start < level_end; start += 12 {
			end := if start + 12 < level_end { start + 12 } else { level_end }
			mut summary := summary_zero()
			for i in start .. end { add_summary(mut summary, nodes[i].summary) }
			nodes << SummaryNode{ summary: summary, start: nodes[start].start, end: nodes[end - 1].end, child_start: start, child_end: end }
		}
		level_start = next_start
		level_end = nodes.len
	}
	return ItemTree{ core: arc.new(ItemTreeCore{ items: items, nodes: nodes, root: level_start }) }
}

fn tree_summary(tree &ItemTree) ListItemSummary {
	core := tree.core.get()
	return core.nodes[core.root].summary
}

fn tree_find_count(tree &ItemTree, target int, bias Bias) SeekResult {
	return tree_find(tree, true, target, 0, bias, 0)
}

fn tree_find_height(tree &ItemTree, target f32, bias Bias) SeekResult {
	return tree_find(tree, false, 0, target, bias, 0)
}

fn tree_find_height_from(tree &ItemTree, target f32, bias Bias, minimum_index int) SeekResult {
	return tree_find(tree, false, 0, target, bias, minimum_index)
}

fn tree_find(tree &ItemTree, by_count bool, count int, height f32, bias Bias, minimum_index int) SeekResult {
	core := tree.core.get()
	mut node_ix := core.root
	mut start := summary_zero()
	for {
		node := core.nodes[node_ix]
		if node.leaf {
			for i in node.start .. node.end {
				mut end := start
				add_summary(mut end, item_summary(&core.items[i]))
				comparison := if by_count { count_cmp(count, end) } else { height_cmp(height, end) }
				if i >= minimum_index && (comparison < 0 || (comparison == 0 && bias == .left)) {
					return SeekResult{ index: i, start: start, end: end }
				}
				start = end
			}
			return SeekResult{ index: node.end, start: start, end: start }
		}
		mut found := false
		for child in node.child_start .. node.child_end {
			mut end := start
			add_summary(mut end, core.nodes[child].summary)
			comparison := if by_count { count_cmp(count, end) } else { height_cmp(height, end) }
			if core.nodes[child].end > minimum_index && (comparison < 0 || (comparison == 0 && bias == .left)) {
				node_ix = child
				found = true
				break
			}
			start = end
		}
		if !found { return SeekResult{ index: node.end, start: start, end: start } }
	}
	return SeekResult{}
}

fn tree_prefix(tree &ItemTree, count int) ListItemSummary {
	return tree_find_count(tree, count, .right).start
}

fn tree_replace(tree &ItemTree, start int, end int, replacements []ListItem) ItemTree {
	defer { drop_owned(replacements) }
	core := tree.core.get()
	assert start >= 0 && end >= start
	from := if start < core.items.len { start } else { core.items.len }
	until := if end < core.items.len { end } else { core.items.len }
	mut items := []ListItem{cap: core.items.len - (until - from) + replacements.len}
	for i in 0 .. from { items << clone_item(&core.items[i]) }
	for i in 0 .. replacements.len { items << clone_item(&replacements[i]) }
	for i in until .. core.items.len { items << clone_item(&core.items[i]) }
	return tree_from_items(items)
}

fn focused_item_index(tree &ItemTree, window &Window, app &App) ?int {
	core := tree.core.get()
	return focused_node_index(core, core.root, window, app)
}

fn focused_node_index(core &ItemTreeCore, index int, window &Window, app &App) ?int {
	node := core.nodes[index]
	if !node.summary.has_focus_handles { return none }
	if node.leaf {
		for i in node.start .. node.end {
			if item_contains_focused(&core.items[i], window, app) { return i }
		}
		return none
	}
	for i in node.child_start .. node.child_end {
		if result := focused_node_index(core, i, window, app) { return result }
	}
	return none
}
