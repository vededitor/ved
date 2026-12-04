// SPDX-License-Identifier: GPL-3.0-or-later
// Local completion construction, navigation and provider-resolution policy.
module codecontextmenus

import sync.arc

pub fn new_completions_menu(init MenuInit) !CompletionsMenu {
	mut input := init
	defer { input.drop() }
	mut batches := []CandidateBatch{}
	for i, completion in input.completions {
		mut group := -1
		for j, batch in batches {
			if batch.query_start == completion.match_start {
				group = j
				break
			}
		}
		if group < 0 {
			batches << CandidateBatch{ query_start: completion.match_start }
			group = batches.len - 1
		}
		mut candidates := batches[group].candidates.clone()
		candidates << StringMatchCandidate{ id: u64(i), string: completion.filter_text.clone() }
		batches[group] = CandidateBatch{ query_start: completion.match_start, candidates: candidates }
	}
	mut scroll := if input.scroll_handle.len > 0 {
		input.scroll_handle[0].clone()
	} else {
		input.host.get().new_scroll(input.host.get().resource.resource(), false)!
	}
	defer { scroll.drop() }
	mut aside := input.host.get().new_scroll(input.host.get().resource.resource(), true)!
	defer { aside.drop() }
	return CompletionsMenu{
		id:                            input.id
		source:                        input.source
		sort_completions:              input.sort_completions
		initial_position:              input.initial_position
		initial_query:                 input.initial_query.clone()
		is_incomplete:                 input.is_incomplete
		buffer:                        input.buffer.clone()
		editor:                        input.editor.clone()
		completions:                   share(Completions{ values: input.completions.clone() })
		match_candidates:              arc.new(CandidateBatches{ values: batches })
		label_match_state:             label_match_state(&input.completions)
		entries:                       share(Entries{})
		cancel_filter:                 cancellation()
		scroll_handle:                 scroll.clone()
		scroll_handle_aside:           aside.clone()
		resolve_completions:           true
		show_completion_documentation: input.show_completion_documentation
		last_rendered_range:           share(LastRange{})
		markdown_cache:                share(MarkdownCache{})
		language_registry:             input.language_registry.clone()
		language:                      input.language.clone()
		display_options:               input.display_options
		snippet_sort_order:            input.snippet_sort_order
		host:                          input.host.clone()
	}
	// The source prefetch call has an empty entry set at construction.
}

pub fn new_snippet_choices(init MenuInit, choices &[]string, selection AnchorRange) !CompletionsMenu {
	mut input := init
	defer { input.drop() }
	mut completions := []Completion{}
	mut entries := []CompletionMenuEntry{}
	for i, choice in choices {
		completions << Completion{ replace_range: selection, new_text: choice.clone(), label: CodeLabel{ text: choice.clone(), filter_range: ByteRange{ end: choice.len } }, filter_text: choice.clone(), sort_label: choice.clone() }
		entries << match_entry(StringMatch{ candidate_id: u64(i), score: 1, string: choice.clone() })
	}
	mut menu := new_completions_menu(MenuInit{ id: input.id, source: CompletionsMenuSource{ kind: .snippet_choices }, sort_completions: input.sort_completions, initial_position: input.initial_position, buffer: input.buffer.clone(), editor: input.editor.clone(), completions: completions, scroll_handle: input.scroll_handle.clone(), snippet_sort_order: input.snippet_sort_order, host: input.host.clone() })!
	menu.entries.replace(Entries{ values: entries })
	return snippet_menu(menu)
}

fn snippet_menu(menu CompletionsMenu) CompletionsMenu {
	mut owned := menu
	defer { owned.drop() }
	return CompletionsMenu{
		id:                  owned.id
		source:              owned.source
		sort_completions:    owned.sort_completions
		initial_position:    owned.initial_position
		buffer:              owned.buffer.clone()
		editor:              owned.editor.clone()
		completions:         owned.completions.clone()
		match_candidates:    arc.new(CandidateBatches{ values: [CandidateBatch{ candidates: owned.label_match_state.candidates.get().values.clone() }] })
		label_match_state:   owned.label_match_state.clone()
		entries:             owned.entries.clone()
		cancel_filter:       cancellation()
		scroll_handle:       owned.scroll_handle.clone()
		scroll_handle_aside: owned.scroll_handle_aside.clone()
		last_rendered_range: owned.last_rendered_range.clone()
		markdown_cache:      owned.markdown_cache.clone()
		snippet_sort_order:  owned.snippet_sort_order
		host:                owned.host.clone()
	}
}

