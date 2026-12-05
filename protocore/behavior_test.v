// vtest vflags: -ownership
module protocore

struct BoundedTime {}

fn (_ &BoundedTime) checked_add_epoch(seconds u64, nanos u32) ?SystemTime {
	if seconds > u64(9223372036854775807) { return none }
	return SystemTime{ seconds: seconds, nanos: nanos }
}

struct ProbeCodec {
	fail bool
	size u64 = 1
}

fn (codec &ProbeCodec) decode(buffer &[]u8) !Envelope {
	if codec.fail || buffer.len != 1 { return error('decode boundary') }
	return Envelope{ id: u32((*buffer)[0]) }
}

fn (codec &ProbeCodec) encode(envelope &Envelope, mut buffer []u8) ! {
	if codec.fail { return error('encode boundary') }
	buffer << u8(envelope.id)
}

fn (codec &ProbeCodec) encoded_len(_ &Envelope) u64 { return codec.size }

fn test_timestamp_normalization_and_pre_epoch_clamping() {
	adapter := BoundedTime{}
	value := timestamp_to_system_time(Timestamp{ seconds: 12, nanos: 4294967295 }, &adapter)
	assert value.seconds == 16 && value.nanos == 294967295
	assert system_time_to_timestamp(value) == Timestamp{ seconds: 16, nanos: 294967295 }
	assert system_time_to_timestamp(SystemTime{ before_epoch: true, seconds: 5, nanos: 6 }) == Timestamp{}
	assert timestamp_to_system_time(Timestamp{}, &adapter) == SystemTime{}
}

fn test_nonce_halves_peer_ids_and_constants() {
	values := [Uint128{}, Uint128{ high: ~u64(0), low: ~u64(0) },
		Uint128{ high: 0x123456789abcdef0, low: 0xfedcba9876543210 }]
	for value in values {
		assert nonce_to_u128(nonce_from_u128(value)) == value
	}
	for value in [u64(0), u64(0x0000000a00000003), ~u64(0)] {
		assert peer_id_from_u64(value).as_u64() == value
	}
	assert PeerId{ owner_id: 10, id: 3 }.str() == '10/3'
	assert PeerId{ owner_id: 1, id: 9 }.compare(PeerId{ owner_id: 2, id: 0 }) < 0
	assert remote_server_peer_id == PeerId{} && remote_server_project_id == 0
	assert dap_tcp_proxy_startup_prefix.bytes()[0] == 0
	assert dap_tcp_proxy_startup_prefix[1..] == 'zed-dap-proxy-startup:'
}

fn test_every_macro_binding_and_priority_exception() {
	catalog := message_catalog()
	assert catalog.len == 398
	mut names := map[string]bool{}
	mut requests := 0
	mut lsp_count := 0
	mut entities := 0
	for descriptor in &catalog {
		assert descriptor.name !in names
		names[descriptor.name.clone()] = true
		kind := message_kind(&descriptor.name) or { panic('missing name') }
		assert kind == descriptor.kind
		mirror := message_descriptor(kind) or { panic('missing descriptor') }
		assert mirror == *descriptor
		if descriptor.response != none { requests++ }
		if descriptor.entity != .none { entities++ }
		if descriptor.lsp_request {
			lsp_count++
			assert descriptor.stop_previous_requests == (descriptor.kind != .m_inlay_hints)
			assert descriptor.requires_write == (descriptor.kind in [
				.m_get_code_actions,
				.m_get_code_lens,
			])
			assert descriptor.lsp_response != none
		}
	}
	assert requests == 223 && lsp_count == 21 && entities == 206
	toggle := message_descriptor(.m_toggle_lsp_logs) or { panic('missing toggle') }
	assert toggle.priority == .foreground
	assert message_descriptor(.unknown) == none
	unknown := 'not a message'
	assert message_kind(&unknown) == none
}

