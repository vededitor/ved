// vtest vflags: -ownership
module searchtextfinder

import sync.arc

fn release(_ u64) {}
fn entity(id u64) arc.Arc[Entity]{return own_entity(id,release)}
fn parts(_ &Delegate) !PickerParts{return PickerParts{picker:entity(3),editor:entity(4),focus:entity(5)}}
fn ongoing(mut _ Delegate,_ arc.Weak[Picker]) ! {}
fn bind(_ arc.Weak[Picker]) ! {}
fn set_query(_ &arc.Arc[Entity],_ &string,_ SearchOptions) ! {}
fn select_query(_ &arc.Arc[Entity]) ! {}
fn subscribe(_ &arc.Arc[Entity]) !arc.Arc[Entity]{return entity(6)}
fn load_language(_ &arc.Arc[Entity]) !arc.Arc[Entity]{return entity(7)}
fn adjust(mut delegate Delegate) ! {assert delegate.regex_language[0].get().id==7}
fn regex_schedule(job RegexJob) ! {job.run()!}
fn write_schedule(job PersistJob) ! {job.run()!}
fn delegate(workspace &arc.Arc[Entity]) Delegate {
 return Delegate{project:entity(1),project_search_view:entity(2),workspace:workspace.downgrade(),turning:arc.new_atomic(false),search_options:SearchOptions{bits:1}}
}
fn host() arc.Arc[Host] {return arc.new(Host{picker_parts:parts,hook_ongoing:ongoing,bind_picker:bind,set_query:set_query,select_query:select_query,subscribe_dismiss:subscribe,load_regex:load_language,adjust_regex:adjust,schedule_regex:regex_schedule,schedule_write:write_schedule})}
fn test_focused_selection_priority_active_fallback_and_escaping() {
 items:=WorkspaceItems{focused:ItemQuery{id:3,selection:'a.b[0]'},active:ItemQuery{id:4,selection:'center'}}
 seed:=active_item_query(&items) or {panic('seed')}
 assert QuerySeed{kind:.text,text:'a.b[0]'}.into_query(SearchOptions{bits:4})=='a.b[0]'
 assert seed.into_query(SearchOptions{bits:8})=='a\\.b\\[0\\]'
 fallback:=WorkspaceItems{focused:ItemQuery{id:3},active:ItemQuery{id:4,selection:'center'}}
 assert (active_item_query(&fallback) or {panic('seed')}).text=='center'
 same:=WorkspaceItems{focused:ItemQuery{id:3},active:ItemQuery{id:3,selection:'stale'}}
 assert active_item_query(&same)==none
 query:=item_query(&ItemQuery{project_search_query:'a.*',selection:'other'}) or {panic('query')}
 assert query.into_query(SearchOptions{bits:8})=='a.*'
}
fn test_persistence_workspace_mask_empty_and_seed_filters() {
 api:=arc.new(Host{
  read_search:fn (id i64) ![]StoredSearch{return [StoredSearch{workspace_id:id,query:if id==1{''}else{'last'},search_options:0xff}]}
  workspace_id:fn (_ &arc.Arc[Entity]) ?i64{return 42}
  workspace_items:fn (_ &arc.Arc[Entity]) !WorkspaceItems{return WorkspaceItems{focused:ItemQuery{id:1,selection:'selected'}}}
 })
 assert load_last_search(none,&api)==none
 assert load_last_search(1,&api)==none
 stored:=load_last_search(42,&api) or {panic('stored')}
 assert (stored.options or {panic('options')}).bits==63
 workspace:=entity(9)
 seed:=seed_query(&workspace,&api) or {panic('seed')}
 assert seed.query.text=='selected'
 assert (seed.options or {panic('options')}).bits==63
}
fn test_constructor_restores_options_before_query_and_dismiss_uses_saved_id() {
 workspace:=entity(9)
 api:=arc.new(Host{
  picker_parts:parts,hook_ongoing:ongoing,bind_picker:bind,select_query:select_query,subscribe_dismiss:subscribe,load_regex:load_language,adjust_regex:adjust,schedule_regex:regex_schedule,schedule_write:write_schedule
  set_query:fn (_ &arc.Arc[Entity],query &string,options SearchOptions) ! {assert *query=='a\\.b';assert options.bits==8}
  write_search:fn (value StoredSearch) ! {assert value.workspace_id==42 && value.query=='edited' && value.search_options==8}
  workspace_id:fn (_ &arc.Arc[Entity]) ?i64 {panic('dismiss must not read workspace')}
 })
 finder:=new_finder(delegate(&workspace),SearchSeed{query:QuerySeed{kind:.text,text:'a.b'},options:SearchOptions{bits:8}},42,api) or {panic(err)}
 assert finder.focus_handle().get().id==5
 finder.picker.get().set_query_text('edited')
 assert finder.on_before_dismiss()
 core:=finder.picker.get()
 rlock core.data{assert core.data.delegate.regex_language[0].get().id==7;assert core.data.selected_query}
}
fn wait_stream(_ &arc.Arc[Entity]) ![]SearchStream{return [SearchStream{owner:entity(12)}]}
fn test_transfer_moves_matches_and_stream_without_rerunning_search() {
 workspace:=entity(9)
 sequence:=arc.new_atomic(0)
 first:=sequence.clone();second:=sequence.clone();third:=sequence.clone();fourth:=sequence.clone();fifth:=sequence.clone()
 api:=arc.new(Host{
  picker_parts:parts,hook_ongoing:ongoing,bind_picker:bind,set_query:set_query,select_query:select_query,subscribe_dismiss:subscribe,load_regex:load_language,adjust_regex:adjust,schedule_regex:regex_schedule
  adopt_state:fn [first] (_ &arc.Arc[Entity],options SearchOptions,queries []SearchQuery) ! {assert first.load()==0;first.add(1);assert options.bits==1;assert queries[0].text=='search'}
  dismiss:fn [second] (_ &arc.Arc[Entity]) ! {assert second.load()==1;second.add(1)}
  add_item:fn [third] (_ &arc.Arc[Entity],view arc.Arc[Entity],focus bool) ! {assert third.load()==2;third.add(1);assert view.get().id==2 && focus}
  populate:fn [fourth] (_ &arc.Arc[Entity],matches &[]SearchMatch) !Population {assert fourth.load()==3;fourth.add(1);assert matches.len==1;return .completed}
  hook_stream:fn [fifth] (_ &arc.Arc[Entity],stream SearchStream) ! {assert fifth.load()==4;fifth.add(1);assert stream.owner.get().id==12}
 })
 mut data:=delegate(&workspace)
 data.active_query=[SearchQuery{text:'search'}]
 data.matches=[SearchMatch{path:ProjectPath{path:'a'},buffer:entity(10)}]
 data.connected=[SearchTask{owner:entity(11),wait:wait_stream}]
 finder:=new_finder(data,none,42,api) or {panic(err)}
 job:=finder.to_project_search()
 core:=finder.picker.get()
 rlock core.data{assert core.data.delegate.turning.load();assert core.data.delegate.connected.len==0}
 job.run() or {panic(err)}
 assert sequence.load()==5
 rlock core.data{assert core.data.delegate.matches.len==0}
}
fn test_open_job_keeps_workspace_weak_and_tab_removal_flags() {
 api:=host()
 workspace:=entity(9)
 job:=open(&workspace,none,api.clone())
 assert workspace.strong_count()==1
 // The unconnected native delegate boundary is explicit, not a fake success.
 if _:=job.run(){assert false}
 viewhost:=Host{
  pane_for_item:fn (_ &arc.Arc[Entity],id u64) ?arc.Arc[Entity]{assert id==2;return entity(8)}
  remove_item:fn (pane &arc.Arc[Entity],id u64,activate bool,close bool) ! {assert pane.get().id==8 && id==2;assert !activate && !close}
 }
 remove_project_search_tab(2,&workspace,&viewhost) or {panic(err)}
}
