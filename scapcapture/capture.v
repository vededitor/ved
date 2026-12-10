// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/gpui/src/platform/scap_screen_capture.rs at 1ee5d079.
module scapcapture

import sync.arc

pub struct Size { pub: width int height int }
pub struct Display implements IClone { pub: id u64 title string width int height int }
pub enum TargetKind { display window }
pub struct Target implements IClone { pub: kind TargetKind display Display }
pub enum FrameKind { yuv rgb rgbx xbgr bgrx bgr0 bgra }
pub struct Frame implements IClone { pub: kind FrameKind width int height int bytes []u8 }
pub struct Metadata implements IClone { pub: resolution Size label ?string is_main ?bool id u64 }
pub struct CaptureOptions implements IClone {
pub:
 fps int = 60
 show_cursor bool = true
 show_highlight bool = true
 output_type FrameKind = .yuv
 captured_resolution bool = true
 crop_area ?Size
 target ?Target
 excluded_targets ?[]Target
}
// SCAP is an external native dependency. Each capturer owns one handle and the
// static callbacks operate on that handle, without borrowed closure captures.
pub struct Capturer implements Owned, Drop {
pub:
 handle u64
 begin fn (u64) @[required]
 next fn (u64) !Frame @[required]
 selected fn (u64) ?Target @[required]
 stop fn (u64) @[required]
 release fn (u64) @[required]
mut:
 active bool
 valid bool = true
}
pub fn (mut capturer Capturer) start_capture() { capturer.begin(capturer.handle); capturer.active = true }
pub fn (capturer &Capturer) next_frame() !Frame { return capturer.next(capturer.handle) }
pub fn (mut capturer Capturer) stop_capture() { if capturer.active { capturer.active = false; capturer.stop(capturer.handle) } }
pub fn (mut capturer Capturer) drop() {
 if !capturer.valid { return }; capturer.valid = false
 capturer.stop_capture()
 capturer.release(capturer.handle)
}
fn (mut capturer Capturer) move_out() Capturer {
 assert capturer.valid, 'capture handle already moved'
 moved := Capturer{handle: capturer.handle, begin: capturer.begin, next: capturer.next, selected: capturer.selected, stop: capturer.stop, release: capturer.release, active: capturer.active}
 capturer.valid = false
 capturer.active = false
 return moved
}
pub struct CaptureApi implements Drop {
pub:
 context u64
 enumerate fn (u64) ![]Target @[required]
 build fn (u64, CaptureOptions) !Capturer @[required]
 release fn (u64) @[required]
mut:
 dropped bool
}
pub fn (mut api CaptureApi) drop() { if api.dropped { return }; api.dropped = true; api.release(api.context) }
pub struct CaptureHost implements IClone, Drop {
 owner arc.Arc[CaptureApi]
mut:
 dropped bool
}
pub fn capture_host(api CaptureApi) CaptureHost { return CaptureHost{owner: arc.new(api)} }
pub fn (host &CaptureHost) clone() CaptureHost { return CaptureHost{owner: host.owner.clone()} }
pub fn (mut host CaptureHost) drop() { if host.dropped { return }; host.dropped = true; host.owner.drop() }
pub fn new_scap_capturer(host &CaptureHost, target ?Target) !Capturer {
 api := host.owner.get()
 return api.build(api.context, CaptureOptions{target: target})
}

