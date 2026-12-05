// SPDX-License-Identifier: GPL-3.0-or-later
module taskinventory

import sync.arc

pub fn new_inventory(host &Host) arc.Arc[Resource] { return host.new_inventory(Inventory{}) }
pub fn (inventory &Inventory) fmt(host &Host) string {
	return 'Inventory { last_scheduled_tasks: ${host.debug_tasks(&inventory.last_scheduled_tasks)}, last_scheduled_task_id: ${inventory.last_scheduled_task_id}, last_scheduled_scenarios: ${host.debug_scenarios(&inventory.last_scheduled_scenarios)}, templates_from_settings: ${host.debug_templates(&inventory.templates_from_settings)}, scenarios_from_settings: ${host.debug_scenario_settings(&inventory.scenarios_from_settings)} }'
}
pub fn (mut inventory Inventory) scenario_scheduled(scenario DebugScenario, context arc.Arc[TaskContext], worktree ?u64, active_buffer []arc.Weak[Resource]) {
	for i := inventory.last_scheduled_scenarios.len - 1; i >= 0; i-- { if inventory.last_scheduled_scenarios[i].scenario.label == scenario.label { inventory.last_scheduled_scenarios.delete(i) } }
	scheduled := ScheduledScenario{ scenario: scenario, context: DebugScenarioContext{ task_context: context, worktree_id: worktree, active_buffer: active_buffer } }
	inventory.last_scheduled_scenarios.prepend(scheduled)
	if inventory.last_scheduled_scenarios.len > 5000 { inventory.last_scheduled_scenarios.delete(0) }
}
pub fn (inventory &'a Inventory) last_scheduled_scenario['a]() ?&'a ScheduledScenario {
	if inventory.last_scheduled_scenarios.len == 0 { return none }
	return &inventory.last_scheduled_scenarios[0]
}
/// Registers task "usage" as being scheduled – to be used for LRU sorting when listing all tasks.
pub fn (mut inventory Inventory) task_scheduled(kind TaskSourceKind, task ResolvedTask) {
	inventory.last_scheduled_task_id = task.id.clone()
	inventory.last_scheduled_tasks << Sourced[ResolvedTask]{ kind: kind, value: task }
	if inventory.last_scheduled_tasks.len > 5000 { inventory.last_scheduled_tasks.delete(0) }
}
/// Returns the last scheduled task by task_id if provided.
/// Otherwise, returns the last scheduled task.
pub fn (inventory &Inventory) last_scheduled_task(id ?string) ?Sourced[ResolvedTask] {
	if requested := id {
		for task in inventory.last_scheduled_tasks { if task.value.id == requested { return task.clone() } }
	} else if inventory.last_scheduled_tasks.len > 0 {
		task := &inventory.last_scheduled_tasks[inventory.last_scheduled_tasks.len - 1]
		if inventory.last_scheduled_task_id == ?string(task.value.id) { return task.clone() }
	}
	return none
}
/// Deletes a resolved task from history, using its id.
/// A similar may still resurface in `used_and_current_resolved_tasks` when its [`TaskTemplate`] is resolved again.
pub fn (mut inventory Inventory) delete_previously_used(id &string) {
	deleted_target := if previous := inventory.last_scheduled_task(none) { previous.value.id == *id } else { false }
	for i := inventory.last_scheduled_tasks.len - 1; i >= 0; i-- { if inventory.last_scheduled_tasks[i].value.id == *id { inventory.last_scheduled_tasks.delete(i) } }
	if deleted_target {
		inventory.last_scheduled_task_id = if inventory.last_scheduled_tasks.len > 0 { ?string(inventory.last_scheduled_tasks[inventory.last_scheduled_tasks.len - 1].value.id.clone()) } else { none }
	}
}
/// Returns global task templates with the provided tag.
pub fn (inventory &Inventory) global_templates_with_tag(tag &string) []Sourced[TaskTemplate] {
	mut result := []Sourced[TaskTemplate]{}
	for task in inventory.global_templates_from_settings() { if *tag in task.value.tags { result << task.clone() } }
	return result
}
/// Resolves global task templates with the provided tag against the provided task context.
pub fn (inventory &Inventory) resolve_global_tasks_with_tag(tag &string, context &TaskContext, host &Host) []Sourced[ResolvedTask] {
	mut result := []Sourced[ResolvedTask]{}
	for task in inventory.global_templates_with_tag(tag) {
		id := task.kind.to_id_base()
		if value := host.resolve_template(&task.value, &id, context) { result << Sourced[ResolvedTask]{ kind: task.kind.clone(), value: value } }
	}
	return result
}
/// Returns all task templates (worktree and global) that have at least one
/// hook in the provided set.
pub fn (inventory &Inventory) templates_with_hooks(hooks &[]string, worktree u64) []Sourced[TaskTemplate] {
	mut tasks := inventory.worktree_templates_from_settings(worktree)
	tasks << inventory.global_templates_from_settings()
	mut result := []Sourced[TaskTemplate]{}
	for task in tasks { for hook in task.value.hooks { if hook in *hooks { result << task.clone(); break } } }
	return result
}

