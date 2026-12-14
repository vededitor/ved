// vtest vflags: -ownership
module macscreencapture

import sync.arc

fn test_labels_metadata_and_single_completion() {
 screens := [Screen{number:u32(7),localized_name:'Built-in'},Screen{localized_name:'invalid'},Screen{number:u32(9),localized_name:'External'}]
 api:=NativeApi{enumerate:fn (completion &SourcesCompletion,desktop bool,onscreen bool) {
  assert desktop && onscreen
  completion.complete([NativeDisplay{id:7,width:2880,height:1800},NativeDisplay{id:9,width:1920,height:1080},NativeDisplay{id:10,width:1,height:2}],'',true)
  completion.complete([]NativeDisplay{},'ignored duplicate',false)
 }}
 sources:=get_sources(&screens,&api).receive()!
 assert sources.len==3
 assert sources[0].metadata().label?=='Built-in'
 assert sources[0].metadata().is_main? && !sources[1].metadata().is_main?
 assert sources[0].metadata().width==2880
 assert sources[2].metadata().label==none
}
fn test_enumeration_failures() {
 screens:=[]Screen{}
 missing:=NativeApi{}
 get_sources(&screens,&missing).receive() or {
  assert err.msg().starts_with('Screen share failed:')
  return
 }
 assert false
}
fn test_frame_filtering() {
 frames:=arc.new_atomic(0)
 observed:=frames.clone()
 output:=new_output(1,fn [observed] (frame &Frame) { observed.add(int(frame.image_buffer.get().id)) })
 output.get().stream_did_output_sample_buffer_of_type(.audio,arc.new(ImageBuffer{id:10,release:noop_release_stream}))
 output.get().stream_did_output_sample_buffer_of_type(.screen,none)
 assert frames.load()==0
 output.get().stream_did_output_sample_buffer_of_type(.screen,arc.new(ImageBuffer{id:3,release:noop_release_stream}))
 assert frames.load()==3
}
fn make_api(order arc.Atomic[int]) NativeApi {
 release:=order.clone(); remove:=order.clone(); stop:=order.clone()
 return NativeApi{
  create_stream:fn [release] (_ &NativeDisplay,config &StreamConfiguration) !NativeStream {
   assert config.scales_to_fit && config.pixel_format==0x42475241
   assert config.width==800 && config.height==600 && config.exclude_windows.len==0
   return NativeStream{id:5,release:fn [release] (_ u64) { release.store(release.load()*10+3) }}
  }
  add_output:fn (_ &NativeStream,_ &StreamOutput) ! {}
  start_capture:fn (completion &StartCompletion) { completion.complete('');completion.complete('ignored') }
  remove_output:fn [remove] (_ &NativeStream,_ &StreamOutput) ! { remove.store(remove.load()*10+1) }
  stop_capture:fn [stop] (_ &NativeStream) ! { stop.store(stop.load()*10+2) }
 }
}
fn test_stream_completion_shutdown_order_and_retain() {
 order:=arc.new_atomic(0)
 source:=MacScreenCaptureSource{display:arc.new(NativeDisplay{id:1,width:800,height:600}),meta:ScreenMeta{label:'Test',is_main:true}}
 {
  mut stream:=source.stream(arc.new(make_api(order.clone())),noop_frame).receive()!
  assert stream.metadata()!.id==1
  stream.stop()
  stream.stop()
  assert order.load()==12
 }
 assert order.load()==123
}
fn test_start_error_never_publishes_stream() {
 source:=MacScreenCaptureSource{display:arc.new(NativeDisplay{id:1})}
 api:=arc.new(NativeApi{
  create_stream:fn (_ &NativeDisplay,_ &StreamConfiguration) !NativeStream {return NativeStream{id:1}}
  add_output:fn (_ &NativeStream,_ &StreamOutput) ! {}
  start_capture:fn (completion &StartCompletion) {completion.complete('permission denied')}
 })
 source.stream(api,noop_frame).receive() or {
  assert err.msg()=='failed to start screen capture stream: permission denied'
  return
 }
 assert false
}

