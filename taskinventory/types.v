// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/project/src/task_inventory.rs
//! Project-wide storage of the tasks available, capable of updating itself from the sources set.
/// Inventory tracks available tasks for a given project.
module taskinventory

import sync.arc

pub const git_command_task_tag = 'git-command'
pub interface NativeResource { mut: drop() }
pub struct Resource implements Drop { pub: id u64; mut: native []NativeResource }
pub fn resource(id u64, native NativeResource) arc.Arc[Resource] { return arc.new(Resource{ id: id, native: [native] }) }
@[markused]
fn (mut r Resource) drop() { for r.native.len > 0 { drop_owned(r.native.pop()) }; unsafe { r.native.free() } }

pub struct TaskTemplate implements IClone {
pub:
	label string
	tags []string
	hooks []string
	native []arc.Arc[Resource]
}
pub struct ResolvedTask implements IClone {
pub:
	id string
	resolved_label string
	display_label string
	original TaskTemplate
	substituted_variables []string
	native []arc.Arc[Resource]
}
pub struct DebugScenario implements IClone { pub: label string; native []arc.Arc[Resource] }
pub struct TaskContext implements IClone { pub: variables map[string]string; native []arc.Arc[Resource] }
pub struct Location implements IClone { pub: buffer arc.Arc[Resource] @[required]; start u64; end u64; native []arc.Arc[Resource] }
pub struct DebugScenarioContext implements IClone {
pub:
	task_context arc.Arc[TaskContext] @[required]
	worktree_id ?u64
	active_buffer []arc.Weak[Resource]
}
pub struct ScheduledScenario implements IClone { pub: scenario DebugScenario; context DebugScenarioContext }
/// bash-like commands spawned by users, not associated with any path
/// Tasks from the worktree's .zed/task.json
/// ~/.config/zed/task.json - like global files with task definitions, applicable to any path
/// Languages-specific tasks coming from extensions.
/// Language-specific tasks coming from LSP servers.
/// A collection of task contexts, derived from the current state of the workspace.
/// Only contains worktrees that are visible and with their root being a directory.
pub enum SourceKind { user_input worktree abs_path language lsp }
pub struct TaskSourceKind implements IClone {
pub:
	kind SourceKind
	worktree_id u64
	directory arc.Arc[RelPath] = relative_path('')
	id_base string
	abs_path string
	path_native []u8
	language_name string
	server u64
}
pub struct Sourced[T] implements IClone { pub: kind TaskSourceKind; value T }
pub struct ScoredTask implements IClone { pub: kind TaskSourceKind; task ResolvedTask; score u32 }
pub struct ResolvedLists { pub: used []Sourced[ResolvedTask]; current []Sourced[ResolvedTask] }
pub struct ScenarioLists { pub: history []ScheduledScenario; current []Sourced[DebugScenario] }
pub struct ActiveItem implements IClone { pub: worktree ?u64; locations []Location; context TaskContext }
pub struct WorktreeContext implements IClone { pub: worktree u64; context TaskContext }
/// A context, related to the currently opened item.
/// Item can be opened from an invisible worktree, or any other, not necessarily active worktree.
/// A worktree that corresponds to the active item, or the only worktree in the workspace.
/// If there are multiple worktrees in the workspace, all non-active ones are included here.
pub struct TaskContexts implements IClone {
pub:
	active_item []ActiveItem
	active_worktree []WorktreeContext
	other_worktrees []WorktreeContext
	lsp_task_sources map[string][]u64
	latest_selection ?u64
}
pub enum ContentsKind { tasks scenarios }
pub struct SettingsEntry[T] implements IClone { pub: worktree ?u64; directory string; path_native []u8; relative arc.Arc[RelPath] = relative_path(''); contents []T }
// Helper trait for better error messages in [InventoryFor]
/// Kind of a source the tasks are fetched from, used to display more source information in the UI.
pub struct InventoryFor[T] {
pub mut:
	kind ContentsKind
	entries []SettingsEntry[T]
}
pub struct Inventory {
pub mut:
	last_scheduled_tasks []Sourced[ResolvedTask]
	last_scheduled_task_id ?string
	last_scheduled_scenarios []ScheduledScenario
	templates_from_settings InventoryFor[TaskTemplate]
	scenarios_from_settings InventoryFor[DebugScenario] = InventoryFor[DebugScenario]{ kind: .scenarios }
}
pub struct SettingsLocation implements IClone { pub: worktree ?u64; path string; path_native []u8 }
pub struct InvalidSettingsError {
pub:
	kind ContentsKind
	path string
	detail string
}
pub fn (e InvalidSettingsError) msg() string { return e.detail }
pub fn (e InvalidSettingsError) code() int { return 0 }

