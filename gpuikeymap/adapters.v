// SPDX-License-Identifier: Apache-2.0
// Modified translation of Zed GPUI keymap.rs; external leaf contracts.
module gpuikeymap

import sync.arc
import strings

pub enum ActionKind {
	normal
	no_action
	unbind
}

// Native action payload equality is supplied through KeymapAdapters.
pub struct Action {
pub:
	type_id       u64
	name          string
	payload       string
	kind          ActionKind
	unbind_target string
}

pub fn (action &Action) clone() Action {
	return Action{
		type_id:       action.type_id
		name:          action.name.clone()
		payload:       action.payload.clone()
		kind:          action.kind
		unbind_target: action.unbind_target.clone()
	}
}

// The keyboard adapter supplies canonical typed/target representations.
// should_match decides physical, logical and produced-character equivalence.
pub struct Keystroke {
pub:
	key       string
	key_char  string
	modifiers u32
	native_id u64
}

pub fn (stroke &Keystroke) clone() Keystroke {
	return Keystroke{
		key:       stroke.key.clone()
		key_char:  stroke.key_char.clone()
		modifiers: stroke.modifiers
		native_id: stroke.native_id
	}
}

pub struct KeyContext {
pub:
	name    string
	payload string
}

pub struct ContextPredicate {
pub:
	identity   u64
	expression string
}

// Rust Rc predicates remain shared owners. Arc strengthens only counter safety.
pub struct KeyBinding {
pub:
	action            Action
	action_input      ?arc.Arc[string]
	keystrokes        []Keystroke
	context_predicate ?arc.Arc[ContextPredicate]
	meta              ?u32
}

pub fn (binding &KeyBinding) clone() KeyBinding {
	mut strokes := []Keystroke{cap: binding.keystrokes.len}
	for i in 0 .. binding.keystrokes.len {
		strokes << binding.keystrokes[i].clone()
	}
	mut predicate := ?arc.Arc[ContextPredicate](none)
	if binding.context_predicate != none {
		predicate = binding.context_predicate.clone()
	}
	mut input := ?arc.Arc[string](none)
	if binding.action_input != none {
		input = binding.action_input.clone()
	}
	return KeyBinding{
		action:            binding.action.clone()
		action_input:      input
		keystrokes:        strokes
		context_predicate: predicate
		meta:              binding.meta
	}
}

// Typed placeholders for services outside keymap.rs. Unconnected services fail
// explicitly; they cannot silently report a successful native key match.
pub struct KeymapAdapters {
pub:
	should_match       fn (&Keystroke, &Keystroke) bool               = unavailable_keystroke
	action_equal       fn (&Action, &Action) bool                     = unavailable_action_equality
	predicate_depth    fn (&ContextPredicate, &[]KeyContext) ?int     = unavailable_predicate_depth
	predicate_superset fn (&ContextPredicate, &ContextPredicate) bool = unavailable_predicate_superset
}

fn unavailable_keystroke(_ &Keystroke, _ &Keystroke) bool {
	panic('GPUI Keystroke.should_match adapter is not connected')
}

fn unavailable_action_equality(_ &Action, _ &Action) bool {
	panic('GPUI Action.partial_eq adapter is not connected')
}

fn unavailable_predicate_depth(_ &ContextPredicate, _ &[]KeyContext) ?int {
	panic('GPUI context predicate depth adapter is not connected')
}

fn unavailable_predicate_superset(_ &ContextPredicate, _ &ContextPredicate) bool {
	panic('GPUI context predicate superset adapter is not connected')
}

fn borrow_input(input &[]Keystroke) []&Keystroke {
	mut result := []&Keystroke{cap: input.len}
	for stroke in input {
		result << stroke
	}
	return result
}

fn match_keystrokes(binding &KeyBinding, input &[]&Keystroke, adapters &KeymapAdapters) ?bool {
	if binding.keystrokes.len < input.len {
		return none
	}
	for i in 0 .. input.len {
		if !adapters.should_match(input[i], &binding.keystrokes[i]) {
			return none
		}
	}
	return binding.keystrokes.len > input.len
}

// Collision-free structural HashSet key, including all canonical key fields.
fn sequence_key(strokes &[]Keystroke) string {
	mut builder := strings.new_builder(strokes.len * 24)
	for stroke in strokes {
		builder.write_string(stroke.key.len.str())
		builder.write_u8(58)
		builder.write_string(stroke.key)
		builder.write_string(stroke.key_char.len.str())
		builder.write_u8(58)
		builder.write_string(stroke.key_char)
		builder.write_u8(58)
		builder.write_string(stroke.modifiers.str())
		builder.write_u8(58)
		builder.write_string(stroke.native_id.str())
		builder.write_u8(59)
	}
	return builder.str()
}
