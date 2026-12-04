// SPDX-License-Identifier: GPL-3.0-or-later
module vimcore

pub fn (mut vim Vim) input_ignored(text &SharedText, mut globals Globals, host &Host) ! {
	if text.text().len == 0 { return }
	first := text.text().runes()[0]
	if operator := vim.active_operator() {
		match operator.kind {
			.find_forward, .find_backward {
				motion := Motion{
					kind:      if operator.kind == .find_forward {
						FindKind.forward
					} else {
						FindKind.backward
					}
					before:    operator.before
					after:     operator.after
					char:      first
					multiline: operator.multiline
					smartcase: globals.settings.use_smartcase_find
				}
				globals.last_find = motion.clone()
				vim.sibling_void(mut globals, Request{ kind: .motion, motion: motion }, host)!
			}
			.sneak, .sneak_backward {
				if previous := operator.first_char {
					motion := Motion{
						kind:        if operator.kind == .sneak {
							FindKind.sneak
						} else {
							FindKind.sneak_backward
						}
						first_char:  previous
						second_char: first
						smartcase:   globals.settings.use_smartcase_find
					}
					globals.last_find = motion.clone()
					vim.sibling_void(mut globals, Request{ kind: .motion, motion: motion }, host)!
				} else {
					vim.pop_operator_void(globals, host)!
					vim.push_operator(Operator{ kind: operator.kind, first_char: first }, mut globals, host)!
				}
			}
			.helix_jump { vim.handle_helix_jump_input(operator, first, mut globals, host)! }
			.replace {
				if vim.mode == .normal {
					vim.sibling_void(mut globals, Request{ kind: .normal_replace, text: text.text().clone() }, host)!
				} else if vim.mode in [.visual, .visual_line, .visual_block] {
					vim.sibling_void(mut globals, Request{ kind: .visual_replace, text: text.text().clone() }, host)!
				} else if vim.mode.is_helix() {
					vim.sibling_void(mut globals, Request{ kind: .helix_replace, text: text.text().clone() }, host)!
				} else {
					vim.clear_operator(mut globals, host)!
				}
			}
			.digraph {
				if previous := operator.first_char {
					vim.sibling_void(mut globals, Request{ kind: .insert_digraph, first_char: previous, second_char: first }, host)!
				} else {
					vim.pop_operator_void(globals, host)!
					vim.push_operator(Operator{ kind: .digraph, first_char: first }, mut globals, host)!
				}
			}
			.literal {
				vim.sibling_void(mut globals, Request{ kind: .handle_literal_input, name: operator.prefix.text.clone(), text: text.text().clone() }, host)!
			}
			.add_surrounds {
				if vim.mode == .normal {
					if operator.surround_target.len > 0 {
						vim.sibling_void(mut globals, Request{ kind: .add_surrounds, text: text.text().clone(), surround_target: operator.surround_target.clone() }, host)!
						vim.clear_operator(mut globals, host)!
					}
				} else if vim.mode in [.visual, .visual_line, .visual_block] {
					vim.sibling_void(mut globals, Request{ kind: .add_surrounds, text: text.text().clone(), surround_target: [SurroundTarget{ encoded: 'selection' }] }, host)!
					vim.clear_operator(mut globals, host)!
				} else {
					vim.clear_operator(mut globals, host)!
				}
			}
			.change_surrounds {
				if vim.mode == .normal {
					if operator.object_target.len > 0 {
						vim.sibling_void(mut globals, Request{ kind: .change_surrounds, text: text.text().clone(), object_target: operator.object_target.clone(), flag: operator.opening, bracket_anchors: operator.bracket_anchors.clone() }, host)!
						vim.clear_operator(mut globals, host)!
					}
				} else {
					vim.clear_operator(mut globals, host)!
				}
			}
			.delete_surrounds {
				if vim.mode == .normal {
					vim.sibling_void(mut globals, Request{ kind: .delete_surrounds, text: text.text().clone() }, host)!
				}
				vim.clear_operator(mut globals, host)!
			}
			.helix_surround_add {
				if vim.mode.is_helix() {
					vim.extend_empty_helix_selections(host)!
					vim.sibling_void(mut globals, Request{ kind: .helix_surround_add, text: text.text().clone() }, host)!
					vim.switch_mode(.helix_normal, false, mut globals, host)!
				}
				vim.clear_operator(mut globals, host)!
			}
			.helix_surround_replace {
				if vim.mode.is_helix() {
					if previous := operator.replaced_char {
						vim.sibling_void(mut globals, Request{ kind: .helix_surround_replace, first_char: previous, second_char: first }, host)!
						vim.clear_operator(mut globals, host)!
					} else {
						vim.pop_operator_void(globals, host)!
						vim.push_operator(Operator{ kind: .helix_surround_replace, replaced_char: first }, mut globals, host)!
					}
				} else {
					vim.clear_operator(mut globals, host)!
				}
			}
			.helix_surround_delete {
				if vim.mode.is_helix() {
					vim.sibling_void(mut globals, Request{ kind: .helix_surround_delete, first_char: first }, host)!
				}
				vim.clear_operator(mut globals, host)!
			}
			.mark {
				vim.sibling_void(mut globals, Request{ kind: .create_mark, text: text.text().clone() }, host)!
			}
			.record_register {
				vim.sibling_void(mut globals, Request{ kind: .record_register, first_char: first }, host)!
			}
			.replay_register {
				vim.sibling_void(mut globals, Request{ kind: .replay_register, first_char: first }, host)!
			}
			.register {
				if vim.mode == .insert {
					vim.paste_register(first, mut globals, host)!
					vim.clear_operator(mut globals, host)!
				} else {
					vim.select_register(text, globals, host)!
				}
			}
			.jump {
				vim.sibling_void(mut globals, Request{ kind: .jump, text: text.text().clone(), flag: operator.line, flag2: true }, host)!
			}
			else { vim.unmatched_input(text, mut globals, host)! }
		}
	} else {
		vim.unmatched_input(text, mut globals, host)!
	}
}

fn (mut vim Vim) unmatched_input(text &SharedText, mut globals Globals, host &Host) ! {
	if vim.mode == .replace {
		vim.sibling_void(mut globals, Request{ kind: .multi_replace, text: text.text().clone() }, host)!
	}
	if vim.mode == .normal { vim.call_editor_void(Request{ kind: .accept_edit_prediction }, host)! }
}

fn (mut vim Vim) paste_register(name rune, mut globals Globals, host &Host) ! {
	mut editor := vim.editor() or { return }
	defer { editor.drop() }
	mut reply := vim.sibling(mut globals, Request{ kind: .read_register, target_id: editor.id(), first_char: name }, host)!
	defer { reply.drop() }
	if reply.registers.len > 0 {
		host.editor_call_void(&editor, Request{ kind: .do_paste, text: reply.registers[0].text.clone(), clipboard_selections: copy_option(reply.registers[0].clipboard_selections), flag: false })!
	}
}

fn (mut vim Vim) extend_empty_helix_selections(host &Host) ! {
	mut editor := vim.editor() or { return }
	defer { editor.drop() }
	begin_change(&editor, false, host)!
	defer { end_change(&editor, host) }
	mut snap := host.snapshot(host.runtime.resource(), editor.id())!
	defer { snap.drop() }
	mut selections := snap.data().selections.clone()
	for i in 0 .. selections.len {
		if selections[i].is_empty() {
			selections[i].end = display_query(host, &snap, .move_right, selections[i].start)!
		}
	}
	host.editor_call_void(&editor, Request{ kind: .select_display, selections: selections })!
}
