// SPDX-License-Identifier: GPL-3.0-or-later
module vimcore

// Typed projections of sibling state.rs enums; pure enum methods match vimstate.
pub enum Mode {
	normal
	insert
	replace
	visual
	visual_line
	visual_block
	helix_normal
	helix_select
}

pub enum OperatorKind {
	change
	delete
	yank
	replace
	object
	find_forward
	find_backward
	sneak
	sneak_backward
	add_surrounds
	change_surrounds
	delete_surrounds
	mark
	jump
	indent
	outdent
	auto_indent
	rewrap
	shell_command
	lowercase
	uppercase
	opposite_case
	rot13
	rot47
	digraph
	literal
	register
	record_register
	replay_register
	toggle_comments
	toggle_block_comments
	replace_with_register
	exchange
	helix_match
	helix_next
	helix_previous
	helix_surround_add
	helix_surround_replace
	helix_surround_delete
	helix_jump
}

pub enum HelixJumpBehaviour {
	move
	move_to_word_start
	extend
	extend_to_word_start
}

pub struct HelixJumpLabel implements Copy {
pub:
	label [2]rune
	range AnchorRange
}

pub struct SurroundTarget implements IClone {
pub:
	encoded string
}

pub struct ObjectTarget implements IClone {
pub:
	encoded string
}

pub struct Operator implements IClone {
pub:
	kind       OperatorKind
	around     bool
	before     bool
	after      bool
	multiline  bool
	first_char ?rune
	// Typically no need to configure this as `SendKeystrokes` can be used - see #23088.
	surround_target []SurroundTarget
	object_target   []ObjectTarget
	/// Represents whether the opening bracket was used for the target
	/// object.
	opening bool
	/// Computed anchors for the opening and closing bracket characters,
	bracket_anchors []AnchorPair
	line            bool
	prefix          OptionalText
	replaced_char   ?rune
	behaviour       HelixJumpBehaviour
	labels          []HelixJumpLabel
}

pub fn (mode Mode) display() string {
	return match mode {
		.normal, .helix_normal { 'NORMAL' }
		.insert { 'INSERT' }
		.replace { 'REPLACE' }
		.visual { 'VISUAL' }
		.visual_line { 'VISUAL LINE' }
		.visual_block { 'VISUAL BLOCK' }
		.helix_select { 'SELECT' }
	}
}

pub fn (mode Mode) is_visual() bool {
	return mode in [.visual, .visual_line, .visual_block, .helix_select]
}

pub fn (mode Mode) is_helix() bool { return mode in [.helix_normal, .helix_select] }

/// `HelixNormal` qualifies because its cursor is itself a one-character selection.
pub fn (mode Mode) has_selection() bool { return mode.is_visual() || mode == .helix_normal }

pub fn (mode Mode) is_normal() bool { return mode in [.normal, .helix_normal] }

pub fn (operator &Operator) id() string {
	return match operator.kind {
		.object {
			if operator.around { 'a' } else { 'i' }
		}
		.change { 'c' }
		.delete { 'd' }
		.yank { 'y' }
		.replace { 'r' }
		.digraph { '^K' }
		.literal { '^V' }
		.find_forward {
			if operator.before { 't' } else { 'f' }
		}
		.find_backward {
			if operator.after { 'T' } else { 'F' }
		}
		.sneak { 's' }
		.sneak_backward { 'S' }
		.add_surrounds { 'ys' }
		.change_surrounds { 'cs' }
		.delete_surrounds { 'ds' }
		.mark { 'm' }
		.jump {
			if operator.line { "'" } else { '`' }
		}
		.indent { '>' }
		.auto_indent { 'eq' }
		.shell_command { 'sh' }
		.rewrap { 'gq' }
		.replace_with_register { 'gR' }
		.exchange { 'cx' }
		.outdent { '<' }
		.uppercase { 'gU' }
		.lowercase { 'gu' }
		.opposite_case { 'g~' }
		.rot13, .rot47 { 'g?' }
		.register { '"' }
		.record_register { 'q' }
		.replay_register { '@' }
		.toggle_comments { 'gc' }
		.toggle_block_comments { 'gb' }
		.helix_match { 'helix_m' }
		.helix_next { 'helix_next' }
		.helix_previous { 'helix_previous' }
		.helix_jump { 'gw' }
		.helix_surround_add { 'helix_ms' }
		.helix_surround_replace { 'helix_mr' }
		.helix_surround_delete { 'helix_md' }
	}
}

fn make_visible(text &string) string {
	return match *text {
		'\n' { 'enter' }
		'\t' { 'tab' }
		' ' { 'space' }
		else { text.clone() }
	}
}

pub fn (operator &Operator) status() string {
	match operator.kind {
		.digraph {
			if c := operator.first_char {
				text := c.str()
				return '^K${make_visible(&text)}'
			}
		}
		.literal {
			if operator.prefix.present { return '^V${make_visible(&operator.prefix.text)}' }
		}
		.auto_indent, .shell_command { return '=' }
		.helix_match { return 'm' }
		.helix_next { return ']' }
		.helix_previous { return '[' }
		.helix_jump { return 'gw' }
		.helix_surround_add { return 'ms' }
		.helix_surround_replace {
			if c := operator.replaced_char { return 'mr${c}' }
			return 'mr'
		}
		.helix_surround_delete { return 'md' }
		else {}
	}
	return operator.id()
}

pub fn (operator &Operator) is_waiting(mode Mode) bool {
	return match operator.kind {
		.add_surrounds { operator.surround_target.len > 0 || mode.is_visual() }
		.change_surrounds { operator.object_target.len > 0 }
		.find_forward, .mark, .jump, .find_backward, .sneak, .sneak_backward, .register,
		.record_register, .replay_register, .replace, .digraph, .literal, .delete_surrounds,
		.helix_jump, .helix_surround_add, .helix_surround_replace, .helix_surround_delete {
			true
		}
		else { false }
	}
}

pub fn (operator &Operator) starts_dot_recording() bool {
	return match operator.kind {
		.add_surrounds { operator.surround_target.len == 0 }
		.change_surrounds { operator.object_target.len == 0 }
		.change, .delete, .replace, .indent, .outdent, .auto_indent, .lowercase, .uppercase,
		.opposite_case, .rot13, .rot47, .toggle_comments, .toggle_block_comments,
		.replace_with_register, .rewrap, .shell_command, .delete_surrounds, .exchange, .helix_next,
		.helix_previous, .helix_surround_add, .helix_surround_replace, .helix_surround_delete {
			true
		}
		else { false }
	}
}

// Serde's derived unit-variant representation is preserved for settings/state hosts.
pub fn (mode Mode) serialized_name() string {
	return match mode {
		.normal { 'Normal' }
		.insert { 'Insert' }
		.replace { 'Replace' }
		.visual { 'Visual' }
		.visual_line { 'VisualLine' }
		.visual_block { 'VisualBlock' }
		.helix_normal { 'HelixNormal' }
		.helix_select { 'HelixSelect' }
	}
}

pub fn mode_from_serialized(name &string) !Mode {
	return match *name {
		'Normal' { Mode.normal }
		'Insert' { Mode.insert }
		'Replace' { Mode.replace }
		'Visual' { Mode.visual }
		'VisualLine' { Mode.visual_line }
		'VisualBlock' { Mode.visual_block }
		'HelixNormal' { Mode.helix_normal }
		'HelixSelect' { Mode.helix_select }
		else { return error('unknown Vim mode: ${*name}') }
	}
}
