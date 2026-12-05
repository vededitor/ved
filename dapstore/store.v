// SPDX-License-Identifier: GPL-3.0-or-later
module dapstore

import os
import semver

pub fn init(mut host Host) {
 host.register_locators_once(['cargo','go','node','python'])
 host.register_handler('run_debug_locator')
 host.register_handler('get_debug_adapter_binary')
 host.register_handler('log_to_debug_console')
}
pub fn new_local(identity Entity,http Entity,runtime Entity,fs Entity,environment Entity,toolchains Entity,worktrees Entity,breakpoints Entity,headless bool,mut host Host) DapStore {
 local:=LocalDapStore{fs:fs.clone(),node_runtime:runtime,http_client:http,environment:environment,toolchain_store:toolchains,is_headless:headless}
 return new_store(identity,.local,[local],[]RemoteDapStore{},breakpoints,worktrees,fs,mut host)
}
pub fn new_remote(identity Entity,project_id u64,remote_client Entity,breakpoints Entity,worktrees Entity,runtime Entity,http Entity,fs Entity,mut host Host) DapStore {
 client:=host.remote_proto(&remote_client)
 remote:=RemoteDapStore{remote_client:remote_client,upstream_client:client,upstream_project_id:project_id,node_runtime:runtime,http_client:http}
 return new_store(identity,.remote,[]LocalDapStore{},[remote],breakpoints,worktrees,fs,mut host)
}
pub fn new_collab(identity Entity,project_id u64,upstream Entity,breakpoints Entity,worktrees Entity,fs Entity,mut host Host) DapStore {
 _=project_id;_=upstream.id()
 return new_store(identity,.collab,[]LocalDapStore{},[]RemoteDapStore{},breakpoints,worktrees,fs,mut host)
}
fn new_store(identity Entity,mode StoreMode,local []LocalDapStore,remote []RemoteDapStore,breakpoints Entity,worktrees Entity,fs Entity,mut host Host) DapStore {
 directory:=os.join_path(host.debug_adapters_dir(),'js-debug-companion')
 request:=host.begin_read_dir(&fs,directory)
 host.spawn_cleanup(CleanupTask{fs:fs,request:[request]})
 return DapStore{identity:identity,mode:mode,local:local,remote:remote,breakpoints:breakpoints,worktrees:worktrees}
}
fn compare_versions(a &string,b &string) int {
 first:=semver.from(os.base(*a)) or {
  _=semver.from(os.base(*b)) or {return 0}
  return -1
 }
 second:=semver.from(os.base(*b)) or {return 1}
 return if first < second{-1}else if second < first{1}else{0}
}
pub fn (mut task CleanupTask) poll(mut host Host) !bool {
 if task.done{return true}
 if !task.scanned {
  result:=host.poll_directory(&task.request[0])!
  if result.pending{return false}
  task.paths=result.paths.clone()
  task.paths.sort_with_compare(compare_versions)
  if task.paths.len>0 {
   if _:=semver.from(os.base(task.paths.last())) {task.paths.delete(task.paths.len-1)}
  }
  task.request=[]Entity{}
  task.scanned=true
 }
 for task.index<task.paths.len {
  if task.request.len==0 {task.request=[host.begin_remove_dir(&task.fs,task.paths[task.index].clone(),true,true)]}
  result:=host.poll_unit(&task.request[0]) or {task.index++;task.request=[]Entity{};continue}
  if result.pending{return false}
  task.request=[]Entity{}
  task.index++
 }
 task.done=true
 return true
}
pub fn (store &'a DapStore) as_local['a]() []LocalBorrow['a] {
 if store.mode!=.local{return []LocalBorrow['a]{}}
 return [LocalBorrow{value:&store.local[0]}]
}
pub fn (store &DapStore) delegate(worktree &Entity,console Entity,mut host Host) !DapAdapterDelegate {
 if store.mode!=.local{return error('Starting session on remote side')}
 source:=&store.local[0]
 return new_delegate(source.fs.clone(),host.snapshot(worktree),console,source.node_runtime.clone(),source.http_client.clone(),source.toolchain_store.clone(),host.begin_environment(&source.environment,worktree),source.is_headless)
}
pub fn (mut store DapStore) get_debug_adapter_binary(definition DebugTaskDefinition,session_id u32,worktree &Entity,console Entity,mut host Host) !BinaryTask {
 match store.mode {
  .local {
   adapter:=host.adapter(&definition.adapter) or {return error('Failed to find a debug adapter')}
   settings:=host.dap_settings(worktree,&adapter)
   mut path:=?string(none)
   if custom:=settings.custom_binary {path=host.resolve_relative_path(worktree,&custom)}
   delegate:=store.delegate(worktree,console,mut host)!
   request:=host.begin_adapter_binary(&adapter,delegate,definition,path,settings.args,settings.env)
   return BinaryTask{mode:.local,store_owner:[store.identity.downgrade()],request:[request],environment:[store.local[0].environment.clone()],worktree:[worktree.clone()]}
  }
  .remote {
   snapshot:=host.snapshot(worktree)
   request:=host.request_binary(&store.remote[0].upstream_client,BinaryRequest{session_id:session_id,project_id:store.remote[0].upstream_project_id,worktree_id:snapshot.id,definition:[definition]})
   return BinaryTask{mode:.remote,request:[request],remote:[store.remote[0].remote_client.clone()],phase:.remote}
  }
  .collab {return error('Debugging is not yet supported via collab')}
 }
}
pub fn (store &DapStore) debug_scenario_for_build_task(build TaskTemplate,adapter string,label string,mut host Host) ScenarioTask {
 _=store.mode
 return ScenarioTask{build:build,label:label,adapter:adapter,locators:host.locators()}
}
pub fn (mut store DapStore) run_debug_locator(name &string,command BuildCommand,mut host Host) !LocatorTask {
 match store.mode {
  .local {
   // Pre-resolve args with existing environment.
   locator:=host.locator(name) or {return error("Couldn't find any locator for task `${command.label}`. Specify the `attach` or `launch` arguments in your debug scenario definition")}
   label:=command.label.clone()
   return LocatorTask{label:label,local:true,request:host.begin_locator(&locator,command)}
  }
  .remote {
   label:=command.label.clone()
   return LocatorTask{label:label,request:host.request_locator(&store.remote[0].upstream_client,LocatorRequest{project_id:store.remote[0].upstream_project_id,locator:name.clone(),command:[command]})}
  }
  .collab {return error('Debugging is not yet supported via collab')}
 }
}

pub fn (mut store DapStore) new_session(label ?string,adapter string,context Entity,parent []Entity,quirks SessionQuirks,mut host Host) Entity {
 id:=store.next_session_id
 store.next_session_id++
 if parent.len>0 {host.add_child(&parent[0],id)}
 mut remote:=[]Entity{}
 mut runtime:=[]Entity{}
 mut http:=[]Entity{}
 if store.mode==.remote {remote<<store.remote[0].remote_client.clone();runtime<<store.remote[0].node_runtime.clone();http<<store.remote[0].http_client.clone()}
 session:=host.new_session(SessionConfig{id:id,parent:parent,label:label,adapter:adapter,task_context:context,quirks:quirks,breakpoint_store:store.breakpoints.clone(),remote_client:remote,node_runtime:runtime,http_client:http})
 store.sessions << SessionEntry{id:id,session:session.clone()}
 host.notify()
 host.subscribe_session(&session,SessionHandler{session_id:id})
 return session
}
pub fn (handler &SessionHandler) handle(kind SessionEventKind,mut store DapStore,mut host Host) {
 match kind {
  .shutdown {host.spawn_shutdown(store.shutdown_session(handler.session_id,mut host))}
  .running {host.emit(StoreEvent{kind:.debug_client_started,session_id:handler.session_id})}
  .restart,.spawn_child_session {}
 }
}
pub fn (store &DapStore) session_by_id(id u32) ?Entity {
 for i in 0..store.sessions.len {if store.sessions[i].id==id{return store.sessions[i].session.clone()}}
 return none
}
pub fn (store &'a DapStore) sessions['a]() []SessionBorrow['a] {
 mut result:=[]SessionBorrow['a]{}
 for i in 0..store.sessions.len {result << SessionBorrow{value:&store.sessions[i].session}}
 return result
}
pub fn (store &'a DapStore) breakpoint_store['a]() &'a Entity {return &store.breakpoints}
pub fn (store &'a DapStore) worktree_store['a]() &'a Entity {return &store.worktrees}
pub fn (mut store DapStore) boot_session(session Entity,definition DebugTaskDefinition,worktree Entity,mut host Host) !BootTask {
 console:=host.console_output(&session)
 snapshot:=host.session_snapshot(&session)
 binary:=store.get_debug_adapter_binary(definition,snapshot.id,&worktree,console,mut host)!
 return BootTask{session:session,worktree:worktree,store:store.identity.downgrade(),binary:binary}
}
pub fn (store &DapStore) handle_ignore_breakpoint_state(id u32,ignore bool,mut host Host) IgnoreTask {
 session:=store.session_by_id(id) or {return IgnoreTask{done:true}}
 return IgnoreTask{request:[host.begin_ignore_breakpoints(&session,ignore)]}
}

pub fn (mut store DapStore) shutdown_session(id u32,mut host Host) ShutdownTask {
 mut index:=-1
 for i in 0..store.sessions.len {if store.sessions[i].id==id{index=i;break}}
 if index<0{return ShutdownTask{error_message:'Could not find session: ${id}'}}
 session:=store.sessions[index].session.clone()
 store.sessions.delete(index)
 snapshot:=host.session_snapshot(&session)
 mut children:=[]ShutdownTask{}
 for child in snapshot.children {children << store.shutdown_session(child,mut host)}
 mut parent_task:=[]ShutdownTask{}
 if parent_id:=snapshot.parent {
  if parent:=store.session_by_id(parent_id) {
   host.remove_child(&parent,id)
   after:=host.session_snapshot(&parent)
   if after.children.len==0 {parent_task << store.shutdown_session(after.id,mut host)}
  }
 }
 own:=host.begin_shutdown(&session)
 host.emit(StoreEvent{kind:.debug_client_shutdown,session_id:id})
 return ShutdownTask{children:children,own:[own],parent:parent_task}
}
pub fn (mut store DapStore) shutdown_sessions(mut host Host) ShutdownTask {
 mut ids:=[]u32{}
 for i in 0..store.sessions.len {ids<<store.sessions[i].id}
 mut tasks:=[]ShutdownTask{}
 for id in ids {tasks << store.shutdown_session(id,mut host)}
 return ShutdownTask{children:tasks}
}
pub fn (mut store DapStore) shared(project_id u64,client Entity) {store.downstream=[SharedClient{client:client,project_id:project_id}]}
pub fn (mut store DapStore) unshared(mut host Host) {store.downstream=[]SharedClient{};host.notify()}
pub fn (mut store DapStore) sync_adapter_options(session &Entity,mut host Host) SharedOptions {
 snapshot:=host.session_snapshot(session)
 mut exceptions:=map[string]PersistedExceptionBreakpoint{}
 for name,enabled in snapshot.exceptions {exceptions[name]=PersistedExceptionBreakpoint{enabled:enabled}}
 options:=shared_options(PersistedAdapterOptions{exception_breakpoints:exceptions})
 store.options[snapshot.adapter]=options.clone()
 return options
}
pub fn (mut store DapStore) set_adapter_options(adapter string,options PersistedAdapterOptions) {store.options[adapter]=shared_options(options)}
pub fn (store &DapStore) adapter_options(name &string) ?SharedOptions {
 value:=store.options[*name] or {return none}
 return value.clone()
}
