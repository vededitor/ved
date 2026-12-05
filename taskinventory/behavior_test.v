// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module taskinventory
import sync.arc
import json2
struct TestHost {}
fn (host &TestHost) new_inventory(value Inventory) arc.Arc[Resource] { panic('unused new_inventory') }
fn (host &TestHost) language_name(language &arc.Arc[Resource]) string { panic('unused language_name') }
fn (host &TestHost) start_associated_tasks(buffer &[]arc.Arc[Resource], language &arc.Arc[Resource]) []arc.Arc[Resource] { panic('unused start_associated_tasks') }
fn (host &TestHost) await_associated_tasks(task &arc.Arc[Resource]) []TaskTemplate { panic('unused await_associated_tasks') }
fn (host &TestHost) resolve_template(template &TaskTemplate, id_base &string, context &TaskContext) ?ResolvedTask { value := context.variables['VALUE'] or { if template.label.contains('\$VALUE') { return none }; '' }; return ResolvedTask{ id: '${*id_base}_${value}', resolved_label: template.label.replace('\$VALUE', value), display_label: template.label.clone(), original: template.clone(), substituted_variables: if value.len > 0 { ['VALUE'] } else { []string{} } } }
fn (host &TestHost) unknown_variables(template &TaskTemplate) []string { return if template.label == 'unknown' { ['MISSING'] } else { []string{} } }
fn (host &TestHost) templates_equal(left &TaskTemplate, right &TaskTemplate) bool { return left.label == right.label && left.tags == right.tags && left.hooks == right.hooks }
fn (host &TestHost) parse_json_array(raw &string) ![]string { return json2.decode[[]string](*raw) }
fn (host &TestHost) decode_template(raw &string) !TaskTemplate { if *raw == 'bad' { return error('invalid template') }; return TaskTemplate{ label: raw.clone() } }
fn (host &TestHost) decode_scenario(raw &string) !DebugScenario { if *raw == 'bad' { return error('invalid scenario') }; return DebugScenario{ label: raw.clone() } }
fn (host &TestHost) log_error(message string) {  }
fn (host &TestHost) buffer_info(buffer &arc.Arc[Resource]) BufferInfo { panic('unused buffer_info') }
fn (host &TestHost) file(buffer &arc.Arc[Resource]) ?arc.Arc[Resource] { panic('unused file') }
fn (host &TestHost) tasks_enabled(buffer &[]arc.Arc[Resource], language &arc.Arc[Resource]) bool { panic('unused tasks_enabled') }
fn (host &TestHost) associated_tasks(buffer &[]arc.Arc[Resource], language &arc.Arc[Resource]) []TaskTemplate { panic('unused associated_tasks') }
fn (host &TestHost) dap_locators() []arc.Arc[Resource] { panic('unused dap_locators') }
fn (host &TestHost) create_scenario(locator &arc.Arc[Resource], template &TaskTemplate, label &string, adapter &string) ?DebugScenario { panic('unused create_scenario') }
fn (host &TestHost) context_snapshot(provider &BasicContextProvider, location &Location) ContextSnapshot { return ContextSnapshot{ row: 0, column: 2, selected_text: ' value ', symbols: [Symbol{ text: 'function name', name_ranges: [SymbolRange{ start: 9, end: 13 }] }], worktree_roots: ['/work'], local_files: [LocalFile{ relative: 'main.v', relative_parent: '', absolute: '/work/main.v', filename: 'main.v', stem: 'main', dirname: '/work' }], main_git_worktree: '/original', language: 'V' } }
fn (host &TestHost) numeric_label_compare(left &string, right &string) int { return 0 }
fn (host &TestHost) source_kind_compare(left &TaskSourceKind, right &TaskSourceKind) int { panic('unused source_kind_compare') }
fn (host &TestHost) debug_tasks(tasks &[]Sourced[ResolvedTask]) string { panic('unused debug_tasks') }
fn (host &TestHost) debug_scenarios(scenarios &[]ScheduledScenario) string { panic('unused debug_scenarios') }
fn (host &TestHost) debug_templates(settings &InventoryFor[TaskTemplate]) string { panic('unused debug_templates') }
fn (host &TestHost) debug_scenario_settings(settings &InventoryFor[DebugScenario]) string { panic('unused debug_scenario_settings') }

