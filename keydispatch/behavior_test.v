// vtest vflags: -ownership
module keydispatch

fn fixture_key(text string) Keystroke { return Keystroke{ key: text } }

fn fixture_binding(keys []string, id u64, predicate string) KeyBinding {
	mut sequence := []Keystroke{}
	for k in keys { sequence << fixture_key(k.clone()) }
	return KeyBinding{ keystrokes: sequence, action: Action{ action_type: ActionType(id) }, predicate: predicate }
}

fn fixture_services() Services {
	return new_services('', fn (_ &string, request &ServiceRequest) !ServiceReply {
		if request.operation == .build_action {
			if request.action_type == 99 { return error('requires parameters') }
			return ServiceReply{ action: Action{ action_type: request.action_type } }
		}
		all := [fixture_binding(['ctrl-b'], 1, 'Editor'),
			fixture_binding(['ctrl-b', 'h'], 2, 'Editor'),
			fixture_binding(['ctrl-x', 'k'], 3, 'Editor'), fixture_binding(['x'], 4, 'Editor'),
			fixture_binding(['j', 'k'], 5, 'Editor'), fixture_binding(['x'], 6, 'Pane')]
		mut result := []KeyBinding{}
		mut partial := false
		for b in all {
			if request.operation == .bindings_for_action {
				if b.action.partial_eq(&request.action) { result << b.clone() }
				continue
			}
			mut active := false
			for context in request.context_stack {
				if context.name == b.predicate { active = true }
			}
			if !active || request.input.len > b.keystrokes.len { continue }
			mut prefix := true
			for i, k in request.input { if k.key != b.keystrokes[i].key { prefix = false } }
			if !prefix { continue }
			if request.input.len == b.keystrokes.len {
				result << b.clone()
			} else {
				partial = true
				if request.operation == .possible_next_bindings { result << b.clone() }
			}
		}
		// Fixtures model the external keymap's deepest-context precedence.
		if result.len > 1 && request.operation != .bindings_for_action {
			for context_index := request.context_stack.len - 1; context_index >= 0; context_index-- {
				mut winners := []KeyBinding{}
				for b in result {
					if b.predicate == request.context_stack[context_index].name {
						winners << b.clone()
					}
				}
				if winners.len > 0 { return ServiceReply{ bindings: winners, partial: partial } }
			}
		}
		return ServiceReply{ bindings: result, partial: partial }
	})
}

fn noop_listener() Listener {
	return new_listener('retained', fn (state &string, event &Event, _ DispatchPhase, mut runtime Runtime) {
		runtime.events << '${*state}:${event.text}'
	})
}

fn test_tree_stacks_paths_and_reuse() {
	mut source := new_tree(fixture_services())
	root := source.push_node()
	source.set_view_id(EntityId(10))
	source.set_focus_id(FocusId(1))
	source.set_key_context(KeyContext{ name: 'Pane' })
	child := source.push_node()
	source.set_view_id(EntityId(20))
	source.set_focus_id(FocusId(2))
	source.set_key_context(KeyContext{ name: 'Editor' })
	source.on_key_event(noop_listener())
	source.on_modifiers_changed(noop_listener())
	source.on_action(ActionType(1), noop_listener())
	assert source.dispatch_path(child) == [root, child]
	assert source.focus_path(FocusId(2)) == [FocusId(1), FocusId(2)]
	assert source.view_path_reversed(EntityId(20)) == [EntityId(20), EntityId(10)]
	assert source.focus_contains(FocusId(1), FocusId(2))
	assert !source.focus_contains(FocusId(2), FocusId(1))
	source.pop_node()
	source.pop_node()
	source.set_active_node(child)
	assert source.context_stack.len == 2
	source.pop_node()
	source.pop_node()
	mut next := new_tree(fixture_services())
	next.push_node()
	subtree := next.reuse_subtree(0, 2, mut source, FocusId(2))
	assert subtree.contains_focus()
	assert subtree.refresh_node_id(child) == DispatchNodeId(2)
	assert next.node(DispatchNodeId(2)).key_listeners.len == 1
	assert source.node(child).key_listeners.len == 0
	assert source.node(child).action_listeners.len == 0
	assert next.active_node_id() or { DispatchNodeId(-1) } == DispatchNodeId(0)
	mut runtime := Runtime{}
	event := Event{ text: 'hello' }
	next.node(DispatchNodeId(2)).key_listeners[0].invoke(&event, .bubble, mut runtime)
	assert runtime.events == ['retained:hello']
	next.truncate(1)
	assert next.focusable_node_id(FocusId(2)) == none
	next.clear()
	assert next.len() == 0
}

