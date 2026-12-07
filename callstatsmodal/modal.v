// SPDX-License-Identifier: GPL-3.0-or-later
module callstatsmodal
import sync.arc
import json2
import math

pub const webrtc_audio_samples_per_millisecond = 48.0
pub const playback_frame_duration_milliseconds = u64(10)
pub enum ConnectionQuality { excellent good poor lost }
pub enum Color { success warning error muted }
pub enum RoomEvent { joined left other }
pub struct Rating {
pub:
	text string
	color Color
}
pub struct CallStats {
pub:
	connection_quality ?ConnectionQuality
	effective_quality ?ConnectionQuality
	latency_ms ?f64
	jitter_ms ?f64
	packet_loss_pct ?f64
	input_lag_ms ?u64
}
pub struct RemoteAudioDiagnostics {
pub:
	participant_id string
	participant_name string @[json: '-']
	track_id string
	packets_received u64
	packets_lost i64
	packet_loss_pct ?f64
	jitter_ms f64
	jitter_buffer_delay_ms ?f64
	concealed_samples u64
	concealment_events u64
	inserted_samples_for_deceleration u64
	removed_samples_for_acceleration u64
	frames_received u64
	frames_dropped u64
	queue_underflows u64
	current_queue_depth u64
	maximum_queue_depth u64
}
pub fn (audio &RemoteAudioDiagnostics) clone() RemoteAudioDiagnostics {
	return RemoteAudioDiagnostics{participant_id: audio.participant_id.clone(), participant_name: audio.participant_name.clone(), track_id: audio.track_id.clone(),
		packets_received: audio.packets_received, packets_lost: audio.packets_lost, packet_loss_pct: audio.packet_loss_pct, jitter_ms: audio.jitter_ms,
		jitter_buffer_delay_ms: audio.jitter_buffer_delay_ms, concealed_samples: audio.concealed_samples, concealment_events: audio.concealment_events,
		inserted_samples_for_deceleration: audio.inserted_samples_for_deceleration, removed_samples_for_acceleration: audio.removed_samples_for_acceleration,
		frames_received: audio.frames_received, frames_dropped: audio.frames_dropped, queue_underflows: audio.queue_underflows,
		current_queue_depth: audio.current_queue_depth, maximum_queue_depth: audio.maximum_queue_depth}
}
pub struct Snapshot {
pub:
	elapsed_ms u64
	stats CallStats
	remote_audio []RemoteAudioDiagnostics
}
pub fn (snapshot &Snapshot) clone() Snapshot {
	mut audio := []RemoteAudioDiagnostics{}
	for i in 0 .. snapshot.remote_audio.len { audio << snapshot.remote_audio[i].clone() }
	return Snapshot{elapsed_ms: snapshot.elapsed_ms, stats: snapshot.stats, remote_audio: audio}
}
pub struct Diagnostics {
pub:
	id u64
	samples []arc.Arc[Snapshot]
}
pub struct NativeOwner implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
pub fn (mut owner NativeOwner) drop() { owner.release(owner.id) }
pub struct Context {
pub:
	active_call []arc.Arc[NativeOwner]
	diagnostics []arc.Arc[Diagnostics]
	connected bool
	application_version string
	release_channel ?string
	operating_system string
	architecture string
}
pub interface Services {
mut:
	register_show_call_stats()
	new_focus_handle() !arc.Arc[NativeOwner]
	subscribe_active_call(id u64) !arc.Arc[NativeOwner]
	observe_diagnostics(id u64) !arc.Arc[NativeOwner]
	notify()
	dismiss()
	write_clipboard(report string) !
	write_file(path string, report string) !
}
pub struct MissingServices {}
pub fn (mut _ MissingServices) register_show_call_stats() { panic('workspace action adapter unavailable') }
pub fn (mut _ MissingServices) new_focus_handle() !arc.Arc[NativeOwner] { return error('GPUI focus adapter unavailable') }
pub fn (mut _ MissingServices) subscribe_active_call(_ u64) !arc.Arc[NativeOwner] { return error('active-call subscription adapter unavailable') }
pub fn (mut _ MissingServices) observe_diagnostics(_ u64) !arc.Arc[NativeOwner] { return error('diagnostics subscription adapter unavailable') }
pub fn (mut _ MissingServices) notify() { panic('GPUI notify adapter unavailable') }
pub fn (mut _ MissingServices) dismiss() { panic('modal dismissal adapter unavailable') }
pub fn (mut _ MissingServices) write_clipboard(_ string) ! { return error('clipboard adapter unavailable') }
pub fn (mut _ MissingServices) write_file(_ string, _ string) ! { return error('filesystem adapter unavailable') }
pub fn init(mut services Services) { services.register_show_call_stats() }
pub struct CallStatsModal {
mut:
	focus arc.Arc[NativeOwner]
	active_call_subscription []arc.Arc[NativeOwner]
	diagnostics_subscription []arc.Arc[NativeOwner]
}
pub fn new(context &Context, mut services Services) !CallStatsModal {
	mut modal := CallStatsModal{focus: services.new_focus_handle()!}
	if context.active_call.len > 0 {
		modal.active_call_subscription << services.subscribe_active_call(context.active_call[0].get().id)!
		modal.observe_diagnostics(context, mut services)!
	}
	return modal
}
pub fn (mut modal CallStatsModal) observe_diagnostics(context &Context, mut services Services) ! {
	for modal.diagnostics_subscription.len > 0 { drop_owned(modal.diagnostics_subscription.pop()) }
	if context.active_call.len > 0 && context.diagnostics.len > 0 { modal.diagnostics_subscription << services.observe_diagnostics(context.diagnostics[0].get().id)! }
}
pub fn (mut modal CallStatsModal) handle_call_event(event RoomEvent, context &Context, mut services Services) ! {
	match event {
		.joined { modal.observe_diagnostics(context, mut services)! }
		.left { modal.observe_diagnostics(context, mut services)!; services.notify() }
		.other {}
	}
}
pub fn (modal &CallStatsModal) dismiss(mut services Services) { services.dismiss() }
pub fn (modal &CallStatsModal) focus_handle() arc.Arc[NativeOwner] { return modal.focus.clone() }
pub fn call_diagnostics(context &Context) ?arc.Arc[Diagnostics] {
	if context.active_call.len == 0 { return none }
	if context.diagnostics.len > 0 { return context.diagnostics[0].clone() }
	return none
}
pub struct DiagnosticsReport {
pub:
	schema_version u32 = 1
	samples []Snapshot
}
pub struct ExportedCallDiagnostics {
pub:
	application_version string
	release_channel string
	operating_system string
	architecture string
	diagnostics DiagnosticsReport
}
pub fn report(context &Context) ?ExportedCallDiagnostics {
	if context.active_call.len == 0 { return none }
	if context.diagnostics.len > 0 {
		mut samples := []Snapshot{}
		for i in 0 .. context.diagnostics[0].get().samples.len { samples << context.diagnostics[0].get().samples[i].get().clone() }
		return ExportedCallDiagnostics{application_version: context.application_version.clone(),
			release_channel: (context.release_channel or { 'unknown' }).clone(), operating_system: context.operating_system.clone(), architecture: context.architecture.clone(),
			diagnostics: DiagnosticsReport{samples: samples}}
	}
	return none
}
pub struct SerializeTask {
pub:
	report ExportedCallDiagnostics
}
pub fn serialize_report(context &Context) ?SerializeTask {
	value := report(context) or { return none }
	return SerializeTask{report: value}
}
pub fn (task SerializeTask) run() string { return json2.encode(task.report, prettify: true) }
pub fn (modal &CallStatsModal) copy_report(context &Context, mut services Services) ! {
	task := serialize_report(context) or { return }
	services.write_clipboard(task.run())!
}
pub struct SaveTask {
pub:
	report ExportedCallDiagnostics
	default_filename string = 'zed-call-diagnostics.json'
	initial_directory string
}
pub fn (modal &CallStatsModal) save_report(context &Context) ?SaveTask {
	value := report(context) or { return none }
	return SaveTask{report: value}
}
pub fn (task SaveTask) complete(path ?string, mut services Services) ! {
	if destination := path { services.write_file(destination, json2.encode(task.report, prettify: true))! }
}
pub fn quality_label(quality ?ConnectionQuality) Rating {
	if value := quality { return match value {
		.excellent { Rating{'Excellent', .success} }
		.good { Rating{'Good', .success} }
		.poor { Rating{'Poor', .warning} }
		.lost { Rating{'Lost', .error} }
	} }
	return Rating{'—', .muted}
}
pub fn metric_rating(label &string, value_ms f64) Rating {
	if *label == 'Latency' {
		if value_ms < 100 { return Rating{'Normal', .success} }
		if value_ms < 300 { return Rating{'High', .warning} }
		return Rating{'Poor', .error}
	}
	if *label == 'Jitter' {
		if value_ms < 30 { return Rating{'Normal', .success} }
		if value_ms < 75 { return Rating{'High', .warning} }
		return Rating{'Poor', .error}
	}
	return Rating{'Normal', .success}
}
pub fn input_lag_rating(value_ms u64) Rating {
	if value_ms < 20 { return Rating{'Normal', .success} }
	if value_ms < 50 { return Rating{'High', .warning} }
	return Rating{'Poor', .error}
}
pub fn packet_loss_rating(loss_pct f64) Rating {
	if loss_pct < 1 { return Rating{'Normal', .success} }
	if loss_pct < 5 { return Rating{'High', .warning} }
	return Rating{'Poor', .error}
}
fn (audio &RemoteAudioDiagnostics) issue_score() u64 { return audio_issue_score(audio) }
fn saturating_add(a u64, b u64) u64 { return if ~u64(0) - a < b { ~u64(0) } else { a + b } }
fn saturating_frames(frames u64) u64 { return if frames > ~u64(0) / playback_frame_duration_milliseconds { ~u64(0) } else { frames * playback_frame_duration_milliseconds } }
pub fn audio_issue_score(audio &RemoteAudioDiagnostics) u64 {
	mut score := saturating_add(saturating_add(audio.concealment_events, audio.frames_dropped), audio.queue_underflows)
	if loss := audio.packet_loss_pct { if loss >= 1 { score = saturating_add(score, 1) } }
	return score
}
pub fn format_audio_duration(milliseconds f64) string {
	if milliseconds > 0 && milliseconds < 1 { return '<1ms' }
	if milliseconds < 10 && milliseconds != math.trunc(milliseconds) { return '${fixed(milliseconds, 1)}ms' }
	return '${fixed(milliseconds, 0)}ms'
}
pub struct MetricRow {
pub:
	title string
	description string
	rating Rating
	value string
}
pub fn (modal &CallStatsModal) render_metric_row[T](title string, description string, value ?T, format_value fn (T) string, rate fn (T) Rating) MetricRow {
	if present := value { return MetricRow{title: title, description: description, rating: rate(present), value: format_value(present)} }
	return MetricRow{title: title, description: description, rating: Rating{'—', .muted}, value: '—'}
}
pub struct AudioRow {
pub:
	participant string
	identity string
	status Rating
	network string
	repaired string
	playback string
	issue_score u64
}
pub fn (modal &CallStatsModal) render_remote_audio(audio RemoteAudioDiagnostics) AudioRow {
	score := audio_issue_score(&audio)
	status := if score > 0 { Rating{'Affected', .warning} } else { Rating{'Healthy', .success} }
	loss := if value := audio.packet_loss_pct { '${fixed(value, 1)}%' } else { '—' }
	delay := if value := audio.jitter_buffer_delay_ms { '${fixed(value, 1)}ms' } else { '—' }
	repaired := format_audio_duration(f64(audio.concealed_samples) / webrtc_audio_samples_per_millisecond)
	starved := format_audio_duration(f64(saturating_frames(audio.queue_underflows)))
	dropped := format_audio_duration(f64(saturating_frames(audio.frames_dropped)))
	buffered := format_audio_duration(f64(saturating_frames(audio.current_queue_depth)))
	peak := format_audio_duration(f64(saturating_frames(audio.maximum_queue_depth)))
	events := if audio.concealment_events == 1 { 'event' } else { 'events' }
	return AudioRow{participant: audio.participant_name.clone(), identity: '${audio.participant_id} · ${audio.track_id}', status: status,
		network: 'Loss ${loss} · jitter ${fixed(audio.jitter_ms, 1)}ms · jitter buffer ${delay}',
		repaired: 'WebRTC repaired ${repaired} in ${audio.concealment_events} ${events}',
		playback: 'Local playback starved for ${starved} · dropped ${dropped} · buffered ${buffered} (peak ${peak})', issue_score: score}
}
pub struct ModalRender {
pub:
	title string = 'Call Diagnostics'
	key_context string = 'CallStatsModal'
	quality Rating
	message string
	summary string
	metrics []MetricRow
	audio []AudioRow
	awaiting_audio bool
	show_report_buttons bool
	width_rems f32 = 36
	max_height_rems f32 = 42
	scroll_max_height_rems f32 = 32
	copy_label string = 'Copy Report'
	save_label string = 'Save Report…'
	focus arc.Arc[NativeOwner]
}
fn milliseconds(value f64) string { return '${fixed(value, 0)}ms' }
fn percentage(value f64) string { return '${fixed(value, 1)}%' }
fn input_milliseconds(value u64) string { return '${value}ms' }
fn latency_rating(value f64) Rating { label := 'Latency'; return metric_rating(&label, value) }
fn jitter_rating(value f64) Rating { label := 'Jitter'; return metric_rating(&label, value) }
pub fn (modal &CallStatsModal) render(context &Context) ModalRender {
	mut count := 0
	mut retained_ms := u64(0)
	mut recent := 0
	mut stats := CallStats{}
	mut audio := []RemoteAudioDiagnostics{}
	if context.active_call.len > 0 {
		if context.diagnostics.len > 0 {
			count = context.diagnostics[0].get().samples.len
			if count > 0 {
				first := context.diagnostics[0].get().samples[0].get().elapsed_ms
				last := context.diagnostics[0].get().samples[count - 1].get().elapsed_ms
				if last >= first { retained_ms = last - first }
				start := if count > 60 { count - 60 } else { 0 }
				for i in start .. count {
					for j in 0 .. context.diagnostics[0].get().samples[i].get().remote_audio.len {
						if audio_issue_score(&context.diagnostics[0].get().samples[i].get().remote_audio[j]) > 0 { recent++; break }
					}
				}
				stats = context.diagnostics[0].get().samples[count - 1].get().stats
				for i in 0 .. context.diagnostics[0].get().samples[count - 1].get().remote_audio.len { audio << context.diagnostics[0].get().samples[count - 1].get().remote_audio[i].clone() }
			}
		}
	}
	mut order := []int{}
	for i in 0 .. audio.len {
		mut at := order.len
		for j in 0 .. order.len { if audio[i].issue_score() > audio[order[j]].issue_score() { at = j; break } }
		order.insert(at, i)
	}
	mut rendered_audio := []AudioRow{}
	for i in order { rendered_audio << modal.render_remote_audio(audio[i].clone()) }
	mut metrics := []MetricRow{}
	if count > 0 {
		metrics << modal.render_metric_row[f64]('Latency', 'Time for data to travel to the server', stats.latency_ms, milliseconds, latency_rating)
		metrics << modal.render_metric_row[f64]('Jitter', 'Variance or fluctuation in latency', stats.jitter_ms, milliseconds, jitter_rating)
		metrics << modal.render_metric_row[f64]('Packet loss', 'Amount of data lost during transfer', stats.packet_loss_pct, percentage, packet_loss_rating)
		metrics << modal.render_metric_row[u64]('Input lag', 'Delay from audio capture to WebRTC', stats.input_lag_ms, input_milliseconds, input_lag_rating)
	}
	return ModalRender{quality: quality_label(stats.connection_quality),
		message: if count == 0 { 'No call diagnostics available' } else if !context.connected { 'Showing diagnostics from the most recent call' } else { '' },
		summary: if count > 0 { '${count} samples · ${fixed(f64(retained_ms) / 1000, 0)}s retained · ${recent} affected intervals in the last 60s' } else { '' },
		metrics: metrics, audio: rendered_audio, awaiting_audio: count > 0 && audio.len == 0, show_report_buttons: count > 0, focus: modal.focus.clone()}
}

// C's bounded fixed formatter preserves IEEE nearest-even formatting at ties,
// matching Rust's Display precision (V's interpolator rounds half upward).
fn fixed(value f64, precision int) string {
	mut buffer := []u8{len: 768}
	count := unsafe { C.snprintf(&char(buffer.data), u32(buffer.len), c'%.*f', precision, value) }
	assert count >= 0 && count < buffer.len
	return buffer[..count].bytestr()
}
