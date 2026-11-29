// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

pub fn (mut selected SelectedEntry) invalidate() {
	if selected.kind == .valid {
		selected.kind = .invalidated
		selected.index = 0
	} else if selected.kind == .none {
		selected.kind = .invalidated
		selected.entry = none
	}
}

pub fn (selected &SelectedEntry) is_invalidated() bool { return selected.kind == .invalidated }

pub fn (children &FsChildren) may_be_fold_part() bool {
	return children.dirs == 0 || (children.dirs == 1 && children.files == 0)
}

pub fn (outline &IndexedOutline) is_hidden_by(ancestor &IndexedOutline) bool {
	return outline.outline.depth > ancestor.outline.depth && ancestor.ranked_range.contains(outline.ranked_range.start)
}

// Only the next outline's depth is inspected by the source closure. Passing
// that optional scalar avoids cloning an unrelated outline's owned label.
pub fn (outline &IndexedOutline) cache_children(next_depth ?int, mut children map[string]bool) {
	children[outline_child_key(outline.outline.range, outline.outline.depth)] = if depth := next_depth {
		depth > outline.outline.depth
	} else {
		false
	}
}

pub fn (mut buffer BufferOutlines) invalidate_outlines() {
	if buffer.outlines.kind == .outlines { buffer.outlines.kind = .invalidated }
}

pub fn (buffer &BufferOutlines) iter_outlines() []Outline {
	return if buffer.outlines.kind == .not_fetched {
		[]Outline{}
	} else {
		buffer.outlines.items.clone()
	}
}

pub fn (buffer &BufferOutlines) should_fetch_outlines() bool {
	return buffer.outlines.kind != .outlines
}

struct RankedIndex {
	index int
	rank  int
}

fn outline_order_by(outlines &[]IndexedOutline, by_end bool) []int {
	mut ranked := []RankedIndex{cap: outlines.len}
	for index, outline in outlines {
		ranked << RankedIndex{
			index: index
			rank:  if by_end {
				outline.ranked_range.end
			} else {
				outline.ranked_range.start
			}
		}
	}
	ranked.sort(a.rank > b.rank)
	return ranked.map(it.index)
}

fn expanded_excerpt_order(excerpts &[]ExcerptOutlines, by_end bool) []int {
	mut ranked := []RankedIndex{cap: excerpts.len}
	for index, excerpt in excerpts {
		if excerpt.expanded {
			ranked << RankedIndex{
				index: index
				rank:  if by_end {
					excerpt.ranked_range.end
				} else {
					excerpt.ranked_range.start
				}
			}
		}
	}
	ranked.sort(a.rank > b.rank)
	return ranked.map(it.index)
}

fn ordered_int_keys(values &map[int]int) []int {
	mut keys := values.keys()
	keys.sort()
	return keys
}

fn prefix_value(values &map[int]int, position int) ?int {
	keys := ordered_int_keys(values)
	mut last := -1
	for key in keys {
		if key > position { break }
		last = key
	}
	if last < 0 { return none }
	return values[last]
}

// The two source instantiations use usize and Reverse<usize>. The reverse
// owner ordering is represented by a negative owner index, keeping the same
// prefix-minimum comparisons without changing the cache-owner tie break.
pub fn BufferOutlines.insert_outline_prefix_minimum(mut minimums map[int]int, position int, value int) {
	if previous := prefix_value(&minimums, position) {
		if previous <= value { return }
	}
	for next_position in ordered_int_keys(&minimums) {
		if next_position < position { continue }
		if minimums[next_position] < value { break }
		minimums.delete(next_position)
	}
	minimums[position] = value
}

pub fn BufferOutlines.assign_outline_cache_owners(outlines &[]IndexedOutline, mut excerpts []ExcerptOutlines) {
	outline_order := outline_order_by(outlines, false)
	excerpt_order := expanded_excerpt_order(&excerpts, true)
	mut owners := []int{len: outlines.len, init: -1}
	mut frontier := map[int]int{}
	mut cursor := 0
	for index in outline_order {
		outline := outlines[index].clone()
		for cursor < excerpt_order.len {
			excerpt_index := excerpt_order[cursor]
			if excerpts[excerpt_index].ranked_range.end < outline.ranked_range.start { break }
			BufferOutlines.insert_outline_prefix_minimum(mut frontier, excerpts[excerpt_index].ranked_range.start, -excerpt_index)
			cursor++
		}
		if owner := prefix_value(&frontier, outline.ranked_range.end) { owners[index] = -owner }
	}
	for index, owner in owners { if owner >= 0 { excerpts[owner].children_to_cache << index } }
}

