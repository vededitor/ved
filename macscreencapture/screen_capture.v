// SPDX-License-Identifier: Apache-2.0
// Source: crates/gpui_macos/src/screen_capture.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module macscreencapture

import sync.arc

pub struct SourceMetadata implements IClone {
pub:
 id u64
 label ?string
 is_main ?bool
 width int
 height int
}
pub struct ScreenMeta implements IClone {
pub:
 label string
 // Is this the screen with menu bar?
 is_main bool
}
pub struct Screen { pub: number ?u32 localized_name string }
pub struct DisplayResolution {pub: width int height int}
pub struct NativeDisplay implements Drop {
pub:
 id u32
 width int
 height int
 resolution ?fn (u32) DisplayResolution
 release fn (u32) = noop_release_display
mut:
 released bool
}
fn noop_release_display(_ u32) {}
fn (mut display NativeDisplay) drop() { if !display.released { display.released=true; display.release(display.id) } }
pub struct NativeStream implements Drop {
pub:
 id u64
 release fn (u64) = noop_release_stream
mut:
 released bool
}
fn noop_release_stream(_ u64) {}
fn (mut stream NativeStream) drop() { if !stream.released { stream.released=true; stream.release(stream.id) } }
pub struct ImageBuffer implements Drop {
pub:
 id u64
 @[required]
 release fn (u64)
mut:
 released bool
}
fn (mut buffer ImageBuffer) drop() {if !buffer.released {buffer.released=true;buffer.release(buffer.id)}}
pub struct Frame implements IClone { pub: image_buffer arc.Arc[ImageBuffer] }
pub enum BufferType { screen audio microphone }
pub struct StreamOutput {
pub:
 id u64
 frame_callback fn (&Frame) = noop_frame
}
fn noop_frame(_ &Frame) {}
pub fn new_output(id u64, frame_callback fn (&Frame)) arc.Arc[StreamOutput] {
 return arc.new(StreamOutput{id:id,frame_callback:frame_callback})
}
pub fn (output &StreamOutput) stream_did_output_sample_buffer_of_type(buffer_type BufferType, image_buffer ?arc.Arc[ImageBuffer]) {
 if image := image_buffer {
  mut frame:=Frame{image_buffer:image}
  // The dispatch loan ends with this callback. Consumers retain a frame by
  // cloning its Arc-backed value, so a retained buffer outlives native samples.
  defer {frame.image_buffer.drop()}
  if buffer_type != .screen {return}
  output.frame_callback(&frame)
 }
}
pub struct StreamConfiguration {
pub:
 scales_to_fit bool = true
 pixel_format u32 = 0x42475241
 width int
 height int
 exclude_windows []u64
}
// Retained native values carry their release hook into Arc. UI2's macOS host
// attaches these Objective-C operations; the port implements completion,
// metadata, ownership, frame filtering and shutdown order itself.
pub struct NativeApi {
pub:
 create_stream fn (&NativeDisplay, &StreamConfiguration) !NativeStream = missing_create_stream
 add_output fn (&NativeStream, &StreamOutput) ! = missing_add_output
 start_capture fn (&StartCompletion) = missing_start_capture
 remove_output fn (&NativeStream, &StreamOutput) ! = missing_remove_output
 stop_capture fn (&NativeStream) ! = missing_stop_capture
 enumerate fn (&SourcesCompletion, bool, bool) = missing_enumerate
 log_error fn (string) = noop_log
}
fn missing_create_stream(_ &NativeDisplay, _ &StreamConfiguration) !NativeStream { return error('UI2 ScreenCaptureKit bridge is not attached') }
fn missing_add_output(_ &NativeStream, _ &StreamOutput) ! { return error('UI2 ScreenCaptureKit output bridge is not attached') }
fn missing_start_capture(completion &StartCompletion) { completion.complete('UI2 ScreenCaptureKit start bridge is not attached') }
fn missing_remove_output(_ &NativeStream, _ &StreamOutput) ! { return error('UI2 ScreenCaptureKit remove bridge is not attached') }
fn missing_stop_capture(_ &NativeStream) ! { return error('UI2 ScreenCaptureKit stop bridge is not attached') }
fn missing_enumerate(completion &SourcesCompletion, _ bool, _ bool) { completion.complete([]NativeDisplay{},'UI2 ScreenCaptureKit enumeration is not attached',false) }
fn noop_log(_ string) {}

