// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/editor/src/code_actions.rs.
module editorcodeactions

import sync.arc

pub const code_actions_debounce_ms = 250
pub struct Entity implements Drop {
pub:
 id u64
 release fn (u64) @[required]
}
@[markused]
fn (mut entity Entity) drop(){entity.release(entity.id)}
pub fn own_entity(id u64,release fn (u64)) arc.Arc[Entity]{return arc.new(Entity{id:id,release:release})}
pub struct Anchor {
pub:
 row u32
 column u32
 token u64
}
pub struct AnchorRange {
pub:
 start Anchor
 end Anchor
}
pub struct Location implements Owned {
pub:
 buffer arc.Arc[Entity] @[required]
 range AnchorRange
}
pub struct RowLocation implements Owned {
pub:
 buffer arc.Arc[Entity] @[required]
 buffer_row u32
 multibuffer_row u32
}
pub struct Selection implements Owned {
pub:
 start_buffer arc.Arc[Entity] @[required]
 end_buffer arc.Arc[Entity] @[required]
 range AnchorRange
 diff_base bool
 head_row u32
}
pub struct CodeAction implements Owned,IClone {
pub:
 title string
 payload string
 command ?string
}
pub struct ProjectTransaction implements Owned,IClone {
pub:
 payload string
}
pub struct TaskContext implements Owned,IClone {
pub:
 values map[string]string
}
pub struct TaskEntry implements Owned,IClone {
pub:
 source_kind string
 id string
 display_label string
 original_task string
 payload string
}
pub struct Runnables implements Owned,IClone {
pub:
 column u32
 templates []TaskEntry
}
pub struct ResolvedTasks implements Owned,IClone {
pub:
 templates []TaskEntry
 position Anchor
}
pub struct DebugScenario implements Owned,IClone {
pub:
 label string
 payload string
}
pub enum ActionsTaskKind { native project }
pub struct ActionsTask implements Owned {
pub:
 kind ActionsTaskKind
 native []arc.Arc[Entity]
 wait fn (&arc.Arc[Entity]) ![]CodeAction = missing_action_wait
 has_code_lens bool
mut:
 children []ActionsTask
}
fn missing_action_wait(_ &arc.Arc[Entity]) ![]CodeAction{return error('missing native code-action task completion')}
pub fn native_actions_task(owner arc.Arc[Entity],wait fn (&arc.Arc[Entity]) ![]CodeAction) ActionsTask{return ActionsTask{native:[owner],wait:wait}}
pub fn (task ActionsTask) run() ![]CodeAction {
 if task.kind==.native{return task.wait(&task.native[0])}
 mut work:=task
 mut actions:=[]CodeAction{}
 mut index:=0
 for work.children.len>0 {
  prefix:=if work.has_code_lens && index==0{'code lens fetch'}else{'code action fetch'}
  values:=work.children.pop_left().run() or {return error('${prefix}: ${err}')}
  for value in values{actions<<value.clone()}
  index++
 }
 return actions
}
pub struct ApplyTask implements Owned {
pub:
 owner arc.Arc[Entity] @[required]
 wait fn (&arc.Arc[Entity]) !ProjectTransaction @[required]
}
pub fn (task ApplyTask) run() !ProjectTransaction{return task.wait(&task.owner)}
pub struct ProviderName {
pub:
 text string
}
pub struct ProviderResource {
pub:
 name string
 fetch fn (&arc.Arc[Entity],AnchorRange) !ActionsTask @[required]
 apply fn (arc.Arc[Entity],CodeAction,bool) !ApplyTask @[required]
}
pub struct Provider implements Owned,IClone {
 resource arc.Arc[ProviderResource] @[required]
}
pub fn new_provider(name string,fetch fn (&arc.Arc[Entity],AnchorRange) !ActionsTask,apply fn (arc.Arc[Entity],CodeAction,bool) !ApplyTask) Provider {
 return Provider{resource:arc.new(ProviderResource{name:name,fetch:fetch,apply:apply})}
}
pub fn (provider &Provider) clone() Provider{return Provider{resource:provider.resource.clone()}}
pub fn (provider &Provider) id() arc.Arc[ProviderName]{return arc.new(ProviderName{text:provider.resource.get().name.clone()})}
pub fn (provider &Provider) code_actions(buffer &arc.Arc[Entity],range AnchorRange) !ActionsTask{return provider.resource.get().fetch(buffer,range)}
pub fn (provider &Provider) apply_code_action(buffer arc.Arc[Entity],action CodeAction,push_to_history bool) !ApplyTask{return provider.resource.get().apply(buffer,action,push_to_history)}
// V's concrete Provider retains any implementation's native owner and callback
// factory. These functions are the Entity<Project> implementation of the Rust trait.
pub fn project_provider(project arc.Arc[Entity],host arc.Arc[Host]) Provider {
 project_for_fetch:=project.clone();host_for_fetch:=host.clone()
 return new_provider('project',fn [project_for_fetch,host_for_fetch] (buffer &arc.Arc[Entity],range AnchorRange) !ActionsTask{
  return project_code_actions(&project_for_fetch,&host_for_fetch,buffer,range)
 },fn [project,host] (buffer arc.Arc[Entity],action CodeAction,push bool) !ApplyTask{
  return project_apply_code_action(&project,&host,buffer,action,push)
 })
}
pub fn project_code_actions(project &arc.Arc[Entity],host &arc.Arc[Host],buffer &arc.Arc[Entity],range AnchorRange) !ActionsTask {
 mut children:=[]ActionsTask{}
 if host.get().code_lens_in_menu {children<<host.get().start_code_lens(project,buffer,range)!}
 children<<host.get().start_code_actions(project,buffer,range)!
 return ActionsTask{kind:.project,children:children,has_code_lens:host.get().code_lens_in_menu}
}
pub fn project_apply_code_action(project &arc.Arc[Entity],host &arc.Arc[Host],buffer arc.Arc[Entity],action CodeAction,push bool) !ApplyTask{return host.get().apply_project_action(project,buffer,action,push)}
pub struct AvailableCodeAction implements Owned,IClone {
pub:
 action CodeAction
 provider Provider @[required]
}
pub struct ActionCollection implements Owned {
pub:
 values []AvailableCodeAction
}
pub struct ActionFetchReady implements Owned,IClone {
pub:
 location Location @[required]
 actions arc.Arc[ActionCollection] @[required]
}
pub fn (ready &ActionFetchReady) clone() ActionFetchReady{return ActionFetchReady{location:Location{buffer:ready.location.buffer.clone(),range:ready.location.range},actions:ready.actions.clone()}}
pub struct FetchResult {
mut:
 done bool
 ready []ActionFetchReady
}
pub struct FetchCell {
mut:
 state shared FetchResult
}
pub fn (cell &FetchCell) done() bool{rlock cell.state{return cell.state.done}}
pub fn (cell &FetchCell) result() []ActionFetchReady{
 rlock cell.state{if cell.state.ready.len==0{return []ActionFetchReady{}};return [cell.state.ready[0].clone()]}
}
pub enum CodeActionSourceKind { indicator run_menu quick_action_bar }
pub struct CodeActionSource {
pub:
 kind CodeActionSourceKind
 row u32
}
pub fn source_equal(a ?CodeActionSource,b ?CodeActionSource) bool {
 if left:=a{if right:=b{return left.kind==right.kind && (left.kind==.quick_action_bar || left.row==right.row)};return false}
 return b==none
}
pub struct ToggleCodeActions {
pub:
 deployed_from ?CodeActionSource
 quick_launch bool
}
pub enum ItemKind { task code_action debug_scenario }
pub struct ActionItem implements Owned,IClone {
pub:
 kind ItemKind
 task TaskEntry
 action CodeAction
 providers []Provider
 scenario DebugScenario
}
pub fn (item &ActionItem) label() string{return match item.kind{.task{item.task.display_label.clone()}.code_action{item.action.title.clone()}.debug_scenario{item.scenario.label.clone()}}}
pub struct Menu implements Owned {
pub:
 buffer arc.Arc[Entity] @[required]
 items []ActionItem
 context TaskContext
 task_position ?Anchor
 deployed_from ?CodeActionSource
 selected_item int
}
pub enum FetchStatus { none fetching ready }
pub enum RunnableTaskStatus { running success failure }
pub struct TaskKey {
pub:
 buffer_id u64
 buffer_row u32
}
pub struct EditorState {
mut:
 menus []Menu
 other_menu bool
 completion_tasks []arc.Arc[Entity]
 providers []Provider
 fetch_status FetchStatus
 fetching []arc.Arc[FetchCell]
 ready []ActionFetchReady
 statuses map[string]RunnableTaskStatus
 notifications u64
 ignored_predictions u64
}
pub struct EditorCore {
pub:
 host arc.Arc[Host] @[required]
 workspace arc.Weak[Entity] @[required]
 focus arc.Arc[Entity] @[required]
mut:
 state shared EditorState
}
pub struct Editor implements Owned,IClone,Drop {
mut:
 core arc.Arc[EditorCore] @[required]
}
pub fn new_editor(host arc.Arc[Host],workspace arc.Weak[Entity],focus arc.Arc[Entity],providers []Provider) Editor {
 return Editor{core:arc.new(EditorCore{host:host,workspace:workspace,focus:focus,state:EditorState{providers:providers}})}
}
pub fn (editor &Editor) clone() Editor{return Editor{core:editor.core.clone()}}
@[markused]
pub fn (mut editor Editor) drop(){editor.core.drop()}
pub struct ContextTask implements Owned {
pub:
 owner arc.Arc[Entity] @[required]
 wait fn (&arc.Arc[Entity]) ![]TaskContext @[required]
}
pub fn (task ContextTask) run() ![]TaskContext{return task.wait(&task.owner)}
pub struct DebugTask implements Owned {
pub:
 owner arc.Arc[Entity] @[required]
 wait fn (&arc.Arc[Entity]) ?DebugScenario @[required]
}
pub fn (task DebugTask) run() ?DebugScenario{return task.wait(&task.owner)}
pub struct Host {
pub:
 read_only fn () bool = fn () bool{return false}
 newest_row fn () !u32 = missing_newest_row
 map_display_row fn (u32) !u32 = missing_display_row
 buffer_line fn (u32) ?RowLocation = missing_buffer_line
 runnables fn (u64,u32) ?Runnables = missing_runnables
 build_context fn (&arc.Arc[Entity],u32,&Runnables) !ContextTask = missing_context
 resolve_tasks fn (&Runnables,&TaskContext) ![]TaskEntry = missing_resolve_tasks
 anchor_before fn (u32,u32) !Anchor = missing_anchor
 language_debuggers fn (&arc.Arc[Entity]) !DebuggerConfig = missing_debuggers
 debug_scenario fn (TaskEntry,string,string) !DebugTask = missing_debug_scenario
 project_present bool
 discard_prediction fn () ! = missing_discard
 hide_hover fn () ! = missing_hide_hover
 schedule_toggle fn (ToggleJob) ! = missing_schedule_toggle
 wait_fetch fn (&arc.Arc[FetchCell]) ! = missing_wait_fetch
 schedule_fetch fn (FetchJob) ! = missing_schedule_fetch
 timer fn (int) ! = missing_timer
 selection fn () !Selection = missing_selection
 code_action_rows fn (&Location) !RowRange = missing_rows
 toolbar_code_actions bool = true
 focus_editor fn (&arc.Arc[Entity]) ! = missing_focus
 schedule_task fn (TaskEntry,bool,[]Completion) ! = missing_schedule_task
 try_client_command fn (&CodeAction,&arc.Arc[Entity]) bool = missing_client_command
 open_transaction fn (arc.Weak[EditorCore],arc.Weak[Entity],ProjectTransaction,string) ! = missing_transaction
 send_debug_telemetry fn (&DebugScenario,string) ! = missing_telemetry
 start_debug fn (DebugScenario,TaskContext,arc.Arc[Entity]) ! = missing_debug
 code_lens_in_menu bool
 start_code_lens fn (&arc.Arc[Entity],&arc.Arc[Entity],AnchorRange) !ActionsTask = missing_project_actions
 start_code_actions fn (&arc.Arc[Entity],&arc.Arc[Entity],AnchorRange) !ActionsTask = missing_project_actions
 apply_project_action fn (&arc.Arc[Entity],arc.Arc[Entity],CodeAction,bool) !ApplyTask = missing_project_apply
 notify fn () = fn () {}
 log_error fn (string) = fn (_ string) {}
 workspace_error fn (&arc.Arc[Entity],string) = fn (_ &arc.Arc[Entity],_ string) {}
}
pub struct DebuggerConfig implements Owned {
pub:
 has_language bool
 settings []string
 language []string
}
pub struct RowRange {pub:start u32 end u32}
fn missing_newest_row() !u32{return error('missing newest editor selection adapter')}
fn missing_display_row(_ u32) !u32{return error('missing display point to multibuffer point adapter')}
fn missing_buffer_line(_ u32) ?RowLocation{return none}
fn missing_runnables(_ u64,_ u32) ?Runnables{return none}
fn missing_context(_ &arc.Arc[Entity],_ u32,_ &Runnables) !ContextTask{return error('missing build_tasks_context adapter')}
fn missing_resolve_tasks(_ &Runnables,_ &TaskContext) ![]TaskEntry{return error('missing runnable template resolution adapter')}
fn missing_anchor(_ u32,_ u32) !Anchor{return error('missing multibuffer anchor_before adapter')}
fn missing_debuggers(_ &arc.Arc[Entity]) !DebuggerConfig{return error('missing buffer language/debugger settings adapter')}
fn missing_debug_scenario(_ TaskEntry,_ string,_ string) !DebugTask{return error('missing DapStore.debug_scenario_for_build_task adapter')}
fn missing_discard() !{return error('missing edit-prediction discard adapter')}
fn missing_hide_hover() !{return error('missing hover hide adapter')}
fn missing_schedule_toggle(_ ToggleJob) !{return error('missing foreground code-action toggle executor')}
fn missing_wait_fetch(_ &arc.Arc[FetchCell]) !{return error('missing shared code-action task waiter')}
fn missing_schedule_fetch(_ FetchJob) !{return error('missing foreground code-action refresh executor')}
fn missing_timer(_ int) !{return error('missing background debounce timer')}
fn missing_selection() !Selection{return error('missing newest adjusted anchor selection adapter')}
fn missing_rows(_ &Location) !RowRange{return error('missing code-action location snapshot point range adapter')}
fn missing_focus(_ &arc.Arc[Entity]) !{return error('missing focus handle adapter')}
fn missing_schedule_task(_ TaskEntry,_ bool,_ []Completion) !{return error('missing workspace resolved-task scheduler')}
fn missing_client_command(_ &CodeAction,_ &arc.Arc[Entity]) bool{return false}
fn missing_transaction(_ arc.Weak[EditorCore],_ arc.Weak[Entity],_ ProjectTransaction,_ string) !{return error('missing editor open_project_transaction adapter')}
fn missing_telemetry(_ &DebugScenario,_ string) !{return error('missing DAP debug spawn telemetry adapter')}
fn missing_debug(_ DebugScenario,_ TaskContext,_ arc.Arc[Entity]) !{return error('missing workspace start_debug_session adapter')}
fn missing_project_actions(_ &arc.Arc[Entity],_ &arc.Arc[Entity],_ AnchorRange) !ActionsTask{return error('missing project code-lens/code-action task adapter')}
fn missing_project_apply(_ &arc.Arc[Entity],_ arc.Arc[Entity],_ CodeAction,_ bool) !ApplyTask{return error('missing project apply_code_action adapter')}

