// SPDX-License-Identifier: GPL-3.0-or-later
module editorinput

import encoding.utf8

pub fn (mut e Editor) set_input_enabled(value bool) { e.input_enabled = value }

pub fn (mut e Editor) set_expects_character_input(value bool) { e.expects_character_input = value }

pub fn (mut e Editor) set_autoindent(value bool) {
	e.autoindent_mode = if value { Autoindent.each_line } else { Autoindent.disabled }
}

pub fn (mut e Editor) set_use_autoclose(value bool) { e.use_autoclose = value }

pub fn (mut e Editor) set_use_auto_surround(value bool) { e.use_auto_surround = value }

pub fn (mut e Editor) replay_insert_event(value &string, relative_utf16_range ?Range) ! {
	if !e.input_enabled {
		e.notice(Notice{ kind: .input_ignored, text: value.clone() })!
		return
	}
	e.notice(Notice{ kind: .input_handled, text: value.clone(), range: relative_utf16_range })!
	if relative := relative_utf16_range {
		mut selections := []Selection{}
		for s in e.selections {
			head := e.snapshot.utf16_offset(s.head())
			start := e.snapshot.from_utf16(max(0, head + relative.start), .left)
			end := e.snapshot.from_utf16(max(0, head + relative.end), .right)
			selections << Selection{ id: s.id, start: min(start, end), end: max(start, end), reversed: start > end }
		}
		e.select_with_ids(selections, false, true, true)!
	}
	e.handle_input(value)!
}

fn (e &Editor) is_word(language &Language, c rune, linked bool) bool {
	core := e.host.core.get()
	return core.api.is_word(core.id, language.classifier_id, c, linked)
}

fn (e &Editor) closing_quote(selection Selection, pair &BracketPair) bool {
	if pair.end != pair.start || pair.start.len != 1 { return false }
	target := pair.start.runes()[0]
	point := e.snapshot.point(selection.start)
	before := e.snapshot.text[e.snapshot.line_start(point.row)..selection.start].runes()
	mut offset := 0
	mut count := 0
	for i := before.len - 1; i >= 0; i-- {
		c := before[i]
		offset += c.str().len
		if c != target { continue }
		position := selection.start - offset
		mut enabled := true
		mut delimiter := false
		if scope := e.snapshot.language_at(position) {
			for candidate in scope.brackets {
				if candidate.start == pair.start {
					enabled = candidate.enabled
					break
				}
			}
		}
		if scope := e.snapshot.language_at(position + 1) {
			for candidate in scope.brackets {
				if candidate.start == pair.start {
					delimiter = !candidate.enabled
					break
				}
			}
		}
		if enabled && !delimiter { count++ }
	}
	return count % 2 == 1
}

