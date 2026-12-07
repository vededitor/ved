// SPDX-License-Identifier: Apache-2.0
module helloweb

import sync.arc

// ---------------------------------------------------------------------------
// Prime counting (intentionally brute-force so it hammers the CPU)
// ---------------------------------------------------------------------------
pub fn is_prime(n u64) bool {
 if n<2 {return false}
 if n<4 {return true}
 if n%2==0 || n%3==0 {return false}
 mut i:=u64(5)
 for i<=n/i {
  if n%i==0 || n%(i+2)==0 {return false}
  i+=6
 }
 return true
}
pub fn count_primes_in_range(start u64,end u64) u64 {
 mut count:=u64(0)
 for n:=start;n<end;n++ {if is_prime(n) {count++}}
 return count
}
// ---------------------------------------------------------------------------
// App state
// ---------------------------------------------------------------------------
pub const num_chunks=u64(12)
pub enum Preset { ten_million fifty_million hundred_million }
pub fn (p Preset) label() string {return match p {.ten_million {'10 M'} .fifty_million {'50 M'} .hundred_million {'100 M'}}}
pub fn (p Preset) value() u64 {return match p {.ten_million {10000000} .fifty_million {50000000} .hundred_million {100000000}}}
pub const all_presets=[Preset.ten_million,.fifty_million,.hundred_million]!
pub struct ChunkResult {pub: count u64}
pub struct Run {
pub mut:
 limit u64
 chunks_done u64
 chunk_results []ChunkResult
 total ?u64
 elapsed ?f64
}
pub struct PrimeJob implements Owned {
pub:
 generation u64
 index u64
 start u64
 end u64
 started_ms f64
}
pub fn (job &PrimeJob) execute() u64 {return count_primes_in_range(job.start,job.end)}
// Missing GPUI/web worker services are typed here. schedule consumes its job;
// the host must return completion to complete_chunk on the UI thread, and must
// suppress callbacks after cancel. No work is silently reported as completed.
pub interface TaskRuntime {
 schedule(job PrimeJob) u64
 cancel(id u64)
 now_ms() f64
 notify()
}
pub struct TaskHandle implements Drop {
 runtime arc.Arc[TaskRuntime]
 id u64
}
pub fn (mut task TaskHandle) drop() {task.runtime.get().cancel(task.id);task.runtime.drop()}
pub struct HelloWeb {
 runtime arc.Arc[TaskRuntime]
mut:
 tasks []TaskHandle
 generation u64
pub mut:
 selected_preset Preset
 has_run bool
 current_run Run
 history []string
}
pub fn new_app(runtime arc.Arc[TaskRuntime]) HelloWeb {return HelloWeb{runtime:runtime}}
pub fn (app &HelloWeb) is_running() bool {return app.has_run && app.current_run.total==none}
pub fn (mut app HelloWeb) select_preset(preset Preset) {if !app.is_running() {app.selected_preset=preset}}
pub fn (mut app HelloWeb) start_search() {app.start_limit(app.selected_preset.value())}
// A configurable bound makes the same twelve-way scheduling usable in tests
// without running the ten-million default merely to check ownership.
pub fn (mut app HelloWeb) start_limit(limit u64) {
 chunk_size:=limit/num_chunks
 app.current_run=Run{limit:limit}
 app.has_run=true
 app.tasks.clear()
 app.generation++
 app.runtime.get().notify()
 started:=app.runtime.get().now_ms()
 for i:=u64(0);i<num_chunks;i++ {
  start:=i*chunk_size
  end:=if i==num_chunks-1 {limit} else {start+chunk_size}
  id:=app.runtime.get().schedule(PrimeJob{generation:app.generation,index:i,start:start,end:end,started_ms:started})
  app.tasks << TaskHandle{runtime:app.runtime.clone(),id:id}
 }
}
pub fn (mut app HelloWeb) complete_chunk(generation u64,count u64,started_ms f64) {
 if !app.has_run || generation!=app.generation {return}
 app.current_run.chunk_results << ChunkResult{count:count}
 app.current_run.chunks_done++
 if app.current_run.chunks_done==num_chunks {
  mut total:=u64(0)
  for result in app.current_run.chunk_results {total+=result.count}
  elapsed:=app.runtime.get().now_ms()-started_ms
  app.current_run.total=total
  app.current_run.elapsed=elapsed
  app.history << 'π(${format_number(app.current_run.limit)}) = ${format_number(total)} (${elapsed:.0f} ms, ${num_chunks} chunks)'
 }
 app.runtime.get().notify()
}
pub fn (app &HelloWeb) run_generation() u64 {return app.generation}
pub fn format_number(n u64) string {
 s:=n.str()
 mut out:=''
 for i,c in s {
  if i>0 && (s.len-i)%3==0 {out+=','}
  out+=c.ascii_str()
 }
 return out
}
