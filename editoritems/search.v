// SPDX-License-Identifier: GPL-3.0-or-later
module editoritems

import sync.arc

// Replace-all commonly expands several hits against the same line.
pub struct SearchHitContext implements Owned {
mut:
	row  OptionalId
	text string
}

pub struct HitContext implements IClone {
pub:
	text  string
	range OffsetRange
}

pub fn (mut context SearchHitContext) for_hit(host &Host, snapshot &Snapshot, hit AnchorRange) !HitContext {
	start_offset := anchor_offset(host, snapshot, hit.start)!
	end_offset := anchor_offset(host, snapshot, hit.end)!
	start := offset_to_point(&snapshot.text, start_offset)
	end := offset_to_point(&snapshot.text, end_offset)
	mut range := OffsetRange{}
	if start.row == end.row {
		if !context.row.present || context.row.value != start.row {
			line_start := point_to_offset(&snapshot.text, Point{ row: start.row }, .left)
			line_end := snapshot.text.index_after('\n', line_start) or { snapshot.text.len }
			context.text = snapshot.text[line_start..line_end].clone()
			context.row = OptionalId{ present: true, value: start.row }
		}
		range = OffsetRange{ start: int(start.column), end: int(end.column) }
	} else {
		context.row = OptionalId{}
		context.text = snapshot.text[start_offset..end_offset].clone()
		range = OffsetRange{ end: context.text.len }
	}
	// V returns an independent owner instead of exposing a mutable-cache borrow.
	return HitContext{ text: context.text.clone(), range: range }
}

pub fn (editor &Editor) get_matches() []AnchorRange { return editor.search_matches.clone() }

pub fn (mut editor Editor) clear_matches() ! {
	if editor.search_matches_present {
		editor.search_matches = []AnchorRange{}
		editor.search_matches_present = false
		editor.host.command(Command{ kind: .clear_search_highlights, target: editor.entity.id() })!
		editor.host.command(Command{ kind: .emit_search_matches_invalidated, target: editor.entity.id() })!
	}
}

pub fn (mut editor Editor) update_matches(matches &[]AnchorRange, active_index int) ! {
	updated := !editor.search_matches_present || editor.search_matches != *matches
	editor.search_matches = matches.clone()
	editor.search_matches_present = true
	editor.search_active_index = active_index
	editor.host.command(Command{
		kind:          .set_search_highlights
		target:        editor.entity.id()
		anchor_ranges: matches.clone()
		flag:          active_index >= 0
		number:        u64(if active_index < 0 { 0 } else { active_index })
	})!
	if updated {
		editor.host.command(Command{ kind: .emit_search_matches_invalidated, target: editor.entity.id() })!
	}
}

pub fn (editor &Editor) has_filtered_search_ranges() bool { return editor.search_ranges_present }

pub fn (mut editor Editor) toggle_filtered_search_ranges(enabled ?FilteredSearchRange) ! {
	if editor.has_filtered_search_ranges() {
		editor.previous_search_ranges = editor.search_ranges.clone()
		editor.previous_search_ranges_present = true
		editor.search_ranges = []AnchorRange{}
		editor.search_ranges_present = false
		editor.host.command(Command{ kind: .clear_search_ranges, target: editor.entity.id() })!
	}
	if mode := enabled {
		mut ranges := []AnchorRange{}
		if editor.line_mode {
			snapshot := editor.host.snapshot(editor.entity.id())!
			core := editor.host.core.get()
			adjusted := core.api.adjusted_selections(core.id, editor.entity.id())!
			mut lines := []OffsetRange{}
			for selection in adjusted {
				start := selection.start
				end := selection.end
				if lines.len > 0 && start <= lines.last().end {
					last := lines.last()
					lines[lines.len - 1] = OffsetRange{
						start: last.start
						end:   if end > last.end {
							end
						} else {
							last.end
						}
					}
				} else {
					lines << OffsetRange{ start: start, end: end }
				}
			}
			for line in lines {
				ranges << AnchorRange{ start: anchor_at(&editor.host, &snapshot, line.start, .left)!, end: anchor_at(&editor.host, &snapshot, line.end, .right)! }
			}
		} else {
			for selection in editor.selections {
				ranges << AnchorRange{ start: selection.start, end: selection.end }
			}
		}
		mut any_nonempty := false
		for range in ranges {
			if range.start != range.end {
				any_nonempty = true
				break
			}
		}
		if any_nonempty {
			editor.search_ranges = ranges.clone()
			editor.search_ranges_present = true
		} else {
			if editor.previous_search_ranges_present && mode != .selection {
				editor.search_ranges = editor.previous_search_ranges.clone()
				editor.search_ranges_present = true
			}
			editor.previous_search_ranges = []AnchorRange{}
			editor.previous_search_ranges_present = false
		}
		if editor.search_ranges_present {
			editor.host.command(Command{ kind: .set_search_ranges, target: editor.entity.id(), anchor_ranges: editor.search_ranges.clone() })!
		}
	}
}

