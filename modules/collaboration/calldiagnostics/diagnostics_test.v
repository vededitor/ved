// vtest vflags: -ownership
module calldiagnostics

import sync.arc

struct MockRuntime {
	has_stats     bool = true
	ready         arc.Atomic[bool]
	started       arc.Atomic[int]
	completed     arc.Atomic[int]
	cancelled     arc.Atomic[int]
	notifications arc.Atomic[int]
}

fn mock() MockRuntime {
	return MockRuntime{ ready: arc.new_atomic(false), started: arc.new_atomic(0), completed: arc.new_atomic(0), cancelled: arc.new_atomic(0), notifications: arc.new_atomic(0) }
}

fn (host &MockRuntime) room_snapshot(room &Room) RoomSnapshot {
	return RoomSnapshot{ connection_quality: .excellent, participants: [Participant{ user_id: 7, username: 'private-name', tracks: [AudioTrack{ track_id: 'native-track', rtc_track_id: 'rtc-track' }] }] }
}

fn (host &MockRuntime) begin_stats(room &Room) StatsTask {
	host.started.add(1)
	completed := host.completed.clone()
	cancelled := host.cancelled.clone()
	return StatsTask{
		id:      1
		release: fn [completed, cancelled] (_ u64, done bool) {
			if done { completed.add(1) } else { cancelled.add(1) }
		}
	}
}

fn (host &MockRuntime) take_stats(task &StatsTask) StatsReply {
	if !host.has_stats { return StatsReply{ ready: host.ready.load() } }
	return StatsReply{ ready: host.ready.load(), stats: SessionStats{ subscriber_stats: [RtcStat{ kind: .inbound_rtp, id: 's', stream_kind: 'audio', track_identifier: 'rtc-track', packets_received: 100, jitter: 0.01 }] } }
}

fn (host &MockRuntime) notify() { host.notifications.add(1) }

fn test_network_metric_selection_and_quality_thresholds() {
	session := SessionStats{
		publisher_stats:  [
			RtcStat{ kind: .candidate_pair, current_round_trip_time: 0.2 },
			RtcStat{ kind: .remote_inbound_rtp, round_trip_time: 0.1 },
		]
		subscriber_stats: [RtcStat{ kind: .inbound_rtp, packets_received: 98, packets_lost: 2, jitter: 0.04 }]
	}
	stats := compute_network_stats(&session)
	assert stats.latency_ms or { 0.0 } == 100.0
	assert stats.jitter_ms or { 0.0 } == 40.0
	assert stats.packet_loss_pct or { 0.0 } == 2.0
	quality := CallStats{ latency_ms: stats.latency_ms, jitter_ms: stats.jitter_ms, packet_loss_pct: stats.packet_loss_pct }
	assert effective_connection_quality(.good, &quality) == .poor
	assert metric_quality(99.9, 100, 300) == .excellent
	assert metric_quality(100, 100, 300) == .poor
	assert metric_quality(300, 100, 300) == .lost
}

fn test_audio_deltas_resets_and_loss_corrections() {
	tracks := [TrackContext{ participant_id: 'participant-1', participant_name: 'private', track_id: 'audio-track-1', rtc_track_id: 'rtc', playback: RemoteAudioPlaybackStats{ frames_received: 20, current_queue_depth: 3, maximum_queue_depth: 8 } }]
	first := SessionStats{ subscriber_stats: [RtcStat{ kind: .inbound_rtp, id: 'id', stream_kind: 'audio', track_identifier: 'rtc', packets_received: 100, packets_lost: 2, jitter_buffer_delay: 1.0, jitter_buffer_emitted_count: 50 }] }
	initial, previous := compute_remote_audio_stats(&first, &tracks, map[string]InboundCounters{})
	assert initial[0].packets_received == 0 && initial[0].packet_loss_pct == none
	second := SessionStats{ subscriber_stats: [RtcStat{ kind: .inbound_rtp, id: 'id', stream_kind: 'audio', track_identifier: 'rtc', packets_received: 190, packets_lost: 12, jitter: 0.02, jitter_buffer_delay: 1.5, jitter_buffer_emitted_count: 60 }] }
	current, next := compute_remote_audio_stats(&second, &tracks, previous)
	assert current[0].packets_received == 90 && current[0].packets_lost == 10
	assert current[0].packet_loss_pct or { 0.0 } == 10.0
	assert current[0].jitter_buffer_delay_ms or { 0.0 } == 50.0
	assert current[0].current_queue_depth == 3
	reset := SessionStats{ subscriber_stats: [RtcStat{ kind: .inbound_rtp, id: 'id', stream_kind: 'audio', track_identifier: 'rtc', packets_received: 1, packets_lost: 1 }] }
	reset_stats, _ := compute_remote_audio_stats(&reset, &tracks, next)
	assert reset_stats[0].packets_received == 0 && reset_stats[0].packets_lost == -11
	assert reset_stats[0].packet_loss_pct == none && reset_stats[0].jitter_buffer_delay_ms == none
	assert signed_delta(i64(9223372036854775807), -1) == 0
}

