// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/call/src/call_impl/diagnostics.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module calldiagnostics

import json2
import sync.arc

pub const max_history_samples = 60

pub enum ConnectionQuality {
	excellent
	good
	poor
	lost
}

pub struct DurationDTO implements Copy {
pub:
	nanoseconds u64
}

pub struct ConnectionQualityDTO implements Copy {
pub:
	value ConnectionQuality
}

pub fn (duration DurationDTO) serialize() json2.Any {
	return json2.Any(duration.nanoseconds / 1000000)
}

pub fn (quality ConnectionQualityDTO) serialize() json2.Any {
	return json2.Any(quality.value.str())
}

pub struct CallStats implements Copy {
pub:
	connection_quality ?ConnectionQualityDTO
	effective_quality  ?ConnectionQualityDTO
	latency_ms         ?f64
	jitter_ms          ?f64
	packet_loss_pct    ?f64
	input_lag          ?DurationDTO
}

pub struct RemoteAudioPlaybackStats implements Copy {
pub:
	frames_received     u64
	frames_dropped      u64
	queue_underflows    u64
	current_queue_depth u64
	maximum_queue_depth u64
}

pub struct RemoteAudioDiagnostics implements IClone {
pub:
	participant_id                    string
	participant_name                  string
	track_id                          string
	packets_received                  u64
	packets_lost                      i64
	packet_loss_pct                   ?f64
	jitter_ms                         f64
	jitter_buffer_delay_ms            ?f64
	concealed_samples                 u64
	concealment_events                u64
	inserted_samples_for_deceleration u64
	removed_samples_for_acceleration  u64
	frames_received                   u64
	frames_dropped                    u64
	queue_underflows                  u64
	current_queue_depth               u64
	maximum_queue_depth               u64
}

pub struct CallDiagnosticsSnapshot {
pub:
	elapsed      DurationDTO
	stats        CallStats
	remote_audio []RemoteAudioDiagnostics
}

pub struct CallDiagnosticsReport {
pub:
	schema_version u32 = 1
	samples        []arc.Arc[CallDiagnosticsSnapshot]
}

pub struct Room {
pub:
	id u64
}

pub struct AudioTrack {
pub:
	track_id     string
	rtc_track_id string
	playback     RemoteAudioPlaybackStats
}

pub struct Participant {
pub:
	user_id  u64
	username string
	tracks   []AudioTrack
}

pub struct RoomSnapshot {
pub:
	connection_quality ConnectionQuality
	input_lag          ?DurationDTO
	participants       []Participant
}

pub enum RtcStatKind {
	other
	candidate_pair
	inbound_rtp
	remote_inbound_rtp
}

pub struct RtcStat {
pub:
	kind                              RtcStatKind
	id                                string
	stream_kind                       string
	track_identifier                  string
	current_round_trip_time           f64
	round_trip_time                   f64
	packets_received                  u64
	packets_lost                      i64
	jitter                            f64
	jitter_buffer_delay               f64
	jitter_buffer_emitted_count       u64
	concealed_samples                 u64
	concealment_events                u64
	inserted_samples_for_deceleration u64
	removed_samples_for_acceleration  u64
}

pub struct SessionStats {
pub:
	publisher_stats  []RtcStat
	subscriber_stats []RtcStat
}

pub struct TrackContext {
pub:
	participant_id   string
	participant_name string
	track_id         string
	rtc_track_id     string
	playback         RemoteAudioPlaybackStats
}

pub struct InboundCounters implements Copy {
pub:
	packets_received                  u64
	packets_lost                      i64
	jitter_buffer_delay               f64
	jitter_buffer_emitted_count       u64
	concealed_samples                 u64
	concealment_events                u64
	inserted_samples_for_deceleration u64
	removed_samples_for_acceleration  u64
	playback                          RemoteAudioPlaybackStats
}

pub struct ComputedNetworkStats implements Copy {
pub:
	latency_ms      ?f64
	jitter_ms       ?f64
	packet_loss_pct ?f64
}

pub struct PollResult {
pub:
	snapshot         ?CallDiagnosticsSnapshot
	previous_inbound map[string]InboundCounters
}

// A native stats request is cancelled on drop, or released as completed after
// take_stats supplies an answer. The poll loop never keeps a room alive itself.
pub struct StatsTask implements Drop {
pub:
	id      u64
	release fn (u64, bool) = fn (_ u64, _ bool) {}
mut:
	completed bool
	released  bool
}

pub fn (mut task StatsTask) drop() {
	if !task.released && task.id != 0 {
		task.release(task.id, task.completed)
		task.released = true
	}
}

