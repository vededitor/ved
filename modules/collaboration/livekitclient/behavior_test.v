// SPDX-License-Identifier: GPL-3.0-or-later
module livekitclient

import sync.arc

#include "@VMODROOT/modules/collaboration/livekitclient/ownership_checks/counters.h"
fn C.lk_reset()
fn C.lk_inc(int)
fn C.lk_get(int) int

fn counted_release(id u64) { C.lk_inc(int(id)) }
fn owned_handle(id u64) Handle { return handle(resource(id, counted_release), fixture_sdk()) }
fn sdk_sid(value &Resource) string { return 'sid-${value.id}' }
fn sdk_identity(value &Resource) string { return 'participant-${value.id}' }
fn sdk_quality(_ &Resource) NativeConnectionQuality { return .good }
fn sdk_level(_ &Resource) f32 { return 0.25 }
fn sdk_true(_ &Resource) bool { return true }
fn sdk_audio(_ &Resource) TrackKind { return .audio }
fn sdk_remote_track(_ &Resource) ?NativeTrack { return NativeTrack{ kind: .audio, handle: owned_handle(23) } }
fn sdk_local(_ &Resource) Handle { return owned_handle(11) }
fn sdk_remotes(_ &Resource) map[string]Handle { return { 'person-a': owned_handle(12), 'person-b': owned_handle(14) } }
fn sdk_publications(_ &Resource) map[string]Handle { return { 'track-13': owned_handle(13) } }
fn sdk_state(_ &Resource) ConnectionState { return .connected }
fn sdk_name(_ &Resource) string { return 'room-name'.to_owned() }
fn fixture_sdk() Sdk {
	return Sdk{
		local_participant: sdk_local
		remote_participants: sdk_remotes
		connection_state: sdk_state
		room_name: sdk_name
		room_sid: room_sid_task
		get_stats: direct_stats
		connection_quality: sdk_quality
		audio_level: sdk_level
		identity: sdk_identity
		track_publications: sdk_publications
		track_sid: sdk_sid
		rtc_track_id: sdk_sid
		is_muted: sdk_true
		is_enabled: sdk_true
		track: sdk_remote_track
		kind: sdk_audio
	}
}
fn wait_once() ! { C.lk_inc(200) }
fn detach_native(value Resource) { C.lk_inc(201); drop_owned(value) }
fn unit_poll(_ &Resource) !Poll[Unit] { return Poll[Unit]{ ready: true, values: [Unit{}] } }
fn unit_task(id u64) Task[Unit] { return Task[Unit]{ native: resource(id, counted_release), poll: unit_poll, wait_io: wait_once, detach_native: detach_native } }
fn string_poll(_ &Resource) !Poll[string] { return Poll[string]{ ready: true, values: ['room-sid'.to_owned()] } }
fn room_sid_task(_ &Resource) !Task[string] { return Task[string]{ native: resource(41, counted_release), poll: string_poll, wait_io: wait_once, detach_native: detach_native } }
fn stats_poll(_ &Resource) !Poll[SessionStats] { return Poll[SessionStats]{ ready: true, values: [SessionStats{ native: resource(42, counted_release) }] } }
fn direct_stats(_ &Resource) !Task[SessionStats] { return Task[SessionStats]{ native: resource(43, counted_release), poll: stats_poll, wait_io: wait_once, detach_native: detach_native } }
fn tokio_stats(value Handle) !Task[SessionStats] {
	assert value.id() == 10
	C.lk_inc(202)
	return direct_stats(value.native.get())!
}
fn publication_poll(_ &Resource) !Poll[Handle] { return Poll[Handle]{ ready: true, values: [owned_handle(30)] } }
fn publish_native(request PublishRequest) !Task[Handle] {
	assert request.participant.id() == 11
	if request.options.source == .microphone {
		assert request.track.kind == .audio
		assert request.options.video_codec == .default_codec
		C.lk_inc(203)
	} else {
		assert request.options.source == .screenshare
		assert request.track.kind == .video
		assert request.options.video_codec == .vp8
		C.lk_inc(204)
	}
	return Task[Handle]{ native: resource(44, counted_release), poll: publication_poll, wait_io: wait_once, detach_native: detach_native }
}
fn unpublish_native(request UnpublishRequest) !Task[Handle] {
	assert request.participant.id() == 11
	assert request.sid == 'track-id'
	C.lk_inc(205)
	return Task[Handle]{ native: resource(45, counted_release), poll: publication_poll, wait_io: wait_once, detach_native: detach_native }
}
fn mutate_native(request MutationRequest) !Task[Unit] {
	assert request.publication.id() == 30
	match request.operation {
		.mute { C.lk_inc(206) }
		.unmute { C.lk_inc(207) }
		.set_enabled { assert !request.enabled; C.lk_inc(208) }
	}
	return unit_task(46)
}
fn microphone(_ &Resource, name string, staff bool, _ &AppContext) !MicrophoneCapture {
	assert name == 'Ada'
	assert staff
	return MicrophoneCapture{ track: LocalAudioTrack{ owned_handle(21) }, stream: AudioStream{ native: resource(31, counted_release) }, input_lag_us: arc.new_atomic(u64(17)) }
}
fn video(_ &ScreenCaptureSource, _ &AppContext) !VideoCapture {
	return VideoCapture{ track: LocalVideoTrack{ owned_handle(22) }, stream: ScreenCaptureStream{ resources: [resource(32, counted_release)] } }
}
fn wayland(_ &AppContext) !WaylandCapture {
	return WaylandCapture{ track: LocalVideoTrack{ owned_handle(24) }, stop_flag: arc.new_atomic(false), feed_task: unit_task(47), failure_rx: resource(48, counted_release) }
}
fn output_device() ?string { return 'speaker-device'.to_owned() }
fn play_audio(_ &Resource, track &Handle, device ?string) AudioStream {
	assert track.id() == 23
	assert device or { '' } == 'speaker-device'
	C.lk_inc(209)
	return AudioStream{ native: resource(33, counted_release) }
}
fn playback() Playback { return Playback{ capture_microphone: microphone, play_audio: play_audio, capture_video: video, start_wayland: wayland } }
fn context() AppContext { return AppContext{ tokio: Tokio{ publish: publish_native, unpublish: unpublish_native, mutate: mutate_native, stats: tokio_stats }, playback: playback(), output_audio_device: output_device } }
fn room_fixture() Room { return Room{ handle: owned_handle(10), forwarding_task: unit_task(40), playback: AudioStack{ native: resource(34, counted_release), playback: playback() } } }
fn log_event(message &string) { assert message.contains('dropping livekit event:'); C.lk_inc(210) }

