// SPDX-License-Identifier: Apache-2.0
module scapcapture

__global builds int
__global starts int
__global stops int
__global releases int
__global frames int
__global next_count int
__global selected_kind TargetKind
__global fail_first bool
fn release_api(_ u64) {}
fn enumerate(_ u64) ![]Target {
 return [Target{kind: .window, display: Display{id: 1}}, Target{kind: .display, display: Display{id: 2, title: 'Display', width: 1920, height: 1080}}]
}
fn native_begin(_ u64) { starts++ }
fn native_next(_ u64) !Frame {
 next_count++
 if fail_first || next_count > 3 { return error('end') }
 return Frame{kind: .bgra, width: 777, height: 555, bytes: [u8(1), 2, 3, 4]}
}
fn native_target(_ u64) ?Target { return Target{kind: selected_kind, display: Display{id: 2, title: 'Display', width: 1920, height: 1080}} }
fn native_stop(_ u64) { stops++ }
fn native_release(_ u64) { releases++ }
fn native_build(_ u64, options CaptureOptions) !Capturer {
 assert options.fps == 60 && options.show_cursor && options.show_highlight
 assert options.output_type == .yuv && options.captured_resolution
 assert options.crop_area == none && options.excluded_targets == none
 builds++
 return Capturer{handle: 7, begin: native_begin, next: native_next, selected: native_target, stop: native_stop, release: native_release}
}
fn host() CaptureHost { return capture_host(CaptureApi{context: 1, enumerate: enumerate, build: native_build, release: release_api}) }
fn receive_frame(_ u64, frame Frame) { assert frame.kind == .bgra; frames++ }
fn callback() FrameCallback { return frame_callback(CallbackApi{context: 1, frame: receive_frame, release: release_api}) }
fn reset() { builds = 0; starts = 0; stops = 0; releases = 0; frames = 0; next_count = 0; selected_kind = .display; fail_first = false }
struct Sink {
 cancel_immediately bool
 reject bool
mut:
 stream ?ScapStream
 errors []string
}
fn (mut sink Sink) publish(stream ScapStream) bool {
 if sink.cancel_immediately || sink.reject {
  mut owned := stream
  owned.drop()
  return !sink.reject
 }
 sink.stream = stream
 return true
}
fn (mut sink Sink) log_error(message string) { sink.errors << message }
fn test_display_filter_metadata_and_all_frame_dimensions() {
 reset()
 native := host()
 sources := get_screen_targets(&native) or { panic(err) }
 assert sources.len == 1
 {
  source := sources[0] as ScapCaptureSource
  metadata := source.metadata()
  assert metadata.id == 2 && metadata.resolution.width == 1920
  assert metadata.label or { '' } == 'Display'
  assert metadata.is_main == none
 }
 for kind in [FrameKind.yuv, .rgb, .rgbx, .xbgr, .bgrx, .bgr0, .bgra] {
  frame := Frame{kind: kind, width: 30, height: 40}
  assert frame_size(&frame) == Size{width: 30, height: 40}
 }
}
fn test_capture_publishes_before_frames_and_stops_after_error() {
 reset()
 native := host()
 mut capturer := new_scap_capturer(&native, none) or { panic(err) }
 capturer.start_capture()
 mut sink := Sink{}
 run_capture(mut capturer, Display{id: 1, title: 'D', width: 10, height: 20}, callback(), mut sink)
 assert frames == 3 && starts == 1 && stops == 1
 assert sink.errors == ['Halting screen capture due to error: end']
 if stream := sink.stream { assert stream.metadata().resolution == Size{width: 10, height: 20} } else { assert false }
 capturer.drop()
 assert releases == 1 && stops == 1
}
fn test_stream_drop_cancels_before_first_frame_and_rejected_receiver_releases() {
 reset()
 native := host()
 mut first := new_scap_capturer(&native, none) or { panic(err) }
 first.start_capture()
 mut canceled := Sink{cancel_immediately: true}
 run_capture(mut first, Display{}, callback(), mut canceled)
 assert frames == 0 && stops == 1
 first.drop()
 mut second := new_scap_capturer(&native, none) or { panic(err) }
 second.start_capture()
 mut rejected := Sink{reject: true}
 run_capture(mut second, Display{}, callback(), mut rejected)
 assert frames == 0 && stops == 2 && releases == 2
}
fn pending_sources(_ u64) SourcesPoll { return SourcesPoll{status: .pending} }
fn pending_stream(_ u64) StreamPoll { return StreamPoll{status: .pending} }
struct Executor { mut: sources []SourcesJob streams []StreamJob source_relays int stream_relays int }
fn (mut executor Executor) spawn_sources(job SourcesJob) !SourcesRequest {
 executor.sources << job
 return SourcesRequest{handle: 1, poll_fn: pending_sources, release: release_api}
}
fn (mut executor Executor) spawn_stream(job StreamJob) !StreamRequest {
 executor.streams << job
 return StreamRequest{handle: 2, poll_fn: pending_stream, release: release_api}
}
fn (mut executor Executor) foreground_sources(request SourcesRequest) !SourcesRequest { executor.source_relays++; return request }
fn (mut executor Executor) foreground_stream(request StreamRequest) !StreamRequest { executor.stream_relays++; return request }
fn test_ui2_jobs_defer_blocking_work_and_default_stream_is_single_use() {
 reset()
 mut executor := Executor{}
 request := scap_screen_sources(host(), mut executor) or { panic(err) }
 assert request.poll().status == .pending
 assert builds == 0 && executor.source_relays == 1
 sources := executor.sources[0].run() or { panic(err) }
 source := sources[0] as ScapCaptureSource
 stream_request := source.stream(callback(), mut executor) or { panic(err) }
 assert stream_request.poll().status == .pending
 assert builds == 0
 mut sink := Sink{cancel_immediately: true}
 executor.streams[0].run(mut sink) or { panic(err) }
 assert builds == 1 && starts == 1 && frames == 0
 reset()
 native := host()
 defaults := start_default_target_screen_capture(&native) or { panic(err) }
 default_source := defaults[0] as ScapDefaultTargetCaptureSource
 assert default_source.metadata().label == none
 assert default_source.metadata().resolution == Size{width: 777, height: 555}
 assert starts == 1 && next_count == 1
 _ := default_source.stream(callback(), mut executor) or { panic(err) }
 if _ := default_source.stream(callback(), mut executor) { assert false } else { assert err.msg().contains('multiple times') }
 executor.streams[1].run(mut sink) or { panic(err) }
 assert starts == 1
}
fn test_default_first_frame_and_non_display_errors_cleanup() {
 reset()
 native := host()
 fail_first = true
 if _ := start_default_target_screen_capture(&native) { assert false } else { assert err.msg().contains('Failed to get first frame') }
 assert stops == 1 && releases == 1
 fail_first = false
 next_count = 0
 selected_kind = .window
 if _ := start_default_target_screen_capture(&native) { assert false } else { assert err.msg() == 'The screen capture source is not a display' }
 assert stops == 2 && releases == 2
}
