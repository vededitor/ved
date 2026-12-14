// SPDX-License-Identifier: GPL-3.0-or-later
module vimhelix

pub enum ActionKind {
	select_line
	insert
	append
	insert_end_of_line
	yank
	goto_last_modification
	goto_line
	paste
	replace_with_yanked
	select_regex
	keep_newest_selection
	duplicate_below
	duplicate_above
	substitute
	substitute_no_yank
	jump_to_word
	select_next
	select_previous
	trim_selections
	surround_add
	surround_replace
	surround_delete
}

pub struct ActionDescriptor implements Owned, IClone {
pub:
	name                    string
	kind                    ActionKind
	declared_in_this_source bool = true
	before_payload          bool
}

pub struct ActionInput {
pub:
	kind   ActionKind
	before bool
}

// Source order matters for native registration; all 22 callbacks, including
// five explicit closures and the four sibling-declared actions, are retained.
pub fn action_descriptors() []ActionDescriptor {
	return [
		ActionDescriptor{ name: 'vim::HelixSelectLine', kind: .select_line },
		ActionDescriptor{ name: 'vim::HelixInsert', kind: .insert },
		ActionDescriptor{ name: 'vim::HelixAppend', kind: .append },
		ActionDescriptor{ name: 'vim::HelixInsertEndOfLine', kind: .insert_end_of_line },
		ActionDescriptor{ name: 'vim::HelixYank', kind: .yank },
		ActionDescriptor{ name: 'vim::HelixGotoLastModification', kind: .goto_last_modification },
		ActionDescriptor{ name: 'vim::HelixGotoLine', kind: .goto_line },
		ActionDescriptor{ name: 'vim::HelixPaste', kind: .paste, declared_in_this_source: false, before_payload: true },
		ActionDescriptor{ name: 'vim::HelixReplaceWithYanked', kind: .replace_with_yanked },
		ActionDescriptor{ name: 'vim::HelixSelectRegex', kind: .select_regex },
		ActionDescriptor{ name: 'vim::HelixKeepNewestSelection', kind: .keep_newest_selection },
		ActionDescriptor{ name: 'vim::HelixDuplicateBelow', kind: .duplicate_below },
		ActionDescriptor{ name: 'vim::HelixDuplicateAbove', kind: .duplicate_above },
		ActionDescriptor{ name: 'vim::HelixSubstitute', kind: .substitute },
		ActionDescriptor{ name: 'vim::HelixSubstituteNoYank', kind: .substitute_no_yank },
		ActionDescriptor{ name: 'vim::HelixJumpToWord', kind: .jump_to_word },
		ActionDescriptor{ name: 'vim::HelixSelectNext', kind: .select_next },
		ActionDescriptor{ name: 'vim::HelixSelectPrevious', kind: .select_previous },
		ActionDescriptor{ name: 'vim::HelixTrimSelections', kind: .trim_selections },
		ActionDescriptor{ name: 'vim::PushHelixSurroundAdd', kind: .surround_add, declared_in_this_source: false },
		ActionDescriptor{ name: 'vim::PushHelixSurroundReplace', kind: .surround_replace, declared_in_this_source: false },
		ActionDescriptor{ name: 'vim::PushHelixSurroundDelete', kind: .surround_delete, declared_in_this_source: false },
	]
}

pub fn register(host &Host) ! { host.register_actions(host.context_id, action_descriptors())! }

pub fn dispatch_action(mut vim Vim, action ActionInput) ! {
	match action.kind {
		.select_line { helix_select_lines(mut vim) }
		.insert { helix_insert(mut vim) }
		.append { helix_append(mut vim) }
		.insert_end_of_line { helix_insert_end_of_line(mut vim) }
		.yank { helix_yank(mut vim)! }
		.goto_last_modification { helix_goto_last_modification(mut vim)! }
		.goto_line { helix_goto_line(mut vim) }
		.paste {
			discard_native_reply(vim.host.command(vim.host.context_id, NativeCommand{ kind: .paste, before: action.before, count: vim.count, selected_register: vim.selected_register })!)
		}
		.replace_with_yanked { helix_replace_with_yanked(mut vim)! }
		.select_regex { helix_select_regex(mut vim)! }
		.keep_newest_selection { helix_keep_newest_selection(mut vim) }
		.duplicate_below, .duplicate_above {
			times := take_count(mut vim)
			discard_native_reply(vim.host.command(vim.host.context_id, NativeCommand{
				kind:  if action.kind == .duplicate_below {
					NativeCommandKind.duplicate_below
				} else {
					NativeCommandKind.duplicate_above
				}
				count: times
			})!)
		}
		.substitute { helix_substitute(mut vim)! }
		.substitute_no_yank { helix_substitute_no_yank(mut vim)! }
		.jump_to_word { helix_jump_to_word(mut vim)! }
		.select_next { helix_select_next(mut vim)! }
		.select_previous { helix_select_previous(mut vim)! }
		.trim_selections { helix_trim_selections(mut vim) }
		.surround_add, .surround_replace, .surround_delete {
			vim.operator_stack.clear()
			kind := match action.kind {
				.surround_add { OperatorKind.helix_surround_add }
				.surround_replace { OperatorKind.helix_surround_replace }
				else { OperatorKind.helix_surround_delete }
			}
			vim.operator_stack << Operator{ kind: kind }
		}
	}
}
