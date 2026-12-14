// SPDX-License-Identifier: Apache-2.0
module profileractions

import strings
import time

// UNSTABLE: profiler and reliability reporting only.
pub struct ActionTiming implements IClone {
pub:
 name string
 start u64
 end u64
}
pub fn (timing &ActionTiming) duration() u64{return if timing.end>=timing.start{timing.end-timing.start}else{u64(0)}}
pub fn (timing &ActionTiming) runtime() u64{return timing.duration()}
pub struct Running implements IClone {pub: name string; started u64}
pub struct ActionStatistics {
mut:
 // Track problematic polls on the fast path only.
 runtime_to_beat u64=100000
 longest []ActionTiming
 running ?Running
}
pub fn new() ActionStatistics{return ActionStatistics{}}
pub fn (mut stats ActionStatistics) take() ActionStatistics{
 running:=stats.running.clone()
 taken:=ActionStatistics{runtime_to_beat:stats.runtime_to_beat,longest:stats.longest.clone(),running:running.clone()}
 stats.longest.clear()
 stats.runtime_to_beat=100000
 return taken
}
pub fn (stats &ActionStatistics) is_empty() bool{return stats.longest.len==0}
pub fn (mut stats ActionStatistics) update_running_action(name string,started u64){
 stats.running=Running{name:name,started:started}
}
pub fn (mut stats ActionStatistics) save_action_timing_at(now u64){
 running:=stats.running or {return}
 stats.running=none
 // In tests foreground actions may be concurrent and no timing is tracked
 // if the running slot has already been consumed.
 timing:=ActionTiming{name:running.name,start:running.started,end:now}
 runtime:=timing.runtime()
 if runtime<stats.runtime_to_beat{return}
 if stats.longest.len>=5{
  // Preserve the source's boolean min_by_key ordering, including tie order.
  mut replace:=0
  for i in 0 .. stats.longest.len{
   if runtime<stats.longest[i].runtime(){replace=i;break}
  }
  stats.longest[replace]=timing
 }else{stats.longest<<timing}
 mut minimum:=stats.longest[0].runtime()
 for i in 1 .. stats.longest.len{minimum=min(minimum,stats.longest[i].runtime())}
 stats.runtime_to_beat=minimum
}
pub fn (mut stats ActionStatistics) save_action_timing(){stats.save_action_timing_at(time.sys_mono_now())}
pub fn (stats &ActionStatistics) longest_runtimes(include_running bool,now u64) []ActionTiming {
 mut items:=stats.longest.clone()
 if include_running{
  if running:=stats.running{items<<ActionTiming{name:running.name.clone(),start:running.started,end:now}}
 }
 return items
}
fn compare(a &ActionTiming,b &ActionTiming) int{
 if a.runtime()>b.runtime(){return -1}
 if a.runtime()<b.runtime(){return 1}
 return 0
}
pub fn (stats &ActionStatistics) str() string{
 mut values:=stats.longest_runtimes(true,time.sys_mono_now())
 values.sort_with_compare(compare)
 mut out:=strings.new_builder(256)
 out.writeln('Actions that blocked the longest')
 for item in values{out.writeln('${item.runtime()} ns - ${item.name}')}
 return out.str()
}
// V shared state supplies the mutex boundary; no blocking operation occurs
// while the profiler lock is held. The application owns this state.
pub fn update_running_action(shared stats ActionStatistics,name string,started u64){
 $if profiler ? {lock stats {stats.update_running_action(name,started)}}
 $else {drop_owned(name)}
}
pub fn save_action_timing(shared stats ActionStatistics){
 $if profiler ? {lock stats {stats.save_action_timing()}}
}
pub fn take_action_stats(shared stats ActionStatistics) ActionStatistics{
 $if profiler ? {lock stats {return stats.take()}}
 $else {return new()}
}
