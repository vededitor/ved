// vtest vflags: -ownership
module acpsessionupdates

import modules.agent.terminalupdates

fn notice(session string, value string) InboundSessionNotification {
	return InboundSessionNotification{ session_id: session, update: InboundSessionUpdate{ kind: .agent_message, payload: SdkPayload{ json: value } } }
}

fn test_generations_and_request_id_types() {
	same := 'same'
    root := 'root'
    child := 'child'
    session_id := 's'
    _ = same; _ = root; _ = child; _ = session_id
    mut pending := PendingSessionUpdates{}
	pending.begin(RequestId{ integer: 1 })
	assert pending.stage(notice('same', 'old'), 10) == none
	pending.begin(RequestId{ kind: .text, text: '1' })
	new_id := RequestId{ kind: .text, text: '1' }
	assert (pending.take(&new_id, &same) or { panic(err) }).len == 0
	old_id := RequestId{ integer: 1 }
	old := pending.take(&old_id, &same) or { panic(err) }
	assert old.len == 1 && old[0].update.payload.json == 'old'
	assert pending.updates.len == 0 && pending.encoded_bytes == 0
	returned := pending.stage(notice('other', 'direct'), 99) or { panic('must pass through') }
	assert returned.update.payload.json == 'direct'
}

fn test_subagents_are_collected_in_arrival_order_and_pruned() {
	same := 'same'
    root := 'root'
    child := 'child'
    session_id := 's'
    _ = same; _ = root; _ = child; _ = session_id
    mut pending := PendingSessionUpdates{}
	pending.begin(RequestId{ integer: 1 })
	pending.begin(RequestId{ integer: 2 })
	assert pending.stage(notice('child', 'too early'), 1) == none
	assert pending.stage(InboundSessionNotification{ session_id: 'root', update: InboundSessionUpdate{ kind: .subagent, payload: SdkPayload{ session_id: 'child' } } }, 2) == none
	assert pending.stage(notice('child', 'child message'), 3) == none
	assert pending.stage(InboundSessionNotification{ session_id: 'child', update: InboundSessionUpdate{ kind: .subagent, payload: SdkPayload{ session_id: 'grandchild' } } }, 4) == none
	assert pending.stage(notice('grandchild', 'grandchild message'), 5) == none
	assert pending.stage(notice('independent', 'keep'), 6) == none
	id := RequestId{ integer: 1 }
	notifications := pending.take(&id, &root) or { panic(err) }
	assert notifications.len == 4
	assert notifications[1].update.payload.json == 'child message'
	assert notifications[3].update.payload.json == 'grandchild message'
	assert pending.updates.len == 2 && pending.encoded_bytes == 7
	pending.discard_session(&child)
	assert pending.updates.len == 1 && pending.encoded_bytes == 6
	second := RequestId{ integer: 2 }
	pending.finish(&second)
	assert pending.updates.len == 0 && pending.encoded_bytes == 0
}

fn test_byte_and_count_limits_and_generation_overflow() {
	same := 'same'
    root := 'root'
    child := 'child'
    session_id := 's'
    _ = same; _ = root; _ = child; _ = session_id
    mut pending := PendingSessionUpdates{}
	pending.begin(RequestId{ integer: 1 })
	assert pending.stage(notice('s', 'first'), max_pending_session_update_bytes) == none
	assert pending.stage(notice('s', 'overflow'), 1) == none
	assert pending.encoded_bytes == 0 && pending.updates.len == 0
	id := RequestId{ integer: 1 }
	if _ := pending.take(&id, &session_id) { assert false } else { assert err.msg().contains('exceeded its limits') }
	pending.begin(RequestId{ integer: 2 })
	for _ in 0 .. max_pending_session_updates { assert pending.stage(notice('s', ''), 0) == none }
	assert pending.stage(notice('s', ''), 0) == none
	assert pending.updates.len == 0 && pending.warnings.len == 2
	pending.clear()
	pending.generation = ~u64(0)
	pending.begin(RequestId{ integer: 3 })
	assert pending.generation == ~u64(0)
	assert pending.stage(notice('s', 'not staged'), 1) != none
}

fn test_wire_conversion_unknown_variants_and_plan_replacement() {
	converted := try_from(UpdateSessionNotification{ session_id: 's', kind: .plan_update, plan_kind: .other, payload: SdkPayload{ plan_id: 'plan', json: 'opaque' }, update_meta: terminalupdates.OptionalMetadata{ present: true, value: terminalupdates.Metadata{ json: 'plan-meta' } } })
	notification := converted.notification or { panic('expected supported plan') }
	assert notification.update.kind == .plan_items
	assert notification.update.payload.plan_id == 'plan'
	assert notification.update.payload.json == '{"items":[]}'
	assert notification.update.update_meta.value.json == 'plan-meta'
	unknown := try_from(UpdateSessionNotification{ session_id: 's', kind: .plan_update, plan_kind: .unsupported, payload: SdkPayload{ json: 'exact bytes' } })
	rejected := unknown.rejected or { panic('expected original payload') }
	assert rejected.payload.json == 'exact bytes'
	assert unknown.notification == none
}

struct Recorder {
mut:
	operations []ThreadOperation
	payloads []string
	plan_metadata []string
	terminal_metadata []string
}
fn (r &Recorder) session_id() string { return 's' }
fn (mut r Recorder) dispatch(op ThreadOperation, payload SdkPayload, meta terminalupdates.OptionalMetadata) ! {
	r.operations << op
	r.payloads << payload.json
	r.plan_metadata << meta.value.json
}
fn (mut r Recorder) apply_terminal(value terminalupdates.DecodedTerminalNotification) ! { r.terminal_metadata << value.meta.value.json }

fn test_dispatch_metadata_scope_and_session_guard() {
	mut recorder := Recorder{}
	apply(InboundSessionNotification{ session_id: 's', update: InboundSessionUpdate{ kind: .agent_thought_chunk, payload: SdkPayload{ json: 'chunk' } }, meta: terminalupdates.OptionalMetadata{ present: true, value: terminalupdates.Metadata{ json: 'delivery' } } }, mut recorder) or { panic(err) }
	assert recorder.operations == [.append_thought_message_chunk]
	assert recorder.payloads == ['chunk'] && recorder.plan_metadata == ['']
	apply(from_terminal(terminalupdates.DecodedTerminalNotification{ session_id: 's', meta: terminalupdates.OptionalMetadata{ present: true, value: terminalupdates.Metadata{ json: 'delivery' } } }), mut recorder) or { panic(err) }
	assert recorder.terminal_metadata == ['delivery']
	apply(notice('wrong', 'no'), mut recorder) or { assert err.msg().contains('different ACP session') }
	apply(InboundSessionNotification{ session_id: 's', update: InboundSessionUpdate{ kind: .subagent } }, mut recorder) or { assert err.msg().contains('ACP connection') }
	assert recorder.operations.len == 1
}