fn test_pending_matching_replay_and_timeout() {
	mut tree := new_tree(fixture_services())
	id := tree.push_node()
	tree.set_key_context(KeyContext{ name: 'Editor' })
	path := tree.dispatch_path(id)
	first := tree.dispatch_key([]Keystroke{}, fixture_key('ctrl-b'), &path)
	assert first.pending.len == 1 && first.pending_has_binding
	completed := tree.dispatch_key(first.pending, fixture_key('h'), &path)
	assert completed.bindings[0].action.action_type == 2
	assert completed.pending.len == 0
	pending := tree.dispatch_key([]Keystroke{}, fixture_key('ctrl-b'), &path)
	mismatch := tree.dispatch_key(pending.pending, fixture_key('x'), &path)
	assert mismatch.to_replay.len == 1
	assert mismatch.to_replay[0].bindings[0].action.action_type == 1
	assert mismatch.bindings[0].action.action_type == 4
	j := tree.dispatch_key([]Keystroke{}, fixture_key('j'), &path)
	assert !j.pending_has_binding
	timeout := tree.flush_dispatch(j.pending, &path)
	assert timeout.len == 1 && timeout[0].keystroke.key == 'j' && timeout[0].bindings.len == 0
	short := tree.dispatch_key([]Keystroke{}, fixture_key('ctrl-b'), &path)
	flush := tree.flush_dispatch(short.pending, &path)
	assert flush[0].bindings[0].action.action_type == 1
}

fn test_available_actions_precedence_and_continuations() {
	mut tree := new_tree(fixture_services())
	tree.push_node()
	tree.set_key_context(KeyContext{ name: 'Pane' })
	tree.on_action(ActionType(4), noop_listener())
	tree.on_action(ActionType(99), noop_listener())
	child := tree.push_node()
	tree.set_key_context(KeyContext{ name: 'Editor' })
	tree.on_action(ActionType(1), noop_listener())
	tree.on_action(ActionType(4), noop_listener())
	actions := tree.available_actions(child)
	assert actions.len == 2 && actions[0].action_type == 1 && actions[1].action_type == 4
	action := Action{ action_type: ActionType(4) }
	assert tree.is_action_available(&action, child)
	contexts := [KeyContext{ name: 'Pane' }, KeyContext{ name: 'Editor' }]
	visible := tree.bindings_for_action(&action, &contexts)
	assert visible.len == 1
	shadowed := Action{ action_type: ActionType(6) }
	assert tree.bindings_for_action(&shadowed, &contexts).len == 0
	assert tree.highest_precedence_binding_for_action(&action, &contexts) or { panic('missing binding') } == visible[0]
	input := [fixture_key('ctrl-b')]
	assert tree.possible_next_bindings_for_input(&input, &contexts).len == 2
}

fn test_shared_callback_owner_survives_source_scope() {
	listener := new_listener('shared', fn (state &string, event &Event, _ DispatchPhase, mut runtime Runtime) {
		runtime.events << '${*state}:${event.text}'
	})
	other := listener.clone()
	assert listener.callback.strong_count() == 2
	mut runtime := Runtime{}
	event := Event{ text: 'ok' }
	other.invoke(&event, .capture, mut runtime)
	assert runtime.events == ['shared:ok']
}

fn temporary_tree(services Services, listener Listener) {
	mut tree := new_tree(services)
	tree.push_node()
	tree.on_key_event(listener)
	assert tree.len() == 1
}

fn test_tree_drop_releases_shared_service() {
	services := fixture_services()
	assert services.native.strong_count() == 1
	listener := noop_listener()
	temporary_tree(services.clone(), listener.clone())
	assert services.native.strong_count() == 1
	assert listener.callback.strong_count() == 1
}