pub fn (menu &CompletionsMenu) visible() bool {
	mut entries := menu.entries.snapshot()
	defer { entries.drop() }
	return entries.values.any(it.is_selectable())
}

pub fn (_ &CompletionsMenu) origin() ContextMenuOrigin { return ContextMenuOrigin{ kind: .cursor } }

pub fn (menu &CompletionsMenu) find_selectable_entry(start int, forward bool) ?int {
	mut entries := menu.entries.snapshot()
	defer { entries.drop() }
	length := entries.values.len
	if length == 0 { return none }
	mut index := start
	for {
		if entries.values[index].is_selectable() { return index }
		index = if forward { (index + 1) % length } else { (index + length - 1) % length }
		if index == start { return none }
	}
	return none
}

pub fn (menu &CompletionsMenu) prev_match_index() int {
	mut entries := menu.entries.snapshot()
	defer { entries.drop() }
	if entries.values.len == 0 { return 0 }
	start := if menu.selected_item > 0 { menu.selected_item - 1 } else { entries.values.len - 1 }
	return menu.find_selectable_entry(start, false) or { menu.selected_item }
}

pub fn (menu &CompletionsMenu) next_match_index() int {
	mut entries := menu.entries.snapshot()
	defer { entries.drop() }
	if entries.values.len == 0 { return 0 }
	start := if menu.selected_item + 1 < entries.values.len { menu.selected_item + 1 } else { 0 }
	return menu.find_selectable_entry(start, true) or { menu.selected_item }
}

pub fn (mut menu CompletionsMenu) select_first(provider &[]ActionHandle) {
	mut entries := menu.entries.snapshot()
	defer { entries.drop() }
	if entries.values.len == 0 { return }
	flipped := menu.scroll_handle.data.snapshot().y_flipped
	if index := menu.find_selectable_entry(if flipped { entries.values.len - 1 } else { 0 }, !flipped) {
		menu.update_selection_index(index, provider)
	}
}

pub fn (mut menu CompletionsMenu) select_last(provider &[]ActionHandle) {
	mut entries := menu.entries.snapshot()
	defer { entries.drop() }
	if entries.values.len == 0 { return }
	flipped := menu.scroll_handle.data.snapshot().y_flipped
	if index := menu.find_selectable_entry(if flipped { 0 } else { entries.values.len - 1 }, flipped) {
		menu.update_selection_index(index, provider)
	}
}

pub fn (mut menu CompletionsMenu) select_prev(provider &[]ActionHandle) {
	index := if menu.scroll_handle.data.snapshot().y_flipped {
		menu.next_match_index()
	} else {
		menu.prev_match_index()
	}
	menu.update_selection_index(index, provider)
}

pub fn (mut menu CompletionsMenu) select_next(provider &[]ActionHandle) {
	index := if menu.scroll_handle.data.snapshot().y_flipped {
		menu.prev_match_index()
	} else {
		menu.next_match_index()
	}
	menu.update_selection_index(index, provider)
}

pub fn (mut menu CompletionsMenu) update_selection_index(index int, provider &[]ActionHandle) {
	if menu.selected_item == index { return }
	menu.selected_item = index
	menu.handle_selection_changed(provider)
}

pub fn (mut menu CompletionsMenu) handle_selection_changed(provider &[]ActionHandle) {
	menu.effect(CompletionOperation{ kind: .scroll_to_item, item: menu.selected_item, nearest: true, handles: [menu.scroll_handle.native.clone()] })
	if provider.len > 0 {
		mut entries := menu.entries.snapshot()
		defer { entries.drop() }
		mut selected := []StringMatch{}
		if menu.selected_item >= 0 && menu.selected_item < entries.values.len && entries.values[menu.selected_item].is_selectable() {
			selected = entries.values[menu.selected_item].matches.clone()
		}
		menu.effect(CompletionOperation{ kind: .selection_changed, selected: selected, handles: provider.clone() })
	}
	menu.resolve_visible_completions(provider)
	menu.start_markdown_parse_for_nearby_entries()
	menu.effect(CompletionOperation{ kind: .notify })
}