pub fn (editor &Editor) supported_options() SearchOptions {
	return SearchOptions{ replacement: !editor.in_project_search, selection: !editor.in_project_search, find_in_results: editor.in_project_search }
}

pub fn (editor &Editor) query_suggestion(override ?SeedQuerySetting) !string {
	settings := editor.host.settings()!
	setting := override or { settings.seed_query }
	if setting == .never { return ''.to_owned() }
	snapshot := editor.host.snapshot(editor.entity.id())!
	core := editor.host.core.get()
	selection := core.api.newest_adjusted_selection(core.id, editor.entity.id())!
	start := selection.start
	end := selection.end
	if start != end { return snapshot.text[start..end].clone() }
	if setting == .selection { return ''.to_owned() }
	word := core.api.surrounding_word(core.id, &snapshot, start, .completion)!
	if word.kind == .word && word.range.start >= 0 && word.range.end > word.range.start && word.range.end <= snapshot.text.len {
		text := snapshot.text[word.range.start..word.range.end].clone()
		if trim_unicode(&text).len > 0 { return text }
	}
	return ''.to_owned()
}

pub fn (mut editor Editor) activate_match(index int, matches &[]AnchorRange) ! {
	if index < 0 || index >= matches.len { return error('match index out of bounds') }
	original := (*matches)[index]
	editor.host.command(Command{ kind: .unfold_ranges, target: editor.entity.id(), anchor_ranges: [original], flag: false, other_flag: true })!
	core := editor.host.core.get()
	range := core.api.range_for_match(core.id, editor.entity.id(), original)!
	settings := editor.host.settings()!
	editor.host.command(Command{
		kind:   if settings.center_on_match {
			.autoscroll_center
		} else {
			.autoscroll_fit
		}
		target: editor.entity.id()
	})!
	editor.host.command(Command{ kind: .select_search_ranges, target: editor.entity.id(), anchor_ranges: [range], flag: true })!
	editor.selections = [Selection{ start: range.start, end: range.end }]
}

pub fn (mut editor Editor) select_matches(matches &[]AnchorRange) ! {
	editor.host.command(Command{ kind: .unfold_ranges, target: editor.entity.id(), anchor_ranges: matches.clone(), flag: false, other_flag: false })!
	editor.host.command(Command{ kind: .select_ranges, target: editor.entity.id(), anchor_ranges: matches.clone(), flag: false })!
	mut selections := []Selection{}
	for range in matches { selections << Selection{ start: range.start, end: range.end } }
	editor.selections = selections
}

pub fn (mut editor Editor) replace(identifier AnchorRange, query &SearchQuery) ! {
	mut replacement := query.replacement.clone()
	if query.replacement_requires_context {
		snapshot := editor.host.snapshot(editor.entity.id())!
		mut context := SearchHitContext{}
		hit := context.for_hit(&editor.host, &snapshot, identifier)!
		core := editor.host.core.get()
		replacement = core.api.replacement_for(core.id, query, &hit.text, hit.range)!
	}
	if replacement.present {
		editor.host.command(Command{ kind: .transact_edits, target: editor.entity.id(), edits: [TextEdit{ range: identifier, replacement: new_shared_text(replacement.value.clone()) }] })!
	}
}

