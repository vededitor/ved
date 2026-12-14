// SPDX-License-Identifier: GPL-3.0-or-later
module vimobject

import modules.vim.vimmotion

pub struct ActionDescriptor implements Owned, IClone {
pub:
	name string
	object_kind ObjectKind
	parameter string
	default_bool bool
	deny_unknown_fields bool
}

pub struct ActionInput implements Copy {
pub:
	kind ObjectKind
	ignore_punctuation bool
	include_below bool
	opening bool
}

pub struct ActionRegistry implements Owned, IClone {
pub:
	descriptors []ActionDescriptor
}

pub fn action_registry() ActionRegistry {
	return ActionRegistry{descriptors: action_descriptors()}
}

pub enum OperatorKind { other object }

pub struct Operator implements Copy {
pub:
	kind OperatorKind
	around bool
}

pub enum NativeCommandKind { normal_object visual_object push_operator }

pub struct NativeCommand implements Copy {
pub:
	kind NativeCommandKind
	object Object
	count ?int
	opening bool
	operator Operator
}

// GPUI registration and normal/visual object execution live in other source
// modules. Calls borrow Host only for their synchronous duration. Defaults fail
// explicitly, and callers must not retain the borrowed host or a stack pointer.
pub struct Host {
pub:
	context_id u64
	register_actions fn (u64, ActionRegistry) ! = missing_register_actions
	command fn (u64, NativeCommand) ! = missing_command
}

fn missing_register_actions(_ u64, _ ActionRegistry) ! {
	return error('missing GPUI/editor action registration adapter')
}

fn missing_command(_ u64, command NativeCommand) ! {
	return error('missing Vim sibling adapter for ${command.kind}')
}

pub struct Vim implements Owned {
pub mut:
	mode vimmotion.Mode
	// The sibling Vim state supplies the already-combined count; take consumes it.
	count ?int
	operators []Operator
}

pub fn action_descriptors() []ActionDescriptor {
	return [
		ActionDescriptor{name: 'vim::Word', object_kind: .word, parameter: 'ignore_punctuation', deny_unknown_fields: true},
		ActionDescriptor{name: 'vim::Subword', object_kind: .subword, parameter: 'ignore_punctuation', deny_unknown_fields: true},
		ActionDescriptor{name: 'vim::Tag', object_kind: .tag},
		ActionDescriptor{name: 'vim::Sentence', object_kind: .sentence},
		ActionDescriptor{name: 'vim::Paragraph', object_kind: .paragraph},
		ActionDescriptor{name: 'vim::Quotes', object_kind: .quotes},
		ActionDescriptor{name: 'vim::BackQuotes', object_kind: .back_quotes},
		ActionDescriptor{name: 'vim::MiniQuotes', object_kind: .mini_quotes},
		ActionDescriptor{name: 'vim::MiniBrackets', object_kind: .mini_brackets},
		ActionDescriptor{name: 'vim::AnyQuotes', object_kind: .any_quotes},
		ActionDescriptor{name: 'vim::AnyBrackets', object_kind: .any_brackets},
		ActionDescriptor{name: 'vim::AnyPair', object_kind: .any_pair},
		// The duplicate BackQuotes registration is present in the pinned source.
		ActionDescriptor{name: 'vim::BackQuotes', object_kind: .back_quotes},
		ActionDescriptor{name: 'vim::DoubleQuotes', object_kind: .double_quotes},
		ActionDescriptor{name: 'vim::Parentheses', object_kind: .parentheses, parameter: 'opening', deny_unknown_fields: true},
		ActionDescriptor{name: 'vim::SquareBrackets', object_kind: .square_brackets, parameter: 'opening', deny_unknown_fields: true},
		ActionDescriptor{name: 'vim::CurlyBrackets', object_kind: .curly_brackets, parameter: 'opening', deny_unknown_fields: true},
		ActionDescriptor{name: 'vim::AngleBrackets', object_kind: .angle_brackets, parameter: 'opening', deny_unknown_fields: true},
		ActionDescriptor{name: 'vim::VerticalBars', object_kind: .vertical_bars},
		ActionDescriptor{name: 'vim::Argument', object_kind: .argument},
		ActionDescriptor{name: 'vim::Method', object_kind: .method},
		ActionDescriptor{name: 'vim::Class', object_kind: .class},
		ActionDescriptor{name: 'vim::EntireFile', object_kind: .entire_file},
		ActionDescriptor{name: 'vim::Comment', object_kind: .comment},
		ActionDescriptor{name: 'vim::IndentObj', object_kind: .indent_obj, parameter: 'include_below', deny_unknown_fields: true},
	]
}

pub fn register(host &Host) ! { host.register_actions(host.context_id, action_registry())! }

pub fn (mut vim Vim) dispatch_action(action ActionInput, host &Host) ! {
	if action.kind == .comment && (vim.operators.len == 0 || vim.operators[vim.operators.len - 1].kind != .object) {
		operator := Operator{kind: .object, around: true}
		host.command(host.context_id, NativeCommand{kind: .push_operator, operator: operator})!
		vim.operators << operator
	}
	object := Object{kind: action.kind, ignore_punctuation: action.ignore_punctuation, include_below: action.include_below}
	if action.kind in [.parentheses, .square_brackets, .curly_brackets, .angle_brackets] {
		vim.object_impl(object, action.opening, host)!
	} else { vim.object(object, host)! }
}

pub fn (mut vim Vim) object(object Object, host &Host) ! { vim.object_impl(object, false, host)! }

pub fn (mut vim Vim) object_impl(object Object, opening bool, host &Host) ! {
	count := vim.count
	vim.count = none
	match vim.mode {
		.normal, .helix_normal {
			host.command(host.context_id, NativeCommand{kind: .normal_object, object: object, count: count, opening: opening})!
		}
		.visual, .visual_line, .visual_block, .helix_select {
			host.command(host.context_id, NativeCommand{kind: .visual_object, object: object, count: count})!
		}
		.insert, .replace {
			// Text objects should not execute in insert/replace mode. Ignore them.
		}
	}
}