pub struct BufferInfo implements IClone {
pub:
	worktree ?u64
	language_name ?string
	language []arc.Arc[Resource]
	debuggers []string
	language_debuggers []string
}
pub struct SymbolRange implements Copy { pub: start int; end int }
pub struct Symbol implements IClone { pub: text string; name_ranges []SymbolRange }
pub struct LocalFile implements IClone {
pub:
	relative string
	relative_parent ?string
	absolute string
	filename ?string
	stem ?string
	dirname ?string
}
pub struct ContextSnapshot implements IClone {
pub:
	row u32
	column u32
	symbols []Symbol
	selected_text string
	local_files []LocalFile
	worktree_roots []string
	main_git_worktree ?string
	language ?string
}
/// Applied as a base for every custom [`ContextProvider`] unless explicitly oped out.
pub struct BasicContextProvider { pub: worktree_store arc.Arc[Resource] @[required]; git_store arc.Arc[Resource] @[required] }
/// A ContextProvider that doesn't provide any task variables on it's own, though it has some associated tasks.
pub struct ContextProviderWithTasks implements IClone { pub: templates []TaskTemplate }

// All missing imported operations are required; they do not silently resolve
// a template, parse settings, or run a native debugger with fabricated values.
pub interface Host {
	new_inventory(value Inventory) arc.Arc[Resource]
	language_name(language &arc.Arc[Resource]) string
	start_associated_tasks(buffer &[]arc.Arc[Resource], language &arc.Arc[Resource]) []arc.Arc[Resource]
	await_associated_tasks(task &arc.Arc[Resource]) []TaskTemplate
	resolve_template(template &TaskTemplate, id_base &string, context &TaskContext) ?ResolvedTask
	unknown_variables(template &TaskTemplate) []string
	templates_equal(left &TaskTemplate, right &TaskTemplate) bool
	parse_json_array(raw &string) ![]string
	decode_template(raw &string) !TaskTemplate
	decode_scenario(raw &string) !DebugScenario
	log_error(message string)
	buffer_info(buffer &arc.Arc[Resource]) BufferInfo
	file(buffer &arc.Arc[Resource]) ?arc.Arc[Resource]
	tasks_enabled(buffer &[]arc.Arc[Resource], language &arc.Arc[Resource]) bool
	associated_tasks(buffer &[]arc.Arc[Resource], language &arc.Arc[Resource]) []TaskTemplate
	dap_locators() []arc.Arc[Resource]
	create_scenario(locator &arc.Arc[Resource], template &TaskTemplate, label &string, adapter &string) ?DebugScenario
	context_snapshot(provider &BasicContextProvider, location &Location) ContextSnapshot
	numeric_label_compare(left &string, right &string) int
	source_kind_compare(left &TaskSourceKind, right &TaskSourceKind) int
	debug_tasks(tasks &[]Sourced[ResolvedTask]) string
	debug_scenarios(scenarios &[]ScheduledScenario) string
	debug_templates(settings &InventoryFor[TaskTemplate]) string
	debug_scenario_settings(settings &InventoryFor[DebugScenario]) string
}

fn resource_at(values &'a []arc.Arc[Resource]) &'a arc.Arc[Resource] { return unsafe { &values[0] } }
fn context_at(values &'a []WorktreeContext, index int) &'a TaskContext { return unsafe { &values[index].context } }

pub struct RelPath { pub: value string }
pub fn relative_path(value string) arc.Arc[RelPath] { return arc.new(RelPath{value:value}) }