pub fn (mut editor Editor) replace_all(matches &[]AnchorRange, query &SearchQuery) ! {
	snapshot := editor.host.snapshot(editor.entity.id())!
	mut edits := []TextEdit{}
	// Regex variables need the context of each hit; one replacement cannot be
	// reused across all matches. The same-line cache avoids repeated expansion.
	if query.replacement_requires_context {
		mut context := SearchHitContext{}
		core := editor.host.core.get()
		for range in matches {
			hit := context.for_hit(&editor.host, &snapshot, *range)!
			replacement := core.api.replacement_for(core.id, query, &hit.text, hit.range)!
			if replacement.present {
				edits << TextEdit{ range: *range, replacement: new_shared_text(replacement.value.clone()) }
			}
		}
	} else if query.replacement.present {
		mut replacement := new_shared_text(query.replacement.value.clone())
		defer { replacement.drop() }
		for range in matches {
			edits << TextEdit{ range: *range, replacement: replacement.clone() }
		}
	}
	if edits.len > 0 {
		editor.host.command(Command{ kind: .transact_edits, target: editor.entity.id(), edits: edits })!
	}
}

// Start at the cursor, advance count times in the requested direction and wrap.
pub fn (editor &Editor) match_index_for_direction(matches &[]AnchorRange, current_index int, direction Direction, count u64) !int {
	if count == 0 { return current_index }
	if matches.len == 0 || current_index < 0 || current_index >= matches.len {
		return error('match index out of bounds')
	}
	cursor := if editor.selections.len == 1 {
		selection := editor.newest_selection() or { return error('missing newest selection') }
		selection.head()
	} else {
		(*matches)[current_index].start
	}
	snapshot := editor.host.snapshot(editor.entity.id())!
	position := anchor_offset(&editor.host, &snapshot, cursor)!
	mut index := if direction == .next { 0 } else { matches.len - 1 }
	if direction == .next {
		for i, range in matches {
			if anchor_offset(&editor.host, &snapshot, range.start)! > position {
				index = i
				break
			}
		}
	} else {
		for i := matches.len - 1; i >= 0; i-- {
			if anchor_offset(&editor.host, &snapshot, (*matches)[i].end)! < position {
				index = i
				break
			}
		}
	}
	// The first cursor-relative jump above already accounts for one step.
	steps := i64(count - 1)
	mut result := (i64(index) + if direction == .prev { -steps } else { steps }) % i64(matches.len)
	if result < 0 {
		// Preserve the source's len - 1 adjustment, including its boundary
		// behavior; this translation does not silently change Rust navigation.
		result += i64(matches.len - 1)
	}
	assert result < matches.len
	return int(result)
}

pub fn active_match_index(host &Host, direction Direction, ranges &[]AnchorRange, cursor Anchor, snapshot &Snapshot) ![]int {
	if ranges.len == 0 { return []int{} }
	position := anchor_offset(host, snapshot, cursor)!
	mut low := 0
	mut high := ranges.len
	for low < high {
		mid := low + (high - low) / 2
		range := (*ranges)[mid]
		if anchor_offset(host, snapshot, range.end)! < position {
			low = mid + 1
		} else if anchor_offset(host, snapshot, range.start)! > position {
			high = mid
		} else {
			return [mid]
		}
	}
	if direction == .prev { return [if low > 0 { low - 1 } else { 0 }] }
	return [if low < ranges.len { low } else { ranges.len - 1 }]
}

pub fn (editor &Editor) active_match_index(direction Direction, matches &[]AnchorRange) ![]int {
	selection := editor.newest_selection() or { return []int{} }
	snapshot := editor.host.snapshot(editor.entity.id())!
	return active_match_index(&editor.host, direction, matches, selection.head(), &snapshot)
}