pub struct ScapCaptureSource implements IClone {
pub:
 target Display
 resolution Size
 host CaptureHost
}
struct DefaultCapture implements Drop {
 used arc.Atomic[bool]
mut:
 capturer Capturer
 dropped bool
}
fn (mut state DefaultCapture) drop() {
 if state.dropped { return }; state.dropped = true
 state.capturer.drop()
 state.used.drop()
}
pub struct ScapDefaultTargetCaptureSource implements IClone {
 owner arc.Arc[DefaultCapture]
pub:
 target Display
 resolution Size
}
pub type CaptureSource = ScapCaptureSource | ScapDefaultTargetCaptureSource
pub fn get_screen_targets(host &CaptureHost) ![]CaptureSource {
 api := host.owner.get()
 targets := api.enumerate(api.context)!
 mut sources := []CaptureSource{}
 for target in targets {
  if target.kind != .display { continue }
  sources << CaptureSource(ScapCaptureSource{target: target.display.clone(), resolution: Size{width: target.display.width, height: target.display.height}, host: host.clone()})
 }
 return sources
}
pub fn start_default_target_screen_capture(host &CaptureHost) ![]CaptureSource {
 mut capturer := new_scap_capturer(host, none)!
 capturer.start_capture()
 first := capturer.next_frame() or {
  capturer.drop()
  return error('Failed to get first frame of screenshare to get the size.: ${err}')
 }
 resolution := frame_size(&first)
 target := capturer.selected(capturer.handle) or {
  capturer.drop()
  return error('Unable to determine the target display.')
 }
 if target.kind != .display {
  capturer.drop()
  return error('The screen capture source is not a display')
 }
 owner := arc.new(DefaultCapture{used: arc.new_atomic(false), capturer: capturer})
 return [CaptureSource(ScapDefaultTargetCaptureSource{owner: owner, target: target.display.clone(), resolution: resolution})]
}
pub fn (source &ScapCaptureSource) metadata() Metadata {
 return Metadata{resolution: source.resolution, label: source.target.title.clone(), id: source.target.id}
}
pub fn (source &ScapDefaultTargetCaptureSource) metadata() Metadata {
 return Metadata{resolution: source.resolution, id: source.target.id}
}

pub struct CallbackApi implements Drop {
pub:
 context u64
 frame fn (u64, Frame) @[required]
 release fn (u64) @[required]
mut:
 dropped bool
}
pub fn (mut api CallbackApi) drop() { if api.dropped { return }; api.dropped = true; api.release(api.context) }
pub struct FrameCallback implements IClone, Drop {
 owner arc.Arc[CallbackApi]
mut:
 dropped bool
}
pub fn frame_callback(api CallbackApi) FrameCallback { return FrameCallback{owner: arc.new(api)} }
pub fn (callback &FrameCallback) clone() FrameCallback { return FrameCallback{owner: callback.owner.clone()} }
pub fn (mut callback FrameCallback) drop() { if callback.dropped { return }; callback.dropped = true; callback.owner.drop() }
fn (callback &FrameCallback) call(frame Frame) { api := callback.owner.get(); api.frame(api.context, frame) }

pub struct ScapStream implements Owned, Drop {
 cancel arc.Atomic[bool]
pub:
 display Display
 resolution Size
mut:
 dropped bool
}
pub fn (stream &ScapStream) metadata() Metadata {
 return Metadata{resolution: stream.resolution, label: stream.display.title.clone(), id: stream.display.id}
}
pub fn (mut stream ScapStream) drop() {
 if stream.dropped { return }; stream.dropped = true
 stream.cancel.store(true)
 stream.cancel.drop()
}
pub interface StreamSink {
mut:
 publish(stream ScapStream) bool
 log_error(message string)
}
// This is the blocking worker body, invoked by ui2's background executor.
pub fn run_capture(mut capturer Capturer, display Display, callback FrameCallback, mut sink StreamSink) {
 cancel := arc.new_atomic(false)
 resolution := Size{width: display.width, height: display.height}
 stream := ScapStream{cancel: cancel.clone(), display: display, resolution: resolution}
 if !sink.publish(stream) { capturer.drop(); return }
 for !cancel.load() {
  frame := capturer.next_frame() or { sink.log_error('Halting screen capture due to error: ${err}'); break }
  callback.call(frame)
 }
 capturer.stop_capture()
}
pub fn frame_size(frame &Frame) Size {
 // All seven SCAP layouts carry width and height; byte layout does not alter size.
 match frame.kind { .yuv, .rgb, .rgbx, .xbgr, .bgrx, .bgr0, .bgra { return Size{width: frame.width, height: frame.height} } }
}