fn test_context_preference_and_worktree_scope() {
 host := Host(TestHost{})
 contexts := TaskContexts{ active_item: [ActiveItem{ worktree: 2, context: TaskContext{ variables: {'VALUE':'item'} } }], active_worktree: [WorktreeContext{ worktree: 1, context: TaskContext{ variables: {'VALUE':'tree'} } }] }
 template := TaskTemplate{ label: 'echo \$VALUE' }
 local := TaskSourceKind{ kind: .worktree, worktree_id: 1 }
 resolved := contexts.resolve_task(&local, &template, &host) or { panic('missing') }
 assert resolved.resolved_label == 'echo tree'
 user := TaskSourceKind{kind: .user_input}
 preferred := contexts.resolve_task(&user, &template, &host) or { panic('missing') }
 assert preferred.resolved_label == 'echo item'
}
fn test_reresolve_preserves_original_when_variables_missing() {
 host := Host(TestHost{})
 contexts := TaskContexts{}
 old := ResolvedTask{ id:'old', resolved_label:'stale', original:TaskTemplate{label:'echo \$VALUE'} }
 result := contexts.reresolve_task(&TaskSourceKind{}, &old, &host)
 assert result.id == 'old'
 assert result.resolved_label == 'stale'
}
fn test_zed_directory_overrides_vscode_and_clearing_restores_it() {
 mut settings := InventoryFor[TaskTemplate]{}
 settings.replace(&SettingsLocation{worktree:1,path:'.vscode'}, [TaskTemplate{label:'vscode'}])
 settings.replace(&SettingsLocation{worktree:1,path:'.zed'}, [TaskTemplate{label:'zed'}])
 assert settings.worktree_scenarios(1).map(it.value.label) == ['zed']
 settings.replace(&SettingsLocation{worktree:1,path:'.zed'}, []TaskTemplate{})
 assert settings.worktree_scenarios(1).map(it.value.label) == ['vscode']
}
fn test_validation_publishes_valid_templates_before_error() {
 host := Host(TestHost{})
 mut inventory := Inventory{}
 location := SettingsLocation{worktree:1,path:'.zed'}
 inventory.update_file_based_tasks(&location, '["good","bad","unknown"]', &host) or { assert err.msg().contains('unknown variables'); assert err.msg().contains('\$MISSING') }
 assert inventory.worktree_templates_from_settings(1).map(it.value.label) == ['good']
 inventory.update_file_based_tasks(&location, 'bad json', &host) or { assert err.msg().contains('JSON array') }
 assert inventory.worktree_templates_from_settings(1).len == 1
}
fn test_history_dedup_uses_label_and_context_ids() {
 host := Host(TestHost{})
 mut inventory := Inventory{}
 for id in ['old','new','new'] { inventory.task_scheduled(TaskSourceKind{}, ResolvedTask{id:id.clone(),resolved_label:'same',original:TaskTemplate{label:'echo \$VALUE'}}) }
 result := inventory.used_and_current_resolved_tasks(arc.new(TaskContexts{}), &host).run(&host)
 assert result.used.map(it.value.id) == ['new','old']
}
fn test_last_scheduled_target_and_deletion() {
 mut inventory := Inventory{}
 inventory.task_scheduled(TaskSourceKind{}, ResolvedTask{id:'a'})
 inventory.task_scheduled(TaskSourceKind{}, ResolvedTask{id:'b'})
 id := 'b'
 inventory.delete_previously_used(&id)
 assert inventory.last_scheduled_task(none) or { panic('missing') }.value.id == 'a'
}
fn test_unchanged_templates_retain_only_matching_source_history() {
 host := Host(TestHost{})
 mut inventory := Inventory{}
 inventory.task_scheduled(TaskSourceKind{kind:.worktree,worktree_id:1,directory:relative_path('.zed')},ResolvedTask{id:'a',original:TaskTemplate{label:'old'}})
 inventory.task_scheduled(TaskSourceKind{kind:.worktree,worktree_id:2,directory:relative_path('.zed')},ResolvedTask{id:'b',original:TaskTemplate{label:'old'}})
 inventory.update_file_based_tasks(&SettingsLocation{worktree:1,path:'.zed'}, '["new"]', &host) or { panic(err) }
 assert inventory.last_scheduled_tasks.map(it.value.id) == ['b']
}
fn test_comparator_source_specificity_and_symbol_bonus() {
 host := Host(TestHost{})
 ordinary := ScoredTask{kind:TaskSourceKind{kind:.language},task:ResolvedTask{substituted_variables:['file']}}
 symbol := ScoredTask{kind:TaskSourceKind{kind:.language},task:ResolvedTask{substituted_variables:['symbol']}}
 assert task_lru_comparator(&symbol,&ordinary,&host) < 0
 lsp := ScoredTask{kind:TaskSourceKind{kind:.lsp}}
 assert task_lru_comparator(&lsp,&symbol,&host) < 0
 assert task_source_kind_preference(&TaskSourceKind{kind:.abs_path}) == 4
}
fn test_scenarios_update_history_and_preserve_unrelated() {
 host := Host(TestHost{})
 mut inventory := Inventory{}
 location := SettingsLocation{path:'/debug.json'}
 inventory.update_file_based_scenarios(&location, '["old"]', &host) or { panic(err) }
 inventory.scenario_scheduled(DebugScenario{label:'old'},arc.new(TaskContext{}),none,[]arc.Weak[Resource]{})
 inventory.scenario_scheduled(DebugScenario{label:'other'},arc.new(TaskContext{}),none,[]arc.Weak[Resource]{})
 inventory.update_file_based_scenarios(&location, '["new"]', &host) or { panic(err) }
 assert inventory.last_scheduled_scenarios.map(it.scenario.label) == ['other']
}
struct TestResource implements Drop { counter arc.Atomic[int] }
fn (mut value TestResource) drop() { value.counter.add(1) }
fn test_basic_context_preserves_selection_and_symbol_range() {
 host := Host(TestHost{})
 count := arc.new_atomic(0)
 owner := resource(1,TestResource{counter:count.clone()})
 provider := new_basic_context_provider(owner.clone(),owner.clone())
 location := Location{buffer:owner.clone()}
 values := provider.build_context(&location,&host)
 assert values['row'] == '1'
 assert values['column'] == '3'
 assert values['symbol'] == 'name'
 assert values['selected_text'] == ' value '
 assert values['relative_dir'] == '.'
 assert values['main_git_worktree'] == '/original'
 assert values['language'] == 'V'
}
