// vtest vflags: -ownership
module terminalupdates

struct RejectParser {}

fn (parser &RejectParser) parse_message(message &UntypedMessage) !UpdateSessionNotification {
	return error('SDK leaked private-session-marker private-output-marker ${message.params_json}')
}

struct FixtureParser {}

fn (parser &FixtureParser) parse_message(message &UntypedMessage) !UpdateSessionNotification {
	_ = message
	return UpdateSessionNotification{ session_id: 'session-1', kind: .terminal_update, patch: TerminalUpdate{ terminal_id: 'terminal-1' } }
}

struct RecordingThread {
mut:
	id          string = 'session-1'
	terminal_id string
	patch       DisplayTerminalPatch
	data        []u8
	patches     int
	chunks      int
	fail        bool
}

fn (session &RecordingThread) session_id() string { return session.id.clone() }

fn (mut session RecordingThread) upsert_display_terminal(id string, patch DisplayTerminalPatch, mut cx Context) ! {
	if session.fail { return error('terminal update failed') }
	session.terminal_id = id
	session.patch = patch
	session.patches++
	cx.notifications++
}

fn (mut session RecordingThread) append_display_terminal_output(id string, data &[]u8, mut cx Context) ! {
	if session.fail { return error('terminal append failed') }
	session.terminal_id = id
	session.data << data
	session.chunks++
	cx.notifications++
}

fn test_sdk_errors_do_not_echo_private_params() {
	parser := NotificationParser(RejectParser{})
	message := UntypedMessage{ method: 'session/update', params_json: 'private-output-marker' }
	parse_terminal_notification(&message, &parser) or {
		assert err.code() == -32602
		assert err.msg() == 'Malformed ACP v2 terminal notification'
		assert !err.msg().contains('private-')
		return
	}
	assert false
}

fn test_sdk_omitted_malformed_output_remains_omitted() {
	parser := NotificationParser(FixtureParser{})
	message := UntypedMessage{ method: 'session/update' }
	notification := parse_terminal_notification(&message, &parser) or { panic(err) }
	assert notification.patch.output.presence == .undefined
	mut log := WarningLog{}
	decoded := decode_terminal_notification(notification, mut log) or { panic(err) }
	assert decoded.present
	assert decoded.notification.update.patch.output.presence == .undefined
}

fn test_patch_distinguishes_undefined_null_and_values() {
	mut log := WarningLog{}
	for presence in [Presence.undefined, .null] {
		notification := UpdateSessionNotification{
			session_id: 'session-1'
			kind:       .terminal_update
			patch:      TerminalUpdate{
				terminal_id:  'terminal-1'
				command:      PatchValue[string]{ presence: presence }
				cwd:          PatchValue[string]{ presence: presence }
				output:       PatchValue[EncodedOutput]{ presence: presence }
				exit_status:  PatchValue[ExitStatus]{ presence: presence }
				capabilities: PatchValue[Capabilities]{ presence: presence }
				meta:         PatchValue[Metadata]{ presence: presence }
			}
		}
		decoded := decode_terminal_notification(notification, mut log) or { panic(err) }
		patch := &decoded.notification.update.patch
		assert patch.command.presence == presence
		assert patch.cwd.presence == presence
		assert patch.output.presence == presence
		assert patch.exit_status.presence == presence
		assert patch.capabilities.presence == presence
		assert patch.meta.presence == presence
	}
}

fn test_patch_value_metadata_is_scoped_and_binary_exact() {
	mut log := WarningLog{}
	notification := UpdateSessionNotification{
		session_id: 'session-1'
		meta:       OptionalMetadata{ present: true, value: Metadata{ json: '{"scope":"envelope"}' } }
		kind:       .terminal_update
		patch:      TerminalUpdate{
			terminal_id:  'terminal-1'
			command:      PatchValue[string]{ presence: .value, value: 'printf bytes' }
			cwd:          PatchValue[string]{ presence: .value, value: '/tmp' }
			output:       PatchValue[EncodedOutput]{ presence: .value, value: EncodedOutput{ data: '/wCA', meta: OptionalMetadata{ present: true, value: Metadata{ json: '{"scope":"snapshot"}' } } } }
			exit_status:  PatchValue[ExitStatus]{ presence: .value, value: ExitStatus{ exit_code: 7, signal: 'TERM' } }
			capabilities: PatchValue[Capabilities]{ presence: .value, value: Capabilities{ json: '{"kill":true}' } }
			meta:         PatchValue[Metadata]{ presence: .value, value: Metadata{ json: '{"scope":"terminal"}' } }
		}
	}
	decoded := decode_terminal_notification(notification, mut log) or { panic(err) }
	assert decoded.notification.meta.value.json == '{"scope":"envelope"}'
	assert decoded.notification.update.patch.meta.value.json == '{"scope":"terminal"}'
	assert decoded.notification.update.patch.output.value.meta.value.json == '{"scope":"snapshot"}'
	assert decoded.notification.update.patch.output.value.data == [u8(255), 0, 128]
	mut session := RecordingThread{}
	mut cx := Context{}
	apply(decoded.notification.clone(), mut session, mut cx) or { panic(err) }
	assert session.patch.command.value == 'printf bytes'
	assert session.patch.cwd.value == '/tmp'
	assert session.patch.exit_status.value.exit_code == ?int(7)
	assert session.patch.capabilities.value.json == '{"kill":true}'
	assert session.patch.meta.value.json == '{"scope":"terminal"}'
	assert cx.notifications == 1
}