fn expanded_wrapped(range IndexRange, before int, after int, length int) []int {
	mut ranges := []IndexRange{}
	start_wraps := range.start < before
	end_wraps := length < range.end + after
	if start_wraps && end_wraps {
		ranges << IndexRange{ end: length }
	} else if start_wraps {
		start := if range.start + length < before { 0 } else { range.start + length - before }
		if start <= range.end {
			ranges << IndexRange{ end: length }
		} else {
			ranges << IndexRange{ end: range.end + after }
			ranges << IndexRange{ start: start, end: length }
		}
	} else if end_wraps {
		end := range.end + after - length
		if range.start <= end {
			ranges << IndexRange{ end: length }
		} else {
			ranges << IndexRange{ end: end }
			ranges << IndexRange{ start: range.start - before, end: length }
		}
	} else {
		ranges << IndexRange{ start: range.start - before, end: range.end + after }
	}
	mut result := []int{}
	for item in ranges {
		for i in item.start .. item.end { result << i }
	}
	return result
}

fn outward(start int, before int, after int, length int) []int {
	mut result := []int{}
	if length == 0 { return result }
	result << start % length
	mut next := 1
	mut prev := 1
	for result.len < length {
		if next <= after && next <= prev {
			result << (start + next) % length
			next++
		} else if prev <= before {
			result << (start + length - prev) % length
			prev++
		} else if next <= after {
			result << (start + next) % length
			next++
		} else {
			break
		}
	}
	return result
}

pub fn (mut menu CompletionsMenu) resolve_visible_completions(provider &[]ActionHandle) {
	if !menu.resolve_completions || provider.len == 0 { return }
	mut entries := menu.entries.snapshot()
	defer { entries.drop() }
	if entries.values.len == 0 { return }
	if menu.selected_item >= entries.values.len {
		menu.report('bug: completion selected_item >= entries.len(): ${menu.selected_item} >= ${entries.values.len}')
		menu.selected_item = entries.values.len - 1
	}
	last := menu.last_rendered_range.snapshot()
	count := if last.values.len == 0 { 12 } else { last.values[0].end - last.values[0].start }
	mut range := IndexRange{}
	if menu.selected_item == 0 {
		range = IndexRange{ end: min_int(count, entries.values.len) }
	} else if menu.selected_item == entries.values.len - 1 {
		range = IndexRange{ start: max_int(0, entries.values.len - count), end: entries.values.len }
	} else if last.values.len > 0 {
		range = IndexRange{ start: min_int(last.values[0].start, entries.values.len), end: min_int(last.values[0].end, entries.values.len) }
	}
	selected := entries.values[menu.selected_item].clone()
	if !selected.is_selectable() { return }
	selected_id := selected.matches[0].candidate_id
	mut ids := [selected_id]
	mut completions := menu.completions.snapshot()
	defer { completions.drop() }
	for index in expanded_wrapped(range, 4, 4, entries.values.len) {
		entry := &entries.values[index]
		if !entry.is_selectable() { continue }
		id := entry.matches[0].candidate_id
		if id != selected_id && completions.values[int(id)].documentation.kind == .none {
			ids << id
		}
	}
	mut task := menu.host.get().start_resolve(ResolveRequest{ menu_id: menu.id, buffer: menu.buffer.clone(), provider: provider[0].clone(), candidate_ids: ids, completions: menu.completions.clone() }) or {
		menu.report(err.msg().clone())
		return
	}
	defer { task.drop() }
	menu.host.get().detach(menu.host.get().resource.resource(), &task, .resolve_completions) or { menu.report(err.msg().clone()) }
}

pub fn (mut menu CompletionsMenu) resolve_completed(id u64, changed bool) {
	if !changed { return }
	menu.effect(CompletionOperation{ kind: .notify })
	if id == menu.id { menu.start_markdown_parse_for_nearby_entries() }
}

fn min_int(a int, b int) int { return if a < b { a } else { b } }

fn max_int(a int, b int) int { return if a > b { a } else { b } }