fn test_envelope_transfer_keeps_headers_payload_and_capture_ownership() {
	payload := new_payload(.m_get_hover, MessageBody{ encoded: [u8(1), 2, 3], buffer_id: 44, version: [VectorClockEntry{ replica_id: 2, timestamp: 8 }] })
	retained := payload.body.clone()
	assert retained.strong_count() == 2
	envelope := payload.into_envelope(17, u32(12), PeerId{ owner_id: 3, id: 4 })
	assert envelope.id == 17 && (envelope.responding_to or { panic('missing response id') }) == 12 && envelope.ack_id == none
	restored := from_envelope(.m_get_hover, envelope) or { panic('missing payload') }
	assert restored.kind == .m_get_hover && restored.body.get().encoded == [u8(1), 2, 3]
	assert retained.strong_count() == 2
}

fn test_typed_envelope_default_cases_and_wrong_variant_drop() {
	payload := new_payload(.m_git_diff, MessageBody{ encoded: [u8(7)] })
	retained := payload.body.clone()
	typed := build_typed_envelope(PeerId{ owner_id: 8, id: 3 }, 77, payload.into_envelope(5, none, PeerId{ owner_id: 1, id: 9 })) or { panic('missing typed') }
	assert typed.is_background() && typed.payload_type_name() == 'GitDiff'
	assert typed.sender_id == PeerId{ owner_id: 8, id: 3 } && typed.message_id == 5 && typed.received_at_nanos == 77
	assert (typed.original_sender_id or { panic('missing sender') }) == PeerId{ owner_id: 1, id: 9 } && retained.strong_count() == 2
	assert build_typed_envelope(PeerId{}, 0, Envelope{}) == none
	assert build_typed_envelope(PeerId{}, 0, new_payload(.unknown, MessageBody{}).into_envelope(0, none, none)) == none
	other := new_payload(.m_ack, MessageBody{ encoded: [u8(9)] })
	other_retained := other.body.clone()
	assert from_envelope(.m_git_diff, other.into_envelope(0, none, none)) == none
	assert other_retained.strong_count() == 1
}

fn test_codec_calls_preserve_append_and_error_behavior() {
	codec := ProbeCodec{}
	bytes := [u8(41)]
	envelope := decode_from_slice(&bytes, &codec) or { panic(err) }
	assert envelope.id == 41 && envelope.encoded_size(&codec) == 1
	large := ProbeCodec{ size: u64(4294967296) + 17 }
	assert envelope.encoded_size(&large) == u64(4294967313)
	mut output := [u8(99)]
	envelope.encode_to_buffer(mut output, &codec) or { panic(err) }
	assert output == [u8(99), 41]
	bad := ProbeCodec{ fail: true }
	mut rejected := false
	decode_from_slice(&bytes, &bad) or {
		assert err.msg() == 'decode boundary'
		rejected = true
		Envelope{}
	}
	assert rejected
	rejected = false
	envelope.encode_to_buffer(mut output, &bad) or {
		assert err.msg() == 'encode boundary'
		rejected = true
	}
	assert rejected && output == [u8(99), 41]
}

fn version_after_payload_drops() BufferVersionView {
	payload := new_payload(.m_get_hover, MessageBody{ buffer_id: 91, version: [VectorClockEntry{ replica_id: 7, timestamp: 13 }] })
	return payload.buffer_version() or { panic('missing version') }
}

fn test_entity_bindings_lsp_fields_and_retained_version_view() {
	project := new_payload(.m_add_worktree, MessageBody{ project_id: 88, channel_id: 99 })
	assert (project.remote_entity_id() or { panic('missing id') }) == u64(88)
	channel := new_payload(.m_channel_message_sent, MessageBody{ project_id: 88, channel_id: 99 })
	assert (channel.remote_entity_id() or { panic('missing id') }) == u64(99)
	ordinary := new_payload(.m_ack, MessageBody{})
	assert ordinary.remote_entity_id() == none && ordinary.buffer_id() == none && ordinary.buffer_version() == none
	view := version_after_payload_drops()
	assert view.get().buffer_id == 91 && view.get().version[0] == VectorClockEntry{ replica_id: 7, timestamp: 13 }
}