pub struct MacScreenCaptureSource {
pub:
 display arc.Arc[NativeDisplay]
 meta ?ScreenMeta
}
pub fn (source &MacScreenCaptureSource) clone() MacScreenCaptureSource {
 mut meta := ?ScreenMeta(none)
 if value := source.meta { meta = value.clone() }
 return MacScreenCaptureSource{display:source.display.clone(),meta:meta}
}
pub fn (source &MacScreenCaptureSource) metadata() SourceMetadata {
 display := source.display.get()
 mut label := ?string(none)
 mut is_main := ?bool(none)
 if meta := source.meta { label = meta.label.clone(); is_main = meta.is_main }
 resolution:=if query:=display.resolution {query(display.id)}else{DisplayResolution{width:display.width,height:display.height}}
 return SourceMetadata{id:u64(display.id),label:label,is_main:is_main,width:resolution.width,height:resolution.height}
}
pub fn (source &MacScreenCaptureSource) metadata_result() !SourceMetadata { return source.metadata() }
pub struct MacScreenCaptureStream implements Drop {
 native arc.Arc[NativeStream]
 output arc.Arc[StreamOutput]
 api arc.Arc[NativeApi]
 meta arc.Arc[SourceMetadata]
mut:
 stopped bool
}
pub fn (stream &MacScreenCaptureStream) metadata() !SourceMetadata { return stream.meta.get().clone() }
pub fn (mut stream MacScreenCaptureStream) stop() {
 if stream.stopped { return }
 stream.stopped = true
 api := stream.api.get()
 api.remove_output(stream.native.get(),stream.output.get()) or {
  api.log_error('failed to remove screen capture stream output: ${err}')
 }
 api.stop_capture(stream.native.get()) or {
  api.log_error('failed to stop screen capture stream: ${err}')
 }
}
fn (mut stream MacScreenCaptureStream) drop() {
 stream.stop()
 stream.native.drop()
 stream.output.drop()
 stream.api.drop()
 stream.meta.drop()
}
pub struct StreamResult { stream ?MacScreenCaptureStream message string }
pub struct StreamReceiver implements Drop { inner OneShotReceiver[StreamResult] }
fn (mut stream_receiver StreamReceiver) drop() {stream_receiver.inner.drop()}
pub fn (stream_receiver StreamReceiver) receive() !MacScreenCaptureStream {
 result := stream_receiver.inner.receive()!
 if result.message != '' { return error(result.message) }
 return result.stream or { return error('Screen capture completion contained no stream') }
}
pub struct StartCompletion implements Drop {
 once arc.Atomic[bool]
 sender OneShotSender[StreamResult]
 native arc.Arc[NativeStream]
 output arc.Arc[StreamOutput]
 api arc.Arc[NativeApi]
 metadata arc.Arc[SourceMetadata]
}
fn (mut completion StartCompletion) drop() { completion.once.drop(); completion.sender.drop(); completion.native.drop(); completion.output.drop(); completion.api.drop(); completion.metadata.drop() }
pub fn (completion &StartCompletion) clone() StartCompletion { return StartCompletion{once:completion.once.clone(),sender:completion.sender.clone(),native:completion.native.clone(),output:completion.output.clone(),api:completion.api.clone(),metadata:completion.metadata.clone()} }
// Identify the retained stream even when several starts are pending on one API.
pub fn (completion &StartCompletion) stream_id() u64 {
 return completion.native.get().id
}
pub fn (completion &StartCompletion) complete(native_error string) {
 if completion.once.swap(true) { return }
 if native_error != '' {
  completion.sender.send(StreamResult{message:'failed to start screen capture stream: ${native_error}'})
  return
 }
 completion.sender.send(StreamResult{stream:MacScreenCaptureStream{native:completion.native.clone(),output:completion.output.clone(),api:completion.api.clone(),meta:completion.metadata.clone()}})
}
pub fn (source &MacScreenCaptureSource) stream(api arc.Arc[NativeApi], callback fn (&Frame)) StreamReceiver {
 mut api_owner := api
 defer { api_owner.drop() }
 mut sender, receiver := new_oneshot[StreamResult]()
 defer {sender.drop()}
 metadata := source.metadata()
 config := StreamConfiguration{width:metadata.width,height:metadata.height}
 native_value := api_owner.get().create_stream(source.display.get(),&config) or {
  sender.send(StreamResult{message:err.msg()})
  return StreamReceiver{inner:receiver}
 }
 mut native := arc.new(native_value)
 defer { native.drop() }
 mut output := new_output(native.get().id,callback)
 defer { output.drop() }
 api_owner.get().add_output(native.get(),output.get()) or {
  sender.send(StreamResult{message:'failed to add stream output: ${err}'})
  return StreamReceiver{inner:receiver}
 }
 start := api_owner.get().start_capture
 mut completion := StartCompletion{once:arc.new_atomic(false),sender:sender.clone(),native:native.clone(),output:output.clone(),api:api_owner.clone(),metadata:arc.new(metadata)}
 defer { completion.drop() }
 start(&completion)
 return StreamReceiver{inner:receiver}
}
pub fn screen_id_to_human_label(screens &[]Screen) map[u32]ScreenMeta {
 mut result := map[u32]ScreenMeta{}
 defer { result.clear(); unsafe { result.free() } }
 for index, screen in screens {
  if id := screen.number { result[id] = ScreenMeta{label:screen.localized_name.clone(),is_main:index==0} }
 }
 return result.clone()
}
pub struct SourcesResult { sources []MacScreenCaptureSource message string }
pub struct SourcesReceiver implements Drop { inner OneShotReceiver[SourcesResult] }
fn (mut sources_receiver SourcesReceiver) drop() {sources_receiver.inner.drop()}
pub fn (sources_receiver SourcesReceiver) receive() ![]MacScreenCaptureSource {
 result := sources_receiver.inner.receive()!
 if result.message != '' { return error(result.message) }
 return result.sources
}
struct ScreenLabels { values map[u32]ScreenMeta }
pub struct SourcesCompletion implements Drop {
 once arc.Atomic[bool]
 sender OneShotSender[SourcesResult]
 labels arc.Arc[ScreenLabels]
}
fn (mut completion SourcesCompletion) drop() {completion.once.drop();completion.sender.drop();completion.labels.drop()}
pub fn (completion &SourcesCompletion) clone() SourcesCompletion { return SourcesCompletion{once:completion.once.clone(),sender:completion.sender.clone(),labels:completion.labels.clone()} }
pub fn (completion &SourcesCompletion) complete(displays []NativeDisplay, native_error string, has_content bool) {
 mut owned_displays := displays
 // A native callback transfers its retained display references even if this
 // completion loses the one-shot race or returns an error.
 defer {
  owned_displays.clear()
  unsafe { owned_displays.free() }
 }
 if completion.once.swap(true) { return }
 if native_error != '' {
  completion.sender.send(SourcesResult{message:'Screen share failed: ${native_error}'})
  return
 }
 if !has_content {
  // The two pointers are mutually exclusive, this should never happen
  completion.sender.send(SourcesResult{message:'Screen share failed'})
  return
 }
 mut sources := []MacScreenCaptureSource{cap:owned_displays.len}
 // SAFETY: Marked unsafe conservatively by objc2
 for owned_displays.len > 0 {
  display := owned_displays.pop_left()
  // SAFETY: Marked unsafe conservatively by objc2
  mut meta := ?ScreenMeta(none)
  if value := completion.labels.get().values[display.id] { meta = value.clone() }
  sources << MacScreenCaptureSource{display:arc.new(display),meta:meta}
 }
 completion.sender.send(SourcesResult{sources:sources})
}
pub fn get_sources(screens &[]Screen, api &NativeApi) SourcesReceiver {
 mut sender, receiver := new_oneshot[SourcesResult]()
 defer {sender.drop()}
 labels := screen_id_to_human_label(screens)
 mut completion := SourcesCompletion{once:arc.new_atomic(false),sender:sender.clone(),labels:arc.new(ScreenLabels{values:labels})}
 defer {completion.drop()}
 api.enumerate(&completion,true,true)
 return SourcesReceiver{inner:receiver}
}
