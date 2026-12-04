// SPDX-License-Identifier: GPL-3.0-or-later
module vimcore

const helix_jump_overlay_key = 'vim.helix_jump'

pub fn (mut vim Vim) clear_helix_jump_ui(host &Host) ! {
	vim.call_editor_void(Request{ kind: .clear_navigation_overlays, name: helix_jump_overlay_key }, host)!
}

pub fn (mut vim Vim) apply_helix_jump_ui(overlays []NavigationOverlay, host &Host) !bool {
	vim.clear_helix_jump_ui(host)!
	mut result := vim.call_editor(Request{ kind: .set_navigation_overlays, name: helix_jump_overlay_key, overlays: overlays }, host)!
	defer { result.drop() }
	return result.applied
}

fn ascii_lower(ch rune) rune { return if ch >= `A` && ch <= `Z` { ch + 32 } else { ch } }

pub fn (mut vim Vim) handle_helix_jump_input(operator Operator, input_char rune, mut globals Globals, host &Host) ! {
	if operator.kind != .helix_jump { return }
	input := ascii_lower(input_char)
	vim.pop_operator_void(globals, host)!
	if first := operator.first_char {
		for label in operator.labels {
			if ascii_lower(label.label[0]) == ascii_lower(first) && ascii_lower(label.label[1]) == input {
				vim.finish_helix_jump(label, operator.behaviour, host)!
				return
			}
		}
		vim.clear_helix_jump_ui(host)!
	} else {
		mut found := false
		for label in operator.labels {
			if ascii_lower(label.label[0]) == input {
				found = true
				break
			}
		}
		if !found {
			vim.clear_helix_jump_ui(host)!
			return
		}
		vim.push_operator(Operator{ kind: .helix_jump, behaviour: operator.behaviour, first_char: input, labels: operator.labels.clone() }, mut globals, host)!
	}
}

pub fn (mut vim Vim) finish_helix_jump(candidate HelixJumpLabel, behaviour HelixJumpBehaviour, host &Host) ! {
	vim.finish_helix_jump_editor(candidate, behaviour, host)!
	vim.clear_helix_jump_ui(host)!
}

fn (mut vim Vim) finish_helix_jump_editor(candidate HelixJumpLabel, behaviour HelixJumpBehaviour, host &Host) ! {
	mut editor := vim.editor() or { return }
	defer { editor.drop() }
	begin_change(&editor, false, host)!
	defer { end_change(&editor, host) }
	match behaviour {
		.move {
			host.editor_call_void(&editor, Request{ kind: .select_anchor_ranges, ranges: [candidate.range] })!
		}
		.move_to_word_start {
			host.editor_call_void(&editor, Request{ kind: .select_anchor_ranges, ranges: [AnchorRange{ start: candidate.range.start, end: candidate.range.start }] })!
		}
		.extend_to_word_start, .extend {
			mut snap := host.snapshot(host.runtime.resource(), editor.id())!
			defer { snap.drop() }
			mut selections := snap.data().selections.clone()
			for i in 0 .. selections.len {
				word_start := anchor_display(host, &snap, candidate.range.start)!
				tail := selections[i].tail()
				if point_compare(word_start, tail) >= 0 {
					word_end := if behaviour == .extend_to_word_start {
						display_query(host, &snap, .motion_right, word_start)!
					} else {
						anchor_display(host, &snap, candidate.range.end)!
					}
					selections[i].set_head(word_end, SelectionGoal{})
				} else {
					selections[i].set_head_tail(word_start, selections[i].end, SelectionGoal{})
				}
			}
			host.editor_call_void(&editor, Request{ kind: .select_display, selections: selections })!
		}
	}
}
