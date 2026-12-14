// SPDX-License-Identifier: GPL-3.0-or-later
module vimhelix

import math
import modules.vim.vimmotion as motion

__global (
	fixture_commands           []NativeCommandKind
	fixture_yanked             []Selection
	fixture_registers          []Register
	fixture_overlays           []NavigationTargetOverlay
	fixture_registered         []ActionDescriptor
	fixture_apply              bool = true
	fixture_search_available   bool = true
	fixture_search_shown       bool = true
	fixture_active_match       bool = true
	fixture_search_requests    []SearchRequest
	fixture_targets            []SearchLease
	fixture_receivers          []SearchLease
	fixture_poll               SearchPoll
	fixture_task_releases      int
	fixture_target_releases    int
	fixture_transient_releases int
)

fn fixture_command(_ u64, command NativeCommand) !NativeReply {
	fixture_commands << command.kind
	if command.kind in [.yank, .copy] { fixture_yanked = command.selections.clone() }
	if command.kind == .apply_jump_ui { fixture_overlays = command.overlays.clone() }
	if command.kind == .read_register { return NativeReply{ registers: fixture_registers.clone() } }
	return NativeReply{ applied: fixture_apply }
}

fn fixture_register(_ u64, actions []ActionDescriptor) ! { fixture_registered = actions.clone() }

fn fixture_vim(text string, selections []Selection) Vim {
	return new_vim(new_editor(text, selections, motion.SnapshotOptions{ clip_at_line_ends: false }), Host{ command: fixture_command, register_actions: fixture_register }, SearchAdapter{ request: fixture_search, poll: fixture_search_poll })
}

fn fixture_selection(start int, end int) Selection {
	return Selection{ start: motion.Point{ column: start }, end: motion.Point{ column: end } }
}

fn test_action_registration_consumed_counts_and_surround_callbacks() {
	fixture_commands = []NativeCommandKind{}
	mut vim := fixture_vim('word'.to_owned(), [Selection{}])
	register(&vim.host) or { panic(err) }
	assert fixture_registered.len == 22
	assert fixture_registered[7].name == 'vim::HelixPaste'
	assert fixture_registered[7].before_payload
	assert !fixture_registered[19].declared_in_this_source
	vim.count = 4
	dispatch_action(mut vim, ActionInput{ kind: .duplicate_above }) or { panic(err) }
	assert vim.count == none
	assert fixture_commands == [.duplicate_above]
	vim.operator_stack << Operator{ kind: .other }
	dispatch_action(mut vim, ActionInput{ kind: .surround_replace }) or { panic(err) }
	assert vim.operator_stack.len == 1
	assert vim.operator_stack[0].kind == .helix_surround_replace
	assert vim.operator_stack[0].replaced_char == none
}

fn test_unicode_boundary_predicates_and_classifier_frozen_across_injection() {
	classifier := motion.WordClassifier{ word_characters: '_'.to_owned() }
	assert boundary_matches(is_boundary_right(false), ` `, `α`, &classifier)
	assert !boundary_matches(is_boundary_right(false), `α`, ` `, &classifier)
	assert boundary_matches(is_boundary_left(false), `α`, ` `, &classifier)
	assert boundary_matches(is_boundary_right(true), `\n`, ` `, &classifier)
	assert boundary_matches(subword_boundary_start(false, false), `α`, `Β`, &classifier)
	assert boundary_matches(subword_boundary_start(false, true), `Β`, `α`, &classifier)
	assert !boundary_matches(subword_boundary_start(false, false), `Β`, `α`, &classifier)
	assert boundary_matches(subword_boundary_end(false, false), `x`, `_`, &classifier)
	assert is_jump_word_char(rune(0x345))
	mut plain := fixture_vim('αβ::γδ next'.to_owned(), [Selection{}])
	helix_normal_motion(mut plain, motion.Motion{ kind: .next_word_start }, none)
	assert plain.editor.selections[0].end.column == 4
	mut injected := new_vim(new_editor('αβ::γδ next'.to_owned(), [Selection{}], motion.SnapshotOptions{
		clip_at_line_ends: false
		classifiers:       [motion.ClassifierSpan{ range: motion.OffsetRange{ start: 0, end: 4 }, word_characters: ':' }]
	}), Host{}, SearchAdapter{})
	helix_normal_motion(mut injected, motion.Motion{ kind: .next_word_start }, none)
	assert injected.editor.selections[0].end.column == 11
	helix_normal_motion(mut injected, motion.Motion{ kind: .previous_word_start }, none)
	assert injected.editor.selections[0].reversed
}

