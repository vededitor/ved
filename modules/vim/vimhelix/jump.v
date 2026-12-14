// SPDX-License-Identifier: GPL-3.0-or-later
module vimhelix

import math
import modules.vim.vimmotion as motion

pub const helix_jump_label_limit = 26 * 26
pub const helix_jump_monospace_tolerance = f32(0.5)
pub const helix_jump_min_label_scale = f32(1.0)
pub const helix_jump_max_hidden_chars = 16
pub const helix_jump_max_left_ws_chars = 32

pub struct Hsla {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct TextSystem {
pub:
	context_id   u64
	width        fn (u64, u64, f32, &string) !f32 = missing_text_width
	advance      fn (u64, u64, f32, rune) !f32    = missing_char_advance
	layout_width fn (u64, u64, f32, rune) !f32    = missing_char_advance
}

fn missing_text_width(_ u64, _ u64, _ f32, _ &string) !f32 {
	return error('missing GPUI text-system layout_line adapter')
}

fn missing_char_advance(_ u64, _ u64, _ f32, _ rune) !f32 {
	return error('missing GPUI text-system advance/layout_width adapter')
}

fn width_of(style &TextStyle, text &string) !f32 {
	if text.len == 0 { return f32(0) }
	return style.text_system.width(style.text_system.context_id, style.font_id, style.font_size, text)
}

fn width_of_char(style &TextStyle, character rune) !f32 {
	return style.text_system.advance(style.text_system.context_id, style.font_id, style.font_size, character) or {
		style.text_system.layout_width(style.text_system.context_id, style.font_id, style.font_size, character)!
	}
}

// A word candidate before labels are assigned; offsets always index UTF-8.
pub struct JumpCandidate {
pub:
	word_start    int
	word_end      int
	first_two_end int
}

pub struct HelixJumpSkipData implements Owned, IClone {
pub:
	points []int
	ranges []motion.OffsetRange
}

pub struct JumpLabelFit {
pub:
	hide_end_offset int
	left_shift      f32
	scale_factor    f32
}

pub struct JumpLabelFitBudget {
pub:
	max_left_shift            f32
	allowed_trailing_hide_end int
	preserve_full_scale       bool
}

pub struct HiddenPrefixFitState implements Owned {
pub mut:
	text             string
	hide_end_offset  int
	hidden_width     f32
	total_char_count int
	word_char_count  int
}

pub struct HelixJumpLabel {
pub:
	label [2]rune
	range motion.AnchorRange
}

pub struct NavigationOverlayLabel implements Owned, IClone {
pub:
	text         string
	text_color   Hsla
	x_offset     f32
	scale_factor f32
}

pub struct NavigationTargetOverlay implements Owned, IClone {
pub:
	target_range       motion.AnchorRange
	label              NavigationOverlayLabel
	covered_text_range motion.AnchorRange
}

pub struct HelixJumpUiData implements Owned {
pub:
	labels   []HelixJumpLabel
	overlays []NavigationTargetOverlay
}

pub fn is_jump_word_char(character rune) bool {
	return character == `_` || motion.rust_is_alphanumeric(character)
}

pub fn collect_jump_candidates(snapshot &motion.DisplaySnapshot, start int, end int, skip &HelixJumpSkipData) []JumpCandidate {
	mut result := []JumpCandidate{}
	mut in_word := false
	mut word_start := start
	mut first_two_end := start
	mut char_count := 0
	for character in snapshot.characters {
		if character.offset < start { continue }
		if character.offset >= end { break }
		is_word := is_jump_word_char(character.value)
		if is_word {
			if !in_word {
				in_word = true
				word_start = character.offset
				char_count = 0
			}
			if char_count == 1 { first_two_end = character.offset + character.len }
			char_count++
		}
		if !is_word && in_word {
			if char_count >= 2 && !should_skip_jump_candidate(word_start, character.offset, skip) {
				result << JumpCandidate{ word_start: word_start, word_end: character.offset, first_two_end: first_two_end }
			}
			in_word = false
		}
	}
	// A word can run through the last byte of the visible buffer range.
	if in_word && char_count >= 2 && !should_skip_jump_candidate(word_start, end, skip) {
		result << JumpCandidate{ word_start: word_start, word_end: end, first_two_end: first_two_end }
	}
	return result
}

pub fn selection_skip_offsets(snapshot &motion.DisplaySnapshot, selections &[]Selection, allow_targets_in_selection bool) HelixJumpSkipData {
	mut points := []int{cap: selections.len}
	mut ranges := []motion.OffsetRange{}
	for selection in selections {
		points << snapshot.to_offset(selection_head(selection), .left)
		if !allow_targets_in_selection && selection.start != selection.end {
			start := snapshot.to_offset(selection.start, .left)
			end := snapshot.to_offset(selection.end, .left)
			ranges << motion.OffsetRange{ start: int_min(start, end), end: int_max(start, end) }
		}
	}
	points.sort()
	ranges.sort(a.start < b.start)
	mut merged := []motion.OffsetRange{cap: ranges.len}
	for range in ranges {
		if merged.len > 0 && range.start <= merged[merged.len - 1].end {
			previous := merged[merged.len - 1]
			merged[merged.len - 1] = motion.OffsetRange{ start: previous.start, end: int_max(previous.end, range.end) }
		} else {
			merged << range
		}
	}
	return HelixJumpSkipData{ points: points, ranges: merged }
}

pub fn should_skip_jump_candidate(start int, end int, skip &HelixJumpSkipData) bool {
	// word_end is exclusive: a cursor on its delimiter does not skip the word.
	mut low := 0
	mut high := skip.points.len
	for low < high {
		middle := low + (high - low) / 2
		if skip.points[middle] < start { low = middle + 1 } else { high = middle }
	}
	if low < skip.points.len && skip.points[low] < end { return true }
	low = 0
	high = skip.ranges.len
	for low < high {
		middle := low + (high - low) / 2
		if skip.ranges[middle].end <= start { low = middle + 1 } else { high = middle }
	}
	return low < skip.ranges.len && skip.ranges[low].start < end
}

// Interleave nearest forward then nearest backward candidates. Once one side
// runs out, continue the other; never assign more than the 26*26 labels.
pub fn order_jump_candidates(candidates []JumpCandidate, cursor int) []JumpCandidate {
	mut forward := []JumpCandidate{cap: candidates.len}
	mut backward := []JumpCandidate{}
	for candidate in candidates {
		if candidate.word_start < cursor { backward << candidate } else { forward << candidate }
	}
	mut result := []JumpCandidate{cap: int_min(forward.len + backward.len, helix_jump_label_limit)}
	mut next_forward := 0
	mut next_backward := backward.len - 1
	for {
		mut pushed := false
		if result.len < helix_jump_label_limit && next_forward < forward.len {
			result << forward[next_forward]
			next_forward++
			pushed = true
		}
		if result.len < helix_jump_label_limit && next_backward >= 0 {
			result << backward[next_backward]
			next_backward--
			pushed = true
		}
		if !pushed { break }
	}
	return result
}

pub fn jump_label_for_index(index int) [2]rune {
	assert index >= 0 && index < helix_jump_label_limit
	return [rune(`a` + index / 26), rune(`a` + index % 26)]!
}

pub fn jump_label_fit_monospace(hide_end_offset int) JumpLabelFit {
	return JumpLabelFit{ hide_end_offset: hide_end_offset, scale_factor: 1 }
}

pub fn is_monospace_jump_font(style &TextStyle) !bool {
	a := width_of_char(style, `i`)!
	b := width_of_char(style, `w`)!
	c := width_of_char(style, `0`)!
	d := width_of_char(style, `1`)!
	diff_one := if a > b { a - b } else { b - a }
	diff_two := if c > d { c - d } else { d - c }
	return diff_one <= helix_jump_monospace_tolerance && diff_two <= helix_jump_monospace_tolerance
}

pub fn hidden_prefix_fit_state_new(hide_end_offset int) HiddenPrefixFitState {
	return HiddenPrefixFitState{ hide_end_offset: hide_end_offset }
}

pub fn hidden_prefix_needs_more_width(state &HiddenPrefixFitState, label_width f32, max_left_shift f32) bool {
	return (state.hidden_width + max_left_shift) / label_width < helix_jump_min_label_scale
}

pub fn hidden_prefix_extend_to_fit(mut state HiddenPrefixFitState, snapshot &motion.DisplaySnapshot, range_start int, range_end int, word_end int, label_width f32, max_left_shift f32, min_label_scale f32, style &TextStyle) ! {
	for character in snapshot.characters {
		if character.offset < range_start { continue }
		if character.offset >= range_end { break }
		state.total_char_count++
		if state.total_char_count > helix_jump_max_hidden_chars { return }
		state.text += character.value.str()
		if character.offset < word_end && is_jump_word_char(character.value) {
			state.word_char_count++
		}
		if state.word_char_count < 2 { continue }
		state.hide_end_offset = character.offset + character.len
		state.hidden_width = width_of(style, &state.text)!
		effective := state.hidden_width + max_left_shift
		scale := if label_width > 0 { float_min(effective / label_width, 1) } else { f32(1) }
		if scale >= min_label_scale { return }
	}
}

pub fn jump_label_fit_budget(snapshot &motion.DisplaySnapshot, candidate &JumpCandidate, end_offset int, style &TextStyle) !JumpLabelFitBudget {
	mut left_reversed := []rune{}
	mut left_count := 0
	mut stopped_line := false
	mut stopped_non_ws := false
	mut hit_limit := false
	mut index := snapshot.char_index(candidate.word_start) - 1
	for index >= 0 {
		character := snapshot.characters[index].value
		if character == `\n` || character == `\r` {
			stopped_line = true
			break
		}
		if !motion.unicode_whitespace(character) {
			stopped_non_ws = true
			break
		}
		left_count++
		if left_count > helix_jump_max_left_ws_chars {
			hit_limit = true
			break
		}
		left_reversed << character
		index--
	}
	left_reversed.reverse_in_place()
	left_whitespace := left_reversed.string()
	left_width := width_of(style, &left_whitespace)!
	indentation := stopped_line || (!stopped_non_ws && !hit_limit)
	// Between tokens leave two pixels; leading indentation can be used in full.
	gap := if indentation { f32(0) } else { f32(2) }
	max_left_shift := float_max(left_width - gap, 0)
	mut trailing_end := candidate.word_end
	mut whitespace_count := 0
	mut last_whitespace_start := candidate.word_end
	mut whitespace_end := candidate.word_end
	mut next_non_ws := ?rune(none)
	mut hit_line_after := false
	for character in snapshot.characters {
		if character.offset < candidate.word_end { continue }
		if character.offset >= end_offset { break }
		if character.value == `\n` || character.value == `\r` {
			hit_line_after = true
			break
		}
		if !motion.unicode_whitespace(character.value) {
			next_non_ws = character.value
			break
		}
		whitespace_count++
		last_whitespace_start = character.offset
		whitespace_end = character.offset + character.len
	}
	after_word := snapshot.char_at(candidate.word_end)
	preserve := (hit_line_after && next_non_ws == none) || after_word == none || (after_word or { rune(0) }) in [
		`\n`,
		`\r`,
	]
	if whitespace_count > 0 {
		next_word := if character := next_non_ws { is_jump_word_char(character) } else { false }
		if next_word {
			// Keep one whitespace character visible between neighboring labels.
			if whitespace_count > 1 { trailing_end = last_whitespace_start }
		} else {
			trailing_end = whitespace_end
		}
	}
	return JumpLabelFitBudget{ max_left_shift: max_left_shift, allowed_trailing_hide_end: trailing_end, preserve_full_scale: preserve }
}

// Prefer the word, then preceding whitespace, then trailing whitespace, before
// scaling the label. The upstream minimum scale is currently exactly 1.0.
pub fn fit_proportional_jump_label(snapshot &motion.DisplaySnapshot, candidate &JumpCandidate, end_offset int, label_width f32, style &TextStyle) !JumpLabelFit {
	budget := jump_label_fit_budget(snapshot, candidate, end_offset, style)!
	mut hidden := hidden_prefix_fit_state_new(candidate.first_two_end)
	minimum := if budget.preserve_full_scale { f32(1) } else { helix_jump_min_label_scale }
	hidden_prefix_extend_to_fit(mut hidden, snapshot, candidate.word_start, candidate.word_end, candidate.word_end, label_width, budget.max_left_shift, minimum, style)!
	if label_width > 0 && hidden_prefix_needs_more_width(&hidden, label_width, budget.max_left_shift) && budget.allowed_trailing_hide_end > candidate.word_end {
		hidden_prefix_extend_to_fit(mut hidden, snapshot, candidate.word_end, budget.allowed_trailing_hide_end, candidate.word_end, label_width, budget.max_left_shift, minimum, style)!
	}
	// At least the first two word characters have been measured before reading
	// hidden_width, because all candidates contain two or more word characters.
	left_shift := if label_width > hidden.hidden_width {
		float_min(label_width - hidden.hidden_width, budget.max_left_shift)
	} else {
		f32(0)
	}
	mut scale := f32(1)
	if label_width > 0 {
		scale = float_min((hidden.hidden_width + left_shift) / label_width, 1)
		if scale < 1 { scale *= 0.99 }
	}
	return JumpLabelFit{
		hide_end_offset: hidden.hide_end_offset
		left_shift:      left_shift
		scale_factor:    if budget.preserve_full_scale {
			f32(1)
		} else {
			scale
		}
	}
}

pub fn build_helix_jump_ui_data(editor &Editor, start int, end int, cursor int, skip &HelixJumpSkipData) !HelixJumpUiData {
	if start >= end { return HelixJumpUiData{} }
	candidates := collect_jump_candidates(&editor.snapshot, start, end, skip)
	if candidates.len == 0 { return HelixJumpUiData{} }
	ordered := order_jump_candidates(candidates, cursor)
	mut labels := []HelixJumpLabel{cap: ordered.len}
	mut overlays := []NavigationTargetOverlay{cap: ordered.len}
	monospace := is_monospace_jump_font(&editor.style)!
	for index, candidate in ordered {
		start_anchor := make_anchor(editor, candidate.word_start, .right)
		end_anchor := make_anchor(editor, candidate.word_end, .right)
		label := jump_label_for_index(index)
		label_text := label[0].str() + label[1].str()
		// Monospace labels cover exactly two characters. Proportional labels may
		// hide more characters or whitespace, or shift into leading whitespace.
		fit := if monospace {
			jump_label_fit_monospace(candidate.first_two_end)
		} else {
			fit_proportional_jump_label(&editor.snapshot, &candidate, end, width_of(&editor.style, &label_text)!, &editor.style)!
		}
		hide_end := make_anchor(editor, fit.hide_end_offset, .right)
		labels << HelixJumpLabel{ label: label, range: motion.AnchorRange{ start: start_anchor, end: end_anchor } }
		overlays << NavigationTargetOverlay{
			target_range:       motion.AnchorRange{ start: start_anchor, end: end_anchor }
			label:              NavigationOverlayLabel{ text: label_text, text_color: editor.style.label_color, x_offset: -fit.left_shift, scale_factor: fit.scale_factor }
			covered_text_range: motion.AnchorRange{ start: start_anchor, end: hide_end }
		}
	}
	return HelixJumpUiData{ labels: labels, overlays: overlays }
}

pub fn visible_jump_range(editor &Editor) motion.PointRange {
	visible := editor.visible_range
	if editor.visible_line_count != none || visible.start != visible.end { return visible }
	top := int_max(0, int(math.floor(editor.scroll_y)))
	rows := int_max(0, editor.snapshot.max_point().row - top) + 1
	maximum := editor.snapshot.max_point()
	start_display := if top > maximum.row { maximum } else { motion.Point{ row: top } }
	end_display := if top + rows > maximum.row { maximum } else { motion.Point{ row: top + rows } }
	start := editor.snapshot.projection.project(editor.snapshot.projection.context_id, &editor.snapshot, motion.ProjectionRequest{ kind: .to_buffer, point: start_display, bias: .left }).point
	end := editor.snapshot.projection.project(editor.snapshot.projection.context_id, &editor.snapshot, motion.ProjectionRequest{ kind: .to_buffer, point: end_display, bias: .right }).point
	return motion.PointRange{ start: start, end: end }
}

fn collect_helix_jump_data(vim &Vim, allow_targets bool) ![]HelixJumpUiData {
	if !vim.editor.available { return []HelixJumpUiData{} }
	visible := visible_jump_range(&vim.editor)
	start := vim.editor.snapshot.raw_offset(visible.start)
	end := vim.editor.snapshot.raw_offset(visible.end)
	skip := selection_skip_offsets(&vim.editor.snapshot, &vim.editor.selections, allow_targets)
	// The first selection is the primary cursor for alternating label order.
	cursor := if vim.editor.selections.len > 0 {
		vim.editor.snapshot.to_offset(selection_head(&vim.editor.selections[0]), .left)
	} else {
		start
	}
	data := build_helix_jump_ui_data(&vim.editor, start, end, cursor, &skip)!
	return [data]
}

pub fn start_helix_jump(mut vim Vim, behaviour JumpBehaviour) ! {
	// state.rs::Mode::has_selection also includes HelixNormal: its cursor is
	// itself a one-character selection, even outside extension mode.
	allow_targets := vim.mode in [.visual, .visual_line, .visual_block, .helix_normal, .helix_select]
	mut available := collect_helix_jump_data(&vim, allow_targets)!
	if available.len == 0 { return }
	data := available.pop()
	if data.labels.len == 0 {
		discard_native_reply(vim.host.command(vim.host.context_id, NativeCommand{ kind: .clear_jump_ui })!)
		return
	}
	reply := vim.host.command(vim.host.context_id, NativeCommand{ kind: .apply_jump_ui, overlays: data.overlays.clone() })!
	if !reply.applied { return }
	vim.operator_stack << Operator{ kind: .helix_jump, behaviour: behaviour, labels: data.labels.clone() }
}

pub fn helix_jump_to_word(mut vim Vim) ! {
	behaviour := match vim.mode {
		.normal { JumpBehaviour.move_to_word_start }
		.visual, .visual_line, .visual_block { JumpBehaviour.extend_to_word_start }
		.helix_select { JumpBehaviour.extend }
		else { JumpBehaviour.move }
	}
	start_helix_jump(mut vim, behaviour)!
}
