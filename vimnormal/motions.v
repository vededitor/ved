// SPDX-License-Identifier: GPL-3.0-or-later
module vimnormal

import log

fn indent_for_operator(kind OperatorKind) IndentDirection {
	return match kind {
		.outdent { .outward }
		.auto_indent { .auto }
		else { .inward }
	}
}

fn convert_for_operator(kind OperatorKind) ConvertTarget {
	return match kind {
		.uppercase { .upper_case }
		.opposite_case { .opposite_case }
		.rot13 { .rot13 }
		.rot47 { .rot47 }
		else { .lower_case }
	}
}

pub fn (mut vim Vim) normal_motion(motion Motion, operator Operator, times ?u64, forced_motion bool) ! {
	match operator.kind {
		.none { vim.move_cursor(motion, times)! }
		.add_surrounds {
			if operator.has_target {
				log.error('Unexpected normal mode motion operator: ${operator.kind}')
			}
		}
		.indent, .outdent, .auto_indent {
			vim.indent_motion(motion, times, forced_motion, indent_for_operator(operator.kind))!
		}
		.change, .delete, .yank, .rewrap, .shell_command,
		.lowercase, .uppercase,
		.opposite_case, .rot13, .rot47, .toggle_comments, .toggle_block_comments,
		.replace_with_register, .exchange {
			vim.call(Command{
				kind:          .motion_operator
				motion:        motion
				operator:      operator.clone()
				count:         times
				forced_motion: forced_motion
				convert:       convert_for_operator(operator.kind)
			})!
		}
		else { log.error('Unexpected normal mode motion operator: ${operator.kind}') }
	}
	vim.exit_temporary_normal()!
}

pub fn (mut vim Vim) normal_object(object Object, times ?u64, opening bool) ! {
	first := vim.call(Command{ kind: .maybe_pop_operator })!
	operator := first.operator.clone()
	mut waiting := Operator{}
	match operator.kind {
		.object {
			second := vim.call(Command{ kind: .maybe_pop_operator })!
			inner := second.operator.clone()
			match inner.kind {
				.indent, .outdent, .auto_indent {
					vim.indent_object(object, operator.around, indent_for_operator(inner.kind), times)!
				}
				.change, .delete, .yank, .shell_command, .rewrap,
				.lowercase, .uppercase,
				.opposite_case, .rot13, .rot47, .toggle_comments, .toggle_block_comments,
				.replace_with_register, .exchange {
					// The source omits the count for shell/register/exchange objects.
					count := if inner.kind in [.shell_command, .replace_with_register, .exchange] {
						?u64(none)
					} else {
						times
					}
					vim.call(Command{
						kind:     .object_operator
						operator: inner.clone()
						object:   object
						around:   operator.around
						count:    count
						convert:  convert_for_operator(inner.kind)
					})!
				}
				.add_surrounds {
					if !inner.has_target {
						waiting = Operator{ kind: .add_surrounds, has_target: true, target: object, around: operator.around }
					}
				}
				.helix_match {
					vim.call(Command{ kind: .select_current_object, object: object, around: operator.around })!
				}
				else {}
			}
		}
		.helix_next {
			vim.call(Command{ kind: .select_next_object, object: object, around: operator.around })!
		}
		.helix_previous {
			vim.call(Command{ kind: .select_previous_object, object: object, around: operator.around })!
		}
		.delete_surrounds { waiting = Operator{ kind: .delete_surrounds } }
		.change_surrounds {
			if !operator.has_target {
				brackets := vim.call(Command{ kind: .prepare_bracket_pair, object: object })!
				if brackets.anchors.len > 0 {
					waiting = Operator{ kind: .change_surrounds, has_target: true, target: object, opening: opening, bracket_anchors: brackets.anchors.clone() }
				}
			}
		}
		else {}
	}
	vim.call(Command{ kind: .clear_operator })!
	if waiting.kind != .none { vim.call(Command{ kind: .push_operator, operator: waiting })! }
}

pub fn (mut vim Vim) move_cursor(motion Motion, times ?u64) ! {
	before := vim.snapshot()!
	clip := before.data.get().clip_at_line_ends
	disable := motion.kind == .end_of_line && vim.state.temp_mode
	if disable { vim.call(Command{ kind: .set_clip, flag: false })! }
	snapshot := vim.snapshot()!
	data := snapshot.data.get()
	mut selections := data.display_selections.clone()
	for index in 0 .. selections.len {
		head := selections[index].head()
		goal := selections[index].goal
		moved := vim.point(&snapshot, PointQuery{ operation: .motion, point: head, goal: goal, motion: motion, count: times })!
		selections[index].collapse(if moved.valid { moved.point } else { head }, if moved.valid {
			moved.goal
		} else {
			goal
		})
	}
	vim.select_display(selections, SelectionEffects{ nav_history: motion.push_to_jump_list })!
	if disable { vim.call(Command{ kind: .set_clip, flag: clip })! }
}

pub fn (mut vim Vim) exit_temporary_normal() ! {
	if vim.state.temp_mode { vim.switch_mode(.insert, true)! }
}