fn test_document_end_line_and_select_direction_crossing() {
	mut vim := fixture_vim('one\nlast'.to_owned(), [fixture_selection(1, 1)])
	helix_normal_motion(mut vim, motion.Motion{ kind: .end_of_line }, none)
	assert vim.editor.selections[0].start == motion.Point{ column: 2 }
	helix_normal_motion(mut vim, motion.Motion{ kind: .end_of_document }, 2)
	assert vim.editor.selections[0].start == motion.Point{ row: 1 }
	helix_normal_motion(mut vim, motion.Motion{ kind: .start_of_document }, 99)
	assert vim.editor.selections[0].start == motion.Point{ row: 1 }
	helix_normal_motion(mut vim, motion.Motion{ kind: .start_of_document }, 0)
	assert vim.editor.selections[0].start == motion.Point{}
	vim.editor.selections = [fixture_selection(0, 1)]
	helix_select_motion(mut vim, motion.Motion{ kind: .end_of_line }, none)
	assert vim.editor.selections[0].start.column == 0
	assert vim.editor.selections[0].end == motion.Point{ column: 3 }
	mut crossing := fixture_vim('abcde'.to_owned(), [fixture_selection(2, 4)])
	helix_select_motion(mut crossing, motion.Motion{ kind: .left }, 4)
	assert crossing.editor.selections[0].start.column == 0
	assert crossing.editor.selections[0].end.column == 3
	assert crossing.editor.selections[0].reversed
	helix_move_and_collapse(mut crossing, motion.Motion{ kind: .right }, 1)
	assert !crossing.editor.selections[0].reversed
}

fn test_find_motion_includes_original_cursor_and_single_line_limits() {
	mut vim := fixture_vim('aébx\nxx'.to_owned(), [Selection{}])
	helix_normal_motion(mut vim, motion.Motion{ kind: .find_forward, character: `x`, find_range: .single_line }, none)
	assert vim.editor.selections[0].start.column == 0
	assert vim.editor.selections[0].end.column == 5
	vim.editor.selections = [fixture_selection(4, 4)]
	helix_normal_motion(mut vim, motion.Motion{ kind: .find_backward, character: `é`, find_range: .single_line }, none)
	assert vim.editor.selections[0].start.column == 1
	assert vim.editor.selections[0].end.column == 5
	assert vim.editor.selections[0].reversed
}

fn test_insert_append_line_selection_and_newest() {
	mut vim := fixture_vim('one\ntwo\n'.to_owned(), [Selection{ id: 9, start: motion.Point{ column: 1 }, end: motion.Point{ row: 1 }, reversed: true }])
	helix_append(mut vim)
	assert vim.mode == .insert && vim.recording
	assert vim.editor.selections[0].start == motion.Point{ row: 1 }
	assert !vim.editor.selections[0].reversed
	assert vim.append_state[0].selections_before_append[0].start.offset == 4
	assert vim.append_state[0].selections_before_append[0].end.offset == 1
	vim.editor.selections = [Selection{ id: 9, start: motion.Point{}, end: motion.Point{ row: 1 } }]
	helix_insert_end_of_line(mut vim)
	assert vim.editor.selections[0].start == motion.Point{ column: 3 }
	vim.editor.selections = [fixture_selection(1, 3)]
	helix_insert(mut vim)
	assert vim.editor.selections[0].start.column == 1
	mut blank := fixture_vim('\nabc\nz'.to_owned(), [Selection{}])
	helix_select_lines(mut blank)
	assert blank.editor.selections[0].end == motion.Point{ row: 2 }
	blank.editor.selections = [Selection{ id: 4 },
		Selection{ id: 8, start: motion.Point{ row: 1 }, end: motion.Point{ row: 1 } }]
	blank.editor.newest_id = 8
	helix_keep_newest_selection(mut blank)
	assert blank.editor.selections.len == 1 && blank.editor.selections[0].id == 8
}

