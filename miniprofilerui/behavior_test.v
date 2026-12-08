module miniprofilerui
import math.unsigned
fn sample(file string,start u64,duration u64) Timing {return Timing{location:Location{file:file,line:4,column:2},start:nanos(start),duration:nanos(duration)}}
fn test_settings_noop_and_window_lifecycle() {
 mut app:=App{}
 settings:=from_settings(true) or {panic(err)};init(settings,mut app)
 assert app.trace_enabled && app.action_visible && app.settings_observer_registered
 mut window:=open_performance_profiler(nanos(1),true,none,mut app)
 window.apply_deltas([ThreadDelta{thread_id:1,new_timings:[sample('file',0,2000000)]}])
 retained:=open_performance_profiler(nanos(2),false,window,mut app)
 assert retained.timings.len==1 && retained.startup_time==nanos(1) && !retained.has_workspace
 assert app.window_activations==1
 settings_changed(true,mut app);assert app.removed_windows==0
 settings_changed(false,mut app);assert app.removed_windows==1 && !app.action_visible
}
fn test_visibility_cutoff_filters_and_cap() {
 items:=[sample('old',0,1000000),sample('edge',1000000,1000000),sample('miniprofiler_ui.rs',3000000,2000000),sample('tiny',4000000,999999)]
 tail:=visible_tail(&items,nanos(2000000));assert tail.len==3 && tail[0].location.file=='edge'
 filtered:=filter_timings(tail,false);assert filtered.len==1 && filtered[0].location.file=='edge'
 mut many:=[]Timing{};for i in 0..10005 {many<<sample('x',u64(i),1000000)}
 capped:=visible_tail(&many,nanos(0));assert capped.len==10000 && capped[0].start==nanos(5)
}
fn test_merge_order_and_equal_start_stability() {
 merged:=kway_merge([[sample('a',1,1000000),sample('c',3,1000000)],[sample('b',1,1000000),sample('d',4,1000000)]])
 assert merged.len==4 && merged[0].location.file=='a' && merged[1].location.file=='b' && merged[2].location.file=='c'
}
fn test_accumulation_name_fill_and_unseen_collection() {
 mut window:=new(nanos(0),true)
 snapshots:=[ThreadTimings{thread_id:1,timings:[sample('file',0,2000000)]},ThreadTimings{thread_id:2,timings:[sample('other',0,2000000)]}]
 window.poll_timings(1,&snapshots,nanos(3000000));window.poll_timings(1,&snapshots,nanos(4000000))
 assert window.timings.len==1 && window.timings[0].timings.len==1
 window.apply_deltas([ThreadDelta{thread_id:1,thread_name:'worker',new_timings:[sample('next',4000000,2000000)]}])
 assert window.timings[0].thread_name or {''} == 'worker'
 assert window.timings[0].timings.len==2
 window.set_source(.all_threads,nanos(0));window.poll_timings(1,&snapshots,nanos(3000000));assert window.timings.len==2
}
fn test_shared_display_snapshot_retains_prior_data() {
 mut window:=new(nanos(0),true)
 window.apply_deltas([ThreadDelta{thread_id:1,new_timings:[sample('first',0,2000000)]}]);window.rebuild_display_timings(nanos(3000000))
 snapshot:=window.display_timings.clone()
 window.apply_deltas([ThreadDelta{thread_id:1,new_timings:[sample('second',3000000,2000000)]}]);window.rebuild_display_timings(nanos(5000000))
 assert snapshot.get().values.len==1 && window.display_timings.get().values.len==2
}
fn test_remote_poll_interval_clock_pause_and_cancel() {
 mut window:=new(nanos(0),true);window.set_remote_client(new_remote_client(42));window.set_source(.remote_all_threads,nanos(100))
 request:=window.poll_request(nanos(100)) or {panic('request')};assert request.client_id==42 && !request.foreground_only && !request.cancelled.load()
 assert window.poll_request(nanos(101))==none
 assert window.receive_response(&request,RemoteResponse{now_nanos:1000000,threads:[ThreadDelta{thread_id:8,new_timings:[sample('remote',0,2000000)]}]},nanos(500))
 assert window.now_nanos(nanos(800))==nanos(1000300)
 window.toggle_pause(nanos(800));assert request.cancelled.load()
 assert !window.receive_response(&request,RemoteResponse{},nanos(900))
 window.toggle_pause(nanos(1000));next:=window.poll_request(nanos(1000)) or {panic('resumed request')};assert next.generation>request.generation
 window.set_source(.foreground,nanos(1100));assert next.cancelled.load() && window.timings.len==0
}
fn test_timing_geometry_windows_path_and_u128() {
 bar:=render_timing(nanos(1000000),nanos(10000000),TimingBar{location:Location{file:'C:\\src\\file.rs',line:10,column:3},start_nanos:nanos(0),duration_nanos:nanos(3000000),color_index:9})
 assert bar.label=='file.rs:10:3' && bar.clipboard_text==bar.label && bar.duration_text=='3.0 ms'
 assert bar.start_fraction==0 && bar.width_fraction==f32(0.2)
 high:=unsigned.uint128_new(0,1)
 mut window:=new(high,true)
 assert window.now_nanos(high+nanos(42))==nanos(42)
}
fn test_render_dropdown_autoscroll_and_pause() {
 mut window:=new(nanos(0),true)
 snapshots:=[ThreadTimings{thread_id:1,timings:[sample('file',0,2000000)]}]
 output:=window.render(1,&snapshots,nanos(3000000),-100,120,0,10)
 assert output.autoscroll && output.rows.len==1 && output.pause_label=='Pause' && output.source_dropdown.sources.len==2
 window.toggle_pause(nanos(0));second:=window.render(1,&snapshots,nanos(5000000),0,100,0,10)
 assert second.pause_label=='Resume' && !second.autoscroll && window.animation_requests==1
}
fn test_export_shape_and_exact_u128_numbers() {
 mut window:=new(nanos(0),true)
 window.apply_deltas([ThreadDelta{thread_id:1,new_timings:[Timing{location:Location{file:'x'},start:unsigned.uint128_new(0,1),duration:nanos(2000000)}]}])
 flat:=window.export_data() or {panic('export')};assert flat.contains('18446744073709551616') && !flat.contains('thread_id')
 window.source=.all_threads;grouped:=window.export_data() or {panic('export')};assert grouped.contains('"thread_id":1') && grouped.contains('"thread_name":null')
}
fn test_siphash_location_stability() {
 empty:=[]u8{};assert siphash13(&empty)==u64(0xd1fba762150c532c)
 a:=Location{file:'file.rs',line:1,column:2};b:=Location{file:'file.rs',line:1,column:3}
 assert location_color_index(&a)==location_color_index(&a) && location_color_index(&a)!=location_color_index(&b)
}