// BEGIN TRANSLATED INPUT COMMENTS Editor.handle_input
// input.rs:L109 — translated comment
// note, ideally we'd clip the tail to the closest writeable region towards the head
// input.rs:L115 — translated comment
// Determine if the inserted text matches the opening or closing
// input.rs:L116 — translated comment
// bracket of any of this language's bracket pairs.
// input.rs:L122 — translated comment
// `text` can be empty when a user is using IME (e.g. Chinese Wubi Simplified)
// input.rs:L123 — translated comment
//  and they are removing the character that triggered IME popup.
// input.rs:L148 — translated comment
// take first bracket pair matching end, but don't break in case a later bracket
// input.rs:L149 — translated comment
// pair matches start
// input.rs:L168 — translated comment
// If the inserted text is a suffix of an opening bracket and the
// input.rs:L169 — translated comment
// selection is preceded by the rest of the opening bracket, then
// input.rs:L170 — translated comment
// insert the closing bracket.
// input.rs:L268 — translated comment
// If the selection is followed by an auto-inserted closing bracket,
// input.rs:L269 — translated comment
// then don't insert that closing bracket again; just move the selection
// input.rs:L270 — translated comment
// past the closing bracket.
// input.rs:L289 — translated comment
// Otherwise, when `always_treat_brackets_as_autoclosed` is set to `true
// input.rs:L290 — translated comment
// and the inserted text is a closing bracket and the selection is followed
// input.rs:L291 — translated comment
// by the closing bracket then move the selection past the closing bracket.
// input.rs:L297 — translated comment
// If an opening bracket is 1 character long and is typed while
// input.rs:L298 — translated comment
// text is selected, then surround that text with the bracket pair.
// input.rs:L338 — translated comment
// Remove shortcode from buffer
// input.rs:L351 — translated comment
// Insert emoji
// input.rs:L363 — translated comment
// If not handling any auto-close operation, then just replace the selected
// input.rs:L364 — translated comment
// text with the given input and move the selection to the end of the
// input.rs:L365 — translated comment
// newly inserted text.
// input.rs:L367 — translated comment
// After edits the right bias would shift those anchor to the next visible fragment
// input.rs:L368 — translated comment
// but we want to resolve to the previous one
// input.rs:L511 — translated comment
// Reuse the post-edit snapshot captured in `snapshot` above; the buffer
// input.rs:L512 — translated comment
// is not mutated between there and here (only selections move), so a
// input.rs:L513 — translated comment
// fresh `buffer().snapshot(cx)` would be redundant.
// END TRANSLATED INPUT COMMENTS Editor.handle_input
pub fn (mut e Editor) handle_input(value &string) ! {
	if e.snapshot.read_only { return }
	e.notice(Notice{ kind: .unfold_selections })!
	shared_text := text(value.clone())
	selections := e.host.core.get().api.adjusted_selections(e.host.core.get().id, &e.snapshot, &e.selections)!
	regions := e.selections_with_autoclose_regions(&selections)
	multiple := selections.len > 1
	mut bracket_inserted := false
	mut edits := []Edit{}
	mut linked := []Edit{}
	mut plans := []SelectionPlan{}
	mut new_regions := []NewAutoclose{}
	mut clear_linked := false
	mut all_read_only := true
	mut adjacent := false
	mut in_adjacent_group := false
	for index, selection in selections {
		if !e.snapshot.editable_at(selection.head()) { continue }
		if !e.snapshot.editable_at(selection.tail()) {
			// Ideally clip the tail to the nearest writable region toward the head.
			continue
		}
		all_read_only = false
		if scope := e.snapshot.language_at(selection.head()) {
			// Prefer an opening match over the first matching closing delimiter.
			mut selected_pair := -1
			mut matching_end := -1
			mut is_start := false
			mut is_end := false
			// IME can submit an empty string when removing its trigger character.
			if value.len > 0 {
				for i, pair in scope.brackets {
					if !pair.close && !pair.surround { continue }
					if pair.enabled && pair.start.ends_with(*value) {
						prefix_len := pair.start.len - value.len
						p := e.snapshot.point(selection.start)
						prefix := pair.start[..prefix_len]
						if prefix_len == 0 || (p.column >= prefix_len && e.snapshot.contains_at(selection.start - prefix_len, &prefix)) {
							selected_pair = i
							is_start = true
							break
						}
					}
					if pair.end == *value && matching_end < 0 { matching_end = i }
				}
				if selected_pair < 0 && matching_end >= 0 {
					selected_pair = matching_end
					is_end = true
				}
			}
			if selected_pair >= 0 {
				pair := scope.brackets[selected_pair].clone()
				settings := e.snapshot.language_at(selection.start) or { scope.clone() }
				if selection.is_empty() {
					if is_start {
						// A suffix of a multi-byte opening delimiter completes that delimiter
						// only when its prefix immediately precedes the selection.
						mut following := true
						if c := e.snapshot.char_at(selection.start) {
							following = scope.autoclose_before.runes().contains(c)
						}
						mut preceding := true
						if e.snapshot.point(selection.start).column > 0 {
							if c := e.snapshot.previous_char(selection.start) {
								preceding = pair.start != pair.end || !e.is_word(&scope, c, false)
							}
						}
						if e.use_autoclose && settings.use_autoclose && pair.close && following && preceding && !e.closing_quote(selection, &pair) {
							anchor := Anchor{selection.end, .left}
							plans << SelectionPlan{selection, anchor, anchor, value.len}
							new_regions << NewAutoclose{anchor, value.len, selection.id, pair.clone()}
							edits << Edit{ range: selection.range(), text: text(*value + pair.end) }
							bracket_inserted = true
							continue
						}
					}
					if regions[index] >= 0 {
						region := &e.autoclose_regions[regions[index]]
						// Skip an existing auto-inserted closer instead of inserting it twice.
						if selection.end == region.range.end && *value == region.pair.end && e.snapshot.contains_at(region.range.end, value) {
							anchor := Anchor{selection.end, .right}
							plans << SelectionPlan{selection, anchor, anchor, region.pair.end.len}
							continue
						}
					}
					// This setting also skips closers not created by this editor instance.
					if settings.always_treat_brackets_as_autoclosed && is_end && e.snapshot.contains_at(selection.end, value) {
						anchor := Anchor{selection.end, .right}
						plans << SelectionPlan{selection, anchor, anchor, value.len}
						continue
					}
				} else if e.use_auto_surround && settings.use_auto_surround && pair.surround && is_start && pair.start.runes().len == 1 {
					// A single opening character surrounds selected text with its pair.
					edits << Edit{ range: Range{selection.start, selection.start}, text: shared_text.clone() }
					edits << Edit{ range: Range{selection.end, selection.end}, text: text(pair.end.clone()) }
					plans << SelectionPlan{selection, Anchor{selection.start, .right}, Anchor{selection.end, .left}, 0}
					bracket_inserted = true
					continue
				}
			}
		}
		if e.auto_replace_emoji_shortcode && selection.is_empty() && value.ends_with(':') {
			if shortcode := e.find_possible_emoji_shortcode_at_position(selection.start) {
				if shortcode.len > 0 {
					core := e.host.core.get()
					if emoji := core.api.emoji(core.id, &shortcode) {
						start := selection.start - shortcode.len - 1
						// Remove the shortcode first, then insert the replacement emoji.
						edits << Edit{ range: Range{start, selection.start}, text: text('') }
						plans << SelectionPlan{selection, Anchor{start, .right}, Anchor{selection.start, .left}, 0}
						anchor := Anchor{selection.start, .right}
						plans << SelectionPlan{selection, anchor, anchor, 0}
						edits << Edit{ range: selection.range(), text: text(emoji.clone()) }
						continue
					}
				}
			}
		}
		next_adjacent := index + 1 < selections.len && selection.end == selections[index + 1].start
		// For adjacent edits, left bias retains the previous visible fragment.
		anchor := Anchor{selection.end, if in_adjacent_group || next_adjacent {
			Bias.left
		} else {
			Bias.right
		}}
		if e.linked_edit_ranges.len > 0 {
			if range := e.snapshot.buffer_range(selection.range()) {
				mut is_word := true
				if value.len > 0 {
					scope := e.snapshot.language_at(selection.start) or { Language{} }
					is_word = e.is_word(&scope, value.runes()[0], true)
				}
				if is_word || *value == '.' {
					if ranges := e.linked_editing_ranges_for(range) {
						for r in ranges {
							linked << Edit{ range: r.range, buffer_id: r.buffer_id, text: shared_text.clone(), source_version: e.snapshot.version }
						}
					}
				} else {
					clear_linked = true
				}
			}
		}
		// Ordinary input replaces the selection and places its cursor at the end.
		plans << SelectionPlan{selection, anchor, anchor, 0}
		edits << Edit{ range: selection.range(), text: shared_text.clone() }
		adjacent = adjacent || next_adjacent
		in_adjacent_group = next_adjacent
	}
	if all_read_only { return }
	e.begin()!
	defer { e.end() }
	if clear_linked { e.linked_edit_ranges = []LinkedRangeSet{} }
	versions := e.host.core.get().api.jsx_versions(e.host.core.get().id, &edits)!
	mut anchors := []Anchor{}
	for p in plans {
		anchors << p.start
		anchors << p.end
	}
	for r in new_regions { anchors << r.anchor }
	mode := if multiple && e.autoindent_mode != .disabled {
		Autoindent.preserve_single_line
	} else {
		e.autoindent_mode
	}
	mut resolved := e.apply(edits, anchors, mode, adjacent)!
	if linked.len > 0 {
		mut follow := []Anchor{}
		for offset in resolved { follow << Anchor{offset, .right} }
		resolved = e.apply(linked, follow, .disabled, false)!
	}
	mut updated := []Selection{}
	for i, p in plans {
		updated << Selection{
			id:       p.selection.id
			start:    resolved[2 * i]
			end:      resolved[2 * i + 1]
			reversed: p.selection.reversed
		}
	}
	updated = e.host.core.get().api.resolve_wrapping_selections(e.host.core.get().id, &e.snapshot, &updated)!
	if updated.len != plans.len {
		return error('wrapping-block resolution changed selection count')
	}
	for i, mut selection in updated {
		selection.start += plans[i].delta
		selection.end += plans[i].delta
	}
	for i, region in new_regions {
		position := resolved[2 * plans.len + i] + region.delta
		e.autoclose_regions << AutocloseRegion{ selection_id: region.selection_id, range: Range{position, position}, pair: region.pair.clone() }
	}
	e.autoclose_regions.sort_with_compare(fn (a &AutocloseRegion, b &AutocloseRegion) int {
		if a.range.start != b.range.start { return a.range.start - b.range.start }
		return b.range.end - a.range.end
	})
	had_prediction := e.has_active_edit_prediction
	e.select(updated, true, false)!
	if !bracket_inserted { e.format(value)! }
	if bracket_inserted && (e.auto_signature_help || e.show_signature_help_after_edits) {
		e.notice(Notice{ kind: .signature_help })!
	}
	trigger_in_words := e.show_edit_predictions_in_menu || !had_prediction
	if e.hard_wrap {
		latest := e.newest()
		// Reuse the post-edit snapshot: changing selections has not mutated it.
		if latest.is_empty() && e.snapshot.line_end(e.snapshot.point(latest.start).row) == latest.start {
			e.command(.rewrap, true)!
		}
	}
	e.notice(Notice{ kind: .completion, text: value.clone(), flag: trigger_in_words })!
	e.notice(Notice{ kind: .refresh_linked_ranges })!
	e.notice(Notice{ kind: .refresh_edit_prediction, flag: true })!
	e.host.core.get().api.jsx_finish(e.host.core.get().id, versions)!
}

