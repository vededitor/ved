// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

// Rust L11338: native action types become stable adapter tags. The retained
// listener still owns its editor identity, policy and captured arguments.
pub fn register_action(editor_id u64, binding ActionBinding, mut cx ElementContext) {
	mut owned := binding
	owned.editor_id = editor_id
	register_action_erased(owned, mut cx)
}

// Rust L11353: source action listeners run only in the bubbling phase.
pub fn register_action_erased(binding ActionBinding, mut cx ElementContext) {
	mut owned := binding
	owned.id = cx.allocate_id()
	cx.emit(HostEffect{
		id:        owned.id
		kind:      'window.on_action'
		editor_id: owned.editor_id
		action:    owned.action_type.clone()
		text:      owned.handler.clone()
	})
	cx.editor.bindings << owned
}

fn (state &EditorState) action_binding(id u64) ?ActionBinding {
	for binding in state.bindings { if binding.id == id { return binding.clone() } }
	return none
}

pub fn (e &EditorElement) dispatch_action(event ActionEvent, mut cx ElementContext) {
	if event.phase != .bubble || !cx.editor.alive || cx.editor.id != e.editor_id { return }
	binding := cx.editor.action_binding(event.registration_id) or { return }
	if binding.policy == .handle_input && event.text.len == 0 { return }
	mut values := []f64{}
	mut data := event.data.clone()
	if binding.policy == .scroll {
		values << binding.scroll_amount
		data['unit'] = binding.scroll_unit.clone()
	}
	if binding.policy == .rewrap { data['options'] = 'default' }
	request_id := cx.emit(HostEffect{
		kind:      'editor.invoke_action'
		editor_id: binding.editor_id
		action:    binding.handler.clone()
		text:      event.text.clone()
		data:      data
		values:    values
	})
	if binding.policy in [.log_error, .detach_log_error, .optional_notify, .optional_log] {
		cx.editor.pending_actions[request_id] = ActionContinuation{ binding: binding.clone() }
	}
}

fn (state &EditorState) action_continuation(id u64) ?ActionContinuation {
	if pending := state.pending_actions[id] { return pending.clone() }
	return none
}

// The external Editor method supplies its actual optional-task/result value.
// A native host must deliver synchronous action results before propagation
// advances to another listener in the same event dispatch.
pub fn (e &EditorElement) complete_action(request_id u64, reply ActionReply, mut cx ElementContext) {
	pending := cx.editor.action_continuation(request_id) or { return }
	cx.editor.pending_actions.delete(request_id)
	if pending.binding.editor_id != e.editor_id || !cx.editor.alive { return }
	policy := pending.binding.policy
	if policy in [.optional_notify, .optional_log] && !reply.has_task {
		cx.emit(HostEffect{ kind: 'event.propagate', editor_id: e.editor_id })
		return
	}
	if policy in [.detach_log_error, .optional_notify, .optional_log] && reply.has_task {
		cx.emit(HostEffect{
			kind:      if policy == .optional_notify {
				'task.detach_and_notify_error'
			} else {
				'task.detach_and_log_error'
			}
			editor_id: e.editor_id
			entity_id: reply.task_id
		})
	}
	if failure := reply.error {
		cx.emit(HostEffect{
			kind:      if policy == .optional_notify { 'editor.notify_error' } else { 'log.error' }
			editor_id: e.editor_id
			text:      failure.clone()
		})
	}
}

// Rust L869: callbacks retain the position map from this layout. Inlay hint
// modifiers are queried from the live editor state when the event arrives.
pub fn (e &EditorElement) register_key_listeners(layout &EditorLayout, mut cx ElementContext) {
	id := cx.emit(HostEffect{ kind: 'window.on_modifiers_changed', editor_id: e.editor_id })
	cx.editor.key_callbacks[id] = layout.position_map.clone()
}

fn (state &EditorState) key_position_map(id u64) ?PositionMap {
	if position_map := state.key_callbacks[id] { return position_map.clone() }
	return none
}

pub fn (e &EditorElement) dispatch_modifiers_changed(registration_id u64, modifiers Modifiers, phase DispatchPhase, mut cx ElementContext) {
	if phase != .bubble || !cx.editor.alive || e.editor_id != cx.editor.id { return }
	position_map := cx.editor.key_position_map(registration_id) or { return }
	if toggle := cx.editor.inlay_toggle_modifiers {
		if toggle.shift || toggle.control || toggle.alt || toggle.platform {
			cx.emit(HostEffect{
				kind:      'editor.refresh_inlay_hints'
				editor_id: e.editor_id
				action:    'modifiers_changed'
				flag:      toggle == modifiers
			})
		}
	}
	if cx.editor.hover_focused { return }
	// The captured map is retained under this callback ID for the mouse adapter.
	cx.emit(HostEffect{
		kind:      'editor.handle_modifiers_changed'
		editor_id: e.editor_id
		entity_id: registration_id
		bounds:    position_map.text_hitbox.bounds
		data:      {
			'shift':    modifiers.shift.str()
			'control':  modifiers.control.str()
			'alt':      modifiers.alt.str()
			'platform': modifiers.platform.str()
		}
	})
}