pub fn (mut task StatsTask) finish() {
	task.completed = true
	task.drop()
}

pub struct StatsReply {
pub:
	ready bool
	stats ?SessionStats
}

pub interface Runtime {
	room_snapshot(room &Room) RoomSnapshot
	begin_stats(room &Room) StatsTask
	take_stats(task &StatsTask) StatsReply
	notify()
}

pub struct PendingPoll implements Drop {
mut:
	task               StatsTask
	connection_quality ConnectionQuality
	input_lag          ?DurationDTO
	remote_tracks      []TrackContext
	previous_inbound   map[string]InboundCounters
}

// Explicitly release owned pending storage. Emptying the collections makes
// repeated automatic/manual destruction harmless on current upstream V.
pub fn (mut pending PendingPoll) drop() {
	pending.task.drop()
	pending.remote_tracks = []TrackContext{}
	drop_owned(pending.previous_inbound.move())
}

pub struct CallDiagnostics {
mut:
	current_stats    CallStats
	snapshots        []arc.Arc[CallDiagnosticsSnapshot]
	previous_inbound map[string]InboundCounters
	participant_ids  map[u64]string
	track_ids        map[string]string
	started_at       u64
	room             arc.Weak[Room]
	pending          []PendingPoll
	polling          bool
	next_poll_at     u64
}

pub fn new(room arc.Weak[Room], now_ns u64) CallDiagnostics {
	mut diagnostics := CallDiagnostics{ room: room, started_at: now_ns, next_poll_at: now_ns }
	diagnostics.start_polling()
	return diagnostics
}

pub fn (diagnostics &'a CallDiagnostics) stats['a]() &'a CallStats {
	return &diagnostics.current_stats
}

pub fn (diagnostics &CallDiagnostics) latest() ?arc.Arc[CallDiagnosticsSnapshot] {
	if diagnostics.snapshots.len == 0 { return none }
	sample := &diagnostics.snapshots[diagnostics.snapshots.len - 1]
	return sample.clone()
}

pub fn (diagnostics &CallDiagnostics) history() []arc.Arc[CallDiagnosticsSnapshot] {
	mut retained := []arc.Arc[CallDiagnosticsSnapshot]{cap: diagnostics.snapshots.len}
	for i in 0 .. diagnostics.snapshots.len {
		sample := &diagnostics.snapshots[i]
		retained << sample.clone()
	}
	return retained
}

pub fn (diagnostics &CallDiagnostics) report() CallDiagnosticsReport {
	return CallDiagnosticsReport{ samples: diagnostics.history() }
}

pub fn (mut diagnostics CallDiagnostics) start_polling() { diagnostics.polling = true }

// The foreground host calls advance after stats readiness or the one-second
// timer. This is the source async loop expressed as a cancellable state machine.
pub fn (mut diagnostics CallDiagnostics) advance(now_ns u64, host &Runtime) {
	if !diagnostics.polling { return }
	if diagnostics.pending.len > 0 {
		// Check readiness through a borrow before moving the pending owner.
		// Moving it back in one branch previously suppressed its completion
		// cleanup in the current upstream ownership backend.
		reply := host.take_stats(&diagnostics.pending[0].task)
		if !reply.ready {
			drop_owned(reply)
			return
		}
		mut pending := diagnostics.pending.pop()
		pending.task.finish()
		mut previous := pending.previous_inbound.move()
		mut snapshot := ?CallDiagnosticsSnapshot(none)
		if session := reply.stats {
			computed := compute_network_stats(&session)
			audio, mut next := compute_remote_audio_stats(&session, &pending.remote_tracks, previous.move())
			previous = next.move()
			preliminary := CallStats{ connection_quality: ConnectionQualityDTO{pending.connection_quality}, latency_ms: computed.latency_ms, jitter_ms: computed.jitter_ms, packet_loss_pct: computed.packet_loss_pct, input_lag: pending.input_lag }
			stats := CallStats{ ...preliminary, effective_quality: ConnectionQualityDTO{effective_connection_quality(pending.connection_quality, &preliminary)} }
			snapshot = CallDiagnosticsSnapshot{ elapsed: DurationDTO{now_ns - diagnostics.started_at}, stats: stats, remote_audio: audio }
			drop_owned(session)
		}
		diagnostics.apply_poll_result(PollResult{ snapshot: snapshot, previous_inbound: previous }, host)
		diagnostics.next_poll_at = now_ns + 1000000000
		pending.drop()
		return
	}
	if now_ns < diagnostics.next_poll_at { return }
	mut room := diagnostics.room.upgrade() or {
		diagnostics.polling = false
		return
	}
	diagnostics.pending << diagnostics.poll_stats(room.get(), host)
	// Current V retains the temporary returned-borrow owner unless released
	// explicitly here. This is the Rust Entity argument's end of scope.
	room.drop()
}

