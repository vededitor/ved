// vtest vflags: -ownership
// SPDX-License-Identifier: Apache-2.0
module gpuikeymap

import sync.arc

fn mock_match(typed &Keystroke, target &Keystroke) bool {
	return (typed.modifiers == target.modifiers && typed.key == target.key)
		|| (target.modifiers == 0 && typed.key_char != '' && typed.key_char == target.key)
}

fn mock_action_equal(a &Action, b &Action) bool {
	return a.type_id == b.type_id && a.name == b.name && a.payload == b.payload
}

fn mock_depth(predicate &ContextPredicate, contexts &[]KeyContext) ?int {
	for i := contexts.len - 1; i >= 0; i-- {
		if contexts[i].name == predicate.expression {
			return i + 1
		}
	}
	return none
}

fn mock_superset(a &ContextPredicate, b &ContextPredicate) bool {
	return a.expression == b.expression || a.expression == 'all'
}

fn mock_adapters() KeymapAdapters {
	return KeymapAdapters{
		should_match:       mock_match
		action_equal:       mock_action_equal
		predicate_depth:    mock_depth
		predicate_superset: mock_superset
	}
}

fn mock_binding(name string, keys string, kind ActionKind, meta ?u32) KeyBinding {
	mut strokes := []Keystroke{}
	for key in keys.split(' ') {
		strokes << Keystroke{ key: key.clone() }
	}
	target := if kind == .unbind { name.clone() } else { '' }
	return KeyBinding{
		action:     Action{ type_id: 1, name: name, kind: kind, unbind_target: target }
		keystrokes: strokes
		meta:       meta
	}
}

fn test_versions_and_borrowed_action_bindings() {
	mut keymap := new_keymap([
		mock_binding('first', 'x', .normal, none),
		mock_binding('second', 'x', .normal, none),
	], mock_adapters())
	assert keymap.version().value == 1
	action := Action{ type_id: 1, name: 'first' }
	matches := keymap.bindings_for_action(&action)
	assert matches.len() == 1
	assert matches.binding(0).action.name == 'first'
	input := [Keystroke{ key: 'x' }]
	all := keymap.all_bindings_for_input(&input)
	assert all.len == 2
	assert all.binding(0).action.name == 'second'
	assert all.binding(1).action.name == 'first'
	// End borrowed matches before mutating the map.
}

fn test_clear_and_add_even_empty_batches_increment_version() {
	mut keymap := new_keymap([]KeyBinding{}, mock_adapters())
	keymap.add_bindings([]KeyBinding{})
	assert keymap.version().value == 2
	keymap.clear()
	assert keymap.version().value == 3
	assert keymap.bindings().len == 0
}

fn test_null_keeps_stronger_sources_and_hides_weaker_sources() {
	keymap := new_keymap([
		mock_binding('default', 'x', .normal, u32(3)),
		mock_binding('user', 'x', .normal, none),
		mock_binding('base-null', 'x', .no_action, u32(2)),
	], mock_adapters())
	input := [Keystroke{ key: 'x' }]
	contexts := []KeyContext{}
	bindings, pending := keymap.bindings_for_input(&input, &contexts)
	assert !pending
	assert bindings.len == 1
	assert bindings.binding(0).action.name == 'user'
}

fn test_unbind_only_removes_the_target_action_and_later_definitions_win() {
	keymap := new_keymap([
		mock_binding('remove', 'x', .normal, none),
		mock_binding('keep', 'x', .normal, none),
		mock_binding('remove', 'x', .unbind, none),
		mock_binding('remove', 'x', .normal, none),
	], mock_adapters())
	input := [Keystroke{ key: 'x' }]
	contexts := []KeyContext{}
	bindings, _ := keymap.bindings_for_input(&input, &contexts)
	assert bindings.len == 2
	assert bindings.binding(0).action.name == 'remove'
	assert bindings.binding(1).action.name == 'keep'
	action := Action{ type_id: 1, name: 'remove' }
	action_bindings := keymap.bindings_for_action(&action)
	assert action_bindings.len() == 1
	assert action_bindings.indices[0].value == 3
}

