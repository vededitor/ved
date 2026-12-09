// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/terminal/src/pty_info.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module ptyinfo

pub enum Platform { unix windows other }
pub struct ProcessIdGetter { pub: handle int fallback_pid u32 }
pub fn new_process_id_getter(handle int, fallback_pid u32) ProcessIdGetter { return ProcessIdGetter{handle:handle,fallback_pid:fallback_pid} }
pub fn (g ProcessIdGetter) fallback_pid() u32 { return g.fallback_pid }
pub fn (g ProcessIdGetter) pid(mut host ProcessHost) ?u32 {
 native := host.foreground_pid(g.handle)
 // Negative means error, zero means no foreground process group. Never send a
 // zero pid to killpg: that would target the current process group.
 if native > 0 { return u32(native) }
 // Windows GetProcessId can return zero when child_watcher has no child; the
 // nonzero fallback avoids the source's historical recursive failure.
 if g.fallback_pid > 0 { return g.fallback_pid }
 return none
}
pub struct ProcessInfo implements IClone { pub: name string cwd string argv []string }
pub struct NativeProcess implements IClone {
pub:
 pid u32
 name ?string
 cwd ?string
 // none represents a command argument that is not valid Unicode.
 argv []?string
}
pub struct RefreshKind { pub: command_always bool = true cwd_always bool = true exe_always bool = true enumerate_tasks bool }
// The sysinfo/platform adapter must retain exactly the requested process set
// when reset is true, evict dead entries, and never enumerate threads.
pub interface ProcessHost {
mut:
 foreground_pid(handle int) i64
 refresh_processes(pids &[]u32, reset bool, kind RefreshKind) []NativeProcess
 kill_process(pid u32) bool
 signal_process_group(pid u32, signal int) bool
}
pub struct MissingProcessHost {}
pub fn (mut _ MissingProcessHost) foreground_pid(_ int) i64 { return -1 }
pub fn (mut _ MissingProcessHost) refresh_processes(_ &[]u32,_ bool,_ RefreshKind) []NativeProcess { return []NativeProcess{} }
pub fn (mut _ MissingProcessHost) kill_process(_ u32) bool { return false }
pub fn (mut _ MissingProcessHost) signal_process_group(_ u32,_ int) bool { return false }
// V has one mutable owner of the cache. A UI2 executor may move this owner to
// its worker or run refresh serially; mutable references never escape a call.
pub struct PtyProcessInfo {
 platform Platform
 refresh_kind RefreshKind
mut:
 system []NativeProcess
 getter ProcessIdGetter
 last_foreground_pid ?u32
 current ?ProcessInfo
 task ?u64
 next_task u64
}
pub fn new(getter ProcessIdGetter, platform Platform, mut host ProcessHost) PtyProcessInfo {
 kind := RefreshKind{}
 // System::new avoids an all-process snapshot. Refresh only the child so it can
 // be killed even before the first foreground refresh. Thread enumeration is
 // disabled, avoiding one retained /proc handle for every thread (#58651).
 pids := [getter.fallback_pid()]
 processes := host.refresh_processes(&pids,true,kind)
 return PtyProcessInfo{platform:platform,getter:getter,refresh_kind:kind,system:processes}
}
// The getter is entirely copyable. Return its value snapshot so callers cannot
// escape a pointer into a destroyed cache (the current checker accepts that
// nested scalar reference even with an explicit named lifetime).
pub fn (info &PtyProcessInfo) pid_getter() ProcessIdGetter { return info.getter }
pub fn (mut info PtyProcessInfo) refresh(mut host ProcessHost) ?NativeProcess {
 pid := info.getter.pid(mut host)?
 fallback := info.getter.fallback_pid()
 // sysinfo does not evict pids omitted from a refresh. Rebuilding when the
 // foreground changes prevents old /proc/<pid>/stat handles accumulating.
 reset := info.last_foreground_pid != ?u32(pid)
 info.last_foreground_pid=pid
 pids := if pid == fallback { [pid] } else { [pid,fallback] }
 info.system=host.refresh_processes(&pids,reset,info.refresh_kind)
 for process in info.system { if process.pid == pid { return process.clone() } }
 return none
}
pub fn (info &PtyProcessInfo) get_child() ?NativeProcess {
 for process in info.system { if process.pid == info.getter.fallback_pid() { return process.clone() } }
 return none
}
pub fn (mut info PtyProcessInfo) kill_current_process(mut host ProcessHost) bool {
 if info.platform == .unix {
  pid := info.getter.pid(mut host) or { return false }
  return host.signal_process_group(pid,9)
 }
 process := info.refresh(mut host) or { return false }
 return host.kill_process(process.pid)
}
pub fn (info &PtyProcessInfo) kill_child_process(mut host ProcessHost) bool {
 process := info.get_child() or { return false }
 return host.kill_process(process.pid)
}
pub fn (info &PtyProcessInfo) terminate_child_process(mut host ProcessHost) bool {
 if info.platform != .unix { return false }
 return host.signal_process_group(info.getter.fallback_pid(),15)
}
pub fn (mut info PtyProcessInfo) load(mut host ProcessHost) ?ProcessInfo {
 process := info.refresh(mut host)?
 name := process.name or { return none }
 cwd := process.cwd or { ''.clone() }
 mut argv := []string{}
 for arg in process.argv { if value := arg { argv << value.clone() } }
 result := ProcessInfo{name:name,cwd:cwd,argv:argv}
 info.current=result.clone()
 return result
}
pub struct TitleChange {
pub:
 task_id u64
 has_changed bool
 changed_cwd ?string
}
pub interface TerminalHost {
mut:
 record_cwd_change(cwd &string)
 emit_title_changed()
}
pub fn (mut info PtyProcessInfo) begin_title_change(mut host ProcessHost) ?TitleChange {
 if info.task != none { return none }
 info.next_task++
 info.task=info.next_task
 mut previous := ?ProcessInfo(none)
 if value := info.current { previous=value.clone() }
 current := info.load(mut host)
 mut changed := false
 mut found_current := false
 mut changed_cwd := ?string(none)
 if before := previous {
  if after := current {
   found_current=true
   changed=before.cwd != after.cwd || before.name != after.name
   if before.cwd != after.cwd { changed_cwd=after.cwd.clone() }
  } else { changed=true }
 } else if after := current { found_current=true;changed=true;changed_cwd=after.cwd.clone() }
 // load already installed an owned snapshot on success. The consumed result
 // is not read again; only a newly absent process clears the previous cache.
 if changed && !found_current { info.current=none }
 return TitleChange{task_id:info.next_task,has_changed:changed,changed_cwd:changed_cwd}
}
pub fn (mut info PtyProcessInfo) finish_title_change(change TitleChange, mut terminal TerminalHost) {
 if info.task != ?u64(change.task_id) { return }
 if change.has_changed {
  if cwd := change.changed_cwd { terminal.record_cwd_change(&cwd) }
  terminal.emit_title_changed()
 }
 info.task=none
}
// This convenience preserves the complete source flow. Asynchronous UI2 hosts
// split begin/finish at their worker-to-window dispatch boundary; the pending
// task id prevents overlapping refresh requests.
pub fn (mut info PtyProcessInfo) emit_title_changed_if_changed(mut host ProcessHost, mut terminal TerminalHost) {
 change := info.begin_title_change(mut host) or { return }
 info.finish_title_change(change,mut terminal)
}
pub fn (info &PtyProcessInfo) pid(mut host ProcessHost) ?u32 { return info.getter.pid(mut host) }
pub fn (info &PtyProcessInfo) cached() ?ProcessInfo { if value := info.current { return value.clone() };return none }
pub fn (info &PtyProcessInfo) process_count() int { return info.system.len }
