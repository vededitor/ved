module macosdisplaylink

import math
import sync.arc

#include "@VMODROOT/modules/platform/macos/macosdisplaylink/fixture.h"
fn C.dl_reset()
fn C.dl_fail(int)
fn C.dl_code(int) int
fn C.dl_create() u64
fn C.dl_release(u64)
fn C.dl_retain(u64) u64
fn C.dl_start() int
fn C.dl_stop() int
fn C.dl_dispatch_new() u64
fn C.dl_resume(u64)
fn C.dl_merge(u64,u64)
fn C.dl_cancel(u64)
fn C.dl_dispatch_release(u64)
fn C.dl_signal_new() u64
fn C.dl_signal_release(u64)
fn C.dl_record(u64,i64)
fn C.dl_has_signal(u64) int
fn C.dl_take(u64) i64
fn C.dl_stat(int) int
fn C.dl_warn()
fn C.dl_capture_enabled() int
fn C.dl_set_capture(int)

fn pin_for_test(_ Registry) ! {}
fn on_main_thread() bool {return true}
fn create_link() CreateLinkResult {
	code:=C.dl_code(1)
	return CreateLinkResult{code:code,id:if code==0 {C.dl_create()} else {u64(0)}}
}
fn set_callback(_ u64,_ OutputCallback,_ u32) int {return C.dl_code(2)}
fn set_display(_ u64,_ u32) int {return C.dl_code(3)}
fn start_link(_ u64) int {return C.dl_start()}
fn stop_link(_ u64) int {return C.dl_stop()}
fn release_link(id u64) {C.dl_release(id)}
fn retain_link(id u64) u64 {return C.dl_retain(id)}
fn create_dispatch() !u64 {return C.dl_dispatch_new()}
fn set_context(_ u64,_ u64) {}
fn set_handler(_ u64,_ fn(u64)) {}
fn resume_dispatch(id u64) {C.dl_resume(id)}
fn merge_dispatch(id u64,data u64) {C.dl_merge(id,data)}
fn cancel_dispatch(id u64) {C.dl_cancel(id)}
fn release_dispatch(id u64) {C.dl_dispatch_release(id)}
fn create_signal() u64 {return C.dl_signal_new()}
fn release_signal(id u64) {C.dl_signal_release(id)}
fn record_signal(id u64,signal Signal) {C.dl_record(id,signal.at)}
fn take_signal(id u64) ?Signal {if C.dl_has_signal(id)==0 {return none};return Signal{at:C.dl_take(id)}}
fn capture_enabled() bool {return C.dl_capture_enabled()!=0}
fn host_time() u64 {return 10000000}
fn now() i64 {return 20000000}
fn clock_frequency() f64 {return 1e9}
fn warn(_ &string) {C.dl_warn()}
fn noop(_ u64) {}
fn fixture_host() Host {
	return Host{pin_registry:pin_for_test,main_thread:on_main_thread,create_link:create_link,set_output_callback:set_callback,set_display:set_display,start_link:start_link,stop_link:stop_link,release_link:release_link,retain_link:retain_link,create_dispatch:create_dispatch,set_dispatch_context:set_context,set_dispatch_handler:set_handler,resume_dispatch:resume_dispatch,merge_dispatch:merge_dispatch,cancel_dispatch:cancel_dispatch,release_dispatch:release_dispatch,create_signal:create_signal,release_signal:release_signal,record_signal:record_signal,take_signal:take_signal,capture_enabled:capture_enabled,current_host_time:host_time,now:now,host_clock_frequency:clock_frequency,warn:warn}
}

fn test_paired_clock_samples_invalid_values_and_exact_duration_rounding() {
	received:=i64(1000000000)
	first:=CVTimeStamp{host_time:4000000,flags:timestamp_host_time_valid}
	second:=CVTimeStamp{host_time:1760000,flags:timestamp_host_time_valid}
	assert frame_request_instant(&first,10000000,1e9,received)==received-6000000
	assert frame_request_instant(&second,2000000,24e6,received)==received-10000000
	valid:=CVTimeStamp{host_time:1000,flags:timestamp_host_time_valid}
	assert frame_request_instant(none,2000,1e9,received)==received
	assert frame_request_instant(&CVTimeStamp{host_time:1000},2000,1e9,received)==received
	assert frame_request_instant(&CVTimeStamp{version:1,host_time:1000,flags:timestamp_host_time_valid},2000,1e9,received)==received
	assert frame_request_instant(&valid,999,1e9,received)==received
	for invalid in [0.0,-1.0,math.nan(),math.inf(1),f64(2.2250738585072014e-308)] {
		assert frame_request_instant(&valid,2000,invalid,received)==received
	}
	assert duration_from_seconds(f64(1)/1024) or {panic('duration')} == Duration{nanoseconds:976562}
	assert duration_from_seconds(f64(3)/1024) or {panic('duration')} == Duration{nanoseconds:2929688}
	assert duration_from_seconds(1.9999999996) or {panic('duration')} == Duration{seconds:2}
	assert duration_from_seconds(-1)==none && duration_from_seconds(18446744073709551616.0)==none
	assert checked_sub_instant(i64(-9223372036854775807)-1,Duration{nanoseconds:1})==none
}