pub fn task_source_kind_preference(kind &TaskSourceKind) u32 {
	return match kind.kind { .lsp { 0 } .language { 1 } .user_input { 2 } .worktree { 3 } .abs_path { 4 } }
}
pub fn task_variables_preference(task &ResolvedTask) int {
	return -(task.substituted_variables.len + if 'symbol' in task.substituted_variables { 1 } else { 0 })
}
// First, display recently used templates above all.
// Then, ensure more specific sources are displayed first.
// After that, display first more specific tasks, using more template variables.
// Bonus points for tasks with symbol variables.
// Finally, sort by the resolved label, but a bit more specifically, to avoid mixing letters and digits.
pub fn task_lru_comparator(left &ScoredTask, right &ScoredTask, host &Host) int {
	if left.score != right.score { return if left.score < right.score { -1 } else { 1 } }
	a := task_source_kind_preference(&left.kind)
	b := task_source_kind_preference(&right.kind)
	if a != b { return if a < b { -1 } else { 1 } }
	x := task_variables_preference(&left.task)
	y := task_variables_preference(&right.task)
	if x != y { return if x < y { -1 } else { 1 } }
	numeric := host.numeric_label_compare(&left.task.resolved_label, &right.task.resolved_label)
	if numeric != 0 { return numeric }
	if left.task.resolved_label != right.task.resolved_label { return if left.task.resolved_label < right.task.resolved_label { -1 } else { 1 } }
	return source_kind_compare(&left.kind, &right.kind)
}
fn sort_scored(mut tasks []ScoredTask, host &Host) {
 tasks.sort_with_compare(fn [host] (left &ScoredTask, right &ScoredTask) int { return task_lru_comparator(left, right, host) })
}

fn insert_seen(mut seen map[string]map[string]bool, task &ResolvedTask) bool {
	mut ids := if found := seen[task.resolved_label] { found.clone() } else { map[string]bool{} }
	if task.id in ids { return false }
	ids[task.id] = true
	seen[task.resolved_label] = ids
	return true
}

