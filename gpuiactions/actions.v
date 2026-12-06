// SPDX-License-Identifier: GPL-3.0-or-later
module gpuiactions

import json2
import sync.arc
import strconv

// Box<dyn Action> is an owned interface. Reads borrow; clones are explicit.
pub interface Action {
	boxed_clone() Action
	partial_eq(other &Action) bool
	name() string
	type_key() string
}
// Boxed action owner. Views retain the same allocation without invoking Clone.
pub struct ActionHandle {
    owner arc.Arc[Action]
}
pub struct AnyActionView {
    owner arc.Arc[Action]
}
pub fn own_action(action Action) ActionHandle { return ActionHandle{owner: arc.new(action)} }
pub fn (handle &ActionHandle) boxed_clone() ActionHandle { return own_action(handle.owner.get().boxed_clone()) }
pub fn (handle &ActionHandle) partial_eq(other &ActionHandle) bool { return handle.owner.get().partial_eq(other.owner.get()) }
pub fn (handle &ActionHandle) name() string { return handle.owner.get().name() }
pub fn (handle &ActionHandle) type_key() string { return handle.owner.get().type_key() }
pub fn (handle &'a ActionHandle) borrow['a]() &'a Action { return handle.owner.get() }
pub fn (view &'a AnyActionView) get['a]() &'a Action { return view.owner.get() }
pub fn action_boxed_clone(action &ActionHandle) ActionHandle { return action.boxed_clone() }
pub fn action_partial_eq(action &ActionHandle, other &ActionHandle) bool { return action.partial_eq(other) }
pub fn action_name(action &ActionHandle) string { return action.name() }
pub fn action_debug(action &ActionHandle) string {
    name := action.name()
    quoted := debug_quote(&name)
    return 'dyn Action { name: ${quoted} }'
}
pub fn as_any(action &ActionHandle) AnyActionView { return AnyActionView{owner: action.owner.clone()} }

pub struct NoAction implements Owned, IClone {}
pub fn (action &NoAction) boxed_clone() Action { return NoAction{} }
pub fn (action &NoAction) partial_eq(other &Action) bool { return other is NoAction }
pub fn (action &NoAction) name() string { return 'zed::NoAction' }
pub fn (action &NoAction) type_key() string { return 'gpuiactions.NoAction' }

pub struct Unbind {
pub:
	action_name arc.Arc[string]
}
pub fn new_unbind(name string) Unbind { return Unbind{action_name: arc.new(name)} }
pub fn (action &Unbind) boxed_clone() Action { return Unbind{action_name: action.action_name.clone()} }
pub fn (action &Unbind) partial_eq(other &Action) bool {
	if other is Unbind { return *action.action_name.get() == *other.action_name.get() }
	return false
}
pub fn (action &Unbind) name() string { return 'zed::Unbind' }
pub fn (action &Unbind) type_key() string { return 'gpuiactions.Unbind' }
pub fn is_no_action(action &ActionHandle) bool { return action.borrow() is NoAction }
pub fn is_unbind(action &ActionHandle) bool { return action.borrow() is Unbind }

// Typed unit actions replace declarations emitted by actions!(...).
pub struct UnitAction implements IClone {
pub:
	qualified_name string
	concrete_type string
}
pub fn (action &UnitAction) boxed_clone() Action { return action.clone() }
pub fn (action &UnitAction) partial_eq(other &Action) bool {
	if other is UnitAction { return action.concrete_type == other.concrete_type }
	return false
}
pub fn (action &UnitAction) name() string { return action.qualified_name.clone() }
pub fn (action &UnitAction) type_key() string { return action.concrete_type.clone() }
pub fn build_no_action(value json2.Any) !Action { _ = value; return NoAction{} }
pub fn build_unbind(value json2.Any) !Action {
	if value is string { return new_unbind(value.clone()) }
	return error('invalid type: expected a string for zed::Unbind')
}
fn no_action_schema(mut generator SchemaGenerator) ?string {
	_ = generator
	return none
}
fn unbind_schema(mut generator SchemaGenerator) ?string { _ = generator; return '{"type":"string"}' }
fn no_action_metadata() MacroActionData {
	return MacroActionData{
		name: 'zed::NoAction'
		type_id: 'gpuiactions.NoAction'
		builder: build_no_action
		schema: no_action_schema
		doc: 'Action with special handling which unbinds the keybinding this is associated with, if it is the highest precedence match.'
	}
}
fn unbind_metadata() MacroActionData {
	return MacroActionData{
		name: 'zed::Unbind'
		type_id: 'gpuiactions.Unbind'
		builder: build_unbind
		schema: unbind_schema
		doc: 'Action with special handling which unbinds later bindings for the same keystrokes when they dispatch the named action, regardless of that action\'s context.'
	}
}
pub fn builtin_action_builders() []MacroActionBuilder {
	return [MacroActionBuilder{factory: no_action_metadata}, MacroActionBuilder{factory: unbind_metadata}]
}

// Rust Debug quoting uses short escapes for these characters and brace-style
// Unicode escapes for other non-printable scalar values.
fn debug_quote(text &string) string {
	mut out := '"'
	for scalar in text.runes() {
		out += match scalar {
			0 { r'\0' }
			9 { r'\t' }
			10 { r'\n' }
			13 { r'\r' }
			34 { r'\"' }
			92 { r'\\' }
			else {
				if strconv.is_print(scalar) { scalar.str() } else { '\\u{${u32(scalar).hex()}}' }
			}
		}
	}
	return out + '"'
}
