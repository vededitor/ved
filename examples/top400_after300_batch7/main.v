// SPDX-License-Identifier: GPL-3.0-or-later
// Combined ownership smoke for the seventh ten-file batch after rank 300.
// Every check uses local state; native adapters are not needed to run it.
module main

import modules.project.lsplogstore
import modules.debugger.daptransport
import modules.collaboration.channelstore
import modules.collaboration.userstore
import modules.collaboration.mediaplayback
import modules.collaboration.dbchannels
import modules.project.breakpointstore
import modules.collaboration.dbbuffers
import modules.project.dapstore
import modules.agent.evalcli

fn smoke_lsp_logs() {
	mut tracker := lsplogstore.RpcRequestTracker{}
	request := '{"jsonrpc":"2.0","id":7,"method":"textDocument/hover"}'
	response := '{"jsonrpc":"2.0","id":7,"result":null}'
	assert tracker.observe(.send, &request, 1_000_000) == none
	assert tracker.observe(.receive, &response, 3_500_000) or { panic('missing RPC duration') } == 2_500_000
	assert tracker.observe(.receive, &response, 4_000_000) == none
	assert lsplogstore.format_duration(2_500_000) == '2.5ms'
}

fn smoke_dap_transport() ! {
	request := daptransport.Message{
		seq:       7
		kind:      'request'
		command:   'evaluate'
		arguments: '{"expression":"雪"}'
	}
	encoded := daptransport.encode_message(&request)!
	decoded := daptransport.decode_message(&encoded)!
	assert decoded.seq == 7 && decoded.command == 'evaluate'
	assert decoded.arguments or { '' } == '{"expression":"雪"}'
	assert daptransport.build_rpc_message(encoded.clone()) == 'Content-Length: ${encoded.len}\r\n\r\n${encoded}'
	response := daptransport.process_response(daptransport.Message{
		kind:        'response'
		request_seq: 7
		success:     true
	})!
	assert response.request_seq == 7
}

fn smoke_channel_store() {
	name := '  Héllo_世界! '
	assert channelstore.slug(&name) == 'Héllo-世界'
	channel := channelstore.Channel{ id: 9, name: 'Notes', parent_path: [u64(3), 5] }
	assert channel.root_id() == 3 && !channel.is_root_channel()
	mut version := dbbuffers.GlobalVersion{}
	version.observe(2, 5)
	mut state := channelstore.ChannelState{}
	state.update_latest_notes_version(4, &version)
	assert state.has_channel_buffer_changed()
	state.acknowledge_notes_version(4, &version)
	assert !state.has_channel_buffer_changed()
}

fn smoke_user_store() ! {
	user := userstore.own_user(userstore.User{ legacy_id: 7, username: 'Ada' })
	shared := user.clone()
	assert shared.get().equals(user.get()) && shared.username() == 'Ada'
	collaborator := userstore.collaborator_from_proto(userstore.ProtoCollaborator{
		peer_id:    userstore.PeerId{ owner_id: 41, id: 7 }
		replica_id: 65_537
		user_id:    7
	})!
	assert collaborator.peer_id.owner_id == 41 && collaborator.peer_id.id == 7
	assert collaborator.replica_id == 1
	headers := {
		'X-Zed-Edit-Predictions-Usage-Limit':  '3'
		'x-zed-edit-predictions-usage-amount': '+3'
	}
	assert userstore.edit_prediction_usage_from_headers(&headers)!.value.over_limit()
}

fn smoke_audio_mixer() {
	source := mediaplayback.new_audio_mixer_source(11, 48_000, 2)
	shared := source.clone()
	source.receive(mediaplayback.AudioFrame{
		data:                []i16{len: 960, init: i16(7)}
		sample_rate:         48_000
		num_channels:        2
		samples_per_channel: 480
	})
	frame := shared.get_audio_frame_with_info(48_000) or { panic('missing audio frame') }
	assert frame.data.len == 960 && frame.data[0] == 7 && frame.samples_per_channel == 480
	assert source.ssrc() == 11 && source.preferred_sample_rate() == 48_000
	assert source.get_audio_frame_with_info(48_000) == none
	stats := shared.diagnostics.snapshot()
	assert stats.frames_received == 1 && stats.current_queue_depth == 0 && stats.queue_underflows == 1
}

fn smoke_channel_database() ! {
	name := '\u3000##Notes\u00a0'
	assert dbchannels.sanitize_channel_name(&name)! == 'Notes'
	channel := dbchannels.Channel{ id: 9, parent_path: '3/5/' }
	assert channel.path() == '3/5/9/' && channel.root_id() == 3
	assert channel.parent_id() or { i64(0) } == 5
	assert channel.ancestors_including_self() == [i64(3), 5, 9]
	assert dbchannels.Role.guest.can_see_channel(.public)
	assert !dbchannels.Role.guest.can_see_channel(.members)
}

fn smoke_breakpoints() {
	standard := breakpointstore.new_standard()
	assert standard.is_enabled() && !standard.is_disabled()
	converted := breakpointstore.source_to_dap(breakpointstore.SourceBreakpoint{
		row:       8
		path:      breakpointstore.shared_text('/example/main.v')
		message:   [breakpointstore.shared_text('value={value}')]
		condition: [breakpointstore.shared_text('value > 0')]
		state:     .enabled
	})
	assert converted.line == 9
	assert converted.log_message or { '' } == 'value={value}'
	assert converted.condition or { '' } == 'value > 0'
}

fn smoke_buffer_database() {
	entries := [dbbuffers.ClockEntry{ replica_id: 2, timestamp: 5 },
		dbbuffers.ClockEntry{ replica_id: 2, timestamp: 3 }]
	version := dbbuffers.version_from_wire(&entries)
	assert version.observed(2, 5) && !version.observed(2, 6)
	wire := dbbuffers.version_to_wire(&version)
	assert wire.len == 3
	assert wire[0].timestamp == 0 && wire[1].timestamp == 0 && wire[2].timestamp == 5
	stored := dbbuffers.version_to_storage(&wire)
	assert dbbuffers.version_from_storage(&stored) == wire
}

fn smoke_dap_store() {
	assert dapstore.format_value('first\nsecond') == ': first…'
	assert dapstore.format_value('42') == ': 42'
	assert dapstore.format_value('雪'.repeat(34)) == ': ' + '雪'.repeat(33) + '…'
}

fn smoke_eval_cli() ! {
	cli_arguments := ['--model', 'anthropic/claude-sonnet-4-6-latest', '--timeout=30',
		'--thinking=false', '--no-staff']
	args := evalcli.parse_args(&cli_arguments)!
	assert args.timeout or { u64(0) } == 30
	assert args.thinking or { true } == false && args.no_staff
	selected := evalcli.selected_model(&args.model)!
	assert evalcli.selected_model_name(&selected) == args.model
	available := 'claude-sonnet-4-6-20260217'
	assert evalcli.anthropic_model_ids_match(&available, &selected.model)
	termination := evalcli.new_termination()
	observer := termination.clone()
	assert !observer.requested()
	termination.terminate()
	assert observer.requested()
}

fn main() {
	smoke_lsp_logs()
	smoke_dap_transport() or { panic(err) }
	smoke_channel_store()
	smoke_user_store() or { panic(err) }
	smoke_audio_mixer()
	smoke_channel_database() or { panic(err) }
	smoke_breakpoints()
	smoke_buffer_database()
	smoke_dap_store()
	smoke_eval_cli() or { panic(err) }
	println('All ten after-300 batch-seven ports passed the combined ownership smoke (10 behavior groups).')
}
