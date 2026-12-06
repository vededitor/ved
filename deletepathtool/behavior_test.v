module deletepathtool

import sync.arc

struct State {
 input_calls arc.Atomic[int] @[required]
 fs_calls arc.Atomic[int] @[required]
 roots_calls arc.Atomic[int] @[required]
 sensitive_calls arc.Atomic[int] @[required]
 global_sensitive_calls arc.Atomic[int] @[required]
 symlink_auth arc.Atomic[int] @[required]
 sensitive_auth arc.Atomic[int] @[required]
 auth_await arc.Atomic[int] @[required]
 apply_calls arc.Atomic[int] @[required]
 find_calls arc.Atomic[int] @[required]
 snapshot_calls arc.Atomic[int] @[required]
 sent arc.Atomic[int] @[required]
 received arc.Atomic[int] @[required]
 opened arc.Atomic[int] @[required]
 logged arc.Atomic[int] @[required]
 deleted arc.Atomic[int] @[required]
 cancellation_waits arc.Atomic[int] @[required]
 created arc.Atomic[int] @[required]
 released arc.Atomic[int] @[required]
 entities_released arc.Atomic[int] @[required]
 senders_released arc.Atomic[int] @[required]
 receivers_released arc.Atomic[int] @[required]
 traversals_released arc.Atomic[int] @[required]
 buffers_released arc.Atomic[int] @[required]
}
fn state() arc.Arc[State] {
 return arc.new(State{input_calls:arc.new_atomic(0),fs_calls:arc.new_atomic(0),roots_calls:arc.new_atomic(0),sensitive_calls:arc.new_atomic(0),global_sensitive_calls:arc.new_atomic(0),symlink_auth:arc.new_atomic(0),sensitive_auth:arc.new_atomic(0),auth_await:arc.new_atomic(0),apply_calls:arc.new_atomic(0),find_calls:arc.new_atomic(0),snapshot_calls:arc.new_atomic(0),sent:arc.new_atomic(0),received:arc.new_atomic(0),opened:arc.new_atomic(0),logged:arc.new_atomic(0),deleted:arc.new_atomic(0),cancellation_waits:arc.new_atomic(0),created:arc.new_atomic(0),released:arc.new_atomic(0),entities_released:arc.new_atomic(0),senders_released:arc.new_atomic(0),receivers_released:arc.new_atomic(0),traversals_released:arc.new_atomic(0),buffers_released:arc.new_atomic(0)})
}
struct Scenario implements IClone {
 path string = 'dir'
 input_error string
 decision DecisionKind
 skills_dir bool
 global_path bool
 symlink bool
 sensitive bool
 global_sensitive bool
 auth_error string
 find_missing bool
 snapshot_missing bool
 deletion_missing bool
 open_first_fails bool
 send_error bool
 delete_error string
 cancel_delete bool
 cancel_paths bool
}
enum OpKind { input roots skills_dir path settings authorization buffer deletion cancel }
struct Operation implements Drop {
 state arc.Arc[State] @[required]
 scenario Scenario
 kind OpKind
 buffer_index int
}
fn fixture_operation(shared &arc.Arc[State], scenario &Scenario, kind OpKind) Operation {
 shared.get().created.add(1)
 return Operation{state:shared.clone(),scenario:scenario.clone(),kind:kind}
}
fn (mut op Operation) drop(){op.state.get().released.add(1)}
fn (mut op Operation) recv() !DeletePathToolInput {
 op.state.get().input_calls.add(1)
 if op.scenario.input_error.len>0{return error(op.scenario.input_error.clone())}
 return DeletePathToolInput{path:op.scenario.path.clone()}
}
fn (mut op Operation) await_roots() CanonicalRoots {
 op.state.get().roots_calls.add(1)
 return CanonicalRoots{roots:[CanonicalRoot{worktree_id:12,path:NativePath{bytes:[u8(0xff)],display:'/project'}}]}
}
fn (mut op Operation) await_value() bool {return op.scenario.skills_dir}
fn (mut op Operation) await_path() ?NativePath {if op.scenario.global_path{return NativePath{bytes:[u8(0xfe)],display:'/skills/dir'}};return none}
fn (mut op Operation) await_kind() ?SensitiveSettingsKind {if op.scenario.sensitive{return SensitiveSettingsKind{name:'settings',native_payload:[u8(3)]}};return none}
fn (mut op Operation) await_authorization() ! {
 op.state.get().auth_await.add(1)
 if op.scenario.auth_error.len>0{return error(op.scenario.auth_error.clone())}
}
struct OpenBuffer implements Drop {state arc.Arc[State] @[required] id u64}
fn (buffer &OpenBuffer) identity() u64{return buffer.id}
fn (mut buffer OpenBuffer) drop(){buffer.state.get().buffers_released.add(1)}
fn (mut op Operation) await_buffer() !arc.Arc[Buffer] {
 if op.scenario.open_first_fails && op.buffer_index==0{return error('unopenable')}
 return arc.new(Buffer(OpenBuffer{state:op.state.clone(),id:u64(op.buffer_index+1)}))
}
fn (mut op Operation) await_deleted() ! {if op.scenario.delete_error.len>0{return error(op.scenario.delete_error.clone())}}
fn (mut op Operation) await_cancelled(){op.state.get().cancellation_waits.add(1)}
struct Fs { }
fn (_ &Fs) identity() u64{return 7}
struct ProjectFixture implements Drop {state arc.Arc[State] @[required] scenario Scenario}
fn (mut project ProjectFixture) drop(){project.state.get().entities_released.add(1)}
fn (project &ProjectFixture) filesystem() arc.Arc[FileSystem]{project.state.get().fs_calls.add(1);return arc.new(FileSystem(Fs{}))}
fn fixture_project_path(path string) ProjectPath{return ProjectPath{worktree_id:12,path:arc.new(RelativePath{unix:path})}}
fn (project &ProjectFixture) find_project_path(path &string) ?ProjectPath {
 project.state.get().find_calls.add(1);assert *path==project.scenario.path
 if project.scenario.find_missing{return none};return fixture_project_path('dir')
}
fn (project &ProjectFixture) worktree_snapshot(id u64) ?WorktreeSnapshot {
 project.state.get().snapshot_calls.add(1);assert id==12
 if project.scenario.snapshot_missing{return none};return SnapshotFixture{state:project.state.clone(),scenario:project.scenario.clone()}
}
fn (project &ProjectFixture) open_buffer(path ProjectPath) BufferFuture {
 index:=project.state.get().opened.add(1)
 assert path.worktree_id==12 && path.path.get().unix==if index==0{'dir/a'}else{'dir/sub/b'}
 project.state.get().created.add(1)
 return buffer_future(Operation{state:project.state.clone(),scenario:project.scenario.clone(),kind:.buffer,buffer_index:index})
}
fn (project &ProjectFixture) delete_file(path ProjectPath) ?DeleteFuture {
 project.state.get().deleted.add(1)
 assert path.worktree_id==12 && path.path.get().unix=='dir'
 if project.scenario.deletion_missing{return none}
 return delete_future(fixture_operation(&project.state,&project.scenario,.deletion))
}
struct Log implements Drop {state arc.Arc[State] @[required]}
fn (log &Log) will_delete_buffer(buffer BufferOwner){assert buffer.identity() in [u64(1),2];log.state.get().logged.add(1);mut owner:=buffer;owner.drop()}
fn (mut log Log) drop(){log.state.get().entities_released.add(1)}
struct Global {state arc.Arc[State] @[required] scenario Scenario}
fn (global &Global) is_skills_dir(path string) BoolFuture{assert path==global.scenario.path;return bool_future(fixture_operation(&global.state,&global.scenario,.skills_dir))}
fn (global &Global) resolve_descendant(path string) PathFuture{assert path==global.scenario.path;return path_future(fixture_operation(&global.state,&global.scenario,.path))}
fn (global &Global) apply(request GlobalSkillFileOperation) DeleteFuture{assert request.path==global.scenario.path;global.state.get().apply_calls.add(1);return delete_future(fixture_operation(&global.state,&global.scenario,.deletion))}
struct Events implements Drop {state arc.Arc[State] @[required] scenario Scenario}
fn (events &Events) cancelled_by_user() CancelFuture{return cancel_future(fixture_operation(&events.state,&events.scenario,.cancel))}
fn (mut events Events) drop(){events.state.get().entities_released.add(1)}
struct SnapshotFixture {state arc.Arc[State] @[required] scenario Scenario}
fn (snapshot &SnapshotFixture) traverse_from_path(files bool,ignored bool,dirs bool,path &RelativePath) Traversal {
 assert files && !ignored && !dirs && path.unix=='dir'
 return TraversalFixture{state:snapshot.state.clone()}
}
struct TraversalFixture implements Drop {state arc.Arc[State] @[required] mut:index int}
fn (mut traversal TraversalFixture) next_entry() ?Entry {
 paths:=['dir/a','dir/sub/b','directory/outside','dir/never']
 if traversal.index>=paths.len{return none}
 path:=paths[traversal.index].clone();traversal.index++
 return Entry{path:arc.new(RelativePath{unix:path})}
}
fn (mut traversal TraversalFixture) drop(){traversal.state.get().traversals_released.add(1)}
struct Sender implements Drop {state arc.Arc[State] @[required] scenario Scenario}
fn (mut sender Sender) send(path ProjectPath) ! {
 if sender.scenario.send_error{return error('receiver closed')}
 index:=sender.state.get().sent.add(1)
 assert path.worktree_id==12 && path.path.get().unix==if index==0{'dir/a'}else{'dir/sub/b'}
}
fn (mut sender Sender) drop(){sender.state.get().senders_released.add(1)}
struct Receiver implements Drop {state arc.Arc[State] @[required] mut:index int}
fn (mut receiver Receiver) next_path() ?ProjectPath {
 receiver.state.get().received.add(1)
 if receiver.index>=receiver.state.get().sent.load(){return none}
 path:=if receiver.index==0{'dir/a'}else{'dir/sub/b'};receiver.index++
 return fixture_project_path(path)
}
fn (mut receiver Receiver) drop(){receiver.state.get().receivers_released.add(1)}
struct Queued {mut:works []RunWork}
fn (mut queued Queued) await_result() ToolOutcome{return execute(queued.works.pop())}
struct Host implements Drop {state arc.Arc[State] @[required] scenario Scenario}
fn (mut host Host) drop(){host.state.get().entities_released.add(1)}
fn (_ &Host) spawn(work RunWork) ToolTask{return tool_task(Queued{works:[work]})}
fn (host &Host) decide_permission_for_path(tool &string,path &string) PermissionDecision{assert *tool=='delete_path' && *path==host.scenario.path;return PermissionDecision{kind:host.scenario.decision,reason:'denied'}}
fn (host &Host) canonicalize_worktree_roots(_ &arc.Arc[Project],fs &arc.Arc[FileSystem]) RootsFuture{assert fs.get().identity()==7;return roots_future(fixture_operation(&host.state,&host.scenario,.roots))}
fn (host &Host) global_skill_files(_ &arc.Arc[Project]) arc.Arc[GlobalSkillFiles]{return arc.new(GlobalSkillFiles(Global{state:host.state.clone(),scenario:host.scenario.clone()}))}
fn (host &Host) detect_symlink_escape(_ &Project,path &string,roots &CanonicalRoots) ?NativePath{assert *path==host.scenario.path && roots.roots[0].path.bytes==[u8(0xff)];if host.scenario.symlink{return NativePath{display:'/outside',bytes:[u8(0xfd)]}};return none}
fn (host &Host) sensitive_settings_kind(path string,roots CanonicalRoots,fs arc.Arc[FileSystem]) SettingsFuture{assert path==host.scenario.path && roots.roots.len==1 && fs.get().identity()==7;host.state.get().sensitive_calls.add(1);return settings_future(fixture_operation(&host.state,&host.scenario,.settings))}
fn (host &Host) global_skill_settings_kind(path ?&NativePath) ?SensitiveSettingsKind{
 host.state.get().global_sensitive_calls.add(1)
 if p:=path{assert p.bytes==[u8(0xfe)]}
 if host.scenario.global_sensitive{return SensitiveSettingsKind{name:'global',native_payload:[u8(4)]}};return none
}
fn (host &Host) authorize_symlink_access(request SymlinkAuthorization,_ &ToolCallEventStream) AuthorizationFuture{assert request.tool_name=='delete_path' && request.path==host.scenario.path && request.canonical_target.bytes==[u8(0xfd)];host.state.get().symlink_auth.add(1);return authorization_future(fixture_operation(&host.state,&host.scenario,.authorization))}
fn (host &Host) authorize_with_sensitive_settings(request SensitiveAuthorization,_ &ToolCallEventStream) AuthorizationFuture{
 assert request.context.tool_name=='delete_path' && request.context.paths==[host.scenario.path]
 assert request.title=='Delete '+markdown_inline_code(&host.scenario.path)
 if host.scenario.sensitive {assert request.settings or {panic('missing settings')}.name=='settings'}
 else if host.scenario.global_sensitive {assert request.settings or {panic('missing global')}.name=='global'}
 else {assert request.settings==none}
 host.state.get().sensitive_auth.add(1);return authorization_future(fixture_operation(&host.state,&host.scenario,.authorization))
}
fn (host &Host) channel(capacity int) PathChannel{assert capacity==256;return path_channel(Sender{state:host.state.clone(),scenario:host.scenario.clone()},Receiver{state:host.state.clone()})}
fn (_ &Host) background_spawn_detached(work TraversalWork){execute_traversal(work) or {}}
fn (host &Host) select_delete(deletion DeleteFuture,cancellation CancelFuture) DeleteRace{
 if host.scenario.cancel_delete{await_cancelled(cancellation);drop_owned(deletion);return DeleteRace{cancelled:true}}
 drop_owned(cancellation)
 await_deleted(deletion) or {return failed_deletion(err.msg())}
 return DeleteRace{}
}
fn (host &Host) select_path(mut receiver PathReceiver,cancellation CancelFuture) PathRace{
 if host.scenario.cancel_paths{await_cancelled(cancellation);return PathRace{cancelled:true}}
 drop_owned(cancellation)
 if path:=receiver.next_path(){return received_path(path)}
 return PathRace{}
}
fn schedule(shared &arc.Arc[State],scenario &Scenario) ToolTask{
 project:=arc.new(Project(ProjectFixture{state:shared.clone(),scenario:scenario.clone()}))
 log:=arc.new(ActionLog(Log{state:shared.clone()}))
 tool:=arc.new(new(project,log))
 context:=Context{runtime:arc.new(Runtime(Host{state:shared.clone(),scenario:scenario.clone()}))}
 return run(tool,input_task(fixture_operation(shared,scenario,.input)),Events{state:shared.clone(),scenario:scenario.clone()},&context)
}
fn invoke(shared &arc.Arc[State],scenario &Scenario) ToolOutcome{return wait(schedule(shared,scenario))}
fn all_released(shared &arc.Arc[State]){assert shared.get().created.load()==shared.get().released.load();assert shared.get().entities_released.load()==4}

