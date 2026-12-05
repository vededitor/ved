// vtest vflags: -ownership
module dapstore

fn release_mock(id u64){assert id>0}
fn owner(id u64) Entity{return entity(id,release_mock)}
struct SessionData implements IClone {
mut:
 id u32
 parent ?u32
 children []u32
 adapter string
 exceptions map[string]bool
}
struct MockHost {
mut:
 pending bool
 binary DebugAdapterBinary
 env map[string]string
 proxy bool
 shares bool
 forwarded []PortForward
 builds []string
 custom_path ?string
 directory []string
 removals []string
 cleanup []CleanupTask
 scenarios int
 scenario_after int=1
 missing_locator bool
 failed_locator bool
 missing_adapter bool
 session_data map[u32]SessionData
 events []StoreEvent
 notifications int
 errors []string
 shutdown_order []u32
 shutdown_tasks []ShutdownTask
 vars_local []Variable
 vars_global []Variable
 eval_value string='evaluated'
 eval_error bool
 output []string
 used_path ?string
 loaded []string
}
fn (mut host MockHost) register_locators_once(names []string){assert names==['cargo','go','node','python']}
fn (mut host MockHost) register_handler(name string){assert name.len>0}
fn (mut host MockHost) remote_proto(remote &Entity) Entity{assert remote.id()>0;return owner(30)}
fn (mut host MockHost) debug_adapters_dir() string{return '/adapters'}
fn (mut host MockHost) begin_read_dir(fs &Entity,path string) Entity{assert fs.id()>0 && path.ends_with('js-debug-companion');return owner(31)}
fn (mut host MockHost) poll_directory(request &Entity) !DirectoryPoll{assert request.id()>0;return DirectoryPoll{pending:host.pending,paths:host.directory.clone()}}
fn (mut host MockHost) begin_remove_dir(fs &Entity,path string,recursive bool,ignore_missing bool) Entity{assert fs.id()>0 && recursive && ignore_missing;host.removals<<path;return owner(32)}
fn (mut host MockHost) poll_unit(request &Entity) !UnitPoll{assert request.id()>0;return UnitPoll{pending:host.pending}}
fn (mut host MockHost) spawn_cleanup(task CleanupTask){host.cleanup<<task}
fn (mut host MockHost) adapter(name &string) ?Entity{assert name.len>0;if host.missing_adapter{return none};return owner(33)}
fn (mut host MockHost) dap_settings(worktree &Entity,adapter &Entity) DapSettings{assert worktree.id()>0 && adapter.id()>0;return DapSettings{custom_binary:host.custom_path}}
fn (mut host MockHost) resolve_relative_path(worktree &Entity,path &string) string{assert worktree.id()>0;return '/project/${*path}'}
fn (mut host MockHost) snapshot(worktree &Entity) WorktreeSnapshot{return WorktreeSnapshot{id:worktree.id(),root:'/project',entries:{'main.v':'main.v'}}}
fn (mut host MockHost) begin_environment(environment &Entity,worktree &Entity) Entity{assert environment.id()>0 && worktree.id()>0;return owner(34)}
fn (mut host MockHost) poll_environment(request &Entity) !EnvironmentPoll{assert request.id()>0;return EnvironmentPoll{pending:host.pending,present:true,values:host.env.clone()}}
fn (mut host MockHost) begin_adapter_binary(adapter &Entity,delegate DapAdapterDelegate,definition DebugTaskDefinition,path ?string,args ?[]string,env ?map[string]string) Entity{assert adapter.id()>0 && delegate.worktree_id()>0 && definition.adapter.len>0;_=args;_=env;host.custom_path=path;return owner(35)}
fn (mut host MockHost) poll_binary(request &Entity) !BinaryPoll{assert request.id()>0;return BinaryPoll{pending:host.pending,values:[host.binary.clone()]}}
fn (mut host MockHost) request_binary(client &Entity,message BinaryRequest) Entity{assert client.id()>0 && message.definition.len==1;return owner(36)}
fn (mut host MockHost) proxy_commands(remote &Entity,connection &TcpArguments,timeout u64,binary &DebugAdapterBinary) ![]ProxyCommands{assert remote.id()>0 && connection.port>0 && timeout>0;_=binary.command;if host.proxy{return [ProxyCommands{proxy:Command{program:'proxy',args:['outer']},child:Command{program:'child',args:['inner']}}]};return []ProxyCommands{}}
fn (mut host MockHost) build_command(remote &Entity,command ?string,args &[]string,env &map[string]string,cwd ?string,forward &[]PortForward) !Command{assert remote.id()>0;_=cwd;program:=command or {'remote'};host.builds<<program.clone();host.forwarded=forward.clone();return Command{program:'ssh-${program}',args:args.clone(),env:env.clone()}}
fn (mut host MockHost) shares_network(remote &Entity) bool{assert remote.id()>0;return host.shares}
fn (mut host MockHost) unused_port(address &string) !u16{assert *address=='127.0.0.1';return 4500}
fn (mut host MockHost) default_timeout() u64{return 1000}
fn (mut host MockHost) locators() []Entity{return [owner(37),owner(38)]}
fn (mut host MockHost) locator(name &string) ?Entity{assert name.len>0;if host.missing_locator{return none};return owner(37)}
fn (mut host MockHost) begin_scenario(locator &Entity,build &TaskTemplate,label &string,adapter &string) Entity{assert locator.id()>0;_=build.label;_=label.len;_=adapter.len;host.scenarios++;return owner(39)}
fn (mut host MockHost) poll_scenario(request &Entity) !ScenarioPoll{assert request.id()>0;return ScenarioPoll{pending:host.pending,values:if host.scenarios>=host.scenario_after{[DebugScenario{label:'generated',adapter:'debug'}]}else{[]DebugScenario{}}}}
fn (mut host MockHost) begin_locator(locator &Entity,command BuildCommand) Entity{assert locator.id()>0 && command.label.len>0;return owner(40)}
fn (mut host MockHost) request_locator(client &Entity,message LocatorRequest) Entity{assert client.id()>0 && message.command.len>0;return owner(40)}
fn (mut host MockHost) poll_request(request &Entity) !RequestPoll{assert request.id()>0;if host.failed_locator{return error('locator failed')};return RequestPoll{pending:host.pending,values:[DebugRequest{kind:'launch',arguments:'{}'}]}}
fn (mut host MockHost) add_child(parent &Entity,id u32){key:=u32(parent.id()-100);mut data:=host.session_data[key] or {SessionData{id:key}};data.children<<id;host.session_data[key]=data}
fn (mut host MockHost) new_session(config SessionConfig) Entity{mut parent:=?u32(none);if config.parent.len>0{parent=u32(config.parent[0].id()-100)};host.session_data[config.id]=SessionData{id:config.id,parent:parent,adapter:config.adapter.clone()};return owner(u64(config.id)+100)}
fn (mut host MockHost) subscribe_session(session &Entity,handler SessionHandler){assert session.id()==u64(handler.session_id)+100}
fn (mut host MockHost) session_snapshot(session &Entity) SessionSnapshot{key:=u32(session.id()-100);data:=host.session_data[key] or {SessionData{id:key,adapter:'debug'}};return SessionSnapshot{id:key,parent:data.parent,children:data.children.clone(),adapter:data.adapter.clone(),exceptions:data.exceptions.clone()}}
fn (mut host MockHost) console_output(session &Entity) Entity{assert session.id()>0;return owner(41)}
fn (mut host MockHost) begin_boot(session &Entity,binary DebugAdapterBinary,worktree Entity,store WeakEntity) Entity{assert session.id()>0 && worktree.id()>0 && binary.command!=none;_=store.upgrade();return owner(42)}
fn (mut host MockHost) begin_ignore_breakpoints(session &Entity,ignore bool) Entity{assert session.id()>0;_=ignore;return owner(43)}
fn (mut host MockHost) buffer_snapshot(buffer &Entity) Entity{assert buffer.id()>0;return owner(44)}
fn (mut host MockHost) variables(session &Entity,frame u64,global bool,local bool) []Variable{assert session.id()>0 && frame>0;if global{return host.vars_global.clone()};assert local;return host.vars_local.clone()}
fn (mut host MockHost) anchor_after(snapshot &Entity,row u32,column u32) Anchor{return Anchor{snapshot_id:snapshot.id(),row:row,column:column}}
fn (mut host MockHost) begin_evaluate(session &Entity,frame u64,expression string,context string) Entity{assert session.id()>0 && frame>0 && expression.len>0 && context=='variables';return owner(45)}
fn (mut host MockHost) poll_string(request &Entity) !StringPoll{assert request.id()>0;if host.eval_error{return error('eval error')};return StringPoll{pending:host.pending,values:[host.eval_value.clone()]}}
fn (mut host MockHost) remove_child(parent &Entity,id u32){key:=u32(parent.id()-100);mut data:=host.session_data[key] or {SessionData{id:key}};data.children=data.children.filter(it!=id);host.session_data[key]=data}
fn (mut host MockHost) begin_shutdown(session &Entity) Entity{host.shutdown_order<<u32(session.id()-100);return owner(46)}
fn (mut host MockHost) spawn_shutdown(incoming ShutdownTask){host.shutdown_tasks<<incoming}
fn (mut host MockHost) worktree_for_id(store &Entity,id u64) ?Entity{assert store.id()>0;return owner(id)}
fn (mut host MockHost) console_channel() ConsolePair{return ConsolePair{sender:owner(47),receiver:owner(48)}}
fn (mut host MockHost) spawn_console_worker(worker ConsoleWorker){assert worker.receiver.id()>0}
fn (mut host MockHost) poll_console(receiver &Entity) !ConsolePoll{assert receiver.id()>0;return ConsolePoll{closed:true}}
fn (mut host MockHost) send_console(client &Entity,message ConsoleMessage) !{assert client.id()>0;host.output<<message.message.clone()}
fn (mut host MockHost) output_console(sender &Entity,message string) !{assert sender.id()>0;host.output<<message}
fn (mut host MockHost) which_windows(command &string) ?string{return 'C:/${*command}.exe'}
fn (mut host MockHost) which_in(command &string,path ?string,cwd &string) ?string{host.used_path=path;return '${*cwd}/${*command}'}
fn (mut host MockHost) begin_load_file(fs &Entity,path string) Entity{assert fs.id()>0;host.loaded<<path;return owner(49)}
fn (mut host MockHost) notify(){host.notifications++}
fn (mut host MockHost) emit(event StoreEvent){host.events<<event}
fn (mut host MockHost) log_error(message string){host.errors<<message}
fn local_store(mut host MockHost) DapStore{return new_local(owner(1),owner(2),owner(3),owner(4),owner(5),owner(6),owner(7),owner(8),false,mut host)}

