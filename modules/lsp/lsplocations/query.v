// SPDX-License-Identifier: GPL-3.0-or-later
module lsplocations

import sync.arc

pub fn (kind PickerKind) run_query(editor u64, project u64, mut host Host) []arc.Arc[NativeEntity] {
	return match kind {
		.references { host.begin_references(editor, project) }
		.definition { host.begin_definition(editor, .symbol) }
		.declaration { host.begin_definition(editor, .declaration) }
		.implementation { host.begin_definition(editor, .implementation) }
		.type_definition { host.begin_definition(editor, .typ) }
	}
}
pub enum QueryProgress { pending stopped ready }
pub struct PickerQuery {
	kind PickerKind
	editor arc.Weak[NativeEntity]
	workspace arc.Weak[NativeEntity]
	project arc.Arc[NativeEntity]
mut:
	started bool
	progress QueryProgress
	operation []arc.Arc[NativeEntity]
	locations []Location
}
pub fn run_picker_query(kind PickerKind, editor arc.Weak[NativeEntity], workspace arc.Weak[NativeEntity], project arc.Arc[NativeEntity]) PickerQuery {
	return PickerQuery{kind: kind, editor: editor, workspace: workspace, project: project}
}
fn clone_locations(value &QueryPoll) []Location { return value.locations.clone() }
fn report_query_error(kind PickerKind, message &string, workspace &arc.Weak[NativeEntity], mut host Host) {
	name := match kind { .references { 'References' } .definition { 'Definition' } .declaration { 'Declaration' } .implementation { 'Implementation' } .type_definition { 'TypeDefinition' } }
	text := 'LSP ${name} query failed: ${*message}'
	host.log_error(&text)
	if mut owner := workspace.upgrade() {
		defer { owner.drop() }
		host.show_error(owner.get().id, message)
	} else { unavailable_workspace(mut host) }
}

pub struct PickerMatches {
mut:
	query PickerQuery
	progress QueryProgress
	matches []LocationMatch
}
pub fn run_picker_matches(kind PickerKind, editor arc.Weak[NativeEntity], workspace arc.Weak[NativeEntity], project arc.Arc[NativeEntity]) PickerMatches {
	return PickerMatches{query: run_picker_query(kind, editor, workspace, project)}
}
pub fn (mut task PickerMatches) poll(mut host Host) QueryProgress {
	if task.progress != .pending { return task.progress }
	progress := task.query.poll(mut host)
	if progress == .pending { return .pending }
	if progress == .stopped { task.progress = .stopped; return .stopped }
	if mut editor := task.query.editor.upgrade() {
		defer { editor.drop() }
		task.matches = build_location_matches(&task.query.locations, mut host)
		task.progress = .ready
	} else { task.progress = .stopped }
	task.query.locations.clear()
	return task.progress
}
pub fn show_no_results_toast(workspace &arc.Weak[NativeEntity], kind PickerKind, mut host Host) {
	if mut owner := workspace.upgrade() {
		defer { owner.drop() }
		message := kind.empty_message()
		identity := 'NoLspResults'
		host.show_toast(owner.get().id, &message, &identity, true)
	} else { unavailable_workspace(mut host) }
}

pub struct OpenTask {
	invoked_kind PickerKind
	project arc.Arc[NativeEntity]
	editor arc.Weak[NativeEntity]
	workspace arc.Weak[NativeEntity]
	fallback bool
mut:
	kind PickerKind
	query PickerMatches
	opening []arc.Arc[NativeEntity]
	done bool
}
pub fn open(kind PickerKind, editor arc.Arc[NativeEntity], workspace &arc.Arc[NativeEntity], mut host Host) {
	project := host.project(workspace.get().id)
	fallback := host.definition_fallback_references()
	weak_editor := editor.downgrade()
	weak_workspace := workspace.downgrade()
	query := run_picker_matches(kind, weak_editor.clone(), weak_workspace.clone(), project.clone())
	host.spawn_open(OpenTask{invoked_kind: kind, kind: kind, project: project, editor: weak_editor, workspace: weak_workspace, fallback: fallback, query: query})
}
pub fn (mut task OpenTask) poll(mut host Host) bool {
	if task.done { return true }
	if task.opening.len > 0 {
		result := host.poll_open(task.opening[0].get().id)
		if result.status == .pending { drop_owned(result); return false }
		if result.status == .failed { host.log_error(&result.error_message) }
		drop_owned(result)
		task.opening.clear()
		task.done = true
		return true
	}
	progress := task.query.poll(mut host)
	if progress == .pending { return false }
	if progress == .stopped { task.done = true; return true }
	if task.query.matches.len == 0 && task.kind == .definition && task.fallback {
		task.kind = .references
		task.query = run_picker_matches(.references, task.editor.clone(), task.workspace.clone(), task.project.clone())
		return task.poll(mut host)
	}
	if task.query.matches.len == 0 {
		show_no_results_toast(&task.workspace, task.invoked_kind, mut host)
		task.done = true
		return true
	}
	if task.query.matches.len == 1 {
		if mut editor := task.editor.upgrade() {
			defer { editor.drop() }
			location := location_from_match(&task.query.matches[0])
			task.opening << host.open_location(editor.get().id, location, false)
			task.query.matches.clear()
			return task.poll(mut host)
		}
		task.done = true
		return true
	}
	if mut workspace := task.workspace.upgrade() {
		defer { workspace.drop() }
		host.toggle_modal(workspace.get().id, task.kind, task.query.matches.clone(), task.project.clone(), task.editor.clone(), []NavigationEntry{})
	} else { unavailable_workspace(mut host) }
	task.query.matches.clear()
	task.done = true
	return true
}
fn unavailable_workspace(mut host Host) { role := 'workspace'; host.log_unavailable(&role) }
pub fn (mut query PickerQuery) poll(mut host Host) QueryProgress {
	if query.progress != .pending { return query.progress }
	if !query.started {
		mut editor := query.editor.upgrade() or { query.progress = .stopped; return .stopped }
		defer { editor.drop() }
		query.operation = query.kind.run_query(editor.get().id, query.project.get().id, mut host)
		query.started = true
		assert query.operation.len <= 1
		if query.operation.len == 0 { query.progress = .stopped; return .stopped }
	}
	response := host.poll_locations(query.operation[0].get().id)
	match response.status {
		.pending { drop_owned(response); return .pending }
		.failed {
			report_query_error(query.kind, &response.error_message, &query.workspace, mut host)
			query.progress = .stopped
		}
		.ready { query.locations = clone_locations(&response); query.progress = .ready }
	}
	drop_owned(response)
	query.operation.clear()
	return query.progress
}

fn location_from_match(item &LocationMatch) Location { return Location{buffer: item.buffer.clone(), range: item.anchor_range} }
