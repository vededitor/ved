// SPDX-License-Identifier: GPL-3.0-or-later
module editorinput

pub fn (mut e Editor) insert(value &string) ! {
	e.replace_selections(value, if value.len > 0 { Autoindent.block } else { Autoindent.disabled }, false)!
}

// Pair each linked range with a clone of the shared inserted text.
// BEGIN TRANSLATED INPUT COMMENTS Editor.linked_edits_for_selections
// input.rs:L956 — translated comment
// Collects linked edits for the current selections, pairing each linked
// input.rs:L957 — translated comment
// range with `text`.
// END TRANSLATED INPUT COMMENTS Editor.linked_edits_for_selections
pub fn (e &Editor) linked_edits_for_selections(value Text) []Edit {
	mut edits := []Edit{}
	if e.linked_edit_ranges.len > 0 {
		for selection in e.selections {
			query := e.snapshot.buffer_range(selection.range()) or { continue }
			if ranges := e.linked_editing_ranges_for(query) {
				for range in ranges {
					edits << Edit{ range: range.range, buffer_id: range.buffer_id, text: value.clone(), source_version: e.snapshot.version }
				}
			}
		}
	}
	return edits
}

// Delete selected contents and their associated linked-edit ranges.
// BEGIN TRANSLATED INPUT COMMENTS Editor.delete_selections_with_linked_edits
// input.rs:L974 — translated comment
// Deletes the content covered by the current selections and applies
// input.rs:L975 — translated comment
// linked edits.
// END TRANSLATED INPUT COMMENTS Editor.delete_selections_with_linked_edits
pub fn (mut e Editor) delete_selections_with_linked_edits() ! {
	empty := ''
	e.replace_selections(&empty, .disabled, true)!
}

// BEGIN TRANSLATED INPUT COMMENTS Editor.linked_editing_ranges_for
// input.rs:L1919 — translated comment
// find offset from the start of current range to current cursor position
// input.rs:L1927 — translated comment
// Current range has associated linked ranges.
// END TRANSLATED INPUT COMMENTS Editor.linked_editing_ranges_for
pub fn (e &Editor) linked_editing_ranges_for(query BufferRange) ?[]BufferRange {
	if e.linked_edit_ranges.len == 0 { return none }
	mut buffer_len := -1
	for span in e.snapshot.spans {
		if span.buffer_id == query.buffer_id {
			buffer_len = span.buffer_len
			break
		}
	}
	if buffer_len < 0 { return none }
	mut base_index := -1
	for i, set in e.linked_edit_ranges {
		if set.buffer_id == query.buffer_id && set.base.contains(query.range) {
			base_index = i
			break
		}
	}
	if base_index < 0 { return none }
	base := &e.linked_edit_ranges[base_index]
	// Compute the cursor's offsets relative to the matching base range.
	start_difference := query.range.start - base.base.start
	end_difference := query.range.end - base.base.start
	mut result := []BufferRange{}
	for linked in base.linked {
		start := linked.start + start_difference
		end := linked.start + end_difference
		if start > buffer_len || end > buffer_len { continue }
		mut selected := false
		for s in e.selections {
			selection := e.snapshot.buffer_range(s.range()) or { continue }
			if selection.buffer_id == query.buffer_id && selection.range.start <= end && selection.range.end >= start {
				selected = true
				break
			}
		}
		if selected { continue }
		// The current range's associated linked ranges use right-biased anchors.
		result << BufferRange{query.buffer_id, Range{start, end}}
	}
	return result
}

// Replace selections with text; disabled autoindent means exactly no autoindent.
// Read-only editors return without edits or notifications.
// BEGIN TRANSLATED INPUT COMMENTS Editor.replace_selections
// input.rs:L1982 — translated comment
// Replaces the editor's selections with the provided `text`, applying the
// input.rs:L1983 — translated comment
// given `autoindent_mode` (`None` will skip autoindentation).
// input.rs:L1984 — translated comment

