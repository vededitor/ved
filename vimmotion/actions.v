// SPDX-License-Identifier: GPL-3.0-or-later
module vimmotion

pub enum ActionPayloadKind {
	none
	display_lines
	ignore_punctuation
	character
	match_quotes
}

pub struct ActionDescriptor implements Owned, IClone {
pub:
	name                string
	kind                MotionTag
	payload             ActionPayloadKind
	deprecated_alias    string
	deny_unknown_fields bool
}

pub struct ActionInput {
pub:
	kind               MotionTag
	display_lines      bool
	ignore_punctuation bool
	character          rune
	match_quotes       bool
}

pub enum OperatorKind {
	other
	find_forward
	find_backward
	sneak
	sneak_backward
	add_surrounds
}

pub struct Operator implements Owned, IClone {
pub:
	kind     OperatorKind
	identity u64
	target   []Motion
}

pub enum CommandKind {
	select_ranges
	pop_operator
	normal_motion
	visual_motion
	helix_normal_motion
	helix_select_motion
	clear_operator
	push_operator
}

pub struct VimCommand implements Owned, IClone {
pub:
	kind          CommandKind
	motions       []Motion
	operators     []Operator
	ranges        []AnchorRange
	count         ?int
	forced_motion bool
}

// Missing sibling-module functions have concrete, typed call contracts. Their
// default handlers report a missing adapter instead of fabricating success.
pub struct VimHost {
pub:
	context_id       u64
	command          fn (u64, VimCommand) !         = missing_vim_command
	register_actions fn (u64, []ActionDescriptor) ! = missing_action_registration
}

fn missing_vim_command(_ u64, command VimCommand) ! {
	return error('missing Vim/editor adapter for ${command.kind}')
}

fn missing_action_registration(_ u64, _ []ActionDescriptor) ! {
	return error('missing GPUI action-registration adapter')
}

pub struct Vim implements Owned {
pub mut:
	mode          Mode
	operators     []Operator
	count         ?int
	forced_motion bool
	last_find     []Motion
	pre_count     ?int
pub:
	host VimHost
}

// register owns descriptor strings and gives the native GPUI adapter all action
// names, payload fields, serde defaults and deprecated aliases in source order.
pub fn register(host &VimHost) ! { host.register_actions(host.context_id, action_descriptors())! }

pub fn (mut vim Vim) dispatch_action(action ActionInput) ! {
	vim_dispatch_action_impl(mut vim, action)!
}

fn vim_dispatch_action_impl(mut vim Vim, action ActionInput) ! {
	if action.kind in [.repeat_find, .repeat_find_reversed] {
		if vim.last_find.len == 0 { return }
		vim_motion_impl(mut vim, Motion{ kind: action.kind, last_find: [vim.last_find[0].clone()] })!
		return
	}
	vim_motion_impl(mut vim, Motion{ kind: action.kind, display_lines: action.display_lines, ignore_punctuation: action.ignore_punctuation, character: action.character, match_quotes: action.match_quotes })!
}

pub fn (mut vim Vim) search_motion(motion Motion) ! {
	vim_search_motion_impl(mut vim, motion)!
}

fn vim_search_motion_impl(mut vim Vim, motion Motion) ! {
	if motion.kind == .zed_search_result {
		match vim.mode {
			.visual, .visual_line, .visual_block {
				if motion.prior_selections.len > 0 {
					vim.host.command(vim.host.context_id, VimCommand{ kind: .select_ranges, ranges: motion.prior_selections.clone() })!
				}
			}
			.normal, .replace, .insert {
				if vim.operators.len == 0 { return }
			}
			.helix_normal, .helix_select {}
		}
	}
	vim_motion_impl(mut vim, motion)!
}

// Every incoming Motion is moved into the selected sibling continuation or the
// waiting AddSurrounds operator. The motion never aliases a mutable caller value.
pub fn (mut vim Vim) motion(motion Motion) ! {
	vim_motion_impl(mut vim, motion)!
}

fn vim_motion_impl(mut vim Vim, motion Motion) ! {
	if vim.operators.len > 0 && vim.operators.last().kind in [.find_forward, .find_backward, .sneak,
		.sneak_backward] {
		vim.host.command(vim.host.context_id, VimCommand{ kind: .pop_operator })!
		vim.operators.delete_last()
	}
	count := vim.count
	vim.count = none
	forced := vim.forced_motion
	vim.forced_motion = false
	mut active := []Operator{}
	if vim.operators.len > 0 { active << vim.operators.last().clone() }
	mut waiting := []Operator{}
	match vim.mode {
		.normal, .replace, .insert {
			if active.len == 1 && active[0].kind == .add_surrounds && active[0].target.len == 0 {
				waiting << Operator{ kind: .add_surrounds, identity: active[0].identity, target: [motion] }
			} else {
				vim.host.command(vim.host.context_id, VimCommand{ kind: .normal_motion, motions: [motion], operators: active, count: count, forced_motion: forced })!
			}
		}
		.visual, .visual_line, .visual_block {
			vim.host.command(vim.host.context_id, VimCommand{ kind: .visual_motion, motions: [motion], count: count })!
		}
		.helix_normal {
			vim.host.command(vim.host.context_id, VimCommand{ kind: .helix_normal_motion, motions: [motion], count: count })!
		}
		.helix_select {
			vim.host.command(vim.host.context_id, VimCommand{ kind: .helix_select_motion, motions: [motion], count: count })!
		}
	}
	vim.host.command(vim.host.context_id, VimCommand{ kind: .clear_operator })!
	vim.operators.clear()
	if waiting.len == 1 {
		vim.host.command(vim.host.context_id, VimCommand{ kind: .push_operator, operators: waiting.clone() })!
		vim.operators = waiting
		vim.pre_count = count
	}
}