pub struct ListTasksWork {
pub:
	worktree []Sourced[TaskTemplate]
	global []Sourced[TaskTemplate]
	language_kinds []TaskSourceKind
	associated []arc.Arc[Resource]
}
pub fn (work ListTasksWork) run(host &Host) []Sourced[TaskTemplate] {
	mut result := work.worktree.clone()
	if work.associated.len > 0 && work.language_kinds.len > 0 {
		for template in host.await_associated_tasks(resource_at(&work.associated)) { result << Sourced[TaskTemplate]{ kind: work.language_kinds[0].clone(), value: template.clone() } }
	}
	result << work.global
	return result
}
/// Pulls its task sources relevant to the worktree and the language given,
/// returns all task templates with their source kinds, worktree tasks first, language tasks second
/// and global tasks last. No specific order inside source kinds groups.
pub fn (inventory &Inventory) list_tasks(buffer &[]arc.Arc[Resource], language &[]arc.Arc[Resource], worktree ?u64, host &Host) ListTasksWork {
	global := inventory.global_templates_from_settings()
	local := if id := worktree { inventory.worktree_templates_from_settings(id) } else { []Sourced[TaskTemplate]{} }
	mut kinds := []TaskSourceKind{}
	mut associated := []arc.Arc[Resource]{}
	if language.len > 0 {
		kinds << TaskSourceKind{ kind: .language, language_name: host.language_name(resource_at(language)) }
		if host.tasks_enabled(buffer, resource_at(language)) { associated = host.start_associated_tasks(buffer, resource_at(language)) }
	}
	return ListTasksWork{ worktree: local, global: global, language_kinds: kinds, associated: associated }
}
pub struct LabelWork { pub: tasks ListTasksWork; label string }
pub fn (work LabelWork) run(host &Host) ?TaskTemplate {
	for task in work.tasks.run(host) { if task.value.label == work.label { return task.value.clone() } }
	return none
}
pub fn (inventory &Inventory) task_template_by_label(buffer []arc.Arc[Resource], worktree ?u64, label &string, host &Host) LabelWork {
	info := if buffer.len > 0 { host.buffer_info(resource_at(&buffer)) } else { BufferInfo{} }
	id := worktree or { info.worktree or { return LabelWork{ tasks: inventory.list_tasks(&buffer, &info.language, none, host), label: label.clone() } } }
	return LabelWork{ tasks: inventory.list_tasks(&buffer, &info.language, id, host), label: label.clone() }
}

pub struct ResolveTasksWork {
pub:
	previous []Sourced[ResolvedTask]
	seen map[string]map[string]bool
	not_used_score u32
	tasks ListTasksWork
	contexts arc.Arc[TaskContexts] @[required]
}
pub fn (work ResolveTasksWork) run(host &Host) ResolvedLists {
	mut seen := work.seen
	mut scored := []ScoredTask{}
	for item in work.tasks.run(host) {
		if task := work.contexts.get().resolve_task(&item.kind, &item.value, host) {
			if insert_seen(mut seen, &task) { scored << ScoredTask{ kind: item.kind.clone(), task: task, score: work.not_used_score } }
		}
	}
	sort_scored(mut scored, host)
	mut current := []Sourced[ResolvedTask]{}
	for item in scored { current << Sourced[ResolvedTask]{ kind: item.kind.clone(), value: item.task.clone() } }
	return ResolvedLists{ used: work.previous, current: current }
}
/// Pulls its task sources relevant to the worktree and the language given and resolves them with the [`TaskContexts`] given.
/// Joins the new resolutions with the resolved tasks that were used (spawned) before,
/// orders them so that the most recently used come first, all equally used ones are ordered so that the most specific tasks come first.
/// Deduplicates the tasks by their labels and context and splits the ordered list into two: used tasks and the rest, newly resolved tasks.
// Allow distinct re-resolved tasks that share a label but differ by context.
// Allow new tasks with the same label, if their context is different
pub fn (inventory &Inventory) used_and_current_resolved_tasks(contexts arc.Arc[TaskContexts], host &Host) ResolveTasksWork {
	mut buffer := []arc.Arc[Resource]{}
	if location := contexts.get().location() { buffer << location.buffer.clone() }
	info := if buffer.len > 0 { host.buffer_info(resource_at(&buffer)) } else { BufferInfo{} }
	mut zed := map[u64]bool{}
	for entry in inventory.templates_from_settings.entries { if id := entry.worktree { if basename(&entry.directory) == '.zed' { zed[id] = true } } }
	mut seen := map[string]map[string]bool{}
	mut score := u32(0)
	mut scored := []ScoredTask{}
	for i := inventory.last_scheduled_tasks.len - 1; i >= 0; i-- {
		old := &inventory.last_scheduled_tasks[i]
		if old.kind.kind == .language && info.language_name != ?string(old.kind.language_name) { continue }
		if old.kind.kind == .worktree && old.kind.worktree_id in zed && basename(&old.kind.directory.get().value) == '.vscode' { continue }
		resolved := contexts.get().reresolve_task(&old.kind, &old.value, host)
		task := if resolved.resolved_label == old.value.resolved_label { resolved } else { old.value.clone() }
		if insert_seen(mut seen, &task) { scored << ScoredTask{ kind: old.kind.clone(), task: task, score: score }; score++ }
	}
	sort_scored(mut scored, host)
	mut previous := []Sourced[ResolvedTask]{}
	for item in scored { previous << Sourced[ResolvedTask]{ kind: item.kind.clone(), value: item.task.clone() } }
	tasks := inventory.list_tasks(&buffer, &info.language, contexts.get().worktree(), host)
	return ResolveTasksWork{ previous: previous, seen: seen, not_used_score: score, tasks: tasks, contexts: contexts }
}