// Only the caller holds the temporary upgraded strong owner. The snapshots and
// native request acquire the data they need without retaining the Room entity.
pub fn (mut diagnostics CallDiagnostics) poll_stats(room &Room, host &Runtime) PendingPoll {
	snapshot := host.room_snapshot(room)
	task := host.begin_stats(room)
	mut tracks := []TrackContext{}
	for participant_index in 0 .. snapshot.participants.len {
		participant := &snapshot.participants[participant_index]
		next_participant_number := diagnostics.participant_ids.len + 1
		if participant.user_id !in diagnostics.participant_ids {
			diagnostics.participant_ids[participant.user_id] = 'participant-${next_participant_number}'
		}
		for track_index in 0 .. participant.tracks.len {
			track := &participant.tracks[track_index]
			next_track_number := diagnostics.track_ids.len + 1
			if track.track_id !in diagnostics.track_ids {
				diagnostics.track_ids[track.track_id] = 'audio-track-${next_track_number}'
			}
			track_id := diagnostics.track_ids[track.track_id].clone()
			tracks << TrackContext{ participant_id: diagnostics.participant_ids[participant.user_id].clone(), participant_name: participant.username.clone(), track_id: track_id, rtc_track_id: track.rtc_track_id.clone(), playback: track.playback }
		}
	}
	connection_quality := snapshot.connection_quality
	input_lag := snapshot.input_lag
	drop_owned(snapshot)
	previous := diagnostics.previous_inbound.move()
	return PendingPoll{ task: task, connection_quality: connection_quality, input_lag: input_lag, remote_tracks: tracks, previous_inbound: previous }
}

pub fn (mut diagnostics CallDiagnostics) apply_poll_result(result PollResult, host &Runtime) {
	diagnostics.previous_inbound = result.previous_inbound
	if snapshot := result.snapshot {
		diagnostics.current_stats = snapshot.stats
		if diagnostics.snapshots.len + 1 > max_history_samples { diagnostics.snapshots.delete(0) }
		diagnostics.snapshots << arc.new(snapshot)
		host.notify()
	}
}

pub fn compute_network_stats(stats &SessionStats) ComputedNetworkStats {
	mut metrics := NetworkAccumulator{}
	for i in 0 .. stats.publisher_stats.len {
		extract_metrics(&stats.publisher_stats[i], mut metrics)
	}
	for i in 0 .. stats.subscriber_stats.len {
		extract_metrics(&stats.subscriber_stats[i], mut metrics)
	}
	expected := i64(metrics.received) + metrics.lost
	return ComputedNetworkStats{
		latency_ms:      if value := metrics.min_rtt {
			?f64(value * 1000.0)
		} else {
			none
		}
		jitter_ms:       if value := metrics.max_jitter { ?f64(value * 1000.0) } else { none }
		packet_loss_pct: if expected > 0 {
			?f64(f64(metrics.lost) / f64(expected) * 100.0)
		} else {
			none
		}
	}
}

pub struct NetworkAccumulator {
pub mut:
	min_rtt    ?f64
	max_jitter ?f64
	received   u64
	lost       i64
}

pub fn extract_metrics(stat &RtcStat, mut metrics NetworkAccumulator) {
	match stat.kind {
		.candidate_pair, .remote_inbound_rtp {
			value := if stat.kind == .candidate_pair {
				stat.current_round_trip_time
			} else {
				stat.round_trip_time
			}
			if value > 0 {
				metrics.min_rtt = if current := metrics.min_rtt {
					if current < value { current } else { value }
				} else {
					value
				}
			}
		}
		.inbound_rtp {
			if stat.jitter > 0 {
				metrics.max_jitter = if current := metrics.max_jitter {
					if current > stat.jitter { current } else { stat.jitter }
				} else {
					stat.jitter
				}
			}
			metrics.received += stat.packets_received
			metrics.lost += stat.packets_lost
		}
		else {}
	}
}

// The upstream non-LiveKit platform branch retains its prior map and emits no
// remote data; it is kept separate from the production RTC calculation.
pub fn compute_remote_audio_stats_unavailable(previous map[string]InboundCounters) ([]RemoteAudioDiagnostics, map[string]InboundCounters) {
	return []RemoteAudioDiagnostics{}, previous
}

pub fn extract_metrics_unavailable(stat &RtcStat, mut metrics NetworkAccumulator) {}

fn delta(current u64, previous u64) u64 {
	return if current >= previous { current - previous } else { 0 }
}