fn test_losing_completion_releases_native_inputs() {
 releases := arc.new_atomic(0)
 counter := releases.clone()
 screens := []Screen{}
 api := NativeApi{enumerate:fn [counter] (completion &SourcesCompletion,_ bool,_ bool) {
  completion.complete([]NativeDisplay{},'',true)
  completion.complete([NativeDisplay{id:2,release:fn [counter] (_ u32) {counter.add(1)}}],'ignored',true)
 }}
 sources := get_sources(&screens,&api).receive()!
 assert sources.len==0
 assert releases.load()==1
}

struct PendingStarts { mut: values []StartCompletion }
struct PendingSources { mut: values []SourcesCompletion }
fn deferred_stream(queue &arc.Arc[PendingStarts],order arc.Atomic[int]) StreamReceiver {
 weak:=queue.downgrade()
 base:=make_api(order)
 api:=NativeApi{...base,start_capture:fn [weak] (completion &StartCompletion) {
  if owner:=weak.upgrade() {mut state:=unsafe {owner.get()};state.values << completion.clone()}
 }}
 source:=MacScreenCaptureSource{display:arc.new(NativeDisplay{id:1,width:800,height:600})}
 return source.stream(arc.new(api),noop_frame)
}
fn deferred_sources(queue &arc.Arc[PendingSources]) SourcesReceiver {
 weak:=queue.downgrade()
 api:=NativeApi{enumerate:fn [weak] (completion &SourcesCompletion,_ bool,_ bool) {
  if owner:=weak.upgrade() {mut state:=unsafe {owner.get()};state.values << completion.clone()}
 }}
 screens:=[]Screen{}
 return get_sources(&screens,&api)
}
fn test_stream_receiver_dropped_before_completion_stops_rejected_stream() {
 order:=arc.new_atomic(0)
 queue:=arc.new(PendingStarts{})
 {
  abandoned_stream:=deferred_stream(&queue,order.clone())
  assert abandoned_stream.inner.state.get().receiver_open
 }
 mut pending:=unsafe {queue.get()}
 pending.values[0].complete('')
 assert order.load()==12
 pending.values[0].complete('ignored duplicate')
 pending.values.clear()
 assert order.load()==123
}
fn test_stream_receiver_dropped_after_completion_drops_queued_stream() {
 order:=arc.new_atomic(0)
 source:=MacScreenCaptureSource{display:arc.new(NativeDisplay{id:1,width:800,height:600})}
 {
  queued_stream:=source.stream(arc.new(make_api(order.clone())),noop_frame)
  assert queued_stream.inner.state.get().receiver_open
  assert order.load()==0
 }
 assert order.load()==123
}
fn test_final_stream_completion_drop_cancels_receiver() {
 order:=arc.new_atomic(0)
 queue:=arc.new(PendingStarts{})
 canceled_stream:=deferred_stream(&queue,order.clone())
 mut pending:=unsafe {queue.get()}
 pending.values.clear()
 canceled_stream.receive() or {
  assert err.msg()=='screen capture request canceled'
  assert order.load()==3
  return
 }
 assert false
}
fn test_sources_receiver_drop_before_callback_releases_displays() {
 releases:=arc.new_atomic(0)
 queue:=arc.new(PendingSources{})
 {
  abandoned_sources:=deferred_sources(&queue)
  assert abandoned_sources.inner.state.get().receiver_open
 }
 mut pending:=unsafe {queue.get()}
 counter:=releases.clone()
 pending.values[0].complete([NativeDisplay{id:1,release:fn [counter] (_ u32) {counter.add(1)}}],'',true)
 assert releases.load()==1
 pending.values.clear()
 assert releases.load()==1
}
fn test_sources_receiver_drop_after_callback_releases_queued_displays() {
 releases:=arc.new_atomic(0)
 counter:=releases.clone()
 api:=NativeApi{enumerate:fn [counter] (completion &SourcesCompletion,_ bool,_ bool) {
  completion.complete([NativeDisplay{id:1,release:fn [counter] (_ u32) {counter.add(1)}}],'',true)
 }}
 screens:=[]Screen{}
 {
  queued_sources:=get_sources(&screens,&api)
  assert queued_sources.inner.state.get().receiver_open
  assert releases.load()==0
 }
 assert releases.load()==1
}
fn wait_for_source_cancellation(waiting_sources SourcesReceiver) bool {
 waiting_sources.receive() or {return err.msg()=='screen capture request canceled'}
 return false
}
fn test_final_source_completion_drop_wakes_waiting_receiver() {
 queue:=arc.new(PendingSources{})
 waiting_receiver:=deferred_sources(&queue)
 waiter:=spawn wait_for_source_cancellation(waiting_receiver)
 mut pending:=unsafe {queue.get()}
 pending.values.clear()
 canceled:=waiter.wait()
 assert canceled
}