pub fn (editor &Editor) toggle_code_actions(action ToggleCodeActions) ! {
 core:=editor.core.get()
 lock core.state{
  if core.state.menus.len>0 {
   same:=source_equal(core.state.menus[0].deployed_from,action.deployed_from)
   core.state.menus.clear();core.state.notifications++;core.host.get().notify()
   if same{return}
  }
  core.state.completion_tasks.clear();core.state.ignored_predictions++
 }
 core.host.get().discard_prediction()!
 row:=if source:=action.deployed_from{
  if source.kind in [.indicator,.run_menu]{core.host.get().map_display_row(source.row)!}else{core.host.get().newest_row()!}
 }else{core.host.get().newest_row()!}
 location:=core.host.get().buffer_line(row) or {return}
 mut runnables:=[]arc.Arc[Runnables]{}
 if value:=core.host.get().runnables(location.buffer.get().id,location.buffer_row){runnables<<arc.new(value)}
 indicator:=if source:=action.deployed_from{source.kind==.indicator}else{false}
 mut contexts:=[]ContextTask{}
 if !indicator && runnables.len>0 && core.host.get().project_present {
  contexts<<core.host.get().build_context(&location.buffer,location.buffer_row,runnables[0].get())!
 }
 job:=ToggleJob{editor:editor.core.downgrade(),host:core.host.clone(),workspace:core.workspace.clone(),buffer:location.buffer.clone(),buffer_row:location.buffer_row,multibuffer_row:location.multibuffer_row,source:action.deployed_from,quick_launch:action.quick_launch,indicator:indicator,runnables:runnables,contexts:contexts}
 core.host.get().schedule_toggle(job)!
}
pub struct ToggleJob implements Owned {
 editor arc.Weak[EditorCore] @[required]
 host arc.Arc[Host] @[required]
 workspace arc.Weak[Entity] @[required]
 buffer arc.Arc[Entity] @[required]
 buffer_row u32
 multibuffer_row u32
 source ?CodeActionSource
 quick_launch bool
 indicator bool
mut:
 runnables []arc.Arc[Runnables]
 contexts []ContextTask
}
pub fn (job ToggleJob) run() ! {
 mut work:=job
 mut contexts:=[]TaskContext{}
 if work.contexts.len>0 {
  contexts=work.contexts.pop().run() or {
   if workspace:=work.workspace.upgrade(){work.host.get().workspace_error(&workspace,err.msg())}
   []TaskContext{}
  }
 }
 mut resolved:=[]ResolvedTasks{}
 mut scenarios:=[]DebugScenario{}
 if !work.indicator {
  if work.runnables.len>0 && contexts.len>0 {
   context:=contexts[0].clone()
   templates:=work.host.get().resolve_tasks(work.runnables[0].get(),&context)!
   position:=work.host.get().anchor_before(work.multibuffer_row,work.runnables[0].get().column)!
   resolved<<ResolvedTasks{templates:templates,position:position}
  }
  debug_task:=prepare_debug_scenarios(&work.editor,&resolved,&work.buffer) or {return}
  scenarios=debug_task.run()
 }
 mut ready:=[]ActionFetchReady{}
 run_menu:=if source:=work.source{source.kind==.run_menu}else{false}
 if !run_menu {
  state:=fetch_snapshot(&work.editor) or {return}
  ready=state.ready.clone()
  if state.pending.len>0{pending:=state.pending[0].clone();work.host.get().wait_fetch(&pending)!;ready=pending.get().result()}
  if ready.len>0{
   rows:=work.host.get().code_action_rows(&ready[0].location)!
   if work.buffer_row<rows.start || work.buffer_row>rows.end{ready.clear()}
  }
 }
 owner:=work.editor.upgrade() or {return}
 core:=owner.get()
 count:=if ready.len>0{ready[0].actions.get().values.len}else{0}
 spawn_now:=work.quick_launch && resolved.len>0 && resolved[0].templates.len==1 && count==0 && scenarios.len==0
 work.host.get().hide_hover()!
 mut items:=[]ActionItem{}
 if resolved.len>0{for entry in resolved[0].templates{items<<ActionItem{kind:.task,task:entry.clone()}}}
 if ready.len>0{for action in ready[0].actions.get().values{items<<ActionItem{kind:.code_action,action:action.action.clone(),providers:[action.provider.clone()]}}}
 for scenario in scenarios{items<<ActionItem{kind:.debug_scenario,scenario:scenario.clone()}}
 // Don't show the menu if there are no actions available
 if items.len==0{lock core.state{core.state.notifications++};core.host.get().notify();return}
 context:=if contexts.len>0{contexts.pop()}else{TaskContext{}}
 position:=if resolved.len>0{?Anchor(resolved[0].position)}else{?Anchor(none)}
 lock core.state{core.state.menus=[Menu{buffer:work.buffer.clone(),items:items,context:context,task_position:position,deployed_from:work.source}];core.state.other_menu=false;core.state.notifications++}
 core.host.get().notify()
 if spawn_now{editor:=Editor{core:owner.clone()};if task:=editor.confirm_code_action(0){task.run() or {work.host.get().log_error('failed to spawn a toggled code action: ${err}')}}}
}
// The native background executor owns this one-shot job, just as the Rust
// runnables_for_selection_toggle task owns its async move closure.
pub fn (job ToggleJob) execute() {
 host:=job.host.clone()
 job.run() or {host.get().log_error('failed to toggle code actions: ${err}')}
}
pub fn (editor &Editor) runnable_task_key_for_source(source ?CodeActionSource) ?TaskKey {
 deployed:=source or {return none}
 if deployed.kind!=.run_menu{return none}
 core:=editor.core.get()
 row:=core.host.get().map_display_row(deployed.row) or {return none}
 location:=core.host.get().buffer_line(row) or {return none}
 return TaskKey{buffer_id:location.buffer.get().id,buffer_row:location.buffer_row}
}
pub fn (editor &Editor) code_actions_enabled_for_toolbar() bool {core:=editor.core.get();rlock core.state{return core.state.providers.len>0 && core.host.get().toolbar_code_actions}}
pub fn (editor &Editor) has_available_code_actions_for_selection() bool {core:=editor.core.get();rlock core.state{return core.state.fetch_status==.ready && core.state.ready.len>0 && core.state.ready[0].actions.get().values.len>0}}
pub fn (editor &'a Editor) context_menu['a]() &'a EditorCore{return editor.core.get()}
pub fn (editor &Editor) menu_labels() []string {core:=editor.core.get();mut labels:=[]string{};rlock core.state{if core.state.menus.len>0{for item in core.state.menus[0].items{labels<<item.label()}}};return labels}
pub struct InlineButton implements Owned {
pub:
 id string = 'inline_code_actions'
 icon string = 'BoltFilled'
 icon_size int
 square bool = true
 hidden_icon_color bool = true
 active bool
 tooltip bool
 tooltip_text string = 'Toggle Code Actions'
 row u32
 focus arc.Arc[Entity] @[required]
 editor arc.Weak[EditorCore] @[required]
}
pub fn (editor &Editor) render_inline_code_actions(icon_size int,row u32,active bool) InlineButton {
 core:=editor.core.get();mut tooltip:=false
 rlock core.state{tooltip=core.state.menus.len==0 && !core.state.other_menu}
 return InlineButton{icon_size:icon_size,row:row,active:active,tooltip:tooltip,focus:core.focus.clone(),editor:editor.core.downgrade()}
}
pub fn (button &InlineButton) click() ! {
 if owner:=button.editor.upgrade(){core:=owner.get();core.host.get().focus_editor(&core.focus)!;editor:=Editor{core:owner.clone()};editor.toggle_code_actions(ToggleCodeActions{deployed_from:CodeActionSource{kind:.indicator,row:button.row}})!}
}
pub struct DebugScenariosTask implements Owned {
mut:
 tasks []DebugTask
}
pub fn (task DebugScenariosTask) run() []DebugScenario {
 mut work:=task
 mut scenarios:=[]DebugScenario{}
 for work.tasks.len>0{if scenario:=work.tasks.pop_left().run(){scenarios<<scenario}}
 return scenarios
}
fn prepare_debug_scenarios(owner &arc.Weak[EditorCore],resolved &[]ResolvedTasks,buffer &arc.Arc[Entity]) ?DebugScenariosTask {
 editor:=Editor{core:owner.upgrade() or {return none}}
 return editor.debug_scenarios(resolved,buffer) or {none}
}
pub fn (editor &Editor) debug_scenarios(resolved &[]ResolvedTasks,buffer &arc.Arc[Entity]) !DebugScenariosTask {
 core:=editor.core.get()
 if !core.host.get().project_present || resolved.len==0{return DebugScenariosTask{}}
 config:=core.host.get().language_debuggers(buffer)!
 if !config.has_language{return DebugScenariosTask{}}
 adapter:=if config.settings.len>0{config.settings[0].clone()}else if config.language.len>0{config.language[0].clone()}else{return DebugScenariosTask{}}
 mut tasks:=[]DebugTask{}
 for entry in resolved[0].templates{tasks<<core.host.get().debug_scenario(entry.clone(),adapter.clone(),entry.display_label.clone())!}
 return DebugScenariosTask{tasks:tasks}
}
pub struct FetchJob implements Owned {
 editor arc.Weak[EditorCore] @[required]
 result arc.Arc[FetchCell] @[required]
 host arc.Arc[Host] @[required]
}
struct FetchSnapshot implements Owned {
 ready []ActionFetchReady
 pending []arc.Arc[FetchCell]
}
fn fetch_snapshot(editor &arc.Weak[EditorCore]) ?FetchSnapshot {
 owner:=editor.upgrade() or {return none}
 core:=owner.get()
 mut ready:=[]ActionFetchReady{}
 mut pending:=[]arc.Arc[FetchCell]{}
 rlock core.state{
  if core.state.fetch_status==.ready && core.state.ready.len>0{ready<<core.state.ready[0].clone()}
  if core.state.fetch_status==.fetching && core.state.fetching.len>0{pending<<core.state.fetching[0].clone()}
 }
 return FetchSnapshot{ready:ready,pending:pending}
}
fn fetch_providers(editor &arc.Weak[EditorCore]) ?[]Provider {
 owner:=editor.upgrade() or {return none}
 core:=owner.get()
 mut providers:=[]Provider{}
 rlock core.state{for provider in core.state.providers{providers<<provider.clone()}}
 return providers
}
pub fn (editor &Editor) refresh_code_actions_for_selection() ! {
 core:=editor.core.get()
 result:=arc.new(FetchCell{state:FetchResult{}})
 lock core.state{core.state.fetch_status=.fetching;core.state.ready.clear();core.state.fetching=[result.clone()]}
 core.host.get().schedule_fetch(FetchJob{editor:editor.core.downgrade(),result:result,host:core.host.clone()})!
}
pub fn (job FetchJob) run() ! {
 job.host.get().timer(code_actions_debounce_ms)!
 if job.editor.upgrade()==none{return}
 selection:=job.host.get().selection()!
 if selection.diff_base || selection.start_buffer.get().id!=selection.end_buffer.get().id{cell:=job.result.get();lock cell.state{cell.state.done=true};return}
 providers:=fetch_providers(&job.editor) or {return}
 mut tasks:=[]ActionsTask{}
 mut task_providers:=[]Provider{}
 for provider in providers{
  task:=provider.code_actions(&selection.start_buffer,selection.range) or {job.host.get().log_error(err.msg());continue}
  tasks<<task;task_providers<<provider.clone()
 }
 mut actions:=[]AvailableCodeAction{}
 mut index:=0
 for tasks.len>0{
  values:=tasks.pop_left().run() or {job.host.get().log_error(err.msg());index++;continue}
  for action in values{actions<<AvailableCodeAction{action:action.clone(),provider:task_providers[index].clone()}}
  index++
 }
 cell:=job.result.get()
 owner:=job.editor.upgrade() or {lock cell.state{cell.state.done=true};return}
 core:=owner.get()
 if actions.len==0{
  lock core.state{core.state.fetch_status=.none;core.state.ready.clear();core.state.fetching.clear();core.state.notifications++}
  lock cell.state{cell.state.done=true}
 }else{
  ready:=ActionFetchReady{location:Location{buffer:selection.start_buffer.clone(),range:selection.range},actions:arc.new(ActionCollection{values:actions})}
  lock core.state{core.state.fetch_status=.ready;core.state.ready=[ready.clone()];core.state.fetching.clear();core.state.notifications++}
  lock cell.state{cell.state.ready=[ready.clone()];cell.state.done=true}
 }
 job.host.get().notify()
}
pub struct Completion implements Owned {
 editor arc.Weak[EditorCore] @[required]
 key TaskKey
}
fn status_key(key &TaskKey) string{return '${key.buffer_id}:${key.buffer_row}'}
pub fn (completion Completion) complete(success bool) {
 if owner:=completion.editor.upgrade(){core:=owner.get();lock core.state{core.state.statuses[status_key(&completion.key)]=if success{.success}else{.failure};core.state.notifications++};core.host.get().notify()}
}
pub fn (editor &Editor) task_status(key TaskKey) ?RunnableTaskStatus {core:=editor.core.get();rlock core.state{key_string:=status_key(&key);if key_string in core.state.statuses{return core.state.statuses[key_string]};return none}}
pub struct ConfirmJob implements Owned {
 editor arc.Weak[EditorCore] @[required]
 host arc.Arc[Host] @[required]
 buffer arc.Arc[Entity] @[required]
 item ActionItem
 context TaskContext
 key ?TaskKey
 title string
mut:
 workspaces []arc.Arc[Entity]
}
pub fn (editor &Editor) confirm_code_action(item_index ?int) ?ConfirmJob {
 core:=editor.core.get()
 if core.host.get().read_only(){return none}
 mut menus:=[]Menu{}
 lock core.state{if core.state.menus.len==0{core.state.other_menu=false;return none};menus<<core.state.menus.pop()}
 menu:=menus.pop()
 index:=item_index or {menu.selected_item}
 if index<0||index>=menu.items.len{return none}
 workspace:=core.workspace.upgrade() or {return none}
 item:=menu.items[index].clone()
 return ConfirmJob{editor:editor.core.downgrade(),host:core.host.clone(),workspaces:[workspace],buffer:menu.buffer.clone(),item:item.clone(),context:menu.context.clone(),key:editor.runnable_task_key_for_source(menu.deployed_from),title:item.label()}
}
struct Applying implements Owned {
 workspace arc.Weak[Entity] @[required]
mut:
 tasks []ApplyTask
}
fn begin_apply(workspace arc.Arc[Entity],host &arc.Arc[Host],provider &Provider,buffer arc.Arc[Entity],action CodeAction) !Applying {
 if host.get().try_client_command(&action,&workspace){return Applying{workspace:workspace.downgrade()}}
 task:=provider.apply_code_action(buffer,action,true)!
 return Applying{workspace:workspace.downgrade(),tasks:[task]}
}
pub fn (job ConfirmJob) run() ! {
 mut work:=job
 match work.item.kind{
  .task{
   mut completions:=[]Completion{}
   if key:=work.key{
    if owner:=work.editor.upgrade(){core:=owner.get();lock core.state{core.state.statuses[status_key(&key)]=.running;core.state.notifications++};core.host.get().notify()}
    completions<<Completion{editor:work.editor.clone(),key:key}
   }
   work.host.get().schedule_task(work.item.task,false,completions)!
  }
  .code_action{
   provider:=work.item.providers[0].clone()
   mut applying:=begin_apply(work.workspaces.pop(),&work.host,&provider,work.buffer.clone(),work.item.action)!
   if applying.tasks.len==0{return}
   transaction:=applying.tasks.pop().run()!
   work.host.get().open_transaction(work.editor.clone(),applying.workspace,transaction,work.title)!
  }
  .debug_scenario{
   work.host.get().send_debug_telemetry(&work.item.scenario,'Gutter')!
   work.host.get().start_debug(work.item.scenario,work.context,work.buffer.clone())!
  }
 }
}