pub fn BufferOutlines.outlines_are_well_formed(outlines &[]IndexedOutline) bool {
	for i := 1; i < outlines.len; i++ {
		if outlines[i - 1].ranked_range.start > outlines[i].ranked_range.start { return false }
	}
	mut ancestors := []int{}
	for index, outline in outlines {
		if outline.ranked_range.start > outline.ranked_range.end { return false }
		for ancestors.len > 0 && outlines[ancestors.last()].outline.depth >= outline.outline.depth {
			parent := ancestors.pop()
			if outlines[parent].ranked_range.end > outline.ranked_range.start { return false }
		}
		if ancestors.len > 0 && outline.ranked_range.end > outlines[ancestors.last()].ranked_range.end {
			return false
		}
		ancestors << index
	}
	return true
}

fn lower_bound_int(items &[]int, value int) int {
	mut lo := 0
	mut hi := items.len
	for lo < hi {
		mid := lo + (hi - lo) / 2
		if items[mid] < value { lo = mid + 1 } else { hi = mid }
	}
	return lo
}

fn upper_bound_int(items &[]int, value int) int {
	mut lo := 0
	mut hi := items.len
	for lo < hi {
		mid := lo + (hi - lo) / 2
		if items[mid] <= value { lo = mid + 1 } else { hi = mid }
	}
	return lo
}

fn insert_sorted_int(mut items []int, value int) {
	index := lower_bound_int(&items, value)
	if index == items.len {
		items << value
	} else if items[index] != value {
		items.insert(index, value)
	}
}

fn upper_bound_outline_start(outlines &[]IndexedOutline, value int) int {
	mut lo := 0
	mut hi := outlines.len
	for lo < hi {
		mid := lo + (hi - lo) / 2
		if outlines[mid].ranked_range.start <= value { lo = mid + 1 } else { hi = mid }
	}
	return lo
}

pub fn BufferOutlines.collect_nested_outlines(outlines &[]IndexedOutline, mut excerpts []ExcerptOutlines, mut children map[string]bool) {
	mut collapsed_ancestor := -1
	mut unfolded := map[int]bool{}
	for index, outline in outlines {
		if collapsed_ancestor >= 0 {
			ancestor := outlines[collapsed_ancestor].clone()
			if outline.is_hidden_by(&ancestor) { continue }
		}
		collapsed_ancestor = if outline.collapsed { index } else { -1 }
		unfolded[index] = true
	}
	mut active := []int{}
	mut unfolded_active := []int{}
	outline_order := outline_order_by(outlines, true)
	excerpt_order := expanded_excerpt_order(&excerpts, false)
	mut cursor := 0
	for excerpt_index in excerpt_order {
		excerpt_start := excerpts[excerpt_index].ranked_range.start
		excerpt_end := excerpts[excerpt_index].ranked_range.end
		for cursor < outline_order.len && outlines[outline_order[cursor]].ranked_range.end >= excerpt_start {
			index := outline_order[cursor]
			insert_sorted_int(mut active, index)
			if index in unfolded { insert_sorted_int(mut unfolded_active, index) }
			cursor++
		}
		limit := upper_bound_outline_start(outlines, excerpt_end)
		for index in unfolded_active {
			if index >= limit { break }
			excerpts[excerpt_index].visible << outlines[index].outline.clone()
		}
		for index in excerpts[excerpt_index].children_to_cache.clone() {
			next_position := lower_bound_int(&active, index + 1)
			mut next_depth := ?int(none)
			if next_position < active.len && active[next_position] < limit {
				next_depth = outlines[active[next_position]].outline.depth
			}
			outlines[index].cache_children(next_depth, mut children)
		}
	}
}

struct OutlineStartSet implements IClone {
mut:
	items []int
}

struct OutlineDepthMinimum implements IClone {
mut:
	values map[int]int
}