fn test_context_depth_beats_insertion_order_and_predicates_share_ownership() {
	predicate := arc.new(ContextPredicate{ identity: 7, expression: 'editor' })
	binding := KeyBinding{
		action:            Action{ type_id: 1, name: 'deep' }
		keystrokes:        [Keystroke{ key: 'x' }]
		context_predicate: predicate.clone()
	}
	copied := binding.clone()
	assert predicate.strong_count() == 3
	keymap := new_keymap([
		binding,
		KeyBinding{
			action:            Action{ type_id: 1, name: 'shallow' }
			keystrokes:        [Keystroke{ key: 'x' }]
			context_predicate: arc.new(ContextPredicate{ identity: 8, expression: 'workspace' })
		},
	], mock_adapters())
	contexts := [KeyContext{ name: 'workspace' }, KeyContext{ name: 'editor' }]
	input := [Keystroke{ key: 'x' }]
	bindings, _ := keymap.bindings_for_input(&input, &contexts)
	assert bindings.len == 2
	assert bindings.binding(0).action.name == 'deep'
	assert copied.action.name == 'deep'
}

fn test_pending_sequences_can_be_disabled_and_full_match_precedence_filters_pending() {
	keymap := new_keymap([
		mock_binding('chord', 'x y', .normal, none),
		mock_binding('disabled-chord', 'x y', .no_action, none),
		mock_binding('full', 'x', .normal, none),
	], mock_adapters())
	input := [Keystroke{ key: 'x' }]
	contexts := []KeyContext{}
	bindings, pending := keymap.bindings_for_input(&input, &contexts)
	assert bindings.len == 1
	assert !pending
	assert keymap.possible_next_bindings_for_input(&input, &contexts).len == 0
}

fn test_possible_next_preserves_produced_character_in_typed_prefix() {
	keymap := new_keymap([
		mock_binding('physical', 's x', .normal, none),
		mock_binding('logical', 'ß x', .normal, none),
		mock_binding('logical', 'ß x', .unbind, none),
	], mock_adapters())
	input := [Keystroke{ key: 's', key_char: 'ß' }]
	contexts := []KeyContext{}
	possible := keymap.possible_next_bindings_for_input(&input, &contexts)
	assert possible.len == 1
	assert possible.binding(0).action.name == 'physical'
}

fn test_contextual_null_does_not_hide_a_global_binding_for_action_display() {
	predicate := arc.new(ContextPredicate{ identity: 2, expression: 'editor' })
	keymap := new_keymap([
		mock_binding('save', 'x', .normal, none),
		KeyBinding{
			action:            Action{ name: 'context-null', kind: .no_action }
			keystrokes:        [Keystroke{ key: 'x' }]
			context_predicate: predicate
		},
	], mock_adapters())
	action := Action{ type_id: 1, name: 'save' }
	assert keymap.bindings_for_action(&action).len() == 1
}

fn map_predicate_weak() arc.Weak[ContextPredicate] {
	predicate := arc.new(ContextPredicate{ identity: 19, expression: 'editor' })
	weak := predicate.downgrade()
	keymap := new_keymap([KeyBinding{
		action:            Action{ type_id: 1, name: 'owned'.to_owned() }
		keystrokes:        [Keystroke{ key: 'x'.to_owned() }]
		context_predicate: predicate
	}], mock_adapters())
	assert keymap.bindings().len == 1
	return weak
}

fn test_keymap_drop_releases_last_shared_predicate_owner() {
	weak := map_predicate_weak()
	assert weak.upgrade() == none
}

fn assert_action_input(binding &KeyBinding, expected &arc.Arc[string]) {
	if binding.action_input != none {
		assert *binding.action_input.get() == '{"count":2}'
		assert binding.action_input.get() == expected.get()
	} else {
		assert false, 'returned binding lost its shared action input'
	}
}