fn test_polling_timer_completion_and_privacy() {
	host := mock()
	room := arc.new(Room{ id: 1 })
	mut diagnostics := new(room.downgrade(), 0)
	diagnostics.advance(0, &host)
	assert host.started.load() == 1 && diagnostics.latest() == none
	diagnostics.advance(10, &host)
	assert host.completed.load() == 0
	host.ready.store(true)
	diagnostics.advance(1000000000, &host)
	assert host.completed.load() == 1 && host.notifications.load() == 1
	latest := diagnostics.latest() or { panic('missing sample') }
	assert latest.get().elapsed.nanoseconds == 1000000000
	report := diagnostics.report()
	encoded := report.to_json().json_str()
	assert !encoded.contains('private-name') && encoded.contains('participant-1') && encoded.contains('audio-track-1')
	diagnostics.advance(1500000000, &host)
	assert host.started.load() == 1
	diagnostics.advance(2000000000, &host)
	assert host.started.load() == 2
}

fn start_and_drop(host &MockRuntime) {
	room := arc.new(Room{ id: 1 })
	mut diagnostics := new(room.downgrade(), 0)
	diagnostics.advance(0, host)
}

fn test_pending_task_drop_cancels() {
	host := mock()
	start_and_drop(&host)
	assert host.cancelled.load() == 1 && host.completed.load() == 0
}

fn test_bounded_shared_history_retains_report_samples() {
	host := mock()
	room := arc.new(Room{ id: 1 })
	mut diagnostics := new(room.downgrade(), 0)
	diagnostics.apply_poll_result(PollResult{ snapshot: CallDiagnosticsSnapshot{ elapsed: DurationDTO{1} } }, &host)
	report := diagnostics.report()
	for n in 2 .. 63 {
		diagnostics.apply_poll_result(PollResult{ snapshot: CallDiagnosticsSnapshot{ elapsed: DurationDTO{u64(n)} } }, &host)
	}
	history := diagnostics.history()
	assert history.len == 60
	assert history[0].get().elapsed.nanoseconds == 3
	assert report.samples[0].get().elapsed.nanoseconds == 1
}

fn diagnostics_without_live_room(host &MockRuntime) (CallDiagnostics, arc.Weak[Room]) {
	room := arc.new(Room{ id: 9 })
	weak := room.downgrade()
	mut diagnostics := new(room.downgrade(), 0)
	diagnostics.advance(0, host)
	assert room.strong_count() == 1
	diagnostics.advance(1, host)
	assert room.strong_count() == 1
	return diagnostics, weak
}

fn test_poll_uses_only_temporary_strong_room_owner() {
	host := mock()
	mut diagnostics, room := diagnostics_without_live_room(&host)
	assert room.upgrade() == none
	assert host.started.load() == 1
	// Source awaits an already-started request even if the room disappears;
	// only the next iteration fails its weak upgrade and exits the loop.
	host.ready.store(true)
	diagnostics.advance(100, &host)
	assert host.completed.load() == 1
	assert host.notifications.load() == 1
	diagnostics.advance(1000000100, &host)
	assert !diagnostics.polling
	assert host.started.load() == 1
	assert room.upgrade() == none
}

fn test_completed_request_is_released_once_across_repeated_polls() {
	host := mock()
	host.ready.store(true)
	room := arc.new(Room{ id: 10 })
	mut diagnostics := new(room.downgrade(), 0)
	for n in 0 .. 5 {
		start := u64(n) * 1000000100
		diagnostics.advance(start, &host)
		assert room.strong_count() == 1
		diagnostics.advance(start + 100, &host)
		assert host.completed.load() == n + 1
		assert host.cancelled.load() == 0
		assert diagnostics.pending.len == 0
	}
}

fn test_empty_stats_completion_restores_counters_and_waits_interval() {
	host := MockRuntime{ has_stats: false, ready: arc.new_atomic(true), started: arc.new_atomic(0), completed: arc.new_atomic(0), cancelled: arc.new_atomic(0), notifications: arc.new_atomic(0) }
	room := arc.new(Room{ id: 11 })
	mut diagnostics := new(room.downgrade(), 0)
	diagnostics.previous_inbound['previous'] = InboundCounters{ packets_received: 42 }
	diagnostics.advance(0, &host)
	assert diagnostics.previous_inbound.len == 0
	diagnostics.advance(1, &host)
	assert diagnostics.previous_inbound['previous'].packets_received == 42
	assert diagnostics.latest() == none
	assert host.completed.load() == 1 && host.notifications.load() == 0
	diagnostics.advance(1000000000, &host)
	assert host.started.load() == 1
	diagnostics.advance(1000000001, &host)
	assert host.started.load() == 2
	assert room.strong_count() == 1
}

fn snapshot_without_retained_owners(host &MockRuntime) arc.Weak[CallDiagnosticsSnapshot] {
	room := arc.new(Room{ id: 12 })
	mut diagnostics := new(room.downgrade(), 0)
	diagnostics.apply_poll_result(PollResult{ snapshot: CallDiagnosticsSnapshot{ elapsed: DurationDTO{1} } }, host)
	latest := diagnostics.latest() or { panic('snapshot missing') }
	assert latest.strong_count() == 2
	weak := latest.downgrade()
	report := diagnostics.report()
	assert latest.strong_count() == 3
	encoded := report.to_json().json_str()
	assert encoded.contains('schema_version')
	assert latest.strong_count() == 3
	history := diagnostics.history()
	assert latest.strong_count() == 4
	assert history.len == 1
	// Explicit consumption also checks that the returned collection releases
	// every Arc; current V omits automatic destruction of some bare array locals.
	drop_owned(history)
	return weak
}

fn test_snapshot_queries_clone_only_retained_owners() {
	host := mock()
	weak := snapshot_without_retained_owners(&host)
	assert weak.upgrade() == none
}