// Borrowed query data retains the segment-tree pruning from the Rust closure.
// It is used only during the call and never escapes the captured arrays.
struct OutlineNodePredicate {
	starts         &[]OutlineStartSet
	depths         &[]OutlineDepthMinimum
	excerpt_end    int
	has_ancestor   bool
	ancestor_start int
	ancestor_end   int
	ancestor_depth int
}

fn (predicate &OutlineNodePredicate) has_match(node int) bool {
	items := (*predicate.starts)[node].items.clone()
	if items.len == 0 || items[0] > predicate.excerpt_end { return false }
	if !predicate.has_ancestor { return true }
	if items[0] < predicate.ancestor_start { return true }
	position := upper_bound_int(&items, predicate.excerpt_end) - 1
	if position >= 0 && items[position] >= predicate.ancestor_end { return true }
	minimums := (*predicate.depths)[node].values.clone()
	if depth := prefix_value(&minimums, predicate.excerpt_end) {
		return depth <= predicate.ancestor_depth
	}
	return false
}

fn BufferOutlines.next_outline(first int, leaf_count int, predicate &OutlineNodePredicate) ?int {
	if first >= leaf_count { return none }
	mut node := leaf_count + first
	for {
		for node % 2 == 0 { node /= 2 }
		if predicate.has_match(node) {
			for node < leaf_count {
				node *= 2
				if !predicate.has_match(node) { node++ }
			}
			return node - leaf_count
		}
		node++
		if node > 0 && node & (node - 1) == 0 { return none }
	}
	return none
}

pub fn BufferOutlines.collect_overlapping_outlines(outlines &[]IndexedOutline, mut excerpts []ExcerptOutlines, mut children map[string]bool) {
	mut leaf_count := 1
	for leaf_count < outlines.len { leaf_count *= 2 }
	mut starts := []OutlineStartSet{len: 2 * leaf_count}
	mut depths := []OutlineDepthMinimum{len: 2 * leaf_count}
	outline_order := outline_order_by(outlines, true)
	excerpt_order := expanded_excerpt_order(&excerpts, false)
	mut cursor := 0
	for excerpt_index in excerpt_order {
		excerpt_start := excerpts[excerpt_index].ranked_range.start
		excerpt_end := excerpts[excerpt_index].ranked_range.end
		for cursor < outline_order.len && outlines[outline_order[cursor]].ranked_range.end >= excerpt_start {
			index := outline_order[cursor]
			mut node := leaf_count + index
			for node > 0 {
				insert_sorted_int(mut starts[node].items, outlines[index].ranked_range.start)
				BufferOutlines.insert_outline_prefix_minimum(mut depths[node].values, outlines[index].ranked_range.start, outlines[index].outline.depth)
				node /= 2
			}
			cursor++
		}
		for index in excerpts[excerpt_index].children_to_cache.clone() {
			predicate := OutlineNodePredicate{ starts: &starts, depths: &depths, excerpt_end: excerpt_end }
			mut next_depth := ?int(none)
			if next := BufferOutlines.next_outline(index + 1, leaf_count, &predicate) {
				next_depth = outlines[next].outline.depth
			}
			outlines[index].cache_children(next_depth, mut children)
		}
		mut collapsed_ancestor := -1
		mut first := 0
		for {
			predicate := OutlineNodePredicate{
				starts:         &starts
				depths:         &depths
				excerpt_end:    excerpt_end
				has_ancestor:   collapsed_ancestor >= 0
				ancestor_start: if collapsed_ancestor >= 0 {
					outlines[collapsed_ancestor].ranked_range.start
				} else {
					0
				}
				ancestor_end:   if collapsed_ancestor >= 0 {
					outlines[collapsed_ancestor].ranked_range.end
				} else {
					0
				}
				ancestor_depth: if collapsed_ancestor >= 0 {
					outlines[collapsed_ancestor].outline.depth
				} else {
					0
				}
			}
			index := BufferOutlines.next_outline(first, leaf_count, &predicate) or { break }
			excerpts[excerpt_index].visible << outlines[index].outline.clone()
			collapsed_ancestor = if outlines[index].collapsed { index } else { -1 }
			first = index + 1
		}
	}
}

pub fn (entry &FsEntryPath) equals(other &FsEntryPath) bool { return entry.path == other.path }