pub fn (mut editor Editor) search_bar_visibility_changed() {
	editor.expect_bounds_change = editor.last_bounds.clone()
}

pub fn (mut editor Editor) set_select_search_options(options SelectSearchOptions) {
	if editor.select_next_options == options { return }
	editor.select_next_options = options
	editor.select_next_state = false
	editor.select_prev_state = false
}

pub struct SharedQuery implements Owned, IClone, Drop {
	core arc.Arc[SearchQuery]
}

pub struct SharedText implements Owned, IClone, Drop {
	core arc.Arc[string]
}

pub fn new_shared_text(value string) SharedText { return SharedText{ core: arc.new(value) } }

pub fn (value &SharedText) clone() SharedText { return SharedText{ core: value.core.clone() } }

pub fn (value &SharedText) copy_string() string { return value.core.get().clone() }

@[markused]
pub fn (mut value SharedText) drop() { value.core.drop() }

pub fn new_query(query SearchQuery) SharedQuery { return SharedQuery{ core: arc.new(query) } }

pub fn (query &SharedQuery) clone() SharedQuery { return SharedQuery{ core: query.core.clone() } }

pub fn (query &SharedQuery) copy_query() SearchQuery { return query.core.get().clone() }

@[markused]
pub fn (mut query SharedQuery) drop() { query.core.drop() }

pub struct SearchTask implements Owned, Drop {
mut:
	host     Host
	snapshot Snapshot
	query    SharedQuery
	ranges   []AnchorRange
}

pub fn (editor &Editor) find_matches(query SharedQuery) !SearchTask {
	return SearchTask{
		host:     editor.host.clone()
		snapshot: editor.host.snapshot(editor.entity.id())!
		query:    query
		ranges:   editor.search_ranges.clone()
	}
}

pub fn (job SearchTask) run() ![]AnchorRange {
	mut work := job
	defer { work.drop() }
	mut within := work.ranges.clone()
	if within.len == 0 {
		within << AnchorRange{ start: anchor_at(&work.host, &work.snapshot, 0, .left)!, end: anchor_at(&work.host, &work.snapshot, work.snapshot.text.len, .right)! }
	}
	core := work.host.core.get()
	mut ranges := []AnchorRange{}
	for range in within {
		segments := core.api.search_segments(core.id, &work.snapshot, range)!
		for segment in segments {
			chunks := chunk_search_range(&segment.buffer, work.query.core.get(), core.api.num_cpus(core.id), segment.range)
			mut tasks := []Task{}
			// Start every chunk before awaiting any. Each request owns the buffer
			// snapshot and a shared Arc query, like the scoped Rust move futures.
			for chunk in chunks {
				tasks << start_task(&work.host, Request{
					kind:          .search
					search_buffer: segment.buffer.clone()
					search_query:  [work.query.clone()]
					search_range:  chunk
				}, []Entity{})!
			}
			// Receiver order, not completion order, preserves the match ordering.
			for i, mut task in tasks {
				if reply := task.wait() {
					for match_range in reply.ranges {
						start := core.api.text_anchor_at(core.id, &segment.buffer, chunks[i].start + match_range.start, .right)!
						end := core.api.text_anchor_at(core.id, &segment.buffer, chunks[i].start + match_range.end, .left)!
						if segment.has_deleted_hunk {
							base := segment.deleted_hunk_anchor
							ranges << AnchorRange{ start: Anchor{ ...base, diff_base: true, diff_anchor: start }, end: Anchor{ ...base, diff_base: true, diff_anchor: end } }
						} else if mapped := core.api.map_buffer_range(core.id, &work.snapshot, TextAnchorRange{ start: start, end: end }) {
							ranges << mapped
						}
					}
				}
				// A dropped oneshot receiver is ignored, matching `if let Ok`.
				task.drop()
			}
		}
	}
	return ranges
}

@[markused]
pub fn (mut job SearchTask) drop() {
	job.ranges = []AnchorRange{}
	job.snapshot = Snapshot{}
	job.query.drop()
	job.host.drop()
}