fn test_owned_and_borrowed_binding_routes_preserve_shared_action_input() {
	input := arc.new('{"count":2}'.to_owned())
	keymap := new_keymap([KeyBinding{
		action:       Action{ type_id: 8, name: 'repeat'.to_owned() }
		action_input: input.clone()
		keystrokes:   [Keystroke{ key: 'x'.to_owned() }, Keystroke{ key: 'y'.to_owned() }]
	}], mock_adapters())
	action := Action{ type_id: 8, name: 'repeat'.to_owned() }
	borrowed := keymap.bindings_for_action(&action)
	assert borrowed.len() == 1
	assert_action_input(borrowed.binding(0), &input)
	assert input.strong_count() == 2
	complete := [Keystroke{ key: 'x' }, Keystroke{ key: 'y' }]
	prefix := [Keystroke{ key: 'x' }]
	contexts := []KeyContext{}
	all := keymap.all_bindings_for_input(&complete)
	dispatched, pending := keymap.bindings_for_input(&complete, &contexts)
	next := keymap.possible_next_bindings_for_input(&prefix, &contexts)
	assert !pending
	assert all.len == 1 && dispatched.len == 1 && next.len == 1
	assert_action_input(all.binding(0), &input)
	assert_action_input(dispatched.binding(0), &input)
	assert_action_input(next.binding(0), &input)
	assert input.strong_count() == 5
}

fn test_disabled_context_queries_borrow_predicate_owners() {
	predicate := arc.new(ContextPredicate{ identity: 21, expression: 'editor'.to_owned() })
	keymap := new_keymap([
		KeyBinding{
			action:            Action{ type_id: 1, name: 'save'.to_owned() }
			keystrokes:        [Keystroke{ key: 'x'.to_owned() }]
			context_predicate: predicate.clone()
		},
		KeyBinding{
			action:            Action{ name: 'null'.to_owned(), kind: .no_action }
			keystrokes:        [Keystroke{ key: 'x'.to_owned() }]
			context_predicate: predicate.clone()
		},
	], mock_adapters())
	action := Action{ type_id: 1, name: 'save' }
	strokes := [Keystroke{ key: 'x' }]
	contexts := [KeyContext{ name: 'editor' }]
	for _ in 0 .. 3 {
		assert keymap.bindings_for_action(&action).len() == 0
		bindings, pending := keymap.bindings_for_input(&strokes, &contexts)
		assert bindings.len == 0 && !pending
		assert predicate.strong_count() == 3
	}
}

fn contextual_binding(name string, context string, kind ActionKind) KeyBinding {
	return KeyBinding{
		action:            Action{ type_id: 1, name: name.clone(), kind: kind, unbind_target: name }
		keystrokes:        [Keystroke{ key: 'x' }]
		context_predicate: arc.new(ContextPredicate{ expression: context })
	}
}

fn test_action_display_checks_target_payload_and_superset_context() {
	action := Action{ type_id: 1, name: 'save' }
	narrow := new_keymap([
		contextual_binding('save', 'all', .normal),
		contextual_binding('save', 'editor', .unbind),
		contextual_binding('other', 'all', .unbind),
		KeyBinding{
			action:     Action{ type_id: 1, name: 'save', payload: 'other payload' }
			keystrokes: [Keystroke{ key: 'x' }]
		},
		KeyBinding{ action: Action{ type_id: 2, name: 'save' }, keystrokes: [Keystroke{ key: 'x' }] },
	], mock_adapters())
	assert narrow.bindings_for_action(&action).len() == 1
	assert narrow.bindings_for_action(&action).indices[0].value == 0
	broad := new_keymap([
		contextual_binding('save', 'editor', .normal),
		contextual_binding('save', 'all', .unbind),
	], mock_adapters())
	assert broad.bindings_for_action(&action).len() == 0
	global := new_keymap([
		contextual_binding('save', 'editor', .normal),
		mock_binding('save', 'x', .unbind, none),
	], mock_adapters())
	assert global.bindings_for_action(&action).len() == 0
}