pub fn (entry &FsEntryFile) equals(other &FsEntryFile) bool {
	return entry.buffer_id == other.buffer_id
}

pub fn (entry &FsEntryFile) hash_key() string { return entry.buffer_id.str() }

pub fn (entry &FsEntryDirectory) equals(other &FsEntryDirectory) bool {
	return entry.worktree_id == other.worktree_id && entry.first_buffer_id == other.first_buffer_id && entry.entry.path == other.entry.path
}

pub fn (entry &FsEntryDirectory) hash_key() string {
	return '${entry.worktree_id}:${entry.first_buffer_id}:${entry.entry.path.len}:${entry.entry.path}'
}

pub fn (entry &FsEntryExternalFile) equals(other &FsEntryExternalFile) bool {
	return entry.buffer_id == other.buffer_id
}

pub fn (entry &FsEntryExternalFile) hash_key() string { return entry.buffer_id.str() }

pub fn (entry &FsEntry) buffer_id() ?u64 {
	return match entry.kind {
		.file { entry.file.buffer_id }
		.external_file { entry.external_file.buffer_id }
		.directory { none }
	}
}

pub fn (entry &FsEntry) equals(other &FsEntry) bool {
	if entry.kind == .directory && other.kind == .directory {
		return entry.directory.equals(&other.directory)
	}
	id := entry.buffer_id() or { return false }
	return id == (other.buffer_id() or { return false })
}

pub fn (entry &FoldedDirsEntry) equals(other &FoldedDirsEntry) bool {
	if entry.worktree_id != other.worktree_id || entry.first_buffer_id != other.first_buffer_id || entry.entries.len != other.entries.len {
		return false
	}
	for index, path in entry.entries { if !path.equals(&other.entries[index]) { return false } }
	return true
}

pub fn (entry &OutlineEntry) buffer_id() u64 {
	return if entry.kind == .excerpt {
		entry.excerpt.context.start.buffer_id
	} else {
		entry.outline.range.start.buffer_id
	}
}

pub fn (entry &OutlineEntry) range() AnchorRange {
	return if entry.kind == .excerpt { entry.excerpt.context } else { entry.outline.range }
}

pub fn (entry &OutlineEntry) equals(other &OutlineEntry) bool {
	return entry.kind == other.kind && if entry.kind == .excerpt {
		entry.excerpt == other.excerpt
	} else {
		entry.outline == other.outline
	}
}

pub fn (excerpt &ExcerptRange) contains(anchor Anchor, snapshot &BufferSnapshot) !bool {
	return snapshot.cmp_anchors(excerpt.context.start, anchor)! <= 0 && snapshot.cmp_anchors(excerpt.context.end, anchor)! >= 0
}

pub fn (entry &PanelEntry) equals(other &PanelEntry) bool {
	if entry.kind != other.kind { return false }
	return match entry.kind {
		.fs { entry.fs.equals(&other.fs) }
		.folded_dirs { entry.folded.equals(&other.folded) }
		.outline { entry.outline.equals(&other.outline) }
		.search {
			entry.search.kind == other.search.kind && entry.search.match_range == other.search.match_range
		}
	}
}

pub fn directory_element_id(worktree_id u64, first_buffer_id u64, path string) DirectoryElementId {
	return DirectoryElementId{ name: 'directory-${first_buffer_id}-${path}', worktree_id: worktree_id }
}

pub fn is_parent_row(entry &PanelEntry, worktree_id u64, parent_path string) bool {
	if entry.kind == .fs && entry.fs.kind == .directory {
		return entry.fs.directory.worktree_id == worktree_id && entry.fs.directory.entry.path == parent_path
	}
	if entry.kind == .folded_dirs {
		return entry.folded.worktree_id == worktree_id && entry.folded.entries.len > 0 && entry.folded.entries.last().path == parent_path
	}
	return false
}

pub fn is_deleted_file(file &BufferFile, status ?FileStatus, has_base_text bool) bool {
	return match file.disk_state.kind {
		.deleted { true }
		.historic { file.disk_state.was_deleted }
		.present { false }
		.new_file {
			if s := status { s.is_deleted() || has_base_text } else { has_base_text }
		}
	}
}