pub struct SourcesJob {
 host CaptureHost
 default_target bool
}
pub fn (job &SourcesJob) run() ![]CaptureSource {
 return if job.default_target { start_default_target_screen_capture(&job.host) } else { get_screen_targets(&job.host) }
}
pub struct ExplicitStream implements Owned {
 host CaptureHost
 display Display
 callback FrameCallback
}
pub struct StartedStream implements Owned {
 display Display
 callback FrameCallback
mut:
 capturer Capturer
}
pub type StreamJob = ExplicitStream | StartedStream
pub fn (mut job StreamJob) run(mut sink StreamSink) ! {
 match mut job {
  ExplicitStream {
   mut capturer := new_scap_capturer(&job.host, Target{kind: .display, display: job.display.clone()})!
   capturer.start_capture()
   run_capture(mut capturer, job.display.clone(), job.callback.clone(), mut sink)
  }
  StartedStream { run_capture(mut job.capturer, job.display.clone(), job.callback.clone(), mut sink) }
 }
}
pub enum TaskStatus { pending ready failed canceled }
pub struct SourcesPoll { pub: status TaskStatus sources []CaptureSource failure string }
pub struct StreamPoll { pub: status TaskStatus stream ?ScapStream failure string }
pub struct SourcesRequest implements Owned, Drop {
pub:
 handle u64
 poll_fn fn (u64) SourcesPoll @[required]
 release fn (u64) @[required]
mut:
 dropped bool
}
pub fn (request &SourcesRequest) poll() SourcesPoll { return request.poll_fn(request.handle) }
pub fn (mut request SourcesRequest) drop() { if request.dropped { return }; request.dropped = true; request.release(request.handle) }
pub struct StreamRequest implements Owned, Drop {
pub:
 handle u64
 poll_fn fn (u64) StreamPoll @[required]
 release fn (u64) @[required]
mut:
 dropped bool
}
pub fn (request &StreamRequest) poll() StreamPoll { return request.poll_fn(request.handle) }
pub fn (mut request StreamRequest) drop() { if request.dropped { return }; request.dropped = true; request.release(request.handle) }
// Exact scheduling/oneshot delivery is a missing ui2 integration boundary.
// The executor must run Jobs on worker threads, retain early completions,
// publish stream handles before reading frames, and relay on the UI thread.
pub interface Ui2Executor {
mut:
 spawn_sources(job SourcesJob) !SourcesRequest
 spawn_stream(job StreamJob) !StreamRequest
 foreground_sources(request SourcesRequest) !SourcesRequest
 foreground_stream(request StreamRequest) !StreamRequest
}
pub fn scap_screen_sources(host CaptureHost, mut executor Ui2Executor) !SourcesRequest {
 request := executor.spawn_sources(SourcesJob{host: host})!
 return to_dyn_screen_capture_sources(request, mut executor)
}
pub fn start_scap_default_target_source(host CaptureHost, mut executor Ui2Executor) !SourcesRequest {
 request := executor.spawn_sources(SourcesJob{host: host, default_target: true})!
 return to_dyn_screen_capture_sources(request, mut executor)
}
pub fn (source &ScapCaptureSource) stream(callback FrameCallback, mut executor Ui2Executor) !StreamRequest {
 request := executor.spawn_stream(StreamJob(ExplicitStream{host: source.host.clone(), display: source.target.clone(), callback: callback}))!
 return to_dyn_screen_capture_stream(request, mut executor)
}
pub fn (source &ScapDefaultTargetCaptureSource) stream(callback FrameCallback, mut executor Ui2Executor) !StreamRequest {
 if !source.owner.get().used.compare_and_swap(false, true) { return error("Can't call ScapDefaultTargetCaptureSource::stream multiple times.") }
 // The successful atomic claim gives this call sole access to the native owner.
 mut state := unsafe { source.owner.get() }
 capturer := state.capturer.move_out()
 request := executor.spawn_stream(StreamJob(StartedStream{capturer: capturer, display: source.target.clone(), callback: callback}))!
 return to_dyn_screen_capture_stream(request, mut executor)
}
pub fn to_dyn_screen_capture_sources(request SourcesRequest, mut executor Ui2Executor) !SourcesRequest { return executor.foreground_sources(request) }
pub fn to_dyn_screen_capture_stream(request StreamRequest, mut executor Ui2Executor) !StreamRequest { return executor.foreground_stream(request) }