struct RetainedFrames {mut: values []Frame}
fn test_frame_buffer_survives_native_callback_until_last_owner() {
 releases:=arc.new_atomic(0)
 frames:=arc.new(RetainedFrames{})
 weak:=frames.downgrade()
 output:=new_output(1,fn [weak] (frame &Frame) {
  if owner:=weak.upgrade() {mut queue:=unsafe {owner.get()};queue.values << frame.clone()}
 })
 counter:=releases.clone()
 output.get().stream_did_output_sample_buffer_of_type(.screen,arc.new(ImageBuffer{id:9,release:fn [counter] (_ u64) {counter.add(1)}}))
 assert releases.load()==0
 mut retained:=unsafe {frames.get()}
 assert retained.values[0].image_buffer.get().id==9
 retained.values.clear()
 assert releases.load()==1
}
fn test_metadata_and_stream_query_current_resolution() {
 width:=arc.new_atomic(800)
 query_width:=width.clone()
 source:=MacScreenCaptureSource{display:arc.new(NativeDisplay{id:1,resolution:fn [query_width] (_ u32) DisplayResolution {return DisplayResolution{width:query_width.load(),height:600}}})}
 assert source.metadata().width==800
 width.store(1024)
 assert source.metadata().width==1024
 api:=arc.new(NativeApi{
  create_stream:fn (_ &NativeDisplay,config &StreamConfiguration) !NativeStream {assert config.width==1024;return NativeStream{id:1}}
  add_output:fn (_ &NativeStream,_ &StreamOutput) ! {}
  start_capture:fn (completion &StartCompletion) {completion.complete('')}
  remove_output:fn (_ &NativeStream,_ &StreamOutput) ! {}
  stop_capture:fn (_ &NativeStream) ! {}
 })
 stream:=source.stream(api,noop_frame).receive()!
 assert stream.metadata()!.width==1024
}

fn test_add_output_error_releases_stream_without_starting() {
 releases := arc.new_atomic(0)
 count := releases.clone()
 source := MacScreenCaptureSource{display:arc.new(NativeDisplay{id:4})}
 api := NativeApi{
  create_stream:fn [count] (_ &NativeDisplay, _ &StreamConfiguration) !NativeStream {
   return NativeStream{id:12,release:fn [count] (_ u64) { count.add(1) }}
  }
  add_output:fn (_ &NativeStream, _ &StreamOutput) ! { return error('output unavailable') }
  start_capture:fn (_ &StartCompletion) { panic('started without an output') }
 }
 source.stream(arc.new(api),noop_frame).receive() or {
  assert err.msg() == 'failed to add stream output: output unavailable'
  assert releases.load() == 1
  return
 }
 assert false
}

fn test_shutdown_logs_both_failures_once_in_order() {
 events := arc.new_atomic(0)
 logged := events.clone()
 source := MacScreenCaptureSource{display:arc.new(NativeDisplay{id:1,width:800,height:600})}
 base := make_api(arc.new_atomic(0))
 api := NativeApi{
  ...base
  remove_output:fn (_ &NativeStream, _ &StreamOutput) ! { return error('remove failed') }
  stop_capture:fn (_ &NativeStream) ! { return error('stop failed') }
  log_error:fn [logged] (message string) {
   if logged.load() == 0 {
    assert message == 'failed to remove screen capture stream output: remove failed'
   } else {
    assert message == 'failed to stop screen capture stream: stop failed'
   }
   logged.add(1)
  }
 }
 {
  mut stream := source.stream(arc.new(api),noop_frame).receive()!
  stream.stop()
 }
 assert events.load() == 2
}
