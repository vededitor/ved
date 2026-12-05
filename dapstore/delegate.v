// SPDX-License-Identifier: GPL-3.0-or-later
module dapstore

import os

pub fn new_delegate(fs Entity,worktree WorktreeSnapshot,status Entity,runtime Entity,http Entity,toolchains Entity,load_env Entity,headless bool) DapAdapterDelegate {
 return DapAdapterDelegate{filesystem:fs,snapshot:worktree,console:status,runtime:runtime,http:http,toolchains:toolchains,load_shell_env_task:load_env,headless:headless}
}
pub fn (delegate &DapAdapterDelegate) worktree_id() u64{return delegate.snapshot.id}
pub fn (delegate &'a DapAdapterDelegate) worktree_root_path['a]() &'a string{return &delegate.snapshot.root}
pub fn (delegate &DapAdapterDelegate) http_client() Entity{return delegate.http.clone()}
pub fn (delegate &DapAdapterDelegate) node_runtime() Entity{return delegate.runtime.clone()}
pub fn (delegate &DapAdapterDelegate) fs() Entity{return delegate.filesystem.clone()}
pub fn (delegate &DapAdapterDelegate) output_to_console(message string,mut host Host){host.output_console(&delegate.console,message) or {}}
pub fn (delegate &DapAdapterDelegate) which(command &string) WhichTask {
 $if windows {return delegate.which_windows(command)}
 return delegate.which_unix(command)
}
pub fn (delegate &DapAdapterDelegate) which_unix(command &string) WhichTask {
 return WhichTask{command:command.clone(),root:delegate.snapshot.root.clone(),request:[delegate.load_shell_env_task.clone()]}
}
pub fn (delegate &DapAdapterDelegate) which_windows(command &string) WhichTask {
 // On Windows, `PATH` is handled differently from Unix. Windows generally expects users to modify the `PATH` themselves,
 // and every program loads it directly from the system at startup.
 // There's also no concept of a default shell on Windows, and you can't really retrieve one, so trying to get shell environment variables
 // from a specific directory doesn’t make sense on Windows.
 return WhichTask{command:command.clone(),root:delegate.snapshot.root.clone(),windows:true}
}
pub fn (mut task WhichTask) poll(mut host Host) !StringPoll {
 if task.finished{return StringPoll{}}
 if task.windows {
  task.finished=true
  found:=host.which_windows(&task.command) or {return StringPoll{}}
  return StringPoll{values:[found]}
 }
 result:=host.poll_environment(&task.request[0])!
 if result.pending{return StringPoll{pending:true}}
 task.finished=true
 present:='PATH' in result.values
 path:=result.values['PATH'] or {''}
 mut path_value:=?string(none)
 if present {path_value=path.clone()}
 found:=host.which_in(&task.command,path_value,&task.root) or {return StringPoll{}}
 return StringPoll{values:[found]}
}
pub fn (delegate &DapAdapterDelegate) shell_env() EnvTask{return EnvTask{request:delegate.load_shell_env_task.clone()}}
pub fn (task &EnvTask) poll(mut host Host) !EnvironmentPoll {
 result:=host.poll_environment(&task.request)!
 if result.pending{return result}
 return EnvironmentPoll{present:true,values:if result.present{result.values.clone()}else{map[string]string{}}}
}
pub fn (delegate &DapAdapterDelegate) toolchain_store() Entity{return delegate.toolchains.clone()}
pub fn (delegate &DapAdapterDelegate) read_text_file(path &string,mut host Host) !ReadTask {
 entry:=delegate.snapshot.entries[*path] or {return error('no worktree entry for path `${*path}`')}
 absolute:=os.join_path(delegate.snapshot.root,entry)
 return ReadTask{request:host.begin_load_file(&delegate.filesystem,absolute)}
}
pub fn (task &ReadTask) poll(mut host Host) !StringPoll{return host.poll_string(&task.request)}
pub fn (delegate &DapAdapterDelegate) is_headless() bool{return delegate.headless}

pub fn (mut store DapStore) handle_run_debug_locator(message LocatorRequest,mut host Host) !LocatorTask {
 if message.command.len==0{return error('missing definition')}
 return store.run_debug_locator(&message.locator,message.command[0].clone(),mut host)
}
pub fn (mut store DapStore) handle_get_debug_adapter_binary(message BinaryRequest,mut host Host) !BinaryTask {
 if message.definition.len==0{return error('missing definition')}
 channels:=host.console_channel()
 host.spawn_console_worker(ConsoleWorker{store:store.identity.downgrade(),receiver:channels.receiver.clone(),session_id:message.session_id})
 worktree:=host.worktree_for_id(&store.worktrees,message.worktree_id) or {return error('Failed to find worktree with a given ID')}
 return store.get_debug_adapter_binary(message.definition[0].clone(),message.session_id,&worktree,channels.sender.clone(),mut host)
}
pub fn (worker &ConsoleWorker) poll(store &DapStore,mut host Host) !bool {
 _=worker.store.upgrade() or {return false}
 result:=host.poll_console(&worker.receiver)!
 if result.pending{return true}
 if result.closed{return false}
 if store.downstream.len>0 {
  host.send_console(&store.downstream[0].client,ConsoleMessage{project_id:store.downstream[0].project_id,session_id:worker.session_id,message:result.message.clone()}) or {}
 }
 return true
}
pub fn (store &DapStore) handle_log_to_debug_console(message ConsoleMessage,mut host Host) {
 session:=store.session_by_id(message.session_id) or {return}
 console:=host.console_output(&session)
 host.output_console(&console,message.message) or {}
}