fn test_query_permissions_response_pairing_and_none_default() {
	for kind in [MessageKind.m_get_hover, .m_get_code_actions, .m_get_code_lens, .m_inlay_hints] {
		payload := new_payload(kind, MessageBody{ buffer_id: 4 })
		assert (payload.buffer_id() or { panic('missing id') }) == u64(4)
		query := to_proto_query(payload, 9, 18, u64(22)) or { panic(err) }
		name, write := query.query_name_and_write_permissions()
		descriptor := message_descriptor(kind) or { panic('missing') }
		assert name == descriptor.name && write == descriptor.requires_write
		assert query.project_id == 9 && query.lsp_request_id == 18 && (query.server_id or { panic('missing server') }) == u64(22)
	}
	name, write := LspQuery{}.query_name_and_write_permissions()
	assert name == '<unknown>' && write
	response := response_to_proto_query(.m_get_hover, new_payload(.m_get_hover_response, MessageBody{}), 16) or { panic(err) }
	assert response.server_id == 16 && response.payload.kind == .m_get_hover_response
	mut rejected := false
	response_to_proto_query(.m_get_hover, new_payload(.m_get_code_lens_response, MessageBody{}), 0) or {
		rejected = true
		LspResponse{ payload: new_payload(.unknown, MessageBody{}) }
	}
	assert rejected
}

fn test_empty_worktree_emits_one_chunk_and_keeps_last_flag() {
	mut chunks := split_worktree_update(UpdateWorktree{ root_name: 'root', is_last_update: true, removed_repositories: [u64(9)] })
	chunk := chunks.next() or { panic('missing empty chunk') }
	assert chunk.root_name == 'root' && chunk.is_last_update && chunk.removed_repositories == [u64(9)]
	assert chunk.updated_entries.len == 0 && chunks.next() == none
	mut nonlast := split_worktree_update(UpdateWorktree{})
	first := nonlast.next() or { panic('missing') }
	assert !first.is_last_update && nonlast.next() == none
}

fn test_worktree_independent_entry_limits_and_final_removals() {
	mut chunks := split_worktree_update_for_test(UpdateWorktree{
		project_id:                   7
		worktree_id:                  9
		root_name:                    'root'
		abs_path:                     '/root'
		root_repo_common_dir:         '/.git'
		root_repo_is_linked_worktree: true
		scan_id:                      11
		is_last_update:               true
		updated_entries:              [
			Entry{ id: 1, path: 'a' },
			Entry{ id: 2, path: 'b' },
			Entry{ id: 3, path: 'c' },
		]
		removed_entries:              [u64(4), 5, 6, 7]
		removed_repositories:         [u64(12)]
	})
	first := chunks.next() or { panic('missing') }
	assert first.updated_entries.len == 2 && first.removed_entries == [u64(4), 5] && first.removed_repositories.len == 0
	assert !first.is_last_update && (clone_optional(first.root_repo_common_dir) or { panic('missing text') }) == '/.git' && first.root_repo_is_linked_worktree
	second := chunks.next() or { panic('missing') }
	assert second.updated_entries.len == 1 && second.updated_entries[0].path == 'c'
	assert second.removed_entries == [u64(6), 7] && second.removed_repositories == [u64(12)] && second.is_last_update
	assert second.project_id == 7 && second.worktree_id == 9 && second.scan_id == 11 && chunks.next() == none
}