fn test_trim_preserves_unicode_direction_and_whitespace_fallback() {
	mut vim := fixture_vim('\u2003αβ\u00a0'.to_owned(), [
		Selection{ id: 1, start: motion.Point{}, end: motion.Point{ column: 9 }, reversed: true },
		Selection{ id: 2 },
	])
	vim.count = 4
	vim.forced_motion = true
	helix_trim_selections(mut vim)
	assert vim.count == none && !vim.forced_motion
	assert vim.editor.selections.len == 1
	assert vim.editor.selections[0].start.column == 3 && vim.editor.selections[0].end.column == 7
	assert vim.editor.selections[0].reversed
	mut whitespace := fixture_vim('  \n \t'.to_owned(), [Selection{ id: 9, end: motion.Point{ row: 1, column: 2 } }])
	helix_trim_selections(mut whitespace)
	assert whitespace.editor.selections[0].start == motion.Point{ row: 1, column: 1 }
	assert whitespace.editor.selections[0].start == whitespace.editor.selections[0].end
}

fn test_yank_character_and_register_replacement_distribution() {
	fixture_commands = []NativeCommandKind{}
	mut vim := fixture_vim('é z'.to_owned(), [Selection{}])
	helix_yank(mut vim) or { panic(err) }
	assert fixture_yanked[0].end.column == 2
	assert vim.editor.selections[0].end.column == 0
	assert vim.mode == .helix_normal
	fixture_registers = [Register{
		text:                 'é\nZ'
		clipboard_selections: [
			ClipboardSelection{ len: 2 },
			ClipboardSelection{ len: 1 },
		]
	}]
	mut replacing := fixture_vim('a b c'.to_owned(), [fixture_selection(0, 1), fixture_selection(2, 3),
		fixture_selection(4, 5)])
	replacing.selected_register = `a`
	helix_replace_with_yanked(mut replacing) or { panic(err) }
	assert replacing.editor.snapshot.text == 'é Z Z'
	assert replacing.selected_register == none
	assert replacing.editor.selections[0].end.column == 2
	assert replacing.editor.selections[2].start.column == 5
	fixture_registers = [Register{ text: 'x\r\ny\rz' }]
	helix_replace_with_yanked(mut vim) or { panic(err) }
	assert vim.editor.snapshot.text == 'x\ny\nz z'
}

fn fixture_graphemes(_ u64, snapshot &motion.DisplaySnapshot, range motion.OffsetRange) !int {
	// The fixture supplies known combining-mark segmentation for this test.
	mut count := 0
	for character in snapshot.characters {
		if character.offset >= range.start && character.offset < range.end && character.value != rune(0x301) {
			count++
		}
	}
	return count
}

fn test_replace_uses_graphemes_normalizes_newlines_and_restores_directions() {
	mut vim := fixture_vim('a\u0301b'.to_owned(), [
		Selection{ id: 1, end: motion.Point{ column: 3 }, reversed: true },
		Selection{ id: 2, start: motion.Point{ column: 3 }, end: motion.Point{ column: 3 } },
	])
	vim.editor.adapters = EditorAdapters{ edit: plain_edit, grapheme_count: fixture_graphemes }
	replacement := 'x\r\n'
	helix_replace(mut vim, &replacement) or { panic(err) }
	assert vim.editor.snapshot.text == 'x\nx\n'
	assert vim.editor.selections[0].reversed
	assert vim.editor.selections[0].end == motion.Point{ row: 1 }
	assert vim.editor.selections[1].start == motion.Point{ row: 1 }
	assert vim.editor.selections[1].start == vim.editor.selections[1].end
	assert vim.editor.last_no_scroll
}

fn test_substitute_preserves_final_newline_and_missing_grapheme_is_explicit() {
	mut vim := fixture_vim('first\nsecond\n'.to_owned(), [Selection{ end: motion.Point{ row: 1 } }])
	helix_substitute(mut vim) or { panic(err) }
	assert fixture_yanked[0].end == motion.Point{ column: 5 }
	assert vim.editor.snapshot.text == '\nsecond\n'
	assert vim.mode == .insert && vim.last_mode_preserve
	mut absent := fixture_vim('abc'.to_owned(), [Selection{}])
	text := 'x'
	mut rejected := false
	helix_replace(mut absent, &text) or { rejected = err.msg().contains('grapheme-count') }
	assert rejected
}

fn fixture_release(id u64) {
	if id == 10 { fixture_task_releases++ }
	if id == 20 { fixture_target_releases++ }
	if id == 30 { fixture_transient_releases++ }
}

