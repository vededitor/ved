// SPDX-License-Identifier: GPL-3.0-or-later
module taskinventory

import sync.arc

pub fn (kind &TaskSourceKind) to_id_base() string {
	return match kind.kind {
		.user_input { 'oneshot'.to_owned() }
		.abs_path { '${kind.id_base}_${kind.abs_path}' }
		.worktree { '${kind.id_base}_${kind.worktree_id}_${kind.directory.get().value}' }
		.language { 'language_${kind.language_name}' }
		.lsp { 'lsp_${kind.language_name}_${kind.server}' }
	}
}
pub fn (contexts &'a TaskContexts) active_context['a]() ?&'a TaskContext {
	if contexts.active_item.len > 0 { return &contexts.active_item[0].context }
	if contexts.active_worktree.len > 0 { return &contexts.active_worktree[0].context }
	return none
}
pub fn (contexts &'a TaskContexts) task_context_for_worktree_id['a](id u64) ?&'a TaskContext {
	for i in 0 .. contexts.active_worktree.len { if contexts.active_worktree[i].worktree == id { return &contexts.active_worktree[i].context } }
	for i in 0 .. contexts.other_worktrees.len { if contexts.other_worktrees[i].worktree == id { return &contexts.other_worktrees[i].context } }
	return none
}
/// Worktree tasks are only resolved with contexts of their own worktree, so that an active item
/// from an unrelated (e.g. invisible or single-file) worktree does not affect their variables.
pub fn (contexts &'a TaskContexts) contexts_for_source['a](kind &TaskSourceKind) []&'a TaskContext {
	mut values := []&TaskContext{}
	if contexts.active_item.len > 0 {
		item := &contexts.active_item[0]
		if kind.kind != .worktree || item.worktree == ?u64(kind.worktree_id) { values << &item.context }
	}
	if kind.kind == .worktree {
		if context := contexts.task_context_for_worktree_id(kind.worktree_id) { values << context }
	} else if contexts.active_worktree.len > 0 { values << &contexts.active_worktree[0].context }
	return values
}
/// Returns the first context, in the task picker's order of preference, in which the task resolves.
pub fn (contexts &'a TaskContexts) context_for_task['a](kind &TaskSourceKind, template &TaskTemplate, host &Host) ?&'a TaskContext {
	id := kind.to_id_base()
	for context in contexts.contexts_for_source(kind) { if _ := host.resolve_template(template, &id, context) { return context } }
	return none
}
pub fn (contexts &TaskContexts) resolve_task(kind &TaskSourceKind, template &TaskTemplate, host &Host) ?ResolvedTask {
	id := kind.to_id_base()
	for context in contexts.contexts_for_source(kind) { if value := host.resolve_template(template, &id, context) { return value } }
	return host.resolve_template(template, &id, &TaskContext{})
}
/// Re-resolves a previously resolved task against the current contexts, so that
/// any context-dependent variables (e.g. the active file or selection) reflect the
/// editor's current state rather than the state from when the task was first run.
/// If none of the contexts resolve, the original `resolved_task` is returned unchanged.
pub fn (contexts &TaskContexts) reresolve_task(kind &TaskSourceKind, task &ResolvedTask, host &Host) ResolvedTask {
	return contexts.resolve_task(kind, &task.original, host) or { task.clone() }
}
pub fn (contexts &'a TaskContexts) location['a]() ?&'a Location {
	if contexts.active_item.len > 0 && contexts.active_item[0].locations.len > 0 { return &contexts.active_item[0].locations[0] }
	return none
}
pub fn (contexts &TaskContexts) file(host &Host) ?arc.Arc[Resource] {
	if location := contexts.location() { return host.file(&location.buffer) }
	return none
}
pub fn (contexts &TaskContexts) worktree() ?u64 {
	if contexts.active_item.len > 0 { if id := contexts.active_item[0].worktree { return id } }
	if contexts.active_worktree.len > 0 { return contexts.active_worktree[0].worktree }
	return none
}

/// A context provided that tries to provide values for all non-custom [`VariableName`] variants for a currently opened file.
pub fn new_basic_context_provider(worktree_store arc.Arc[Resource], git_store arc.Arc[Resource]) BasicContextProvider {
	return BasicContextProvider{ worktree_store: worktree_store, git_store: git_store }
}
pub fn (provider &BasicContextProvider) build_context(location &Location, host &Host) map[string]string {
	snapshot := host.context_snapshot(provider, location)
	mut variables := { 'row': (snapshot.row + 1).str(), 'column': (snapshot.column + 1).str() }
	if snapshot.symbols.len > 0 {
		symbol := &snapshot.symbols[snapshot.symbols.len - 1]
		range := if symbol.name_ranges.len > 0 { symbol.name_ranges[symbol.name_ranges.len - 1] } else { SymbolRange{ end: symbol.text.len } }
		variables['symbol'] = symbol.text[range.start..range.end]
	}
	if snapshot.selected_text.trim_space().len > 0 { variables['selected_text'] = snapshot.selected_text.clone() }
	if snapshot.worktree_roots.len > 0 {
		variables['worktree_root'] = snapshot.worktree_roots[0].clone()
		if snapshot.local_files.len > 0 {
			file := &snapshot.local_files[0]
			variables['relative_file'] = file.relative.clone()
			if parent := file.relative_parent { variables['relative_dir'] = if parent == '' { '.'.to_owned() } else { parent.clone() } }
		}
	}
	if path := snapshot.main_git_worktree { variables['main_git_worktree'] = path.clone() }
	if snapshot.local_files.len > 0 {
		file := &snapshot.local_files[0]
		if name := file.filename { variables['filename'] = name.clone() }
		if stem := file.stem { variables['stem'] = stem.clone() }
		if parent := file.dirname { variables['dirname'] = parent.clone() }
		variables['file'] = file.absolute.clone()
	}
	if language := snapshot.language { variables['language'] = language.clone() }
	return variables
}
pub fn new_context_provider_with_tasks(templates []TaskTemplate) ContextProviderWithTasks { return ContextProviderWithTasks{ templates: templates } }
pub fn (provider &ContextProviderWithTasks) associated_tasks() []TaskTemplate { return provider.templates.clone() }