fn signed_delta(current i64, previous i64) i64 {
	if previous > 0 && current < i64(-9223372036854775807) - 1 + previous { return 0 }
	if previous < 0 && current > i64(9223372036854775807) + previous { return 0 }
	return current - previous
}

pub fn compute_remote_audio_stats(stats &SessionStats, tracks &[]TrackContext, previous map[string]InboundCounters) ([]RemoteAudioDiagnostics, map[string]InboundCounters) {
	mut diagnostics := []RemoteAudioDiagnostics{}
	mut next := map[string]InboundCounters{}
	for stat_index in 0 .. stats.subscriber_stats.len {
		stat := &stats.subscriber_stats[stat_index]
		if stat.kind != .inbound_rtp || stat.stream_kind != 'audio' { continue }
		for track_index in 0 .. tracks.len {
			track := &(*tracks)[track_index]
			if track.rtc_track_id != stat.track_identifier { continue }
			current := InboundCounters{ packets_received: stat.packets_received, packets_lost: stat.packets_lost, jitter_buffer_delay: stat.jitter_buffer_delay, jitter_buffer_emitted_count: stat.jitter_buffer_emitted_count, concealed_samples: stat.concealed_samples, concealment_events: stat.concealment_events, inserted_samples_for_deceleration: stat.inserted_samples_for_deceleration, removed_samples_for_acceleration: stat.removed_samples_for_acceleration, playback: track.playback }
			old := previous[stat.id] or { current }
			next[stat.id] = current
			received := delta(current.packets_received, old.packets_received)
			lost := signed_delta(current.packets_lost, old.packets_lost)
			positive_loss := if lost > 0 { lost } else { i64(0) }
			expected := f64(received) + f64(positive_loss)
			emitted := delta(current.jitter_buffer_emitted_count, old.jitter_buffer_emitted_count)
			delay := current.jitter_buffer_delay - old.jitter_buffer_delay
			diagnostics << RemoteAudioDiagnostics{
				participant_id:                    track.participant_id.clone()
				participant_name:                  track.participant_name.clone()
				track_id:                          track.track_id.clone()
				packets_received:                  received
				packets_lost:                      lost
				packet_loss_pct:                   if expected > 0 {
					?f64(f64(positive_loss) / expected * 100.0)
				} else {
					none
				}
				jitter_ms:                         stat.jitter * 1000.0
				jitter_buffer_delay_ms:            if emitted > 0 && delay >= 0 {
					?f64(delay / f64(emitted) * 1000.0)
				} else {
					none
				}
				concealed_samples:                 delta(current.concealed_samples, old.concealed_samples)
				concealment_events:                delta(current.concealment_events, old.concealment_events)
				inserted_samples_for_deceleration: delta(current.inserted_samples_for_deceleration, old.inserted_samples_for_deceleration)
				removed_samples_for_acceleration:  delta(current.removed_samples_for_acceleration, old.removed_samples_for_acceleration)
				frames_received:                   delta(current.playback.frames_received, old.playback.frames_received)
				frames_dropped:                    delta(current.playback.frames_dropped, old.playback.frames_dropped)
				queue_underflows:                  delta(current.playback.queue_underflows, old.playback.queue_underflows)
				current_queue_depth:               current.playback.current_queue_depth
				maximum_queue_depth:               current.playback.maximum_queue_depth
			}
			break
		}
	}
	drop_owned(previous)
	return diagnostics, next
}

pub fn metric_quality(value f64, warn_threshold f64, error_threshold f64) ConnectionQuality {
	if value < warn_threshold { return .excellent }
	if value < error_threshold { return .poor }
	return .lost
}

/// Computes the effective connection quality by taking the worst of the
/// LiveKit-reported quality and each individual metric rating.
pub fn effective_connection_quality(livekit_quality ConnectionQuality, stats &CallStats) ConnectionQuality {
	mut worst := livekit_quality
	if latency := stats.latency_ms {
		quality := metric_quality(latency, 100.0, 300.0)
		if int(quality) > int(worst) { worst = quality }
	}
	if jitter := stats.jitter_ms {
		quality := metric_quality(jitter, 30.0, 75.0)
		if int(quality) > int(worst) { worst = quality }
	}
	if loss := stats.packet_loss_pct {
		quality := metric_quality(loss, 1.0, 5.0)
		if int(quality) > int(worst) { worst = quality }
	}
	if lag := stats.input_lag {
		quality := metric_quality(f64(lag.nanoseconds) / 1000000.0, 20.0, 50.0)
		if int(quality) > int(worst) { worst = quality }
	}
	return worst
}