fn test_null_priorities_use_minimum_seen_metadata_and_keep_prior_dispatches() {
	keymap := new_keymap([
		mock_binding('weak', 'x', .normal, u32(2)),
		mock_binding('strong', 'x', .normal, none),
		mock_binding('first-null', 'x', .no_action, u32(1)),
		mock_binding('second-null', 'x', .no_action, u32(3)),
		mock_binding('already-dispatched', 'x', .normal, u32(9)),
	], mock_adapters())
	input := [Keystroke{ key: 'x' }]
	contexts := []KeyContext{}
	bindings, pending := keymap.bindings_for_input(&input, &contexts)
	assert !pending
	assert bindings.len == 2
	assert bindings.binding(0).action.name == 'already-dispatched'
	assert bindings.binding(1).action.name == 'strong'
	// Context-free inspection includes disabled entries and ignores source priority.
	assert keymap.all_bindings_for_input(&input).len == 5
}

fn test_pending_cancellation_is_structural_and_later_chords_can_reenable() {
	mut keymap := new_keymap([
		mock_binding('old', 'x y', .normal, none),
		mock_binding('old', 'x y', .unbind, none),
	], mock_adapters())
	input := [Keystroke{ key: 'x' }]
	contexts := []KeyContext{}
	_, disabled := keymap.bindings_for_input(&input, &contexts)
	assert !disabled
	keymap.add_bindings([
		mock_binding('new', 'x y', .normal, none),
		mock_binding('other', 'x z', .normal, none),
		mock_binding('null', 'x y', .no_action, none),
	])
	bindings, pending := keymap.bindings_for_input(&input, &contexts)
	assert bindings.len == 0 && pending
	possible := keymap.possible_next_bindings_for_input(&input, &contexts)
	assert possible.len == 1 && possible.binding(0).action.name == 'other'
	unknown := [Keystroke{ key: 'unmatched' }]
	missing, missing_pending := keymap.bindings_for_input(&unknown, &contexts)
	assert missing.len == 0 && !missing_pending
	assert keymap.possible_next_bindings_for_input(&unknown, &contexts).len == 0
}

fn test_add_transfers_last_native_owners_and_clear_releases_them() {
	predicate := arc.new(ContextPredicate{ expression: 'editor'.to_owned() })
	predicate_weak := predicate.downgrade()
	input := arc.new('native input'.to_owned())
	input_weak := input.downgrade()
	mut keymap := new_keymap([]KeyBinding{}, mock_adapters())
	keymap.add_bindings([KeyBinding{
		action:            Action{ type_id: 1, name: 'save'.to_owned() }
		action_input:      input
		keystrokes:        [Keystroke{ key: 'x'.to_owned() }]
		context_predicate: predicate
	}])
	assert keymap.bindings().len == 1
	keymap.clear()
	assert predicate_weak.upgrade() == none
	assert input_weak.upgrade() == none
}

fn scoped_cloned_owners() (arc.Weak[ContextPredicate], arc.Weak[string]) {
	predicate := arc.new(ContextPredicate{ expression: 'editor'.to_owned() })
	predicate_weak := predicate.downgrade()
	input := arc.new('native input'.to_owned())
	input_weak := input.downgrade()
	mut keymap := new_keymap([KeyBinding{
		action:            Action{ type_id: 1, name: 'save'.to_owned() }
		action_input:      input
		keystrokes:        [Keystroke{ key: 'x'.to_owned() }]
		context_predicate: predicate
	}], mock_adapters())
	keys := [Keystroke{ key: 'x' }]
	cloned := keymap.all_bindings_for_input(&keys)
	keymap.clear()
	assert cloned.len == 1
	assert_single_shared_owners(cloned.binding(0))
	return predicate_weak, input_weak
}

fn assert_single_shared_owners(binding &KeyBinding) {
	if binding.context_predicate != none {
		assert binding.context_predicate.strong_count() == 1
	} else {
		assert false, 'returned binding lost its predicate'
	}
	if binding.action_input != none {
		assert binding.action_input.strong_count() == 1
	} else {
		assert false, 'returned binding lost its action input'
	}
}

fn test_owned_query_results_keep_native_owners_until_the_last_clone_drops() {
	predicate_weak, input_weak := scoped_cloned_owners()
	assert predicate_weak.upgrade() == none
	assert input_weak.upgrade() == none
}