fn exercise_windows() {
	registry:=new_registry(fixture_host()) or {panic(err)}
	mut first:=new_window_frame_source(registry.clone(),100,noop) or {panic(err)}
	mut second:=new_window_frame_source(registry.clone(),101,noop) or {panic(err)}
	assert first.debug_state().contains('"attached":false')
	first.start(7) or {panic(err)};second.start(7) or {panic(err)}
	assert C.dl_stat(0)==1 && C.dl_stat(2)==1 && registry.display_state(7).subscribers==2
	stamp:=CVTimeStamp{host_time:4000000,flags:timestamp_host_time_valid}
	assert display_link_output_callback(&registry,&stamp,7)==0
	assert C.dl_stat(7)==2
	assert (first.take_signal() or {panic('signal')}).at==14000000
	assert first.take_signal()==none
	first.stop();assert registry.display_state(7).subscribers==1 && C.dl_stat(3)==0
	second.stop();assert C.dl_stat(3)==1 && !registry.display_state(7).running
	_ = display_link_output_callback(&registry,&stamp,7)
	assert C.dl_stat(7)==2
	first.start(7) or {panic(err)}
	assert C.dl_stat(0)==1 && C.dl_stat(2)==2
	first.start(8) or {panic(err)}
	assert C.dl_stat(0)==2 && C.dl_stat(2)==3 && C.dl_stat(3)==2
	assert first.debug_state().contains('"display_id":8')
	drop_owned(first);drop_owned(second)
	assert C.dl_stat(5)==0 && C.dl_stat(8)==0 && C.dl_stat(6)==2
	_ = display_link_output_callback(&registry,none,8)
	assert C.dl_stat(7)==2 && C.dl_stat(1)==0
}
fn test_shared_display_subscription_and_late_callback_cleanup() {
	C.dl_reset();exercise_windows()
	assert C.dl_stat(1)==0 && C.dl_stat(5)==0 && C.dl_stat(8)==0
}

fn test_failed_start_rolls_back_and_stop_failure_only_logs() {
	C.dl_reset()
	registry:=new_registry(fixture_host()) or {panic(err)}
	mut window:=new_window_frame_source(registry.clone(),1,noop) or {panic(err)}
	C.dl_fail(4)
	if _ := window.start(7) {assert false} else {assert err.msg().contains('start display link')}
	assert registry.display_state(7).subscribers==0 && !registry.display_state(7).running
	assert window.take_signal()==none && window.debug_state().contains('"attached":false')
	C.dl_fail(0);window.start(7) or {panic(err)}
	assert C.dl_stat(0)==1 && C.dl_stat(2)==2
	C.dl_set_capture(0);_ = display_link_output_callback(&registry,none,7)
	assert C.dl_stat(7)==1 && window.take_signal()==none
	C.dl_fail(5);window.stop()
	assert C.dl_stat(9)==1 && !registry.display_state(7).running
	drop_owned(window);assert C.dl_stat(5)==0 && C.dl_stat(8)==0
}

fn exercise_native_clones() {
	link:=new_display_link(7,display_link_output_callback,fixture_host()) or {panic(err)}
	copy:=link.clone()
	assert link.id==copy.id && link.str().contains('DisplayLink')
	assert C.dl_stat(4)==1
}
fn test_native_error_cleanup_and_foreign_handle_clones() {
	for stage in [1,2,3] {
		C.dl_reset();C.dl_fail(stage)
		if link := new_display_link(7,display_link_output_callback,fixture_host()) {drop_owned(link);assert false}
		assert C.dl_stat(1)==if stage==1 {0} else {1}
	}
	C.dl_reset();exercise_native_clones();assert C.dl_stat(1)==2
}

struct ProbeState {mut: registries []arc.Weak[RegistryCore]}
struct Probe {mut: state shared ProbeState}
fn probe_callback(probe &Probe) {
	mut retained:=[]Registry{}
	rlock probe.state {
		if probe.state.registries.len>0 {
			if owner:=probe.state.registries[0].upgrade() {retained << Registry{core:owner}}
		}
	}
	for registry in retained {_ = registry.display_state(7);_ = display_link_output_callback(&registry,none,7)}
}
fn test_native_start_stop_callbacks_reenter_unlocked_registry() {
	C.dl_reset()
	probe:=arc.new(Probe{state:ProbeState{}})
	start_probe:=probe.clone();stop_probe:=probe.clone()
	backend:=Host{...fixture_host(),start_link:fn[start_probe](_ u64) int {probe_callback(start_probe.get());return C.dl_start()},stop_link:fn[stop_probe](_ u64) int {probe_callback(stop_probe.get());return C.dl_stop()}}
	registry:=new_registry(backend) or {panic(err)}
	weak:=registry.core.downgrade()
	probe_view:=probe.get()
	lock probe_view.state {probe_view.state.registries << weak}
	mut window:=new_window_frame_source(registry.clone(),1,noop) or {panic(err)}
	window.start(7) or {panic(err)}
	assert C.dl_stat(7)==1
	window.stop();assert C.dl_stat(7)==1
	drop_owned(window);assert C.dl_stat(5)==0 && C.dl_stat(8)==0
}
