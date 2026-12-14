// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/search/src/text_finder.rs.
module searchtextfinder

import modules.search.search as controls

import sync.arc

pub const database_domain = 'TextFinderDb'
pub const migration = 'CREATE TABLE text_finder_queries (workspace_id INTEGER PRIMARY KEY, query TEXT NOT NULL, search_options INTEGER NOT NULL DEFAULT 0, FOREIGN KEY(workspace_id) REFERENCES workspaces(workspace_id) ON DELETE CASCADE) STRICT;'
pub const set_last_search_sql = 'INSERT INTO text_finder_queries (workspace_id, query, search_options) VALUES (?1, ?2, ?3) ON CONFLICT(workspace_id) DO UPDATE SET query = ?2, search_options = ?3'
pub const last_search_sql = 'SELECT query, search_options FROM text_finder_queries WHERE workspace_id = ?1'
pub struct Entity implements Drop {
pub:
 id u64
 release fn (u64) @[required]
}
@[markused]
fn (mut entity Entity) drop() {entity.release(entity.id)}
pub fn own_entity(id u64,release fn (u64)) arc.Arc[Entity] {return arc.new(Entity{id:id,release:release})}
pub struct SearchOptions {
pub:
 bits u8
}
pub fn options_from_bits(value i64) SearchOptions {return SearchOptions{bits:u8(value) & controls.all_bits}}
pub enum QueryKind { query text }
pub struct QuerySeed implements Owned,IClone {
pub:
 kind QueryKind
 text string
}
pub fn (seed QuerySeed) into_query(options SearchOptions) string {
 if seed.kind==.query || options.bits & controls.SearchOption.regex.as_options() == 0{return seed.text}
 mut result:=''
 for ch in seed.text.runes(){
  if ch in [`\\`,`.`,`+`,`*`,`?`,`(`,`)`,`|`,`[`,`]`,`{`,`}`,`^`,`$`,`#`,`&`,`-`,`~`]{result+='\\'}
  result+=ch.str()
 }
 return result
}
pub struct SearchSeed implements Owned,IClone {
pub:
 query QuerySeed
 options ?SearchOptions
}
pub struct StoredSearch implements Owned,IClone {
pub:
 workspace_id i64
 query string
 search_options i64
}
pub struct TextFinderDb {
 host arc.Arc[Host] @[required]
}
pub fn new_database(host arc.Arc[Host]) TextFinderDb{return TextFinderDb{host:host}}
pub fn (db &TextFinderDb) set_last_search(workspace_id i64,query string,search_options i64) ! {db.host.get().write_search(StoredSearch{workspace_id:workspace_id,query:query,search_options:search_options})!}
pub fn (db &TextFinderDb) last_search(workspace_id i64) ![]StoredSearch{return db.host.get().read_search(workspace_id)}
pub fn store_last_search(workspace_id ?i64,query string,options SearchOptions,host &arc.Arc[Host]) {
 id:=workspace_id or {return}
 job:=PersistJob{db:new_database(host.clone()),value:StoredSearch{workspace_id:id,query:query,search_options:i64(options.bits)}}
 host.get().schedule_write(job) or {host.get().log_error(err.msg())}
}
pub struct PersistJob implements Owned {
 db TextFinderDb
 value StoredSearch
}
pub fn (job PersistJob) run() ! {job.db.set_last_search(job.value.workspace_id,job.value.query,job.value.search_options)!}
pub fn load_last_search(workspace_id ?i64,host &arc.Arc[Host]) ?SearchSeed {
 id:=workspace_id or {return none}
 db:=new_database(host.clone())
 rows:=db.last_search(id) or {host.get().log_error(err.msg());return none}
 if rows.len==0 || rows[0].query.len==0{return none}
 return SearchSeed{query:QuerySeed{text:rows[0].query.clone()},options:options_from_bits(rows[0].search_options)}
}
pub struct ItemQuery implements Owned,IClone {
pub:
 id u64
 project_search_query ?string
 buffer_search_query ?string
 selection string
}
pub struct WorkspaceItems implements Owned {
pub:
 focused ?ItemQuery
 active ?ItemQuery
}
pub fn item_query(item &ItemQuery) ?QuerySeed {
 if query:=item.project_search_query {if query.len>0{return QuerySeed{text:query.clone()}}}
 if query:=item.buffer_search_query {return QuerySeed{text:query.clone()}}
 if item.selection.len>0{return QuerySeed{kind:.text,text:item.selection.clone()}}
 return none
}
pub fn active_item_query(items &WorkspaceItems) ?QuerySeed {
 mut focused_id:=?u64(none)
 if focused:=items.focused {
  focused_id=focused.id
  if query:=item_query(&focused){return query}
 }
 if active:=items.active {
  if id:=focused_id{if id==active.id{return none}}
  return item_query(&active)
 }
 return none
}
pub fn seed_query(workspace &arc.Arc[Entity],host &arc.Arc[Host]) ?SearchSeed {
 stored:=load_last_search(host.get().workspace_id(workspace),host)
 items:=host.get().workspace_items(workspace) or {host.get().log_error(err.msg());return stored}
 if query:=active_item_query(&items){
  mut options:=?SearchOptions(none)
  if value:=stored {options=value.options}
  return SearchSeed{query:query,options:options}
 }
 return stored
}
pub struct Anchor {
pub:
 offset u64
 token u64
}
pub struct AnchorRange {
pub:
 start Anchor
 end Anchor
}
pub struct ProjectPath implements IClone {
pub:
 worktree_id u64
 path string
}
pub struct SearchMatch implements Owned,IClone {
pub:
 path ProjectPath
 buffer arc.Arc[Entity] @[required]
 anchor_range AnchorRange
 start u64
 end u64
 match_start_byte_column u32
 line_number u32
}
pub struct SearchQuery implements Owned,IClone {
pub:
 text string
 include string
 exclude string
 full_paths bool
 options SearchOptions
 open_buffers []arc.Arc[Entity]
}
pub struct SearchStream implements Owned {
pub:
 owner arc.Arc[Entity] @[required]
}
pub struct SearchTask implements Owned {
pub:
 owner arc.Arc[Entity] @[required]
 wait fn (&arc.Arc[Entity]) ![]SearchStream @[required]
}
pub fn (task SearchTask) run() ![]SearchStream {return task.wait(&task.owner)}
pub struct Delegate implements Owned {
pub:
 project arc.Arc[Entity] @[required]
 project_search_view arc.Arc[Entity] @[required]
 workspace arc.Weak[Entity] @[required]
 turning arc.Atomic[bool] @[required]
pub mut:
 search_options SearchOptions
 active_query []SearchQuery
 matches []SearchMatch
 connected []SearchTask
 query_editor []arc.Arc[Entity]
 regex_language []arc.Arc[Entity]
 focus []arc.Arc[Entity]
}
pub struct PickerData {
mut:
 delegate Delegate @[required]
 query string
 selected_query bool
}
pub struct Picker {
pub:
 entity arc.Arc[Entity] @[required]
mut:
 data shared PickerData
}
pub struct PickerParts implements Owned {
pub:
 picker arc.Arc[Entity] @[required]
 editor arc.Arc[Entity] @[required]
 focus arc.Arc[Entity] @[required]
}
pub enum SplitDirection { left right up down }
pub enum Population { completed superseded_by_new_search }
pub struct Host {
pub:
 write_search fn (StoredSearch) ! = missing_write
 read_search fn (i64) ![]StoredSearch = missing_read
 schedule_write fn (PersistJob) ! = missing_schedule_write
 observe_new fn () ! = missing_observe
 register_toggle fn (&arc.Arc[Entity]) ! = missing_register
 workspace_id fn (&arc.Arc[Entity]) ?i64 = missing_workspace_id
 workspace_items fn (&arc.Arc[Entity]) !WorkspaceItems = missing_items
 new_delegate fn (&arc.Arc[Entity]) !Delegate = missing_delegate
 delegate_from_view fn (&arc.Arc[Entity]) !Delegate = missing_delegate
 view_workspace fn (&arc.Arc[Entity]) !arc.Weak[Entity] = missing_workspace
 picker_parts fn (&Delegate) !PickerParts = missing_parts
 hook_ongoing fn (mut Delegate,arc.Weak[Picker]) ! = missing_hook_ongoing
 bind_picker fn (arc.Weak[Picker]) ! = missing_bind
 set_query fn (&arc.Arc[Entity],&string,SearchOptions) ! = missing_set_query
 select_query fn (&arc.Arc[Entity]) ! = missing_select_query
 cycle_selection fn (&arc.Arc[Entity]) ! = missing_cycle
 subscribe_dismiss fn (&arc.Arc[Entity]) !arc.Arc[Entity] = missing_subscription
 load_regex fn (&arc.Arc[Entity]) !arc.Arc[Entity] = missing_language
 adjust_regex fn (mut Delegate) ! = missing_adjust
 schedule_regex fn (RegexJob) ! = missing_schedule_regex
 toggle_modal fn (&arc.Arc[Entity],TextFinder) ! = missing_modal
 set_collapsed fn (mut Delegate,bool) ! = missing_collapsed
 toggle_all_collapsed fn (mut Delegate) ! = missing_toggle_collapsed
 open_split fn (mut Delegate,SplitDirection) ! = missing_split
 adopt_state fn (&arc.Arc[Entity],SearchOptions,[]SearchQuery) ! = missing_adopt
 dismiss fn (&arc.Arc[Entity]) ! = missing_dismiss
 add_item fn (&arc.Arc[Entity],arc.Arc[Entity],bool) ! = missing_add
 populate fn (&arc.Arc[Entity],&[]SearchMatch) !Population = missing_populate
 hook_stream fn (&arc.Arc[Entity],SearchStream) ! = missing_stream
 pane_for_item fn (&arc.Arc[Entity],u64) ?arc.Arc[Entity] = missing_pane
 remove_item fn (&arc.Arc[Entity],u64,bool,bool) ! = missing_remove
 log_error fn (string) = missing_log
}
fn missing_write(_ StoredSearch) !{return error('missing TextFinderDb UPSERT adapter')}
fn missing_read(_ i64) ![]StoredSearch{return error('missing TextFinderDb SELECT adapter')}
fn missing_schedule_write(_ PersistJob) !{return error('missing database write_and_log executor')}
fn missing_observe() !{return error('missing observe_new TextFinder registration')}
fn missing_register(_ &arc.Arc[Entity]) !{return error('missing workspace Toggle action registration')}
fn missing_workspace_id(_ &arc.Arc[Entity]) ?i64{return none}
fn missing_items(_ &arc.Arc[Entity]) !WorkspaceItems{return error('missing focused/active workspace item adapters')}
fn missing_delegate(_ &arc.Arc[Entity]) !Delegate{return error('missing textfinderdelegate construction adapter')}
fn missing_workspace(_ &arc.Arc[Entity]) !arc.Weak[Entity]{return error('missing project-search weak workspace adapter')}
fn missing_parts(_ &Delegate) !PickerParts{return error('missing single-line query editor and preview picker adapter')}
fn missing_hook_ongoing(mut _ Delegate,_ arc.Weak[Picker]) !{return error('missing delegate hook_up_any_ongoing_search adapter')}
fn missing_bind(_ arc.Weak[Picker]) !{return error('missing native picker state binding adapter')}
fn missing_set_query(_ &arc.Arc[Entity],_ &string,_ SearchOptions) !{return error('missing picker.set_query adapter')}
fn missing_select_query(_ &arc.Arc[Entity]) !{return error('missing picker.select_query adapter')}
fn missing_cycle(_ &arc.Arc[Entity]) !{return error('missing picker.cycle_selection adapter')}
fn missing_subscription(_ &arc.Arc[Entity]) !arc.Arc[Entity]{return error('missing picker DismissEvent subscription adapter')}
fn missing_language(_ &arc.Arc[Entity]) !arc.Arc[Entity]{return error('missing regex language loader')}
fn missing_adjust(mut _ Delegate) !{return error('missing delegate adjust_query_regex_language adapter')}
fn missing_schedule_regex(_ RegexJob) !{return error('missing foreground regex task executor')}
fn missing_modal(_ &arc.Arc[Entity],_ TextFinder) !{return error('missing workspace toggle_modal adapter')}
fn missing_collapsed(mut _ Delegate,_ bool) !{return error('missing delegate selected-group collapse adapter')}
fn missing_toggle_collapsed(mut _ Delegate) !{return error('missing delegate toggle_all_collapsed adapter')}
fn missing_split(mut _ Delegate,_ SplitDirection) !{return error('missing delegate open_in_split adapter')}
fn missing_adopt(_ &arc.Arc[Entity],_ SearchOptions,_ []SearchQuery) !{return error('missing project-search adopt state adapter')}
fn missing_dismiss(_ &arc.Arc[Entity]) !{return error('missing TextFinder DismissEvent adapter')}
fn missing_add(_ &arc.Arc[Entity],_ arc.Arc[Entity],_ bool) !{return error('missing workspace add_item_to_active_pane adapter')}
fn missing_populate(_ &arc.Arc[Entity],_ &[]SearchMatch) !Population{return error('missing matches_to_multibuffer adapter')}
fn missing_stream(_ &arc.Arc[Entity],_ SearchStream) !{return error('missing search hook_up_ongoing_search adapter')}
fn missing_pane(_ &arc.Arc[Entity],_ u64) ?arc.Arc[Entity]{return none}
fn missing_remove(_ &arc.Arc[Entity],_ u64,_ bool,_ bool) !{return error('missing pane.remove_item adapter')}
fn missing_log(_ string) {}