// Indexed results borrow neither the source selections nor region allocation.
// Iteration keeps the original sorted sweep and selects the innermost region.
// BEGIN TRANSLATED INPUT COMMENTS Editor.selections_with_autoclose_regions
// input.rs:L2193 — translated comment
// Iterate the given selections, and for each one, find the smallest surrounding
// input.rs:L2194 — translated comment
// autoclose region. This uses the ordering of the selections and the autoclose
// input.rs:L2195 — translated comment
// regions to avoid repeated comparisons.
// END TRANSLATED INPUT COMMENTS Editor.selections_with_autoclose_regions
pub fn (e &Editor) selections_with_autoclose_regions(selections &[]Selection) []int {
	mut result := []int{}
	mut base := 0
	mut i := 0
	for selection in selections {
		mut enclosing := -1
		for base + i < e.autoclose_regions.len {
			state := &e.autoclose_regions[base + i]
			if state.range.end < selection.start {
				base += i + 1
				i = 0
			} else if state.range.start > selection.end {
				break
			} else {
				if state.selection_id == selection.id { enclosing = base + i }
				i++
			}
		}
		result << enclosing
	}
	return result
}

// BEGIN TRANSLATED INPUT COMMENTS Editor.find_possible_emoji_shortcode_at_position
// input.rs:L2153 — translated comment
// Found a possible emoji shortcode in the middle of the buffer
// input.rs:L2159 — translated comment
// If the previous character is not a whitespace, we are in the middle of a word
// input.rs:L2160 — translated comment
// and we only want to complete the shortcode if the word is made up of other emojis
// input.rs:L2188 — translated comment
// Found a possible emoji shortcode at the beginning of the buffer
// END TRANSLATED INPUT COMMENTS Editor.find_possible_emoji_shortcode_at_position
pub fn (e &Editor) find_possible_emoji_shortcode_at_position(position int) ?string {
	before := e.snapshot.text[..e.snapshot.clip(position, .left)].runes()
	mut chars := []rune{}
	mut found_colon := false
	mut visited := 0
	for i := before.len - 1; i >= 0 && visited < 100; i-- {
		visited++
		c := before[i]
		if found_colon {
			// A shortcode inside the buffer must follow whitespace or an emoji word.
			if utf8.is_space(c) {
				chars.reverse_in_place()
				return chars.string()
			}
			mut word := []rune{}
			mut consumed := 0
			for j := before.len - chars.len - 2; j >= 0 && consumed < 100; j-- {
				if utf8.is_space(before[j]) { break }
				word << before[j]
				consumed++
			}
			word.reverse_in_place()
			word_text := word.string()
			core := e.host.core.get()
			if core.api.word_is_emojis(core.id, &word_text) {
				chars.reverse_in_place()
				return chars.string()
			}
		}
		if utf8.is_space(c) || c > 127 { return none }
		if c == `:` { found_colon = true } else { chars << c }
	}
	// At the beginning of the buffer, preserve the source's collected candidate.
	chars.reverse_in_place()
	return chars.string()
}