fn test_sdk_handles_clone_shared_storage_and_cancel_unique_tasks() {
	C.lk_reset()
	first := owned_handle(1)
	second := first.clone()
	assert first.native.strong_count() == 2
	drop_owned(first)
	assert C.lk_get(1) == 0
	assert second.id() == 1
	drop_owned(second)
	assert C.lk_get(1) == 1
	{
		pending := unit_task(2)
		drop_owned(pending)
	}
	assert C.lk_get(2) == 1
	detach_task(unit_task(3))
	assert C.lk_get(201) == 1
	assert C.lk_get(3) == 1
}

fn test_room_and_sdk_accessors_borrow_and_return_independent_handles() {
	C.lk_reset()
	room := room_fixture()
	assert room.connection_state() == .connected
	assert room.name() == 'room-name'
	assert room.sid()! == 'room-sid'
	local := room.local_participant()
	assert local.connection_quality() == .good
	assert local.audio_level() == 0.25
	remotes := room.remote_participants()
	assert remotes.len == 2
	remote := remotes[ParticipantIdentity('person-a')] or { panic('missing participant') }
	assert remote.identity() == 'participant-12'
	publications := remote.track_publications()
	assert publications.len == 1
	publication := publications[TrackSid('track-13')] or { panic('missing publication') }
	assert publication.sid() == 'sid-13'
	assert publication.is_audio()
	assert publication.is_enabled()
	track := publication.track() or { panic('missing track') }
	match track {
		RemoteAudioTrack { assert track.sid() == 'sid-23'; assert track.rtc_track_id() == 'sid-23' }
		else { assert false }
	}
	participant := Participant(local.clone())
	assert participant.identity() == 'participant-11'
	assert participant.connection_quality() == .good
	assert participant.audio_level() == 0.25
	assert room.connection_state() == .connected
}

