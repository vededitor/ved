// Translation of crates/miniprofiler_ui/src/miniprofiler_ui.rs.
module miniprofilerui

import math.unsigned
import sync.arc
import json2 as json

pub const nanos_per_ms = u64(1000000)
pub const visible_window_nanos = u64(10000000000)
pub const remote_poll_interval_nanos = u64(500000000)
pub const max_visible_per_thread = 10000
pub fn nanos(value u64) unsigned.Uint128 { return unsigned.uint128_from_64(value) }
fn saturating_sub(a unsigned.Uint128, b unsigned.Uint128) unsigned.Uint128 { return if a < b { nanos(0) } else { a-b } }
fn nanos_float(value unsigned.Uint128) f32 { return f32(value.hi)*f32(18446744073709551616.0)+f32(value.lo) }
pub enum ProfileSource { foreground all_threads remote_foreground remote_all_threads }
pub fn (source ProfileSource) label() string { return match source { .foreground { 'Foreground' } .all_threads { 'All threads' } .remote_foreground { 'Remote: Foreground' } .remote_all_threads { 'Remote: All threads' } } }
pub fn (source ProfileSource) is_remote() bool { return source in [.remote_foreground,.remote_all_threads] }
pub fn (source ProfileSource) foreground_only() bool { return source in [.foreground,.remote_foreground] }
pub struct PerformanceProfilerSettings { pub: enabled bool }
pub fn from_settings(enabled ?bool) !PerformanceProfilerSettings { value:=enabled or { return error('performance profiler enabled setting is required') }; return PerformanceProfilerSettings{enabled:value} }
pub struct App {
pub mut:
 trace_enabled bool
 action_visible bool
 profiler_open bool
 window_activations int
 settings_observer_registered bool
 workspace_action_registered bool
 removed_windows int
}
pub fn init(settings PerformanceProfilerSettings,mut app App) { app.trace_enabled=settings.enabled; update_command_palette_filter(settings.enabled,mut app); app.settings_observer_registered=true; app.workspace_action_registered=true }
pub fn update_command_palette_filter(enabled bool,mut app App) { app.action_visible=enabled }
pub fn settings_changed(enabled bool,mut app App) { if app.trace_enabled==enabled { return }; app.trace_enabled=enabled; update_command_palette_filter(enabled,mut app); if !enabled && app.profiler_open { app.profiler_open=false; app.removed_windows++ } }
pub struct Location implements IClone { pub: file string line u32 column u32 }
pub struct Timing implements IClone { pub: location Location start unsigned.Uint128 duration unsigned.Uint128 }
pub struct ThreadTimings implements IClone {
pub:
 thread_id u64
pub mut:
 thread_name ?string
 timings []Timing
}
pub struct ThreadDelta { pub: thread_id u64 thread_name ?string new_timings []Timing }
pub struct TimingList { pub: values []Timing }
pub struct RemoteClient { pub: id u64 alive arc.Atomic[bool] }
pub fn new_remote_client(id u64) RemoteClient { return RemoteClient{id:id,alive:arc.new_atomic(true)} }
pub fn (client &RemoteClient) clone() RemoteClient { return RemoteClient{id:client.id,alive:client.alive.clone()} }
pub struct PollTask implements Drop {
pub:
 generation u64
 foreground_only bool
 cancelled arc.Atomic[bool]
}
fn (mut task PollTask) drop() { task.cancelled.store(true); task.cancelled.drop() }
pub struct RemoteRequest {
pub:
 client_id u64
 generation u64
 foreground_only bool
 cancelled arc.Atomic[bool]
}
pub struct RemoteResponse { pub: now_nanos u64 threads []ThreadDelta }
pub struct ProfilerWindow {
pub mut:
 source ProfileSource
 timings []ThreadTimings
 paused bool
 display_timings arc.Arc[TimingList]
 include_self_timings bool
 autoscroll bool = true
 has_workspace bool
 has_remote bool
 remote_now_nanos unsigned.Uint128
 remote_received_at ?unsigned.Uint128
 startup_time unsigned.Uint128
 remote_client ?RemoteClient
 remote_poll_task ?PollTask
 poll_generation u64
 next_poll_at unsigned.Uint128
 notifications int
 animation_requests int
 collector_seen map[u64]int
}
pub fn new(startup unsigned.Uint128,has_workspace bool) ProfilerWindow { return ProfilerWindow{startup_time:startup,has_workspace:has_workspace,display_timings:arc.new(TimingList{})} }
pub fn open_performance_profiler(startup unsigned.Uint128,has_workspace bool,existing ?ProfilerWindow,mut app App) ProfilerWindow {
 if current:=existing { mut retained:=current; retained.has_workspace=has_workspace; app.window_activations++; return retained }
 app.profiler_open=true
 return new(startup,has_workspace)
}
// Host-facing singleton variant returns false for reuse and updates the existing
// workspace instead of replacing its retained timing/collector state.
pub fn activate_existing(mut window ProfilerWindow,has_workspace bool,mut app App) { window.has_workspace=has_workspace; app.window_activations++ }
pub fn (window &ProfilerWindow) remote_proto_client() ?RemoteClient {
 if !window.has_workspace { return none }
 if client:=window.remote_client { if client.alive.load() { return client.clone() } }
 return none
}
pub fn (mut window ProfilerWindow) set_remote_client(client RemoteClient) { window.remote_client=client; window.has_remote=window.remote_proto_client()!=none }
pub fn (mut window ProfilerWindow) poll_timings(current_thread u64, snapshots &[]ThreadTimings, now unsigned.Uint128) {
 window.has_remote=window.remote_proto_client()!=none
 if !window.source.is_remote() {
  mut deltas:=[]ThreadDelta{}
  for entry in snapshots {
   if window.source==.foreground && entry.thread_id!=current_thread { continue }
   seen:=window.collector_seen[entry.thread_id]
   start:=if seen<=entry.timings.len {seen} else {0}
   deltas<<ThreadDelta{thread_id:entry.thread_id,thread_name:entry.thread_name,new_timings:entry.timings[start..].clone()}
   window.collector_seen[entry.thread_id]=entry.timings.len
  }
  window.apply_deltas(deltas)
 }
 window.rebuild_display_timings(now)
}
pub fn (mut window ProfilerWindow) rebuild_display_timings(now unsigned.Uint128) {
 cutoff:=saturating_sub(window.now_nanos(now),nanos(visible_window_nanos))
 mut lists:=[][]Timing{}
 for entry in window.timings { tail:=visible_tail(&entry.timings,cutoff); lists<<filter_timings(tail,window.include_self_timings) }
 window.display_timings=arc.new(TimingList{values:kway_merge(lists)})
}
pub fn (window &ProfilerWindow) now_nanos(now unsigned.Uint128) unsigned.Uint128 {
 if window.source.is_remote() { elapsed:=if at:=window.remote_received_at {saturating_sub(now,at)} else {nanos(0)}; return window.remote_now_nanos+elapsed }
 return saturating_sub(now,window.startup_time)
}
pub fn (mut window ProfilerWindow) set_source(source ProfileSource, now unsigned.Uint128) {
 if window.source==source { return }
 window.source=source
 window.timings.clear(); window.collector_seen.clear(); window.display_timings=arc.new(TimingList{})
 window.remote_now_nanos=nanos(0); window.remote_received_at=none
 window.has_remote=window.remote_proto_client()!=none
 window.stop_remote_polling()
 if source.is_remote() { window.start_remote_polling(now) }
}
fn (mut window ProfilerWindow) stop_remote_polling() {
 if task:=window.remote_poll_task { mut owned:=task; owned.drop() }
 window.remote_poll_task=none
}
pub fn (mut window ProfilerWindow) start_remote_polling(now unsigned.Uint128) {
 client:=window.remote_proto_client() or { return }
 if !client.alive.load() { return }
 window.stop_remote_polling()
 window.poll_generation++
 window.remote_poll_task=PollTask{generation:window.poll_generation,foreground_only:window.source.foreground_only(),cancelled:arc.new_atomic(false)}
 window.next_poll_at=now
}
pub fn (mut window ProfilerWindow) poll_request(now unsigned.Uint128) ?RemoteRequest {
 request:=window.make_poll_request(now) or {return none}
 window.next_poll_at=now+nanos(remote_poll_interval_nanos)
 return request
}
fn (window &ProfilerWindow) make_poll_request(now unsigned.Uint128) ?RemoteRequest {
 if task:=window.remote_poll_task {
 if task.cancelled.load() || now<window.next_poll_at { return none }
 client:=window.remote_proto_client() or { return none }
 return RemoteRequest{client_id:client.id,generation:task.generation,foreground_only:task.foreground_only,cancelled:task.cancelled.clone()}
 }
 return none
}
pub fn (mut window ProfilerWindow) receive_response(request &RemoteRequest,response RemoteResponse,now unsigned.Uint128) bool {
 if request.cancelled.load() || request.generation!=window.poll_generation { return false }
 window.apply_remote_response(response,now); window.notifications++; return true
}
pub fn (mut window ProfilerWindow) apply_remote_response(response RemoteResponse,now unsigned.Uint128) {
 window.has_remote=true; window.remote_now_nanos=nanos(response.now_nanos); window.remote_received_at=now
 window.apply_deltas(response.threads); window.rebuild_display_timings(now)
}
pub fn (mut window ProfilerWindow) apply_deltas(deltas []ThreadDelta) { for delta in deltas { append_to_thread(mut window.timings,delta.thread_id,delta.thread_name,delta.new_timings) } }
pub struct SourceDropdown { pub: labels []string sources []ProfileSource selected ?int }
pub fn (window &ProfilerWindow) render_source_dropdown() SourceDropdown {
 mut sources:=[ProfileSource.foreground,.all_threads]
 if window.has_remote { sources<<[ProfileSource.remote_foreground,.remote_all_threads] }
 mut labels:=[]string{}; mut selected:=?int(none)
 for index,source in sources { labels<<source.label(); if source==window.source { selected=index } }
 return SourceDropdown{labels:labels,sources:sources,selected:selected}
}
pub struct TimingBar { pub: location Location start_nanos unsigned.Uint128 duration_nanos unsigned.Uint128 color_index u32 }
pub struct RenderedTiming { pub: label string tooltip string clipboard_text string duration_text string start_fraction f32 width_fraction f32 row_height f32=32 label_width f32=200 bar_height f32=24 duration_min_width f32=70 color_index u32 }
fn clamp01(value f32) f32 { return if value<0 {f32(0)} else if value>1 {f32(1)} else {value} }
pub fn render_timing(start unsigned.Uint128,duration unsigned.Uint128,item TimingBar) RenderedTiming {
 denominator:=nanos_float(duration)
 from:=clamp01(nanos_float(saturating_sub(item.start_nanos,start))/denominator)
 to:=clamp01(nanos_float(saturating_sub(item.start_nanos+item.duration_nanos,start))/denominator)
 basename:=item.location.file.replace('\\','/').all_after_last('/')
 label:='${basename}:${item.location.line}:${item.location.column}'
 ms:=nanos_float(item.duration_nanos)/f32(nanos_per_ms)
 return RenderedTiming{label:label.clone(),tooltip:label.clone(),clipboard_text:label,duration_text:'${ms:.1f} ms',start_fraction:from,width_fraction:if to>from {to-from} else {f32(0)},color_index:item.color_index}
}
pub struct RenderedProfiler { pub: pause_label string source_dropdown SourceDropdown rows []RenderedTiming autoscroll bool include_self bool show_divider bool }
pub fn (mut window ProfilerWindow) render(current_thread u64,snapshots &[]ThreadTimings,now unsigned.Uint128,scroll_y f32,max_y f32,visible_start int,visible_end int) RenderedProfiler {
 if !window.paused { window.poll_timings(current_thread,snapshots,now); window.animation_requests++ }
 window.autoscroll=-scroll_y>=max_y-24
 display:=window.display_timings.clone()
 mut rows:=[]RenderedTiming{}
 start:=saturating_sub(window.now_nanos(now),nanos(visible_window_nanos))
 for i in visible_start..visible_end { if i<0 || i>=display.get().values.len {continue}; timing:=&display.get().values[i]; rows<<render_timing(start,nanos(visible_window_nanos),TimingBar{location:timing.location.clone(),start_nanos:timing.start,duration_nanos:timing.duration,color_index:location_color_index(&timing.location)}) }
 return RenderedProfiler{pause_label:if window.paused {'Resume'} else {'Pause'},source_dropdown:window.render_source_dropdown(),rows:rows,autoscroll:window.autoscroll,include_self:window.include_self_timings,show_divider:display.get().values.len>0}
}
pub fn (mut window ProfilerWindow) toggle_pause(now unsigned.Uint128) { window.paused=!window.paused; if window.source.is_remote() { if window.paused {window.stop_remote_polling()} else {window.start_remote_polling(now)} }; window.notifications++ }
pub fn (mut window ProfilerWindow) set_include_self(value bool) { window.include_self_timings=value; window.notifications++ }
pub fn (mut window ProfilerWindow) on_scroll() { window.autoscroll=false; window.notifications++ }
pub fn visible_tail(timings &[]Timing,cutoff unsigned.Uint128) []Timing {
 start:=if timings.len>max_visible_per_thread {timings.len-max_visible_per_thread} else {0}
 mut first:=start
 for i:=timings.len-1;i>=start;i-- { t:=&(*timings)[i]; if t.start+t.duration<cutoff {first=i+1;break} }
 return timings[first..].clone()
}
pub fn filter_timings(timings []Timing,include_self bool) []Timing {
 mut result:=[]Timing{}
 for timing in timings { if timing.duration<nanos(nanos_per_ms) || (!include_self && timing.location.file.ends_with('miniprofiler_ui.rs')) { continue }; result<<timing }
 return result
}
pub fn kway_merge(lists [][]Timing) []Timing {
 mut result:=[]Timing{}
 mut cursors:=[]int{len:lists.len}
 for {
  mut minimum:=unsigned.uint128_max; mut selected:=-1
  for index,list in lists { cursor:=cursors[index]; if cursor<list.len && list[cursor].start<minimum {minimum=list[cursor].start;selected=index} }
  if selected<0 {break}
  result<<lists[selected][cursors[selected]].clone(); cursors[selected]++
 }
 return result
}
pub fn append_to_thread(mut threads []ThreadTimings,id u64,name ?string,timings []Timing) {
 for mut entry in threads { if entry.thread_id==id { entry.timings<<timings; if entry.thread_name==none {entry.thread_name=name}; return } }
 threads<<ThreadTimings{thread_id:id,thread_name:name,timings:timings}
}
// Export stays synchronous at this boundary: the host takes the owned JSON,
// prompts for a path, and writes it on its background executor.
pub fn (window &ProfilerWindow) export_data() ?string {
 if !window.has_workspace {return none}
 mut any:=false; for entry in window.timings { if entry.timings.len>0 {any=true} }; if !any {return none}
 mut chunks:=[]string{}
 if window.source.foreground_only() { for entry in window.timings { for timing in entry.timings { chunks<<timing_json(&timing) } } }
 else { for entry in window.timings { mut timings:=[]string{}; for timing in entry.timings {timings<<timing_json(&timing)}; thread_name:=if name:=entry.thread_name {json.encode(name)} else {'null'}; chunks<<'{"thread_name":${thread_name},"thread_id":${entry.thread_id},"timings":['+timings.join(',')+']}' } }
 return '['+chunks.join(',')+']'
}
fn timing_json(timing &Timing) string { location:=json.encode(timing.location); return '{"location":${location},"start":${timing.start.str()},"duration":${timing.duration.str()}}' }
