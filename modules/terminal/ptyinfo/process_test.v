// vtest vflags: -ownership
module ptyinfo

struct FixtureProcessHost { mut: pid i64 = 9 name string = 'shell' cwd string = '/work' reset_flags []bool signals []string absent bool }
fn (mut h FixtureProcessHost) foreground_pid(_ int) i64 { return h.pid }
fn (mut h FixtureProcessHost) refresh_processes(pids &[]u32, reset bool, kind RefreshKind) []NativeProcess {
 assert !kind.enumerate_tasks && kind.command_always && kind.cwd_always && kind.exe_always
 h.reset_flags << reset
 mut result:=[]NativeProcess{}
 if h.absent { return result }
 for pid in *pids { result << NativeProcess{pid:pid,name:h.name.clone(),cwd:h.cwd.clone(),argv:[?string('cmd'),?string(none)]} }
 return result
}
fn (mut h FixtureProcessHost) kill_process(pid u32) bool { h.signals << 'kill:${pid}'; return true }
fn (mut h FixtureProcessHost) signal_process_group(pid u32,signal int) bool { h.signals << '${signal}:${pid}';return true }
struct FixtureTerminal { mut: cwd string events int }
fn (mut t FixtureTerminal) record_cwd_change(cwd &string) { t.cwd=cwd.clone() }
fn (mut t FixtureTerminal) emit_title_changed() { t.events++ }
fn test_pid_fallback_bounded_refresh_and_signals() {
 mut host:=FixtureProcessHost{}
 getter:=new_process_id_getter(-1,7)
 mut info:=new(getter,.unix,mut host)
 assert info.get_child()?.pid == 7
 assert info.load(mut host)?.argv == ['cmd']
 assert info.process_count() == 2
 host.pid=10
 assert info.load(mut host)?.name == 'shell'
 assert info.process_count() == 2
 assert info.kill_current_process(mut host)
 assert info.kill_child_process(mut host)
 assert info.terminate_child_process(mut host)
 assert host.signals == ['9:10','kill:7','15:7']
 host.pid=0
 assert getter.pid(mut host)? == 7
 assert new_process_id_getter(0,0).pid(mut host) == none
}
fn test_title_changes_ignore_argv_and_do_not_overlap() {
 mut host:=FixtureProcessHost{}
 mut terminal:=FixtureTerminal{}
 mut info:=new(new_process_id_getter(1,7),.unix,mut host)
 first:=info.begin_title_change(mut host)?
 assert info.begin_title_change(mut host) == none
 info.finish_title_change(first,mut terminal)
 assert terminal.events == 1 && terminal.cwd == '/work'
 info.emit_title_changed_if_changed(mut host,mut terminal)
 assert terminal.events == 1
 host.name='changed'
 info.emit_title_changed_if_changed(mut host,mut terminal)
 assert terminal.events == 2
 host.absent=true
 info.emit_title_changed_if_changed(mut host,mut terminal)
 assert terminal.events == 3 && info.cached() == none
}