fn test_publication_media_options_mutations_and_stats_runtime() {
	C.lk_reset()
	room := room_fixture()
	cx := context()
	microphone := room.publish_local_microphone_track('Ada'.to_owned(), true, &cx)!
	assert microphone.input_lag_us.load() == 17
	assert microphone.publication.sid() == 'sid-30'
	microphone.publication.mute(&cx)!
	microphone.publication.unmute(&cx)!
	remote := RemoteTrackPublication{ owned_handle(30) }
	remote.set_enabled(false, &cx)!
	participant := room.local_participant()
	source := ScreenCaptureSource{ native: resource(35, counted_release) }
	screen := participant.publish_screenshare_track(&source, &cx)!
	assert screen.publication.sid() == 'sid-30'
	unpublished := room.unpublish_local_track(TrackSid('track-id'.to_owned()), &cx)!
	assert unpublished.sid() == 'sid-30'
	audio := RemoteAudioTrack{ owned_handle(23) }
	stream := room.play_remote_audio_track(&audio, &cx)!
	assert stream.native.id == 33
	stats := await_task(room.stats_task(&cx)!)!
	assert stats.native.id == 42
	direct := room.get_stats()!
	assert direct.native.id == 42
	assert C.lk_get(202) == 1
	assert C.lk_get(203) == 1
	assert C.lk_get(204) == 1
	assert C.lk_get(205) == 1
	assert C.lk_get(206) == 1
	assert C.lk_get(207) == 1
	assert C.lk_get(208) == 1
	assert C.lk_get(201) == 3
	assert C.lk_get(209) == 1
}

fn test_wayland_stream_stops_capture_and_releases_feed_task() {
	C.lk_reset()
	stop := arc.new_atomic(false)
	{
		stream := ScreenCaptureStream{ stop_flags: [stop.clone()], feed_tasks: [unit_task(47)] }
		assert !stop.load()
		drop_owned(stream)
	}
	assert stop.load()
	assert C.lk_get(47) == 1
	$if linux {
		participant := LocalParticipant{ owned_handle(11) }
		cx := context()
		publication := participant.publish_screenshare_track_wayland(&cx)!
		assert publication.publication.sid() == 'sid-30'
		assert publication.failure_rx.id == 48
	}
}

fn test_events_preserve_payload_variants_order_and_drop_unknown() {
	C.lk_reset()
	event := room_event_from_livekit(NativeEvent(NativeTrackSubscribed{
		track: NativeTrack{ kind: .video, handle: owned_handle(22) }
		publication: owned_handle(13)
		participant: owned_handle(12)
	}), log_event) or { panic('event dropped') }
	match event {
		TrackSubscribed {
			assert event.track is RemoteVideoTrack
			assert event.publication.sid() == 'sid-13'
			assert event.participant.identity() == 'participant-12'
		}
		else { assert false }
	}
	connected := room_event_from_livekit(NativeEvent(NativeConnected{ participants_with_tracks: [
		NativeParticipantWithTracks{ participant: owned_handle(15), tracks: [owned_handle(25), owned_handle(26)] },
		NativeParticipantWithTracks{ participant: owned_handle(16), tracks: []Handle{} },
	] }), log_event) or { panic('event dropped') }
	match connected {
		Connected {
			assert connected.participants_with_tracks.len == 2
			assert connected.participants_with_tracks[0].participant.identity() == 'participant-15'
			assert connected.participants_with_tracks[0].tracks[0].sid() == 'sid-25'
			assert connected.participants_with_tracks[0].tracks[1].sid() == 'sid-26'
			assert connected.participants_with_tracks[1].participant.identity() == 'participant-16'
		}
		else { assert false }
	}
	speakers := room_event_from_livekit(NativeEvent(NativeActiveSpeakersChanged{ speakers: [
		NativeParticipant{ is_local: true, handle: owned_handle(11) },
		NativeParticipant{ handle: owned_handle(12) },
	] }), log_event) or { panic('event dropped') }
	match speakers {
		ActiveSpeakersChanged {
			assert speakers.speakers[0] is LocalParticipant
			assert speakers.speakers[1] is RemoteParticipant
		}
		else { assert false }
	}
	unknown := room_event_from_livekit(NativeEvent(NativeUnknownEvent{ debug: 'DataReceived'.to_owned() }), log_event)
	assert unknown == none
	assert C.lk_get(210) == 1
	for quality in [NativeConnectionQuality.excellent, .good, .poor, .lost] {
		assert int(connection_quality_from_livekit(quality)) == int(quality)
	}
}