fn test_output_chunks_preserve_bytes_and_do_not_promote_metadata() {
	mut log := WarningLog{}
	mut session := RecordingThread{}
	mut cx := Context{}
	for text in ['/wA=', 'wg==', 'og==', ''] {
		notification := UpdateSessionNotification{ session_id: 'session-1', meta: OptionalMetadata{ present: true, value: Metadata{ json: '{}' } }, kind: .terminal_output_chunk, chunk: TerminalOutputChunk{ terminal_id: 'terminal-1', data: text.clone(), meta: OptionalMetadata{ present: true, value: Metadata{ json: '{"scope":"chunk"}' } } } }
		decoded := decode_terminal_notification(notification, mut log) or { panic(err) }
		assert decoded.notification.meta.present
		assert decoded.notification.update.meta.value.json == '{"scope":"chunk"}'
		apply(decoded.notification.clone(), mut session, mut cx) or { panic(err) }
	}
	assert session.data == [u8(255), 0, 194, 162]
	assert session.chunks == 4
	assert session.patch.meta.presence == .undefined
}

fn test_invalid_snapshot_is_ignored_but_other_fields_apply() {
	mut log := WarningLog{}
	notification := UpdateSessionNotification{ session_id: 'session-1', kind: .terminal_update, patch: TerminalUpdate{ terminal_id: 'terminal-1', command: PatchValue[string]{ presence: .value, value: 'echo ready' }, output: PatchValue[EncodedOutput]{ presence: .value, value: EncodedOutput{ data: 'private-output!' } } } }
	decoded := decode_terminal_notification(notification, mut log) or { panic(err) }
	assert decoded.notification.update.patch.output.presence == .undefined
	assert decoded.notification.update.patch.command.value == 'echo ready'
	assert log.messages == ['Ignoring ACP v2 terminal output snapshot with invalid base64']
}

fn test_invalid_chunk_fails_without_echoing_payload() {
	mut log := WarningLog{}
	notification := UpdateSessionNotification{ session_id: 'session-1', kind: .terminal_output_chunk, chunk: TerminalOutputChunk{ terminal_id: 'terminal-1', data: 'private-output!' } }
	decode_terminal_notification(notification, mut log) or {
		assert err.msg().contains('invalid base64 in ACP v2 terminal output chunk')
		assert !err.msg().contains('private-output!')
		return
	}
	assert false
}

fn test_unrelated_update_unclaimed() {
	mut log := WarningLog{}
	decoded := decode_terminal_notification(UpdateSessionNotification{ kind: .other }, mut log) or { panic(err) }
	assert !decoded.present
	assert log.messages.len == 0
}

fn test_session_mismatch_and_thread_errors_propagate() {
	mut session := RecordingThread{}
	mut cx := Context{}
	wrong := DecodedTerminalNotification{ session_id: 'other' }
	mut mismatch_rejected := false
	apply(wrong, mut session, mut cx) or {
		mismatch_rejected = true
		assert err.msg() == 'Terminal notification belongs to a different ACP session'
		assert cx.notifications == 0
	}
	assert mismatch_rejected
	session.fail = true
	for kind in [DecodedKind.patch, .output] {
		notification := DecodedTerminalNotification{ session_id: 'session-1', update: DecodedTerminalUpdate{ kind: kind, terminal_id: 'terminal-1' } }
		apply(notification, mut session, mut cx) or {
			assert err.msg() in ['terminal update failed', 'terminal append failed']
			continue
		}
		assert false
	}
}

fn test_standard_base64_canonical_rules() {
	for invalid in ['AA', 'AA=', 'AB==', 'AAB=', '=AAA', 'AA=A', 'AA==AAAA', 'AA-_', 'AA\nA', '!!!!'] {
		decode_standard_base64(&invalid) or { continue }
		assert false
	}
	empty := ''
	one := 'AA=='
	two := '//8='
	assert decode_standard_base64(&empty) or { panic(err) } == []u8{}
	assert decode_standard_base64(&one) or { panic(err) } == [u8(0)]
	assert decode_standard_base64(&two) or { panic(err) } == [u8(255), 255]
}

fn test_consuming_optional_payload_and_unrelated_result_error() {
	mut log := WarningLog{}
	outcome := decode_terminal_notification(UpdateSessionNotification{ kind: .other }, mut log) or { panic(err) }
	into_notification(outcome) or {
		assert err.msg() == 'session update is not a terminal notification'
		return
	}
	assert false
}