fn fixture_search(_ u64, request SearchRequest) !SearchReply {
	fixture_search_requests << request
	if request.kind == .within_selection {
		return SearchReply{ receivers: fixture_receivers.clone(), targets: fixture_targets.clone() }
	}
	if request.kind == .focus {
		return SearchReply{ receivers: [new_search_lease(30, fixture_release)] }
	}
	if request.kind == .select_match { return SearchReply{ selections: [fixture_selection(4, 7)] } }
	return SearchReply{ available: fixture_search_available, shown: fixture_search_shown, has_active_match: fixture_active_match }
}

fn fixture_search_poll(_ u64, _ u64) !SearchPoll { return fixture_poll }

fn test_search_continuation_retains_receiver_weak_target_and_releases_once() {
	fixture_search_requests = []SearchRequest{}
	fixture_task_releases = 0
	fixture_target_releases = 0
	fixture_transient_releases = 0
	initialize_search_lease(mut fixture_targets, 20)
	initialize_search_lease(mut fixture_receivers, 10)
	assert first_lease_count(&fixture_receivers) == 1
	assert first_lease_count(&fixture_targets) == 1
	fixture_poll = .pending
	mut vim := fixture_vim('one two'.to_owned(), [fixture_selection(0, 3)])
	vim.mode = .helix_select
	helix_select_regex(mut vim) or { panic(err) }
	assert fixture_transient_releases == 1
	assert vim.search[0].helix_select && vim.search[0].prior_mode == .helix_select
	assert vim.recording && vim.search_continuations.len == 1
	assert first_lease_count(&fixture_receivers) == 2
	assert first_lease_count(&fixture_targets) == 1
	poll_search_continuations(mut vim) or { panic(err) }
	assert first_lease_count(&fixture_receivers) == 2
	fixture_poll = .succeeded
	poll_search_continuations(mut vim) or { panic(err) }
	assert vim.search_continuations.len == 0
	assert first_lease_count(&fixture_receivers) == 1
	assert fixture_search_requests[fixture_search_requests.len - 1].kind == .activate_current_match
	helix_select_previous(mut vim) or { panic(err) }
	assert vim.editor.selections.len == 2
	assert vim.editor.selections[0].start.column == 0 && vim.editor.selections[1].start.column == 4
	clear_search_leases(mut fixture_targets)
	clear_search_leases(mut fixture_receivers)
	assert fixture_task_releases == 1 && fixture_target_releases == 1
}

fn fixture_mono_width(_ u64, _ u64, size f32, text &string) !f32 {
	return f32(text.runes().len) * size
}

fn test_cancelled_receiver_and_expired_search_target_do_not_activate() {
	assert_nonactivating_completion(.cancelled, false)
	assert_nonactivating_completion(.succeeded, true)
}

fn assert_nonactivating_completion(status SearchPoll, expire_target bool) {
	fixture_task_releases = 0
	fixture_target_releases = 0
	initialize_search_lease(mut fixture_targets, 20)
	initialize_search_lease(mut fixture_receivers, 10)
	mut vim := fixture_vim('one'.to_owned(), [Selection{}])
	helix_select_regex(mut vim) or { panic(err) }
	before := fixture_search_requests.len
	if expire_target { clear_search_leases(mut fixture_targets) }
	fixture_poll = status
	poll_search_continuations(mut vim) or { panic(err) }
	assert vim.search_continuations.len == 0
	assert fixture_search_requests.len == before
	assert first_lease_count(&fixture_receivers) == 1
	clear_search_leases(mut fixture_targets)
	clear_search_leases(mut fixture_receivers)
	assert fixture_task_releases == 1 && fixture_target_releases == 1
}

fn fixture_mono_advance(_ u64, _ u64, size f32, _ rune) !f32 { return size }

fn fixture_bad_advance(_ u64, _ u64, _ f32, _ rune) !f32 { return error('no glyph advance') }

fn fixture_proportional_width(_ u64, _ u64, _ f32, text &string) !f32 {
	mut width := f32(0)
	for character in text.runes() {
		width += if character in [` `, `i`] {
			f32(1)
		} else if character == `w` {
			f32(4)
		} else {
			f32(2)
		}
	}
	return width
}

fn mono_style() TextStyle {
	return TextStyle{ font_size: 1, text_system: TextSystem{ width: fixture_mono_width, advance: fixture_bad_advance, layout_width: fixture_mono_advance } }
}

fn proportional_style() TextStyle {
	return TextStyle{ font_size: 1, text_system: TextSystem{ width: fixture_proportional_width, advance: fixture_bad_advance, layout_width: fixture_mono_advance } }
}