fn native_events_next(_ &Resource) !NativeEventPoll {
	C.lk_inc(211)
	return match C.lk_get(211) {
		1 { NativeEventPoll{ events: [NativeEvent(NativeReconnecting{})] } }
		2 { NativeEventPoll{ events: [NativeEvent(NativeUnknownEvent{ debug: 'unsupported'.to_owned() })] } }
		3 { NativeEventPoll{ events: [NativeEvent(NativeReconnected{})] } }
		else { NativeEventPoll{ closed: true } }
	}
}
fn failing_send(_ &Resource, event RoomEvent) ! {
	assert event is Reconnecting || event is Reconnected
	C.lk_inc(212)
	return error('receiver closed')
}
fn test_event_forwarder_keeps_receiving_when_receiver_is_closed() {
	C.lk_reset()
	run_event_forwarder(EventForwarder{
		events: NativeEventStream{ native: resource(36, counted_release), next: native_events_next, wait_io: wait_once }
		sender: EventSender{ native: resource(37, counted_release), send: failing_send }
		trace: log_event
	})!
	assert C.lk_get(211) == 4
	assert C.lk_get(212) == 2
	assert C.lk_get(210) == 1
	assert C.lk_get(36) == 1
	assert C.lk_get(37) == 1
}

fn test_missing_dependencies_return_explicit_errors() {
	cx := AppContext{}
	connect('wss://example.invalid'.to_owned(), 'token'.to_owned(), &cx) or {
		assert err.msg().contains('http_client_tls')
		return
	}
	assert false
}

fn error_poll(_ &Resource) !Poll[Handle] {
	if C.lk_get(214) > 0 { return TaskFailure{ kind: .runtime, detail: 'join failed' } }
	return TaskFailure{ kind: .sdk, detail: 'permission denied' }
}
fn error_publish(request PublishRequest) !Task[Handle] {
	drop_owned(request)
	return Task[Handle]{ native: resource(49, counted_release), poll: error_poll, wait_io: wait_once, detach_native: detach_native }
}
fn test_publish_errors_preserve_context_and_drop_captured_media() {
	C.lk_reset()
	room := room_fixture()
	cx := AppContext{ tokio: Tokio{ publish: error_publish }, playback: playback() }
	room.publish_local_microphone_track('Ada'.to_owned(), true, &cx) or {
		assert err.msg() == 'publishing a track: permission denied'
		assert C.lk_get(31) == 1
		assert C.lk_get(21) == 1
		assert C.lk_get(49) == 1
		C.lk_inc(214)
		room.publish_local_microphone_track('Ada'.to_owned(), true, &cx) or {
			assert err.msg() == 'join failed'
			assert C.lk_get(31) == 2
			assert room.connection_state() == .connected
			return
		}
	}
	assert false
}