// input.rs:L1985 — translated comment
// Early returns if the editor is in read-only mode, without applying any
// input.rs:L1986 — translated comment
// edits.
// END TRANSLATED INPUT COMMENTS Editor.replace_selections
pub fn (mut e Editor) replace_selections(value &string, mode Autoindent, apply_linked_edits bool) ! {
	if e.snapshot.read_only { return }
	shared := text(value.clone())
	e.begin()!
	defer { e.end() }
	old := e.host.core.get().api.adjusted_selections(e.host.core.get().id, &e.snapshot, &e.selections)!
	mut linked := []Edit{}
	if apply_linked_edits { linked = e.linked_edits_for_selections(shared.clone()) }
	mut edits := []Edit{}
	mut anchors := []Anchor{}
	for selection in old {
		anchors << Anchor{selection.head(), .right}
		edits << Edit{ range: selection.range(), text: shared.clone() }
	}
	mut resolved := e.apply(edits, anchors, mode, false)!
	if linked.len > 0 {
		mut follow := []Anchor{}
		for offset in resolved { follow << Anchor{offset, .right} }
		resolved = e.apply(linked, follow, .disabled, false)!
	}
	mut updated := []Selection{}
	for i, selection in old {
		updated << Selection{ id: selection.id, start: resolved[i], end: resolved[i], reversed: selection.reversed }
	}
	e.select(updated, true, true)!
	if apply_linked_edits { e.notice(Notice{ kind: .refresh_linked_ranges })! }
	e.notice(Notice{ kind: .notify })!
}

pub fn (mut e Editor) delete_to_previous_word_start(action DeleteAction) ! {
	e.delete_by_movement(.previous_word, action)!
}

pub fn (mut e Editor) delete_to_previous_subword_start(action DeleteAction) ! {
	e.delete_by_movement(.previous_subword, action)!
}

pub fn (mut e Editor) delete_to_next_word_end(action DeleteAction) ! {
	e.delete_by_movement(.next_word, action)!
}

pub fn (mut e Editor) delete_to_next_subword_end(action DeleteAction) ! {
	e.delete_by_movement(.next_subword, action)!
}

fn (mut e Editor) delete_by_movement(movement Movement, action DeleteAction) ! {
	if e.snapshot.read_only { return }
	e.begin()!
	defer { e.end() }
	if movement in [.previous_word, .previous_subword] { e.select_autoclose_pair()! }
	mut selections := e.selections.clone()
	for mut selection in selections {
		if !selection.is_empty() { continue }
		core := e.host.core.get()
		cursor := core.api.movement(core.id, &e.snapshot, movement, selection.head(), action.ignore_newlines)!
		adjusted := core.api.greedy_deletion(core.id, &e.snapshot, selection.head(), cursor, action.ignore_brackets)!
		selection.set_head(adjusted)
	}
	e.select(selections, true, true)!
	empty := ''
	e.insert(&empty)!
}

pub fn (mut e Editor) delete_to_beginning_of_line(stop_at_indent bool) ! {
	if e.snapshot.read_only { return }
	e.begin()!
	defer { e.end() }
	mut selections := e.selections.clone()
	for mut s in selections { s.reversed = true }
	e.select(selections, true, true)!
	e.command(.select_beginning, stop_at_indent)!
	e.command(.backspace, false)!
}

pub fn (mut e Editor) delete_to_end_of_line() ! {
	if e.snapshot.read_only { return }
	e.begin()!
	defer { e.end() }
	mut selections := e.selections.clone()
	for mut s in selections { s.reversed = false }
	e.select(selections, true, true)!
	e.command(.select_end, false)!
	e.command(.delete, false)!
}

pub fn (mut e Editor) cut_to_end_of_line(stop_at_newlines bool) ! {
	if e.snapshot.read_only { return }
	e.begin()!
	defer { e.end() }
	mut selections := e.selections.clone()
	for mut s in selections { s.reversed = false }
	e.select(selections, true, true)!
	e.command(.select_end, false)!
	if !stop_at_newlines {
		mut updated := e.selections.clone()
		for mut selection in updated {
			if selection.is_empty() {
				selection.end = e.snapshot.line_start(e.snapshot.point(selection.end).row + 1)
			}
		}
		e.select(updated, true, true)!
	}
	e.command(.cut, false)!
}

// Expand an empty selection touching its innermost autoclose region to include
// both delimiters; configured implicit pairs use the same byte checks.
// BEGIN TRANSLATED INPUT COMMENTS Editor.select_autoclose_pair
// input.rs:L2043 — translated comment
// If any empty selections is touching the start of its innermost containing autoclose
// input.rs:L2044 — translated comment
// region, expand it to select the brackets.
// END TRANSLATED INPUT COMMENTS Editor.select_autoclose_pair
pub fn (mut e Editor) select_autoclose_pair() ! {
	indices := e.selections_with_autoclose_regions(&e.selections)
	mut selections := e.selections.clone()
	for i, mut selection in selections {
		if !selection.is_empty() { continue }
		if indices[i] >= 0 {
			region := &e.autoclose_regions[indices[i]]
			if selection.start == region.range.start && region.range.start >= region.pair.start.len {
				start := region.range.start - region.pair.start.len
				if e.snapshot.contains_at(start, &region.pair.start) && e.snapshot.contains_at(region.range.end, &region.pair.end) {
					selection.start = start
					selection.end = region.range.end + region.pair.end.len
					continue
				}
			}
		}
		scope := e.snapshot.language_at(selection.start) or { continue }
		if !scope.always_treat_brackets_as_autoclosed { continue }
		for pair in scope.brackets {
			if !pair.enabled || !pair.close { continue }
			if e.snapshot.contains_at(selection.start, &pair.end) && e.snapshot.contains_at(max(0, selection.start - pair.start.len), &pair.start) {
				selection.start -= pair.start.len
				selection.end += pair.end.len
				break
			}
		}
	}
	e.select(selections, false, true)!
}

