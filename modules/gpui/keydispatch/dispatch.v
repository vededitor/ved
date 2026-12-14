// SPDX-License-Identifier: Apache-2.0
module keydispatch

pub fn (tree &DispatchTree) available_actions(target DispatchNodeId) []Action {
	mut actions := []Action{}
	for id in tree.dispatch_path(target) {
		for listener in tree.nodes[int(id)].action_listeners {
			mut index := 0
			for index < actions.len && actions[index].action_type < listener.action_type { index++ }
			if index < actions.len && actions[index].action_type == listener.action_type {
				continue
			}
			// Intentionally silence these errors without logging.
			// If an action cannot be built by default, it's not available.
			request := ServiceRequest{ operation: .build_action, action_type: listener.action_type }
			response := tree.services.call(&request) or { continue }
			if action := response.action { actions.insert(index, action.clone()) }
		}
	}
	return actions
}

pub fn (tree &DispatchTree) is_action_available(action &Action, target DispatchNodeId) bool {
	for id in tree.dispatch_path(target) {
		for listener in tree.nodes[int(id)].action_listeners {
			if listener.action_type == action.action_type { return true }
		}
	}
	return false
}

// Returns key bindings that invoke an action on the currently focused element.
// Returned order is registration order; the last binding has display precedence.
// Only highest-precedence matches are included, excluding shadowed bindings.
pub fn (tree &DispatchTree) bindings_for_action(action &Action, contexts &[]KeyContext) []KeyBinding {
	request := ServiceRequest{ operation: .bindings_for_action, action: action.clone() }
	response := tree.services.call(&request) or { panic(err) }
	mut bindings := []KeyBinding{}
	for binding in response.bindings {
		if tree.binding_matches_predicate_and_not_shadowed(&binding, contexts) {
			bindings << binding.clone()
		}
	}
	return bindings
}

// The last bindings_for_action result, without collecting all matching bindings.
pub fn (tree &DispatchTree) highest_precedence_binding_for_action(action &Action, contexts &[]KeyContext) ?KeyBinding {
	request := ServiceRequest{ operation: .bindings_for_action, action: action.clone() }
	response := tree.services.call(&request) or { panic(err) }
	for index := response.bindings.len - 1; index >= 0; index-- {
		binding := &response.bindings[index]
		if tree.binding_matches_predicate_and_not_shadowed(binding, contexts) {
			return binding.clone()
		}
	}
	return none
}

fn (tree &DispatchTree) binding_matches_predicate_and_not_shadowed(binding &KeyBinding, contexts &[]KeyContext) bool {
	request := ServiceRequest{ operation: .bindings_for_input, input: binding.keystrokes.clone(), context_stack: contexts.clone() }
	response := tree.services.call(&request) or { panic(err) }
	if response.bindings.len > 0 { return response.bindings[0].action.partial_eq(&binding.action) }
	return false
}

pub struct InputBindings {
pub:
	bindings      []KeyBinding
	partial       bool
	context_stack []KeyContext
}

pub fn (tree &DispatchTree) bindings_for_input(input &[]Keystroke, path &[]DispatchNodeId) InputBindings {
	mut contexts := []KeyContext{}
	for id in *path { if context := tree.nodes[int(id)].context { contexts << context.clone() } }
	request := ServiceRequest{ operation: .bindings_for_input, input: input.clone(), context_stack: contexts.clone() }
	response := tree.services.call(&request) or { panic(err) }
	return InputBindings{ bindings: response.bindings.clone(), partial: response.partial, context_stack: contexts }
}

// Find the bindings that can follow the current input sequence.
pub fn (tree &DispatchTree) possible_next_bindings_for_input(input &[]Keystroke, contexts &[]KeyContext) []KeyBinding {
	request := ServiceRequest{ operation: .possible_next_bindings, input: input.clone(), context_stack: contexts.clone() }
	response := tree.services.call(&request) or { panic(err) }
	return response.bindings.clone()
}

// Processes a keystroke. input consumes the pending array from the previous
// call. Returned bindings execute before the current key; pending is retained;
// to_replay contains previously pending keys that ceased matching, in order.
pub fn (tree &DispatchTree) dispatch_key(input []Keystroke, keystroke Keystroke, path &[]DispatchNodeId) DispatchResult {
	mut sequence := input
	sequence << keystroke.clone()
	found := tree.bindings_for_input(&sequence, path)
	if found.partial {
		return DispatchResult{ pending: sequence, pending_has_binding: found.bindings.len > 0, context_stack: found.context_stack.clone() }
	}
	if found.bindings.len > 0 {
		return DispatchResult{ bindings: found.bindings.clone(), context_stack: found.context_stack.clone() }
	}
	if sequence.len == 1 { return DispatchResult{ context_stack: found.context_stack.clone() } }
	sequence.delete_last()
	mut prefix := tree.replay_prefix(sequence, path)
	mut result := tree.dispatch_key(prefix.suffix, keystroke, path)
	prefix.replay << result.to_replay
	result.to_replay = prefix.replay
	return result
}

// A timeout converts any previously pending input to replay events.
pub fn (tree &DispatchTree) flush_dispatch(input []Keystroke, path &[]DispatchNodeId) []Replay {
	mut prefix := tree.replay_prefix(input, path)
	if prefix.suffix.len > 0 { prefix.replay << tree.flush_dispatch(prefix.suffix, path) }
	return prefix.replay
}

struct ReplayPrefix {
mut:
	suffix []Keystroke
	replay []Replay
}

// Converts the longest prefix of input to a replay event and returns the rest.
fn (tree &DispatchTree) replay_prefix(input []Keystroke, path &[]DispatchNodeId) ReplayPrefix {
	mut sequence := input
	mut replay := []Replay{}
	for last := sequence.len - 1; last >= 0; last-- {
		prefix := sequence[..last + 1].clone()
		found := tree.bindings_for_input(&prefix, path)
		if found.bindings.len > 0 {
			for _ in 0 .. last { sequence.delete(0) }
			key := sequence.pop_left()
			replay << Replay{ keystroke: key, bindings: found.bindings.clone() }
			break
		}
	}
	if replay.len == 0 { replay << Replay{ keystroke: sequence.pop_left() } }
	return ReplayPrefix{ suffix: sequence, replay: replay }
}