fn tls_config() !Resource { return resource(71, counted_release) }
fn new_audio_stack() !Resource { return resource(34, counted_release) }
fn connection_poll(_ &Resource) !Poll[NativeConnection] {
	return Poll[NativeConnection]{ ready: true, values: [NativeConnection{
		room: owned_handle(10)
		events: NativeEventStream{ native: resource(36, counted_release), next: native_events_next, wait_io: wait_once }
	}] }
}
fn connect_native(request ConnectRequest) !Task[NativeConnection] {
	assert request.url == 'wss://example.invalid'
	assert request.token == 'token'
	assert request.tls_config.id == 71
	C.lk_inc(215)
	return Task[NativeConnection]{ native: resource(72, counted_release), poll: connection_poll, wait_io: wait_once, detach_native: detach_native }
}
fn receiver_closed(_ &Resource) !RoomEventPoll { return RoomEventPoll{ closed: true } }
fn event_channel() !EventChannel {
	return EventChannel{
		sender: EventSender{ native: resource(37, counted_release), send: failing_send }
		receiver: EventReceiver{ native: resource(38, counted_release), next: receiver_closed }
	}
}
fn spawn_background(worker EventForwarder) !Task[Unit] {
	C.lk_inc(216)
	run_event_forwarder(worker)!
	return unit_task(40)
}
fn test_connect_sets_tls_converts_background_events_and_retains_cancellation() {
	C.lk_reset()
	cx := AppContext{
		tokio: Tokio{ connect: connect_native }
		playback: Playback{ new_audio_stack: new_audio_stack }
		tls_config: tls_config
		event_channel: event_channel
		spawn_background: spawn_background
		trace: log_event
	}
	{
		connection := connect('wss://example.invalid'.to_owned(), 'token'.to_owned(), &cx)!
		assert connection.room.name() == 'room-name'
		assert connection.events.poll()!.closed
		assert C.lk_get(40) == 0
		assert C.lk_get(215) == 1
		assert C.lk_get(216) == 1
		assert C.lk_get(212) == 2
		drop_owned(connection)
	}
	assert C.lk_get(40) == 1
	assert C.lk_get(10) == 1
	assert C.lk_get(34) == 1
	assert C.lk_get(38) == 1
	assert C.lk_get(71) == 1
	assert C.lk_get(72) == 1
}

fn test_converted_events_release_each_native_payload_once() {
	C.lk_reset()
	{
		event := room_event_from_livekit(NativeEvent(NativeTrackSubscribed{
			track: NativeTrack{ kind: .audio, handle: owned_handle(81) }
			publication: owned_handle(82)
			participant: owned_handle(83)
		}), log_event) or { panic('missing event') }
		assert C.lk_get(81) == 0
		assert C.lk_get(82) == 0
		assert C.lk_get(83) == 0
		drop_owned(event)
	}
	for id in [81, 82, 83] { assert C.lk_get(id) == 1 }
	{
		event := room_event_from_livekit(NativeEvent(NativeConnected{ participants_with_tracks: [
			NativeParticipantWithTracks{ participant: owned_handle(85), tracks: [owned_handle(87), owned_handle(88)] },
			NativeParticipantWithTracks{ participant: owned_handle(86), tracks: []Handle{} },
		] }), log_event) or { panic('missing event') }
		for id in [85, 86, 87, 88] { assert C.lk_get(id) == 0 }
		drop_owned(event)
	}
	for id in [85, 86, 87, 88] { assert C.lk_get(id) == 1 }
	{
		event := room_event_from_livekit(NativeEvent(NativeActiveSpeakersChanged{ speakers: [
			NativeParticipant{ is_local: true, handle: owned_handle(90) },
			NativeParticipant{ handle: owned_handle(91) },
		] }), log_event) or { panic('missing event') }
		drop_owned(event)
	}
	assert C.lk_get(90) == 1
	assert C.lk_get(91) == 1
	unknown := room_event_from_livekit(NativeEvent(NativeUnknownEvent{
		debug: 'opaque SDK event'.to_owned()
		payload: resource(94, counted_release)
	}), log_event)
	assert unknown == none
	assert C.lk_get(94) == 1
}

fn test_returned_sdk_maps_release_native_entries_after_last_owner() {
	C.lk_reset()
	room := room_fixture()
	participants := room.remote_participants()
	assert participants.len == 2
	assert C.lk_get(12) == 0
	assert C.lk_get(14) == 0
	drop_owned(participants)
	assert C.lk_get(12) == 1
	assert C.lk_get(14) == 1
	participant := RemoteParticipant{ owned_handle(80) }
	publications := participant.track_publications()
	assert publications.len == 1
	assert C.lk_get(13) == 0
	drop_owned(publications)
	assert C.lk_get(13) == 1
	drop_owned(participant)
	assert C.lk_get(80) == 1
	drop_owned(room)
	assert C.lk_get(10) == 1
	assert C.lk_get(40) == 1
	assert C.lk_get(34) == 1
}