pub fn init(host &Host) ! {host.observe_new()!}
pub fn register(workspace &arc.Arc[Entity],host &Host) ! {host.register_toggle(workspace)!}
pub struct TextFinder implements Owned {
pub:
 picker arc.Arc[Picker] @[required]
 workspace_id ?i64
 subscription arc.Arc[Entity] @[required]
 host arc.Arc[Host] @[required]
}
pub fn toggle(workspace &arc.Arc[Entity],current ?&TextFinder,host &arc.Arc[Host]) ![]OpenJob {
 if finder:=current {host.get().cycle_selection(&finder.picker.get().entity)!;return []OpenJob{}}
 return [open(workspace,seed_query(workspace,host),host.clone())]
}
pub struct OpenJob implements Owned {
 workspace arc.Weak[Entity] @[required]
 view []arc.Arc[Entity]
 seed ?SearchSeed
 host arc.Arc[Host] @[required]
}
pub fn open(workspace &arc.Arc[Entity],seed ?SearchSeed,host arc.Arc[Host]) OpenJob {
 return OpenJob{workspace:workspace.downgrade(),seed:seed,host:host}
}
pub fn open_from_project_search(view arc.Arc[Entity],host arc.Arc[Host]) !OpenJob {
 workspace:=host.get().view_workspace(&view)!
 return OpenJob{workspace:workspace,view:[view],host:host}
}
pub fn (job OpenJob) run() ! {
 workspace:=job.workspace.upgrade() or {return}
 delegate:=if job.view.len>0{job.host.get().delegate_from_view(&job.view[0])!}else{job.host.get().new_delegate(&workspace)!}
 if job.view.len>0 {remove_project_search_tab(job.view[0].get().id,&workspace,job.host.get())!}
 finder:=new_finder(delegate,job.seed,job.host.get().workspace_id(&workspace),job.host.clone())!
 job.host.get().toggle_modal(&workspace,finder)!
}
pub fn new_finder(delegate Delegate,seed ?SearchSeed,workspace_id ?i64,host arc.Arc[Host]) !TextFinder {
 parts:=host.get().picker_parts(&delegate)!
 project:=delegate.project.clone()
 picker:=arc.new(Picker{entity:parts.picker.clone(),data:PickerData{delegate:delegate}})
 core:=picker.get()
 mut query:=?string(none)
 mut options:=SearchOptions{}
 lock core.data {
  core.data.delegate.focus=[parts.focus.clone()]
  core.data.delegate.query_editor=[parts.editor.clone()]
  host.get().hook_ongoing(mut core.data.delegate,picker.downgrade())!
  if value:=seed {
   // Restore filters before seeding the query so the initial search runs with them.
   if restored:=value.options{core.data.delegate.search_options=restored}
   options=core.data.delegate.search_options
   text:=value.query.clone().into_query(options)
   core.data.query=text.clone();core.data.selected_query=true;query=text
  }
 }
 host.get().bind_picker(picker.downgrade())!
 if text:=query{host.get().set_query(&core.entity,&text,options)!;host.get().select_query(&core.entity)!}
 host.get().schedule_regex(RegexJob{picker:picker.downgrade(),project:project,host:host.clone()}) or {host.get().log_error(err.msg())}
 subscription:=host.get().subscribe_dismiss(&core.entity)!
 return TextFinder{picker:picker,workspace_id:workspace_id,subscription:subscription,host:host}
}
pub struct RegexJob implements Owned {
 picker arc.Weak[Picker] @[required]
 project arc.Arc[Entity] @[required]
 host arc.Arc[Host] @[required]
}
pub fn (job RegexJob) run() ! {
 language:=job.host.get().load_regex(&job.project) or {return error('loading regex language: ${err}')}
 if picker:=job.picker.upgrade(){
  core:=picker.get()
  lock core.data{core.data.delegate.regex_language=[language];job.host.get().adjust_regex(mut core.data.delegate)!}
 }
}
pub fn (finder &TextFinder) weak_workspace() arc.Weak[Entity] {core:=finder.picker.get();rlock core.data{return core.data.delegate.workspace.clone()}}
pub fn (finder &TextFinder) project_search_view() arc.Arc[Entity] {core:=finder.picker.get();rlock core.data{return core.data.delegate.project_search_view.clone()}}
pub fn (finder &TextFinder) focus_handle() arc.Arc[Entity] {core:=finder.picker.get();rlock core.data{return core.data.delegate.focus[0].clone()}}
pub fn (finder &TextFinder) take_search_task() []SearchTask {
 core:=finder.picker.get()
 lock core.data {
  core.data.delegate.turning.store(true)
  if core.data.delegate.connected.len==0{return []SearchTask{}}
  return [core.data.delegate.connected.pop()]
 }
}
pub fn (finder &TextFinder) fold() ! {core:=finder.picker.get();lock core.data{finder.host.get().set_collapsed(mut core.data.delegate,true)!}}
pub fn (finder &TextFinder) unfold() ! {core:=finder.picker.get();lock core.data{finder.host.get().set_collapsed(mut core.data.delegate,false)!}}
pub fn (finder &TextFinder) toggle_fold_all() ! {core:=finder.picker.get();lock core.data{finder.host.get().toggle_all_collapsed(mut core.data.delegate)!}}
pub fn (finder &TextFinder) open_in_split(direction SplitDirection) ! {core:=finder.picker.get();lock core.data{finder.host.get().open_split(mut core.data.delegate,direction)!}}
pub fn (finder &TextFinder) split_left() ! {finder.open_in_split(.left)!}
pub fn (finder &TextFinder) split_right() ! {finder.open_in_split(.right)!}
pub fn (finder &TextFinder) split_up() ! {finder.open_in_split(.up)!}
pub fn (finder &TextFinder) split_down() ! {finder.open_in_split(.down)!}
pub fn (finder &TextFinder) on_before_dismiss() bool {
 core:=finder.picker.get()
 mut query:=''
 mut options:=SearchOptions{}
 rlock core.data {query=core.data.query.clone();options=core.data.delegate.search_options}
 store_last_search(finder.workspace_id,query,options,&finder.host)
 return true
}
pub fn (picker &Picker) set_query_text(query string) {lock picker.data{picker.data.query=query}}
pub fn (picker &Picker) query() string {rlock picker.data{return picker.data.query.clone()}}
pub fn remove_project_search_tab(item_id u64,workspace &arc.Arc[Entity],host &Host) ! {
 if pane:=host.pane_for_item(workspace,item_id){host.remove_item(&pane,item_id,false,false)!}
}
pub struct ProjectSearchJob implements Owned {
 picker arc.Arc[Picker] @[required]
 workspace arc.Weak[Entity] @[required]
 view arc.Arc[Entity] @[required]
 connected []SearchTask
 query []SearchQuery
 options SearchOptions
 host arc.Arc[Host] @[required]
}
pub fn (finder &TextFinder) to_project_search() ProjectSearchJob {
 tasks:=finder.take_search_task()
 core:=finder.picker.get()
 rlock core.data {
  return ProjectSearchJob{picker:finder.picker.clone(),workspace:core.data.delegate.workspace.clone(),view:core.data.delegate.project_search_view.clone(),connected:tasks,query:core.data.delegate.active_query.clone(),options:core.data.delegate.search_options,host:finder.host.clone()}
 }
}
pub fn (job ProjectSearchJob) run() ! {
 mut task:=job
 mut streams:=[]SearchStream{}
 if task.connected.len>0{streams=task.connected.pop().run()!}
 core:=task.picker.get()
 mut matches:=[]SearchMatch{}
 lock core.data{for core.data.delegate.matches.len>0{matches<<core.data.delegate.matches.pop_left()}}
 task.host.get().adopt_state(&task.view,task.options,task.query) or {task.host.get().log_error(err.msg())}
 task.host.get().dismiss(&core.entity) or {task.host.get().log_error(err.msg())}
 if workspace:=task.workspace.upgrade(){task.host.get().add_item(&workspace,task.view.clone(),true) or {task.host.get().log_error(err.msg())}}
 population:=task.host.get().populate(&task.view,&matches)!
 if population==.superseded_by_new_search{return}
 if streams.len>0{task.host.get().hook_stream(&task.view,streams.pop())!}
}
