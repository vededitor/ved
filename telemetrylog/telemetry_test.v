module telemetrylog
import json2
import sync.arc
import sync.stdatomic
fn release_native(id u64){assert id>0}
fn handle(id u64) arc.Arc[NativeHandle]{return arc.new(NativeHandle{id:id,release:release_native})}
fn now_test() i64{return 123}
fn timestamp_test(received i64,now i64) string{assert received<=now;return '12:00'}
fn path_test() string{return '/logs/telemetry.json'}
fn open_test(id u64,url string){assert id>0&&url=='file:///logs/telemetry.json'}
fn cancel_test(id u64,subscription u64){assert id>0&&subscription==9}
fn subscribe_test(id u64) !HistorySubscription{
 if id==2{return HistorySubscription{id:9,historical:[EventWrapper{event_type:'ignored'}],queued:[EventWrapper{event_type:'queued'}],read_error:'disk error'}}
 return HistorySubscription{id:9,historical:[EventWrapper{event_type:'historical'}],queued:[EventWrapper{event_type:'queued'}],parse_error_count:2}
}
fn poll_test(id u64,subscription u64) !StreamPoll{assert id>0&&subscription==9;return StreamPoll{status:.pending}}
fn backend(id u64) arc.Arc[TelemetryBackend]{return arc.new(TelemetryBackend{id:id,subscribe:subscribe_test,poll:poll_test,cancel:cancel_test,now:now_test,format_timestamp:timestamp_test,log_file_path:path_test,open_url:open_test,release:release_native})}
fn view() TelemetryLogView{return new(handle(1),handle(2),handle(3),backend(1))}
fn event(name string) EventWrapper{return EventWrapper{event_type:name,event_properties:{'FileName':json2.Any('Hello.V'.to_owned()),'count':json2.Any(42),'nested':json2.Any({'enabled':json2.Any(true)})},signed_in:true}}
fn test_event_filters_match_types_keys_strings_and_json_values(){
 mut log:=view();source:=event('ÉDITOR');log.push_event(&source);log.push_event(&EventWrapper{event_type:'other'})
 assert source.event_type=='ÉDITOR'&&log.events.len==2
 for query in ['éditor','filename','hello.v','42','true']{log.set_search_query(query.clone());assert log.filtered_indices==[0]}
 log.set_search_query('missing'.to_owned());assert log.render().empty_message==?string('No events match the current filter')
 log.set_search_query(''.to_owned());assert log.filtered_indices==[0,1]&&log.list_count==2
}
fn test_capacity_eviction_preserves_upstream_expanded_index_rule(){
 mut log:=view();mut inputs:=[]EventWrapper{cap:max_events+2}
 for i in 0 .. max_events+2{inputs<<EventWrapper{event_type:'event-${i}'}}
 log.expanded[0]=true;log.expanded[max_events]=true
 log.push_events(&inputs)
 assert log.events.len==max_events&&log.events[0].event_type=='event-2'
 assert 0 in log.expanded&&max_events !in log.expanded
 assert log.list_count==max_events&&log.notifications==1
}
fn test_entry_render_and_lazy_markdown_cache_keep_shared_owners(){
 mut log:=view();source:=event('click');log.push_event(&source)
 collapsed:=log.render_entry(0);first:=(collapsed.markdown or {panic('collapsed markdown')}).clone()
 assert first.get().source.contains('{ "FileName": "Hello.V", "count": 42, "nested": { "enabled": true } }')
 assert collapsed.timestamp=='12:00'&&collapsed.chevron=='ChevronRight'&&collapsed.signed_in
 assert !collapsed.copy_button_visible_on_hover&&!collapsed.code_overflow_x_scroll&&!collapsed.code_border
 log.click_entry(0);assert log.list_scroll_reveal==?int(0)
 expanded:=log.render_entry(0);second:=(expanded.markdown or {panic('expanded markdown')}).clone()
 again:=log.render_entry(0);third:=(again.markdown or {panic('cached markdown')}).clone()
 assert arc.ptr_eq(&second,&third)&&expanded.chevron=='ChevronDown'&&expanded.copy_button_visible_on_hover, 'same=${arc.ptr_eq(&second,&third)}, expanded=${expanded.expanded}, chevron=${expanded.chevron}, copy=${expanded.copy_button_visible_on_hover}, cache=${log.events[0].expanded_md!=none}'
 assert second.get().source.contains('\n  "FileName": "Hello.V"')
 log.click_entry(0);assert !log.render_entry(0).expanded
 assert log.render_entry(99).empty
 assert log.tab_content_text()=='Telemetry Log'&&log.tab_icon()=='Sparkle'
 focus:=log.focus_handle();assert focus.get().id==3
 log.clear_events();assert log.events.len==0&&log.expanded.len==0&&log.list_count==0
 assert log.render().empty_message==?string('No telemetry events recorded yet')
 assert first.get().source.len>0&&second.get().source.len>0
}
fn test_history_and_queued_events_are_one_batch_with_parse_or_read_toasts(){
 mut log:=view();log.poll() or {panic(err)}
 assert log.events.len==2&&log.events[0].event_type=='historical'&&log.events[1].event_type=='queued'
 assert log.notifications==1&&log.toasts[0].message=='2 telemetry log entries failed to parse'
 log.poll() or {panic(err)};assert log.events.len==2
 mut failed:=new(handle(1),handle(2),handle(3),backend(2));failed.poll() or {panic(err)}
 assert failed.events.len==1&&failed.events[0].event_type=='queued'
 assert failed.toasts[0].message=='Failed to read telemetry log: disk error'
 failed.show_parse_error_toast(1);assert failed.toasts[1].message=='1 telemetry log entry failed to parse'
}
struct StreamProbe {calls u64 cancellations u64}
fn test_live_stream_events_close_and_cancel_once(){
 probe:=arc.new(StreamProbe{});poll_probe:=probe.clone();cancel_probe:=probe.clone()
 host:=arc.new(TelemetryBackend{id:1,subscribe:subscribe_test,poll:fn[poll_probe](id u64,subscription u64) !StreamPoll{
  assert id==1&&subscription==9
  before:=stdatomic.fetch_add_u64(&poll_probe.get().calls,1)
  if before==0{return StreamPoll{status:.event,event:EventWrapper{event_type:'live'}}}
  return StreamPoll{status:.closed}
 },cancel:fn[cancel_probe](id u64,subscription u64){assert id==1&&subscription==9;_ = stdatomic.fetch_add_u64(&cancel_probe.get().cancellations,1)},now:now_test,format_timestamp:timestamp_test,log_file_path:path_test,open_url:open_test,release:release_native})
 mut log:=new(handle(1),handle(2),handle(3),host)
 log.poll() or {panic(err)}
 assert log.events.len==3&&log.events[2].event_type=='live'&&log.notifications==2
 assert stdatomic.load_u64(&probe.get().calls)==2&&stdatomic.load_u64(&probe.get().cancellations)==1
 log.poll() or {panic(err)};assert stdatomic.load_u64(&probe.get().cancellations)==1
}
fn has_events(id u64) bool{return id==7}
fn set_query(id u64,query string){assert id==7&&query=='search'}
fn clear_log(id u64){assert id==7}
fn test_toolbar_switches_active_log_and_retains_click_binding(){
 mut toolbar:=new_toolbar(handle(4),backend(1))
 assert toolbar.render_toolbar().empty
 native:=handle(7);weak:=native.downgrade()
 active:=LogHandle{owner:native,has_events:has_events,set_query:set_query,clear:clear_log}
 assert toolbar.set_active_pane_item(active)==.primary_right
 toolbar.buffer_edited('search'.to_owned())
 rendered:=toolbar.render_toolbar();assert !rendered.clear_disabled&&rendered.search_width==200
 location:=toolbar.set_active_pane_item(none)
 assert location==.hidden&&toolbar.notifications==2, 'location=${location}, notifications=${toolbar.notifications}'
 assert weak.upgrade()!=none
 rendered.click_clear();toolbar.open_log_file()
 assert toolbar.render_toolbar().empty
}