fn test_jump_candidates_half_open_skip_ranges_order_limit_and_labels() {
	snapshot := motion.new_snapshot('αβ ab cd _x 7 yz'.to_owned(), motion.SnapshotOptions{})
	skip := HelixJumpSkipData{ points: [4], ranges: [motion.OffsetRange{ start: 8, end: 10 }] }
	candidates := collect_jump_candidates(&snapshot, 0, snapshot.text.len, &skip)
	assert candidates.len == 4
	assert candidates[0].word_end == 4
	assert candidates[0].first_two_end == 4
	ordered := order_jump_candidates(candidates, 8)
	assert ordered[0].word_start == 11
	assert ordered[1].word_start == 5
	assert jump_label_for_index(0) == [`a`, `a`]!
	assert jump_label_for_index(1) == [`a`, `b`]!
	assert jump_label_for_index(675) == [`z`, `z`]!
	mut many := []JumpCandidate{}
	for index in 0 .. 800 {
		many << JumpCandidate{ word_start: index * 2, word_end: index * 2 + 2, first_two_end: index * 2 + 2 }
	}
	assert order_jump_candidates(many, 801).len == 676
}

fn test_jump_font_fitting_whitespace_preservation_scaling_and_scan_cap() {
	style := proportional_style()
	snapshot := motion.new_snapshot('xx  if  next'.to_owned(), motion.SnapshotOptions{})
	candidate := JumpCandidate{ word_start: 4, word_end: 6, first_two_end: 6 }
	budget := jump_label_fit_budget(&snapshot, &candidate, snapshot.text.len, &style) or { panic(err) }
	assert budget.max_left_shift == 0 && budget.allowed_trailing_hide_end == 7
	fit := fit_proportional_jump_label(&snapshot, &candidate, snapshot.text.len, 10, &style) or { panic(err) }
	assert fit.hide_end_offset == 7 && fit.left_shift == 0
	assert math.abs(fit.scale_factor - f32(0.396)) < 0.0001
	line := motion.new_snapshot('    if\n'.to_owned(), motion.SnapshotOptions{})
	full := fit_proportional_jump_label(&line, &candidate, line.text.len, 20, &style) or { panic(err) }
	assert full.scale_factor == 1 && full.left_shift == 4
	long_word := motion.new_snapshot('abcdefghijklmnopq'.to_owned(), motion.SnapshotOptions{})
	mut hidden := hidden_prefix_fit_state_new(2)
	hidden_prefix_extend_to_fit(mut hidden, &long_word, 0, 17, 17, 100, 0, 1, &style) or { panic(err) }
	assert hidden.text.len == 16 && hidden.total_char_count == 17
	assert hidden.hide_end_offset == 16
	monospace := mono_style()
	assert is_monospace_jump_font(&monospace) or { panic(err) }
}

fn test_jump_ui_fallback_viewport_behavior_and_overlay_ownership() {
	fixture_apply = true
	fixture_commands = []NativeCommandKind{}
	mut vim := fixture_vim('one two three'.to_owned(), [Selection{}])
	vim.editor.style = mono_style()
	assert visible_jump_range(&vim.editor).end.column == 13
	vim.mode = .normal
	helix_jump_to_word(mut vim) or { panic(err) }
	assert vim.operator_stack.len == 1
	assert vim.operator_stack[0].behaviour == .move_to_word_start
	assert vim.operator_stack[0].labels.len == 2
	assert fixture_overlays[0].label.text == 'aa'
	assert fixture_overlays[0].covered_text_range.end.offset == 6
	fixture_apply = false
	vim.operator_stack.clear()
	helix_jump_to_word(mut vim) or { panic(err) }
	assert vim.operator_stack.len == 0
	fixture_apply = true
	mut empty := fixture_vim('a'.to_owned(), [Selection{}])
	helix_jump_to_word(mut empty) or { panic(err) }
	assert fixture_commands[fixture_commands.len - 1] == .clear_jump_ui
}

fn first_lease_count(leases &[]SearchLease) u64 {
	for lease in leases { return search_lease_strong_count(lease) }
	return 0
}

fn initialize_search_lease(mut leases []SearchLease, id u64) {
	leases.clear()
	leases << new_search_lease(id, fixture_release)
}

fn clear_search_leases(mut leases []SearchLease) { leases.clear() }
