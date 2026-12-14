// vtest vflags: -ownership
module editorcodeactions

import sync.arc

fn fixture_release(_ u64) {}
fn entity(id u64) arc.Arc[Entity]{return own_entity(id,fixture_release)}
fn fixture_newest() !u32{return 8}
fn fixture_map(row u32) !u32{return row+3}
fn fixture_line(row u32) ?RowLocation{return RowLocation{buffer:entity(10),buffer_row:row-3,multibuffer_row:row}}
fn fixture_discard() ! {}
fn fixture_hide() ! {}
fn fixture_toggle(job ToggleJob) ! {job.run()!}
fn fixture_fetch(job FetchJob) ! {job.run()!}
fn fixture_timer(ms int) ! {assert ms==250}
fn fixture_selection() !Selection{return Selection{start_buffer:entity(10),end_buffer:entity(10),range:AnchorRange{start:Anchor{row:1},end:Anchor{row:9}}}}
fn fixture_rows(location &Location) !RowRange{return RowRange{start:location.range.start.row,end:location.range.end.row}}
fn fixture_focus(handle &arc.Arc[Entity]) ! {assert handle.get().id==2}
fn fixture_actions(_ &arc.Arc[Entity]) ![]CodeAction{return [CodeAction{title:'Fix',payload:'edit'}]}
fn fixture_fetch_actions(buffer &arc.Arc[Entity],_ AnchorRange) !ActionsTask{assert buffer.get().id==10;return native_actions_task(entity(20),fixture_actions)}
fn fixture_apply(_ arc.Arc[Entity],_ CodeAction,push bool) !ApplyTask{assert push;return ApplyTask{owner:entity(21),wait:fn (_ &arc.Arc[Entity]) !ProjectTransaction{return ProjectTransaction{payload:'transaction'}}}}
fn fixture_provider() Provider{return new_provider('fixture',fixture_fetch_actions,fixture_apply)}
fn fixture_runnables(id u64,row u32) ?Runnables{assert id==10;if row!=5{return none};return Runnables{column:4,templates:[TaskEntry{id:'build',display_label:'Build',original_task:'build.template'}]}}
fn fixture_context(_ &arc.Arc[Entity],_ u32,_ &Runnables) !ContextTask{return ContextTask{owner:entity(22),wait:fn (_ &arc.Arc[Entity]) ![]TaskContext{return [TaskContext{values:{'root':'/project'}}]}}}
fn fixture_resolve(tasks &Runnables,context &TaskContext) ![]TaskEntry{assert context.values['root']=='/project';return tasks.templates.clone()}
fn fixture_anchor(row u32,column u32) !Anchor{return Anchor{row:row,column:column}}
fn fixture_debuggers(_ &arc.Arc[Entity]) !DebuggerConfig{return DebuggerConfig{}}
fn fixture_host() Host {
 return Host{newest_row:fixture_newest,map_display_row:fixture_map,buffer_line:fixture_line,discard_prediction:fixture_discard,hide_hover:fixture_hide,schedule_toggle:fixture_toggle,schedule_fetch:fixture_fetch,timer:fixture_timer,selection:fixture_selection,code_action_rows:fixture_rows,focus_editor:fixture_focus,runnables:fixture_runnables,build_context:fixture_context,resolve_tasks:fixture_resolve,anchor_before:fixture_anchor,language_debuggers:fixture_debuggers,project_present:true}
}
fn install_menu(editor &Editor,item ActionItem,source ?CodeActionSource) {
 core:=editor.core.get()
 lock core.state{core.state.menus=[Menu{buffer:entity(10),items:[item],context:TaskContext{values:{'root':'/project'}},deployed_from:source}]}
}
fn test_toolbar_source_filter_and_inline_toggle() {
 workspace:=entity(1)
 editor:=new_editor(arc.new(fixture_host()),workspace.downgrade(),entity(2),[fixture_provider()])
 assert editor.code_actions_enabled_for_toolbar()
 assert !editor.has_available_code_actions_for_selection()
 assert source_equal(none,none)
 assert source_equal(CodeActionSource{kind:.quick_action_bar,row:1},CodeActionSource{kind:.quick_action_bar,row:9})
 assert !source_equal(CodeActionSource{kind:.run_menu,row:1},CodeActionSource{kind:.run_menu,row:2})
 editor.refresh_code_actions_for_selection() or {panic(err)}
 assert editor.has_available_code_actions_for_selection()
 button:=editor.render_inline_code_actions(16,5,true)
 assert button.tooltip && button.active && button.square && button.hidden_icon_color
 button.click() or {panic(err)}
 assert editor.menu_labels()==['Fix']
 assert !editor.render_inline_code_actions(16,5,false).tooltip
 // Clicking the same deployment closes the menu and returns before creating jobs.
 button.click() or {panic(err)}
 assert editor.menu_labels().len==0
 core:=editor.context_menu()
 rlock core.state{assert core.state.ignored_predictions==1}
 empty:=new_editor(arc.new(fixture_host()),workspace.downgrade(),entity(2),[])
 assert !empty.code_actions_enabled_for_toolbar()
}
fn test_quick_launch_task_status_and_run_menu_excludes_code_actions() {
 workspace:=entity(1)
 count:=arc.new_atomic(0)
 schedule_count:=count.clone()
 base:=fixture_host()
 api:=Host{...base,schedule_task:fn [schedule_count] (task TaskEntry,omit_history bool,completions []Completion) ! {
  assert task.id=='build' && !omit_history
  assert completions.len==1
  schedule_count.add(1)
  for completion in completions{completion.complete(true)}
 }}
 editor:=new_editor(arc.new(api),workspace.downgrade(),entity(2),[fixture_provider()])
 editor.refresh_code_actions_for_selection() or {panic(err)}
 editor.toggle_code_actions(ToggleCodeActions{deployed_from:CodeActionSource{kind:.run_menu,row:5},quick_launch:true}) or {panic(err)}
 assert count.load()==1
 assert editor.menu_labels().len==0
 assert (editor.task_status(TaskKey{buffer_id:10,buffer_row:5}) or {panic('status')})==.success
 // Default deployment combines runnable templates and fetched provider actions.
 editor.toggle_code_actions(ToggleCodeActions{}) or {panic(err)}
 assert editor.menu_labels()==['Build','Fix']
 core:=editor.core.get()
 rlock core.state{position:=core.state.menus[0].task_position or {panic('task position')};assert position.row==8 && position.column==4}
}
fn test_fetch_starts_all_providers_and_keeps_order_after_failures() {
 workspace:=entity(1)
 started:=arc.new_atomic(0)
 a:=started.clone();b:=started.clone();c:=started.clone()
 first:=new_provider('first',fn [a] (_ &arc.Arc[Entity],_ AnchorRange) !ActionsTask{
  a.add(1);check:=a.clone();return native_actions_task(entity(20),fn [check] (_ &arc.Arc[Entity]) ![]CodeAction{assert check.load()==3;return [CodeAction{title:'First'}]})
 },fixture_apply)
 failed:=new_provider('bad',fn [b] (_ &arc.Arc[Entity],_ AnchorRange) !ActionsTask{
  b.add(1);return native_actions_task(entity(21),fn (_ &arc.Arc[Entity]) ![]CodeAction{return error('failed provider')})
 },fixture_apply)
 last:=new_provider('last',fn [c] (_ &arc.Arc[Entity],_ AnchorRange) !ActionsTask{
  c.add(1);return native_actions_task(entity(22),fn (_ &arc.Arc[Entity]) ![]CodeAction{return [CodeAction{title:'Last'}]})
 },fixture_apply)
 logged:=arc.new_atomic(0);log_count:=logged.clone()
 base:=fixture_host()
 editor:=new_editor(arc.new(Host{...base,log_error:fn [log_count] (message string){assert message=='failed provider';log_count.add(1)}}),workspace.downgrade(),entity(2),[first,failed,last])
 editor.refresh_code_actions_for_selection() or {panic(err)}
 editor.toggle_code_actions(ToggleCodeActions{deployed_from:CodeActionSource{kind:.indicator,row:5}}) or {panic(err)}
 assert editor.menu_labels()==['First','Last']
 assert logged.load()==1
}
fn test_outside_selection_and_cross_buffer_do_not_offer_actions() {
 workspace:=entity(1)
 outside:=new_editor(arc.new(fixture_host()),workspace.downgrade(),entity(2),[fixture_provider()])
 outside.refresh_code_actions_for_selection() or {panic(err)}
 outside.toggle_code_actions(ToggleCodeActions{deployed_from:CodeActionSource{kind:.indicator,row:30}}) or {panic(err)}
 assert outside.menu_labels().len==0
 base:=fixture_host()
 editor:=new_editor(arc.new(Host{...base,selection:fn () !Selection{return Selection{start_buffer:entity(10),end_buffer:entity(11)}}}),workspace.downgrade(),entity(2),[fixture_provider()])
 editor.refresh_code_actions_for_selection() or {panic(err)}
 assert !editor.has_available_code_actions_for_selection()
 core:=editor.core.get()
 rlock core.state{assert core.state.fetch_status==.fetching;assert core.state.fetching[0].get().done()}
}
fn test_confirm_read_only_invalid_index_client_command_and_apply_weak_workspace() {
 workspace:=entity(1)
 base:=fixture_host()
 readonly:=new_editor(arc.new(Host{...base,read_only:fn () bool{return true}}),workspace.downgrade(),entity(2),[])
 install_menu(&readonly,ActionItem{kind:.code_action,action:CodeAction{title:'Fix'},providers:[fixture_provider()]},none)
 assert readonly.confirm_code_action(0)==none
 assert readonly.menu_labels()==['Fix']
 api:=arc.new(Host{open_transaction:fn (editor arc.Weak[EditorCore],workspace arc.Weak[Entity],transaction ProjectTransaction,title string) ! {
  assert editor.upgrade()!=none && workspace.upgrade()!=none
  assert transaction.payload=='transaction' && title=='Fix'
 }})
 editor:=new_editor(api,workspace.downgrade(),entity(2),[])
 invalid:=ActionItem{kind:.code_action,action:CodeAction{title:'Fix'},providers:[fixture_provider()]}
 install_menu(&editor,invalid,none)
 assert editor.confirm_code_action(99)==none && editor.menu_labels().len==0
 weak_workspace:=workspace.downgrade()
 p:=new_provider('checking',fixture_fetch_actions,fn [weak_workspace] (_ arc.Arc[Entity],_ CodeAction,push bool) !ApplyTask{
  assert push;weak_check:=weak_workspace.clone()
  return ApplyTask{owner:entity(21),wait:fn [weak_check] (_ &arc.Arc[Entity]) !ProjectTransaction{
   owner:=weak_check.upgrade() or {panic('workspace')};assert owner.strong_count()==2
   return ProjectTransaction{payload:'transaction'}
  }}
 })
 install_menu(&editor,ActionItem{kind:.code_action,action:CodeAction{title:'Fix'},providers:[p]},none)
 task:=editor.confirm_code_action(none) or {panic('confirm')}
 task.run() or {panic(err)}
 handled:=new_editor(arc.new(Host{try_client_command:fn (_ &CodeAction,_ &arc.Arc[Entity]) bool{return true}}),workspace.downgrade(),entity(2),[])
 install_menu(&handled,ActionItem{kind:.code_action,action:CodeAction{title:'Fix'},providers:[fixture_provider()]},none)
 (handled.confirm_code_action(0) or {panic('client command')}).run() or {panic(err)}
}
fn test_debug_adapter_precedence_scenarios_and_debug_dispatch() {
 workspace:=entity(1)
 scenario_count:=arc.new_atomic(0);count:=scenario_count.clone()
 api:=arc.new(Host{project_present:true,
  language_debuggers:fn (_ &arc.Arc[Entity]) !DebuggerConfig{return DebuggerConfig{has_language:true,settings:['configured'],language:['fallback']}}
  debug_scenario:fn (entry TaskEntry,adapter string,label string) !DebugTask{assert adapter=='configured' && entry.original_task=='template' && label=='Build';return DebugTask{owner:entity(20),wait:fn (_ &arc.Arc[Entity]) ?DebugScenario{return DebugScenario{label:'Debug'}}}}
  send_debug_telemetry:fn (_ &DebugScenario,location string) ! {assert location=='Gutter'}
  start_debug:fn [count] (scenario DebugScenario,context TaskContext,buffer arc.Arc[Entity]) ! {assert scenario.label=='Debug' && context.values['root']=='/project' && buffer.get().id==10;count.add(1)}
 })
 editor:=new_editor(api,workspace.downgrade(),entity(2),[])
 buffer:=entity(10)
 tasks:=editor.debug_scenarios(&[ResolvedTasks{templates:[TaskEntry{original_task:'template',display_label:'Build'}]}],&buffer) or {panic(err)}
 scenarios:=tasks.run()
 assert scenarios.len==1 && scenarios[0].label=='Debug'
 install_menu(&editor,ActionItem{kind:.debug_scenario,scenario:scenarios[0].clone()},none)
 (editor.confirm_code_action(0) or {panic('debug')}).run() or {panic(err)}
 assert scenario_count.load()==1
}
fn test_project_provider_launch_order_chain_and_error_context() {
 starts:=arc.new_atomic(0);lens_start:=starts.clone();action_start:=starts.clone()
 api:=arc.new(Host{code_lens_in_menu:true,
  start_code_lens:fn [lens_start] (_ &arc.Arc[Entity],_ &arc.Arc[Entity],_ AnchorRange) !ActionsTask{
   assert lens_start.load()==0;lens_start.add(1);check:=lens_start.clone()
   return native_actions_task(entity(20),fn [check] (_ &arc.Arc[Entity]) ![]CodeAction{assert check.load()==2;return [CodeAction{title:'Lens'}]})
  }
  start_code_actions:fn [action_start] (_ &arc.Arc[Entity],_ &arc.Arc[Entity],_ AnchorRange) !ActionsTask{assert action_start.load()==1;action_start.add(1);return native_actions_task(entity(21),fixture_actions)}
 })
 p:=project_provider(entity(100),api)
 assert p.id().get().text=='project'
 buffer:=entity(10)
 actions:=(p.code_actions(&buffer,AnchorRange{}) or {panic(err)}).run() or {panic(err)}
 assert actions.len==2 && actions[0].title=='Lens' && actions[1].title=='Fix'
 mut children:=[]ActionsTask{}
 children<<native_actions_task(entity(20),fn (_ &arc.Arc[Entity]) ![]CodeAction{return error('broken')})
 task:=ActionsTask{kind:.project,has_code_lens:true,children:children}
 if _:=task.run(){assert false}else{assert err.msg()=='code lens fetch: broken'}
}