fn test_titles_and_markdown_inline_code_delimiters(){
 assert kind()==.delete && initial_title(none)=='Delete path'
 assert initial_title(DeletePathToolInput{path:'x'})=='Delete “`x`”'
 for text,expected in {'':'``','a':'`a`','`x`':'`` `x` ``',' a ':'`  a  `','a``b':'```a``b```','\u2003\n':'`  `'}{assert markdown_inline_code(&text)==expected}
 assert RelativePath{unix:'directory/x'}.starts_with(&RelativePath{unix:'dir'})==false
 assert RelativePath{unix:'dir/a'}.starts_with(&RelativePath{unix:'dir'})
}
fn test_input_error_deny_and_global_root_reject_before_deletion(){
 for scenario in [Scenario{input_error:'input failed'},Scenario{decision:.deny},Scenario{skills_dir:true}]{
  shared:=state();outcome:=invoke(&shared,&scenario)
  assert !outcome.succeeded
  if scenario.input_error.len>0 {assert outcome.text=='input failed';assert shared.get().fs_calls.load()==0}
  else if scenario.decision==.deny {assert outcome.text=='denied';assert shared.get().fs_calls.load()==0}
  else {assert outcome.text=='Cannot delete the global agent skills directory itself. Delete a skill directory or file beneath it instead.';assert shared.get().roots_calls.load()==1}
  assert shared.get().deleted.load()==0 && shared.get().apply_calls.load()==0
  all_released(&shared)
 }
}
fn test_project_traversal_stops_at_component_boundary_ignores_open_failure_and_logs_buffers(){
 shared:=state();scenario:=Scenario{open_first_fails:true};outcome:=invoke(&shared,&scenario)
 assert outcome.succeeded && outcome.text=='Deleted dir'
 assert shared.get().sent.load()==2 && shared.get().received.load()==3 && shared.get().opened.load()==2
 assert shared.get().logged.load()==1 && shared.get().buffers_released.load()==1
 assert shared.get().deleted.load()==1 && shared.get().sensitive_auth.load()==0 && shared.get().symlink_auth.load()==0
 assert shared.get().senders_released.load()==1 && shared.get().receivers_released.load()==1 && shared.get().traversals_released.load()==1
 all_released(&shared)
}
fn test_sensitive_allow_prompts_and_symlink_replaces_normal_prompt(){
 for scenario in [Scenario{sensitive:true},Scenario{global_sensitive:true},Scenario{decision:.confirm},Scenario{symlink:true,sensitive:true,decision:.confirm}]{
  shared:=state();outcome:=invoke(&shared,&scenario)
  assert outcome.succeeded && shared.get().auth_await.load()==1
  assert shared.get().global_sensitive_calls.load()==1
  assert shared.get().symlink_auth.load()==if scenario.symlink{1}else{0}
  assert shared.get().sensitive_auth.load()==if scenario.symlink{0}else{1}
  assert shared.get().buffers_released.load()==2
  all_released(&shared)
 }
}
fn test_authorization_failure_stops_before_global_apply_or_project_lookup(){
 shared:=state();scenario:=Scenario{decision:.confirm,global_path:true,auth_error:'authorization rejected'};outcome:=invoke(&shared,&scenario)
 assert !outcome.succeeded && outcome.text=='authorization rejected'
 assert shared.get().apply_calls.load()==0 && shared.get().find_calls.load()==0
 all_released(&shared)
}
fn test_global_delete_success_error_and_cancel_skip_project_traversal(){
 for scenario in [Scenario{global_path:true},Scenario{global_path:true,delete_error:'disk failed'},Scenario{global_path:true,cancel_delete:true}]{
  shared:=state();outcome:=invoke(&shared,&scenario)
  assert shared.get().apply_calls.load()==1 && shared.get().find_calls.load()==0 && shared.get().sent.load()==0
  if scenario.cancel_delete {assert !outcome.succeeded && outcome.text=='Delete cancelled by user';assert shared.get().cancellation_waits.load()==1}
  else if scenario.delete_error.len>0 {assert !outcome.succeeded && outcome.text=='Deleting dir: disk failed'}
  else {assert outcome.succeeded && outcome.text=='Deleted dir'}
  all_released(&shared)
 }
}
fn test_project_lookup_missing_snapshot_missing_and_missing_deletion_task(){
 for scenario in [Scenario{find_missing:true},Scenario{snapshot_missing:true},Scenario{deletion_missing:true}]{
  shared:=state();outcome:=invoke(&shared,&scenario)
  assert !outcome.succeeded && outcome.text=="Couldn't delete dir because that path isn't in this project."
  if scenario.find_missing {assert shared.get().snapshot_calls.load()==0}
  if scenario.find_missing || scenario.snapshot_missing {assert shared.get().sent.load()==0}
  all_released(&shared)
 }
}
fn test_path_and_delete_cancellation_and_deletion_error_release_losers(){
 for scenario in [Scenario{cancel_paths:true},Scenario{cancel_delete:true},Scenario{delete_error:'permission changed'}]{
  shared:=state();outcome:=invoke(&shared,&scenario)
  assert !outcome.succeeded
  if scenario.delete_error.len>0{assert outcome.text=='Deleting dir: permission changed'}else{assert outcome.text=='Delete cancelled by user';assert shared.get().cancellation_waits.load()==1}
  if scenario.cancel_paths{assert shared.get().opened.load()==0 && shared.get().deleted.load()==0}
  assert shared.get().receivers_released.load()==1 && shared.get().senders_released.load()==1
  all_released(&shared)
 }
}
fn test_detached_traversal_send_error_closes_sender_but_does_not_invent_tool_error(){
 shared:=state();scenario:=Scenario{send_error:true};outcome:=invoke(&shared,&scenario)
 assert outcome.succeeded && shared.get().sent.load()==0 && shared.get().opened.load()==0 && shared.get().deleted.load()==1
 assert shared.get().traversals_released.load()==1 && shared.get().senders_released.load()==1
 all_released(&shared)
}
fn test_unstarted_task_is_lazy_and_releases_all_entity_captures(){
 shared:=state();scenario:=Scenario{};task:=schedule(&shared,&scenario)
 assert shared.get().input_calls.load()==0 && shared.get().fs_calls.load()==0
 drop_owned(task)
 assert shared.get().input_calls.load()==0
 all_released(&shared)
}
