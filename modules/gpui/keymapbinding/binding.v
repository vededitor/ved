// SPDX-License-Identifier: Apache-2.0
module keymapbinding

import sync.arc
import modules.gpui.gpuiactions
import modules.gpui.platformkeystroke as keys
import modules.gpui.keymapcontext

// A unique identifier for metadata associated with a key binding. Used
// as an index or key into a caller-defined store, e.g. the binding source.
pub type KeyBindingMetaIndex = u32

// A keybinding and its associated metadata, from the keymap.
// The action is uniquely cloned, the context predicate and JSON input
// retain shared allocation ownership.
pub struct KeyBinding {
 action gpuiactions.ActionHandle
 keystrokes []keys.KeybindingKeystroke
 context_predicate ?arc.Arc[keymapcontext.Predicate]
 // The JSON input string used when building the keybinding, if any.
 action_input ?arc.Arc[string]
mut:
 meta ?KeyBindingMetaIndex
}

pub fn (binding &KeyBinding) clone() KeyBinding {
 mut strokes := []keys.KeybindingKeystroke{}
 for i in 0 .. binding.keystrokes.len { strokes << binding.keystrokes[i].clone() }
 return KeyBinding{
  action:binding.action.boxed_clone()
  keystrokes:strokes
  context_predicate:binding.context_predicate.clone()
  action_input:binding.action_input.clone()
  meta:binding.meta
 }
}

// Load a keybinding from the given raw data, resolving secondary modifiers
// on the host OS and optionally mapping keyboard equivalents.
pub fn load(keystrokes &string,action gpuiactions.ActionHandle,predicate ?arc.Arc[keymapcontext.Predicate],use_key_equivalents bool,action_input ?arc.Arc[string],mapper &keys.PlatformKeyboardMapper,os keys.OperatingSystem) !KeyBinding {
 mut strokes := []keys.KeybindingKeystroke{}
 for source in keystrokes.fields() {
  stroke := keys.parse_with_os(&source,os)!
  strokes << keys.new_with_mapper(stroke,use_key_equivalents,mapper)
 }
 return KeyBinding{action:action,keystrokes:strokes,context_predicate:predicate,action_input:action_input}
}

// Constructs a static keybinding with explicit modifiers. Panics on parse
// error. Use load for dynamic input or to resolve secondary using the OS.
pub fn new(keystrokes &string,action gpuiactions.Action,context_expression ?string) KeyBinding {
 mut predicate := ?arc.Arc[keymapcontext.Predicate](none)
 if expression := context_expression {
  predicate = arc.new(keymapcontext.parse_predicate(&expression) or { panic(err) })
 }
 mut strokes := []keys.KeybindingKeystroke{}
 for source in keystrokes.fields() {
  strokes << keys.from_keystroke(keys.parse(&source) or { panic(err) })
 }
 return KeyBinding{action:gpuiactions.own_action(action),keystrokes:strokes,context_predicate:predicate}
}
// Set the metadata for this binding.
pub fn (binding KeyBinding) with_meta(meta KeyBindingMetaIndex) KeyBinding {
 mut result := binding
 result.meta = meta
 return result
}
pub fn (mut binding KeyBinding) set_meta(meta KeyBindingMetaIndex) { binding.meta = meta }

// Check if the given keystrokes match this binding. None means no match;
// false means exact match; true means a matching prefix.
pub fn (binding &KeyBinding) match_keystrokes(typed &[]keys.Keystroke) ?bool {
 if binding.keystrokes.len < typed.len { return none }
 for i in 0 .. typed.len {
  if !typed[i].should_match(&binding.keystrokes[i]) { return none }
 }
 return binding.keystrokes.len > typed.len
}
// Get the keystrokes associated with this binding.
pub fn (binding &'a KeyBinding) keystrokes['a]() &'a []keys.KeybindingKeystroke { return &binding.keystrokes }
// Get the action associated with this binding.
pub fn (binding &'a KeyBinding) action['a]() &'a gpuiactions.Action { return binding.action.borrow() }
// Get the predicate used to match this binding.
pub fn (binding &KeyBinding) predicate() ?arc.Arc[keymapcontext.Predicate] { return binding.context_predicate.clone() }
// Get the metadata for this binding.
pub fn (binding &KeyBinding) meta() ?KeyBindingMetaIndex { return binding.meta }
// Get the action input associated with the action for this binding.
pub fn (binding &KeyBinding) action_input() ?arc.Arc[string] { return binding.action_input.clone() }
pub fn (binding &KeyBinding) debug() string {
 return 'KeyBinding { keystrokes: ${binding.keystrokes}, action: ${binding.action.name()} }'
}