fn test_cleanup_preserves_latest_semver_and_removes_invalid_directories(){
 mut host:=MockHost{directory:['/adapters/1.0.0','/adapters/not-version','/adapters/2.0.0','/adapters/1.5.0']}
 _=local_store(mut host)
 mut task:=host.cleanup.pop()
 assert task.poll(mut host) or {panic(err)}
 assert host.removals==['/adapters/not-version','/adapters/1.0.0','/adapters/1.5.0']
}
fn test_local_binary_waits_then_merges_adapter_environment_last(){
 mut host:=MockHost{pending:true,binary:DebugAdapterBinary{command:'debug',envs:{'KEY':'adapter'}},env:{'KEY':'shell','PATH':'/bin'},custom_path:'debugger'}
 mut store:=local_store(mut host)
 worktree:=owner(9)
 mut task:=store.get_debug_adapter_binary(DebugTaskDefinition{adapter:'debug'},1,&worktree,owner(10),mut host) or {panic(err)}
 assert (host.custom_path or {''})=='/project/debugger'
 assert (task.poll(mut host) or {panic(err)}).pending
 host.pending=false
 result:=task.poll(mut host) or {panic(err)}
 assert result.values[0].envs['KEY']=='adapter' && result.values[0].envs['PATH']=='/bin'
}
fn test_remote_binary_proxy_conversion_keeps_child_and_timeout(){
 mut host:=MockHost{proxy:true}
 remote:=owner(1)
 result:=adapt_remote_binary(&remote,DebugAdapterBinary{command:'debug',arguments:['a'],envs:{'ENV':'1'},cwd:'/remote',connection:[TcpArguments{host:'remote',port:1234}],request_args:'{}'},mut host) or {panic(err)}
 assert (result.command or {''})=='ssh-proxy'
 assert result.connection[0].proxy[0].command=='ssh-child'
 assert (result.connection[0].timeout or {0})==1000 && result.cwd==none
 assert host.builds==['proxy','child']
}
fn test_remote_binary_port_forward_and_shared_network(){
 mut host:=MockHost{}
 remote:=owner(1)
 result:=adapt_remote_binary(&remote,DebugAdapterBinary{command:'debug',connection:[TcpArguments{host:'remote',port:1234,timeout:100}]},mut host) or {panic(err)}
 assert result.connection[0].host=='127.0.0.1' && result.connection[0].port==4500
 assert host.forwarded[0].remote_host=='remote' && host.forwarded[0].remote_port==1234
 host.shares=true
 same:=adapt_remote_binary(&remote,DebugAdapterBinary{connection:[TcpArguments{host:'remote',port:1234}]},mut host) or {panic(err)}
 assert same.connection[0].port==1234 && host.forwarded.len==0
}
fn test_collab_rejects_debugging(){
 mut host:=MockHost{}
 mut store:=new_collab(owner(1),1,owner(2),owner(3),owner(4),owner(5),mut host)
 worktree:=owner(6)
 store.get_debug_adapter_binary(DebugTaskDefinition{adapter:'debug'},1,&worktree,owner(7),mut host) or {assert err.msg()=='Debugging is not yet supported via collab';return}
 assert false
}
fn test_scenarios_try_locators_in_order(){
 mut host:=MockHost{scenario_after:2}
 store:=local_store(mut host)
 mut task:=store.debug_scenario_for_build_task(TaskTemplate{label:'build'},'debug','label',mut host)
 result:=task.poll(mut host) or {panic(err)}
 assert result.values.len==1 && host.scenarios==2
}
fn test_local_locator_failure_retains_task_label(){
 mut host:=MockHost{failed_locator:true}
 mut store:=local_store(mut host)
 name:='cargo'
 task:=store.run_debug_locator(&name,BuildCommand{label:'build'},mut host) or {panic(err)}
 task.poll(mut host) or {assert err.msg()=='None of the locators for task `build` completed successfully';assert host.errors==['locator failed'];return}
 assert false
}
fn test_new_sessions_child_shutdown_and_events(){
 mut host:=MockHost{}
 mut store:=local_store(mut host)
 parent:=store.new_session('parent','debug',owner(20),[]Entity{},SessionQuirks{},mut host)
 child:=store.new_session('child','debug',owner(20),[parent.clone()],SessionQuirks{},mut host)
 assert store.sessions().len==2 && child.id()==101
 handler:=SessionHandler{session_id:1}
 handler.handle(.running,mut store,mut host)
 assert host.events.last().kind==.debug_client_started
 mut task:=store.shutdown_session(1,mut host)
 assert task.poll(mut host) or {panic(err)}
 assert store.sessions().len==0
 assert host.shutdown_order==[u32(0),1]
}
fn test_shutdown_unknown_session_reports_error(){
 mut host:=MockHost{}
 mut store:=local_store(mut host)
 mut task:=store.shutdown_session(99,mut host)
 task.poll(mut host) or {assert err.msg().contains('Could not find session');return}
 assert false
}
fn test_adapter_options_preserve_shared_owned_snapshot(){
 mut host:=MockHost{}
 mut store:=local_store(mut host)
 session:=store.new_session(none,'debug',owner(20),[]Entity{},SessionQuirks{},mut host)
 host.session_data[0].exceptions={'all':true}
 options:=store.sync_adapter_options(&session,mut host)
 name:='debug'
 other:=store.adapter_options(&name) or {panic('absent')}
 assert options.value().exception_breakpoints['all'].enabled && other.value().exception_breakpoints['all'].enabled
 store.set_adapter_options('debug',PersistedAdapterOptions{})
 assert options.value().exception_breakpoints['all'].enabled
}
fn test_format_value_truncates_multiline_and_utf8_safely(){
 assert format_value('a\nb')==': a…'
 assert format_value('é'.repeat(51))==': '+'é'.repeat(50)+'…'
 assert format_value('a'.repeat(99)+'€')==': '+'a'.repeat(99)+'…'
}
fn test_inline_values_prefer_local_then_global_and_evaluate(){
 mut host:=MockHost{vars_local:[Variable{name:'x',value:'local'}],vars_global:[Variable{name:'x',value:'global'},Variable{name:'y',value:'fallback'}]}
 store:=local_store(mut host)
 mut task:=store.resolve_inline_value_locations(owner(100),1,owner(30),[InlineLocation{row:1,variable_name:'x'},InlineLocation{row:2,variable_name:'x',scope:.global},InlineLocation{row:3,variable_name:'y'},InlineLocation{row:4,variable_name:'z',lookup:.expression}],mut host)
 values:=task.poll(mut host) or {panic(err)}
 assert task.completed() && values.len==4
 assert values[0].label==': local' && values[1].label==': global' && values[2].label==': fallback' && values[3].label==': evaluated'
}
fn test_inline_evaluation_pending_and_failure_skip(){
 mut host:=MockHost{pending:true}
 store:=local_store(mut host)
 mut task:=store.resolve_inline_value_locations(owner(100),1,owner(30),[InlineLocation{variable_name:'z',lookup:.expression}],mut host)
 assert (task.poll(mut host) or {panic(err)}).len==0 && !task.completed()
 host.pending=false
 host.eval_error=true
 assert (task.poll(mut host) or {panic(err)}).len==0 && task.completed()
 assert host.errors==['eval error']
}
fn test_delegate_retains_environment_worktree_and_platform_path_rules(){
 mut host:=MockHost{env:{'PATH':'/shell/bin'}}
 store:=local_store(mut host)
 worktree:=owner(9)
 delegate:=store.delegate(&worktree,owner(10),mut host) or {panic(err)}
 assert delegate.worktree_id()==9 && *delegate.worktree_root_path()=='/project'
 command:='debug'
 mut unix:=delegate.which_unix(&command)
 assert (unix.poll(mut host) or {panic(err)}).values[0]=='/project/debug'
 assert (host.used_path or {''})=='/shell/bin'
 mut windows:=delegate.which_windows(&command)
 assert (windows.poll(mut host) or {panic(err)}).values[0]=='C:/debug.exe'
 path:='main.v'
 _=delegate.read_text_file(&path,mut host) or {panic(err)}
 assert host.loaded==['/project/main.v']
 delegate.output_to_console('hello',mut host)
 assert host.output==['hello']
}
fn test_boot_and_rpc_validation(){
 mut host:=MockHost{binary:DebugAdapterBinary{command:'debug'}}
 mut store:=local_store(mut host)
 session:=store.new_session(none,'debug',owner(20),[]Entity{},SessionQuirks{},mut host)
 mut boot:=store.boot_session(session,DebugTaskDefinition{adapter:'debug'},owner(9),mut host) or {panic(err)}
 assert boot.poll(mut host) or {panic(err)}
 store.handle_run_debug_locator(LocatorRequest{},mut host) or {assert err.msg()=='missing definition';return}
 assert false
}

fn abandoned_binary_task(mut host MockHost) BinaryTask {
 mut store:=local_store(mut host)
 worktree:=owner(9)
 return store.get_debug_adapter_binary(DebugTaskDefinition{adapter:'debug'},1,&worktree,owner(10),mut host) or {panic(err)}
}
fn test_local_binary_task_checks_weak_store_after_adapter_finishes() {
 mut host:=MockHost{binary:DebugAdapterBinary{command:'debug'}}
 mut task:=abandoned_binary_task(mut host)
 task.poll(mut host) or {assert err.msg()=='DAP store was released';return}
 assert false
}
fn test_ignore_breakpoint_task_keeps_await_boundary_and_missing_session_is_ready() {
 mut host:=MockHost{pending:true}
 mut store:=local_store(mut host)
 _=store.new_session(none,'debug',owner(20),[]Entity{},SessionQuirks{},mut host)
 mut task:=store.handle_ignore_breakpoint_state(0,true,mut host)
 assert !(task.poll(mut host) or {panic(err)})
 host.pending=false
 assert task.poll(mut host) or {panic(err)}
 mut missing:=store.handle_ignore_breakpoint_state(99,true,mut host)
 assert missing.poll(mut host) or {panic(err)}
}
