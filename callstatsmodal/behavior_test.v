// vtest vflags: -ownership
module callstatsmodal
import sync.arc
import json2

fn release_handle(_ u64) {}
fn native(id u64) arc.Arc[NativeOwner] { return arc.new(NativeOwner{id: id, release: release_handle}) }
struct TestServices {
mut:
 notifications int
 dismissals int
 registrations int
 subscriptions []u64
 clipboard string
 path string
 contents string
}
fn (mut s TestServices) register_show_call_stats() { s.registrations++ }
fn (mut s TestServices) new_focus_handle() !arc.Arc[NativeOwner] { return native(1) }
fn (mut s TestServices) subscribe_active_call(id u64) !arc.Arc[NativeOwner] { s.subscriptions << id; return native(id + 10) }
fn (mut s TestServices) observe_diagnostics(id u64) !arc.Arc[NativeOwner] { s.subscriptions << id; return native(id + 20) }
fn (mut s TestServices) notify() { s.notifications++ }
fn (mut s TestServices) dismiss() { s.dismissals++ }
fn (mut s TestServices) write_clipboard(report string) ! { s.clipboard = report }
fn (mut s TestServices) write_file(path string, report string) ! { s.path = path; s.contents = report }
fn sample_context() Context {
 return Context{active_call: [native(4)], diagnostics: [arc.new(Diagnostics{id: 5, samples: [
  arc.new(Snapshot{elapsed_ms: 1000, remote_audio: [RemoteAudioDiagnostics{participant_id: 'participant-1', participant_name: 'Alice', track_id: 'audio-1', concealment_events: 1}]}),
  arc.new(Snapshot{elapsed_ms: 3500, stats: CallStats{connection_quality: .good, latency_ms: 100, jitter_ms: 75, input_lag_ms: 20, packet_loss_pct: 0.5}, remote_audio: [RemoteAudioDiagnostics{participant_id: 'participant-2', participant_name: 'Bob', track_id: 'audio-2'}, RemoteAudioDiagnostics{participant_id: 'participant-1', participant_name: 'Alice', track_id: 'audio-1', concealment_events: 1, concealed_samples: 24, queue_underflows: 2}]}),
 ]})], application_version: '0.1', operating_system: 'linux', architecture: 'x86_64'}
}
fn test_quality_thresholds_duration_formatting_and_saturation() {
 assert quality_label(.excellent).text == 'Excellent' && quality_label(.good).color == .success
 assert quality_label(.poor).color == .warning && quality_label(.lost).color == .error
 assert quality_label(none).text == '—'
 latency := 'Latency'; jitter := 'Jitter'; unknown := 'Unknown'
 assert metric_rating(&latency, 99.9).text == 'Normal'
 assert metric_rating(&latency, 100).text == 'High' && metric_rating(&latency, 300).text == 'Poor'
 assert metric_rating(&jitter, 29.9).text == 'Normal' && metric_rating(&jitter, 30).text == 'High' && metric_rating(&jitter, 75).text == 'Poor'
 assert metric_rating(&unknown, 1000).text == 'Normal'
 assert input_lag_rating(19).text == 'Normal' && input_lag_rating(20).text == 'High' && input_lag_rating(50).text == 'Poor'
 assert packet_loss_rating(0.9).text == 'Normal' && packet_loss_rating(1).text == 'High' && packet_loss_rating(5).text == 'Poor'
 assert format_audio_duration(0.5) == '<1ms' && format_audio_duration(1.5) == '1.5ms'
 assert format_audio_duration(9) == '9ms' && format_audio_duration(10.5) == '10ms' && format_audio_duration(0) == '0ms'
 assert audio_issue_score(&RemoteAudioDiagnostics{concealment_events: ~u64(0), frames_dropped: 10}) == ~u64(0)
 assert saturating_frames(~u64(0)) == ~u64(0)
}
fn test_render_sorts_affected_audio_and_reports_retained_window() {
 context := sample_context()
 mut services := TestServices{}
 modal := new(&context, mut services)!
 model := modal.render(&context)
 assert model.show_report_buttons && model.metrics.len == 4 && model.quality.text == 'Good'
 assert model.message == 'Showing diagnostics from the most recent call'
 assert model.summary.contains('2 samples') && model.summary.contains('2 affected intervals')
 assert model.audio[0].participant == 'Alice' && model.audio[0].issue_score == 3
 assert model.audio[1].status.text == 'Healthy'
 assert model.audio[0].repaired == 'WebRTC repaired <1ms in 1 event'
 assert model.audio[0].playback.contains('starved for 20ms')
 assert model.metrics[0].rating.text == 'High' && model.metrics[1].rating.text == 'Poor'
 assert model.metrics[2].value == '0.5%' && model.metrics[3].value == '20ms'
 empty := modal.render(&Context{})
 assert empty.message == 'No call diagnostics available' && !empty.show_report_buttons
 assert modal.focus_handle().get().id == 1
}
fn test_reports_keep_schema_and_redact_participant_names() {
 context := sample_context()
 mut services := TestServices{}
 modal := new(&context, mut services)!
 modal.copy_report(&context, mut services)!
 assert services.clipboard.contains('"schema_version": 1')
 assert !services.clipboard.contains('Alice') && !services.clipboard.contains('participant_name')
 decoded := json2.decode[ExportedCallDiagnostics](services.clipboard)!
 assert decoded.release_channel == 'unknown' && decoded.diagnostics.samples.len == 2
 assert decoded.diagnostics.samples[1].elapsed_ms == 3500
 assert (decoded.diagnostics.samples[1].stats.connection_quality or { ConnectionQuality.lost }) == .good
 save := modal.save_report(&context) or { panic('save task missing') }
 assert save.default_filename == 'zed-call-diagnostics.json'
 save.complete('/chosen/report.json'.to_owned(), mut services)!
 assert services.path == '/chosen/report.json' && services.contents == services.clipboard
 canceled := modal.save_report(&context) or { panic('save task missing') }
 canceled.complete(none, mut services)!
 assert services.path == '/chosen/report.json'
 assert report(&Context{}) == none && serialize_report(&Context{}) == none
}
fn test_room_events_rewire_diagnostics_and_notify_only_on_leave() {
 context := sample_context()
 mut services := TestServices{}
 init(mut services)
 mut modal := new(&context, mut services)!
 assert services.registrations == 1 && services.subscriptions == [u64(4), 5]
 modal.handle_call_event(.other, &context, mut services)!
 assert services.subscriptions.len == 2
 modal.handle_call_event(.joined, &context, mut services)!
 assert services.subscriptions.len == 3 && services.notifications == 0
 modal.handle_call_event(.left, &Context{}, mut services)!
 assert services.notifications == 1
 modal.dismiss(mut services)
 assert services.dismissals == 1
}