// Remove invalid anchors and regions whose selection no longer overlaps them.
// BEGIN TRANSLATED INPUT COMMENTS Editor.invalidate_autoclose_regions
// input.rs:L2112 — translated comment
// Remove any autoclose regions that no longer contain their selection or have invalid anchors in ranges.
// END TRANSLATED INPUT COMMENTS Editor.invalidate_autoclose_regions
pub fn (mut e Editor) invalidate_autoclose_regions(selections &[]Selection) {
	mut retained := []AutocloseRegion{}
	mut base := 0
	for region in e.autoclose_regions {
		if !region.valid { continue }
		mut i := 0
		for base + i < selections.len {
			selection := selections[base + i]
			if selection.end < region.range.start {
				base++
				continue
			}
			if selection.start > region.range.end { break }
			if selection.id == region.selection_id {
				retained << region.clone()
				break
			}
			i++
		}
	}
	e.autoclose_regions = retained
}

// BEGIN TRANSLATED INPUT COMMENTS Editor.unwrap_syntax_node
// input.rs:L1743 — translated comment
// subtracting the offset requires sorting
// END TRANSLATED INPUT COMMENTS Editor.unwrap_syntax_node
pub fn (mut e Editor) unwrap_syntax_node() ! {
	if e.snapshot.read_only { return }
	mut selections := e.selections.clone()
	// Replacement offset subtraction requires increasing source positions.
	selections.sort(a.start < b.start)
	mut edits := []Edit{}
	mut ids := []u64{}
	for selection in selections {
		mut child := selection.range()
		if selection.is_empty() {
			if ancestor := e.snapshot.syntax_ancestor(child) { child = ancestor }
		}
		mut parent := child
		for {
			ancestor := e.snapshot.syntax_ancestor(parent) or { break }
			parent = ancestor
			if parent.start < child.start || parent.end > child.end { break }
		}
		if parent == child { continue }
		edits << Edit{ range: parent, text: text(e.snapshot.slice(child)) }
		ids << selection.id
	}
	if edits.len == 0 { return }
	e.begin()!
	defer { e.end() }
	_ := e.apply(edits.clone(), []Anchor{}, .disabled, false)!
	mut offset := 0
	mut updated := []Selection{}
	for i, edit in edits {
		start := edit.range.start - offset
		offset += edit.range.end - edit.range.start - edit.text.len()
		updated << Selection{ id: ids[i], start: start, end: start + edit.text.len() }
	}
	e.select(updated, true, true)!
}

pub fn (mut e Editor) insert_snippet_at_selections(action &InsertSnippet) ! {
	e.try_insert_snippet_at_selections(action) or {
		e.notice(Notice{ kind: .log_error, text: err.msg() })!
	}
}

// BEGIN TRANSLATED INPUT COMMENTS Editor.try_insert_snippet_at_selections
// input.rs:L2254 — translated comment
// todo(andrew): open modal to select snippet
// END TRANSLATED INPUT COMMENTS Editor.try_insert_snippet_at_selections
pub fn (mut e Editor) try_insert_snippet_at_selections(action &InsertSnippet) ! {
	mut ranges := []Range{}
	for selection in e.selections { ranges << selection.range() }
	core := e.host.core.get()
	mut body := ''
	if supplied := action.snippet {
		if action.language != none || action.name != none {
			return error('`snippet` is mutually exclusive with `language` and `name`')
		}
		body = supplied.clone()
	} else if name := action.name {
		if !core.api.has_project(core.id) { return error('no project') }
		query := SnippetQuery{ language: if language := action.language {
			?string(language.clone())
		} else {
			none
		} }
		candidates := core.api.snippets_for(core.id, &query)!
		mut found := false
		for candidate in candidates {
			if candidate.name == name {
				body = candidate.body.clone()
				found = true
				break
			}
		}
		if !found { return error('snippet not found') }
	} else {
		// TODO upstream: open a modal to choose a snippet.
		return error('`name` or `snippet` is required')
	}
	snippet := core.api.parse_snippet(core.id, &body)!
	result := core.api.insert_snippet(core.id, &e, &ranges, snippet)!
	e.apply_command_result(&result)
}
