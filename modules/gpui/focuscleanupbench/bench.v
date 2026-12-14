// Zed crates/gpui/benches/focus_cleanup.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module focuscleanupbench

pub const entity_count = 10000
pub const fps = 120
pub const sample_size = 10
pub const warm_up_seconds = 1
pub const measurement_seconds = 3
pub const no_drops_group = 'focus_cleanup_no_drops_10000_effects'
pub const final_drops_group = 'focus_cleanup_final_drops_10000_effects'
pub const final_drops_with_windows_group = 'focus_cleanup_final_drops_with_windows_10000_handles_10000_effects'
pub struct CompletedBatch {
pub:
	entities []u64
	dropped []u64
}
// Native V UI focus and entity registry owns the real focus handles;
// the benchmark holds strong IDs until release and weak IDs until verify.
pub interface BenchHost {
	is_release_build() bool
	focused(window u64) ?u64
	weak_upgrade(handle u64) ?u64
	observed_entities() []u64
mut:
	add_empty_window() u64
	observe_new_created_entity() u64
	focus_handle() u64
	focus(window u64,handle u64) !
	downgrade(handle u64) u64
	release_focus(handle u64)
	create_entity() u64
	release_entity(entity u64)
	release_weak(handle u64)
	unsubscribe(subscription u64)
	remove_window(window u64)
	clear_observed()
	begin_measurement(group &string)
	end_measurement()
}
pub fn no_drops(handle_count int,mut host BenchHost) ! {measure(handle_count,false,0,mut host)!}
pub fn final_drops(handle_count int,mut host BenchHost) ! {measure(handle_count,true,0,mut host)!}
pub fn final_drops_with_windows(window_count int,mut host BenchHost) ! {measure(entity_count,true,window_count,mut host)!}
fn prepare(count int,windows &[]u64,mut host BenchHost) ![]u64 {
	mut handles:=[]u64{cap:count}
	for _ in 0 .. count {handles << host.focus_handle()}
	for i in 0 .. windows.len {
		host.focus((*windows)[i],handles[i]) or {
			for handle in handles {host.release_focus(handle)}
			return err
		}
		focused := host.focused((*windows)[i]) or { panic('missing focus') }
		assert focused == handles[i]
	}
	return handles
}
fn run(handles []u64,mut host BenchHost) CompletedBatch {
	mut dropped:=[]u64{cap:handles.len}
	for handle in handles {dropped << host.downgrade(handle)}
	for handle in handles {host.release_focus(handle)}
	mut entities:=[]u64{cap:entity_count}
	for _ in 0 .. entity_count {entities << host.create_entity()}
	return CompletedBatch{entities:entities,dropped:dropped}
}
fn (batch &CompletedBatch) verify(mut host BenchHost) {
	assert batch.entities.len==entity_count
	observed:=host.observed_entities()
	assert observed==batch.entities
	host.clear_observed()
	for handle in batch.dropped {assert host.weak_upgrade(handle)==none}
	for entity in batch.entities {host.release_entity(entity)}
	for handle in batch.dropped {host.release_weak(handle)}
}
pub fn measure(handle_count int,final_drops bool,window_count int,mut host BenchHost) ! {
	assert host.is_release_build(), 'use a production V build'
	assert window_count>=0 && window_count<=handle_count
	mut windows:=[]u64{}
	for _ in 0 .. window_count {windows << host.add_empty_window()}
	subscription:=host.observe_new_created_entity()
	defer {
		host.unsubscribe(subscription)
		for window in windows {host.remove_window(window)}
	}
	group:=if !final_drops {no_drops_group} else if window_count>0 {final_drops_with_windows_group} else {final_drops_group}
	if final_drops {
		handles:=prepare(handle_count,&windows,mut host)!
		host.begin_measurement(&group)
		batch:=run(handles,mut host)
		host.end_measurement()
		batch.verify(mut host)
		for window in windows {assert host.focused(window)==none}
	} else {
		handles:=prepare(handle_count,&windows,mut host)!
		host.begin_measurement(&group)
		batch:=run([]u64{},mut host)
		host.end_measurement()
		batch.verify(mut host)
		for handle in handles {
			weak:=host.downgrade(handle)
			upgraded := host.weak_upgrade(weak) or { panic('missing live focus') }
		assert upgraded==handle
			host.release_weak(weak)
			host.release_focus(handle)
		}
	}
}
// The benchmark driver repeats measure with Criterion-equivalent warmup and
// sampling intervals. Host measures only run(), excluding setup and verify().
pub fn run_all(mut host BenchHost) ! {
	for count in [0,100,1000,10000] {no_drops(count,mut host)!}
	final_drops(10000,mut host)!
	for count in [1,10] {final_drops_with_windows(count,mut host)!}
}