fn test_worktree_repository_budget_saturates_after_both_status_lists() {
	mut chunks := split_worktree_update_for_test(UpdateWorktree{
		is_last_update:       true
		updated_repositories: [
			RepositoryEntry{
				repository_id:           1
				branch_summary:          Branch{ ref_name: 'refs/heads/main' }
				current_merge_conflicts: ['conflict']
				updated_statuses:        [
					StatusEntry{ repo_path: 'a' },
					StatusEntry{ repo_path: 'b' },
					StatusEntry{ repo_path: 'c' },
				]
				removed_statuses:        [
					'x',
					'y',
				]
			},
			RepositoryEntry{ repository_id: 2 },
			RepositoryEntry{
				repository_id:    3
				updated_statuses: [
					StatusEntry{ repo_path: 'd' },
					StatusEntry{ repo_path: 'e' },
				]
			},
		]
	})
	first := chunks.next() or { panic('missing') }
	assert first.updated_repositories.len == 1
	assert first.updated_repositories[0].updated_statuses.len == 2 && first.updated_repositories[0].removed_statuses.len == 2
	assert first.updated_repositories[0].current_merge_conflicts == ['conflict'] && !first.is_last_update
	second := chunks.next() or { panic('missing') }
	assert second.updated_repositories.len == 3
	assert second.updated_repositories[0].updated_statuses[0].repo_path == 'c'
	assert second.updated_repositories[1].repository_id == 2 && second.updated_repositories[1].updated_statuses.len == 0
	assert second.updated_repositories[2].updated_statuses[0].repo_path == 'd' && !second.is_last_update
	third := chunks.next() or { panic('missing') }
	assert third.updated_repositories[0].updated_statuses[0].repo_path == 'e' && third.is_last_update
	assert chunks.next() == none
}

fn test_repository_chunks_hold_branch_list_for_final_empty_chunk() {
	mut chunks := split_repository_update_for_test(UpdateRepository{
		project_id:            7
		id:                    12
		abs_path:              '/repo'
		entry_ids:             [u64(9)]
		branch_summary:        Branch{ ref_name: 'refs/heads/main' }
		scan_id:               88
		is_last_update:        false
		updated_statuses:      [
			StatusEntry{ repo_path: 'a' },
			StatusEntry{ repo_path: 'b' },
			StatusEntry{ repo_path: 'c' },
		]
		removed_statuses:      ['x', 'y', 'z', 'q']
		branch_list:           [Branch{ ref_name: 'refs/heads/topic' }]
		branch_list_error:     'partial scan'
		merge_message:         'merge'
		remote_default_branch: 'main'
		head_commit_details:   GitCommitDetails{ sha: 'abc' }
		linked_worktrees:      [Worktree{ path: '/linked' }]
		stash_entries:         [StashEntry{ message: 'saved', oid: [u8(7)] }]
	})
	for _ in 0 .. 2 {
		chunk := chunks.next() or { panic('missing') }
		assert !chunk.is_last_update && chunk.branch_list.len == 0 && chunk.branch_list_error == none
		assert chunk.project_id == 7 && chunk.id == 12 && chunk.scan_id == 88 && chunk.abs_path == '/repo'
		assert chunk.entry_ids == [u64(9)] && (clone_optional(chunk.merge_message) or { panic('missing text') }) == 'merge' && (clone_optional(chunk.remote_default_branch) or { panic('missing text') }) == 'main'
		assert chunk.linked_worktrees[0].path == '/linked' && chunk.stash_entries[0].oid == [u8(7)]
	}
	final := chunks.next() or { panic('missing final') }
	assert final.is_last_update && final.updated_statuses.len == 0 && final.removed_statuses.len == 0
	assert final.branch_list[0].ref_name == 'refs/heads/topic' && (clone_optional(final.branch_list_error) or { panic('missing text') }) == 'partial scan'
	assert chunks.next() == none
}

fn test_repository_empty_and_production_chunk_size() {
	mut empty := split_repository_update(UpdateRepository{ branch_list_error: 'only metadata' })
	only := empty.next() or { panic('missing') }
	assert only.is_last_update && (clone_optional(only.branch_list_error) or { panic('missing text') }) == 'only metadata' && empty.next() == none
	mut statuses := []StatusEntry{}
	for i in 0 .. 513 { statuses << StatusEntry{ repo_path: 'file-${i}' } }
	mut chunks := split_repository_update(UpdateRepository{ updated_statuses: statuses })
	mut sizes := []int{}
	for {
		chunk := chunks.next() or { break }
		sizes << chunk.updated_statuses.len
	}
	assert sizes == [256, 256, 1, 0]
}