pub struct DebugScenariosWork {
pub:
	history []ScheduledScenario
	scenarios []Sourced[DebugScenario]
	tasks []Sourced[ResolvedTask]
	adapters []string
	locators []arc.Arc[Resource]
}
pub fn (work DebugScenariosWork) run(host &Host) ScenarioLists {
	mut scenarios := work.scenarios.clone()
	if work.adapters.len > 0 {
		for item in work.tasks {
			for locator in work.locators {
				if scenario := host.create_scenario(&locator, &item.value.original, &item.value.display_label, &work.adapters[0]) {
					scenarios << Sourced[DebugScenario]{ kind: item.kind.clone(), value: scenario }; break
				}
			}
		}
	}
	return ScenarioLists{ history: work.history, current: scenarios }
}
pub fn (inventory &Inventory) list_debug_scenarios(contexts &TaskContexts, lsp_tasks []Sourced[ResolvedTask], current []Sourced[ResolvedTask], add_language bool, host &Host) DebugScenariosWork {
	mut scenarios := []Sourced[DebugScenario]{}
	if contexts.active_worktree.len > 0 { scenarios << inventory.worktree_scenarios_from_settings(contexts.active_worktree[0].worktree) }
	else if contexts.other_worktrees.len > 0 { scenarios << inventory.worktree_scenarios_from_settings(contexts.other_worktrees[0].worktree) }
	scenarios << inventory.global_debug_scenarios_from_settings()
	mut adapters := []string{}
	mut locators := []arc.Arc[Resource]{}
	if location := contexts.location() {
		info := host.buffer_info(&location.buffer)
		if info.debuggers.len > 0 { adapters << info.debuggers[0].clone() }
		else if info.language_debuggers.len > 0 { adapters << info.language_debuggers[0].clone() }
		if adapters.len > 0 { locators = host.dap_locators() }
	}
	mut tasks := lsp_tasks.clone()
	for task in current { if add_language || task.kind.kind != .language { tasks << task.clone() } }
	return DebugScenariosWork{ history: inventory.last_scheduled_scenarios.clone(), scenarios: scenarios, tasks: tasks, adapters: adapters, locators: locators }
}

fn compare_string(a &string, b &string) int { return if *a < *b { -1 } else if *a > *b { 1 } else { 0 } }
pub fn source_kind_compare(a &TaskSourceKind, b &TaskSourceKind) int {
 if a.kind != b.kind { return if int(a.kind) < int(b.kind) { -1 } else { 1 } }
 match a.kind {
  .user_input { return 0 }
  .worktree { if a.worktree_id != b.worktree_id { return if a.worktree_id < b.worktree_id { -1 } else { 1 } }; value := compare_string(&a.directory.get().value, &b.directory.get().value); return if value != 0 { value } else { compare_string(&a.id_base, &b.id_base) } }
  .abs_path { value := compare_string(&a.id_base, &b.id_base); if value != 0 { return value }; limit := if a.path_native.len < b.path_native.len { a.path_native.len } else { b.path_native.len }; for i in 0 .. limit { if a.path_native[i] != b.path_native[i] { return if a.path_native[i] < b.path_native[i] { -1 } else { 1 } } }; if a.path_native.len != b.path_native.len { return if a.path_native.len < b.path_native.len { -1 } else { 1 } }; return compare_string(&a.abs_path, &b.abs_path) }
  .language { return compare_string(&a.language_name, &b.language_name) }
  .lsp { value := compare_string(&a.language_name, &b.language_name); if value != 0 { return value }; return if a.server < b.server { -1 } else if a.server > b.server { 1 } else { 0 } }
 }
}
