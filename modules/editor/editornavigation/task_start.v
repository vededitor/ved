// SPDX-License-Identifier: GPL-3.0-or-later
// Async entry points retain their real native queries and explicit captures.
module editornavigation

import sync.arc

fn ready_task(host &arc.Arc[Backend]) NavigationTask {
	return NavigationTask{ kind: .ready, host: host.clone(), completed: true }
}

fn task_for(owner &arc.Arc[Editor], kind TaskKind) NavigationTask {
	return NavigationTask{ kind: kind, editor: [owner.downgrade()], host: owner.get().host.clone(), window_id: owner.get().window_id }
}

fn (snapshot &Snapshot) newest_anchor() !AnchorSelection {
	if snapshot.newest_index < 0 || snapshot.newest_index >= snapshot.anchor_selections.len {
		return error('newest anchor selection missing')
	}
	return snapshot.anchor_selections[snapshot.newest_index]
}

fn (snapshot &Snapshot) newest_offset() !OffsetSelection {
	if snapshot.newest_index < 0 || snapshot.newest_index >= snapshot.offset_selections.len {
		return error('newest offset selection missing')
	}
	return snapshot.offset_selections[snapshot.newest_index]
}

fn (snapshot &Snapshot) newest_point() !Selection {
	if snapshot.newest_index < 0 || snapshot.newest_index >= snapshot.point_selections.len {
		return error('newest point selection missing')
	}
	return snapshot.point_selections[snapshot.newest_index]
}

pub fn go_to_definition(owner &arc.Arc[Editor]) !NavigationTask {
	mut definition := go_to_definition_of_kind(owner, .symbol, false)!
	defer { definition.drop() }
	settings := owner.get().host.get().get_settings()!
	mut result := task_for(owner, .definition_fallback)
	defer { result.drop() }
	result.fallback = settings.definition_fallback
	result.children = [definition.clone()]
	return result.clone()
}

pub fn go_to_declaration(owner &arc.Arc[Editor]) !NavigationTask {
	return go_to_definition_of_kind(owner, .declaration, false)!
}

pub fn go_to_declaration_split(owner &arc.Arc[Editor]) !NavigationTask {
	return go_to_definition_of_kind(owner, .declaration, true)!
}

pub fn go_to_implementation(owner &arc.Arc[Editor]) !NavigationTask {
	return go_to_definition_of_kind(owner, .implementation, false)!
}

pub fn go_to_implementation_split(owner &arc.Arc[Editor]) !NavigationTask {
	return go_to_definition_of_kind(owner, .implementation, true)!
}

pub fn go_to_type_definition(owner &arc.Arc[Editor]) !NavigationTask {
	return go_to_definition_of_kind(owner, .type_definition, false)!
}

pub fn go_to_definition_split(owner &arc.Arc[Editor]) !NavigationTask {
	return go_to_definition_of_kind(owner, .symbol, true)!
}

pub fn go_to_type_definition_split(owner &arc.Arc[Editor]) !NavigationTask {
	return go_to_definition_of_kind(owner, .type_definition, true)!
}

pub fn go_to_definition_of_kind(owner &arc.Arc[Editor], kind DefinitionKind, split bool) !NavigationTask {
	mut snapshot := owner.get().snapshot()!
	defer { snapshot.drop() }
	if snapshot.provider.len == 0 { return ready_task(&owner.get().host) }
	head := snapshot.newest_offset()!.head()
	mut position := owner.get().host.get().invoke(Call{ kind: .text_anchor_for_offset, objects: [snapshot.buffer.clone()], offsets: [head] })!
	defer { position.drop() }
	if position.positions.len == 0 { return ready_task(&owner.get().host) }
	mut query := owner.get().host.get().invoke(Call{
		kind:            .definitions
		objects:         [
			snapshot.provider[0].clone(),
			position.positions[0].buffer.clone(),
		]
		anchors:         [position.positions[0].anchor]
		definition_kind: kind
	})!
	defer { query.drop() }
	if query.native.len == 0 { return ready_task(&owner.get().host) }
	mut origin := owner.get().navigation_entry(snapshot.newest_anchor()!.head())!
	defer { origin.drop() }
	mut task := task_for(owner, .definitions)
	defer { task.drop() }
	task.tasks = query.native.clone()
	task.buffer = [position.positions[0].buffer.clone()]
	task.head = position.positions[0].anchor
	task.definition_kind = kind
	task.split = split
	task.origin = origin.values.clone()
	return task.clone()
}

pub fn definition_locations_of_kind(owner &arc.Arc[Editor], kind DefinitionKind) !TaskList {
	mut snapshot := owner.get().snapshot()!
	defer { snapshot.drop() }
	if snapshot.provider.len == 0 { return TaskList{} }
	head := snapshot.newest_offset()!.head()
	mut position := owner.get().host.get().invoke(Call{ kind: .text_anchor_for_offset, objects: [snapshot.buffer.clone()], offsets: [head] })!
	defer { position.drop() }
	if position.positions.len == 0 { return TaskList{} }
	mut query := owner.get().host.get().invoke(Call{
		kind:            .definitions
		objects:         [
			snapshot.provider[0].clone(),
			position.positions[0].buffer.clone(),
		]
		anchors:         [position.positions[0].anchor]
		definition_kind: kind
	})!
	defer { query.drop() }
	if query.native.len == 0 { return TaskList{} }
	mut task := task_for(owner, .definition_locations)
	defer { task.drop() }
	task.tasks = query.native.clone()
	task.buffer = [position.positions[0].buffer.clone()]
	task.head = position.positions[0].anchor
	return TaskList{ values: [task.clone()] }
}

pub fn find_all_references_locations(owner &arc.Arc[Editor], project &Native) !TaskList {
	mut snapshot := owner.get().snapshot()!
	defer { snapshot.drop() }
	head := snapshot.newest_offset()!.head()
	mut position := owner.get().host.get().invoke(Call{ kind: .text_anchor_for_offset, objects: [snapshot.buffer.clone()], offsets: [head] })!
	defer { position.drop() }
	if position.positions.len == 0 { return TaskList{} }
	mut query := owner.get().host.get().invoke(Call{
		kind:    .references
		objects: [
			project.clone(),
			position.positions[0].buffer.clone(),
		]
		anchors: [position.positions[0].anchor]
	})!
	defer { query.drop() }
	mut task := task_for(owner, .reference_locations)
	defer { task.drop() }
	task.tasks = query.native.clone()
	return TaskList{ values: [task.clone()] }
}

pub fn go_to_reference_before_or_after_position(owner &arc.Arc[Editor], direction Direction, count u64) !TaskList {
	mut snapshot := owner.get().snapshot()!
	defer { snapshot.drop() }
	head := snapshot.newest_anchor()!.head()
	mut position := owner.get().host.get().invoke(Call{ kind: .text_anchor_for_anchor, objects: [snapshot.buffer.clone()], anchors: [head] })!
	defer { position.drop() }
	if position.positions.len == 0 || snapshot.workspace.len == 0 { return TaskList{} }
	mut project := owner.get().host.get().one_native(Call{ kind: .workspace_project, objects: [snapshot.workspace[0].clone()] })!
	defer { project.drop() }
	mut query := owner.get().host.get().invoke(Call{
		kind:    .references
		objects: [
			project.clone(),
			position.positions[0].buffer.clone(),
		]
		anchors: [position.positions[0].anchor]
	})!
	defer { query.drop() }
	mut task := task_for(owner, .reference_cycle)
	defer { task.drop() }
	task.tasks = query.native.clone()
	task.head = head
	task.direction = direction
	task.count = count
	return TaskList{ values: [task.clone()] }
}

pub fn go_to_next_reference(owner &arc.Arc[Editor]) ! {
	mut task := go_to_reference_before_or_after_position(owner, .next, 1)!
	defer { task.drop() }
	if task.values.len > 0 { task.values[0].clone().detach()! }
}

pub fn go_to_prev_reference(owner &arc.Arc[Editor]) ! {
	mut task := go_to_reference_before_or_after_position(owner, .prev, 1)!
	defer { task.drop() }
	if task.values.len > 0 { task.values[0].clone().detach()! }
}

pub fn find_all_references(owner &arc.Arc[Editor], always_open_multibuffer bool) !TaskList {
	mut snapshot := owner.get().snapshot()!
	defer { snapshot.drop() }
	offset := snapshot.newest_offset()!
	point := snapshot.newest_point()!
	head := offset.head()
	anchor := owner.get().host.get().anchor(Call{
		kind:    .anchor_at_offset
		objects: [snapshot.native.clone()]
		offsets: [head]
		bias:    if head < offset.tail() {
			Bias.right
		} else {
			Bias.left
		}
	})!
	mut state := owner.get().state.snapshot()
	defer { state.drop() }
	index, found := source_index(&state.reference_sources, &snapshot.native, anchor, owner.get().host.get())!
	if found {
		owner.get().host.get().perform(Call{ kind: .log_info, text: 'Ignoring repeated FindAllReferences invocation with the position of already running task' })!
		return TaskList{}
	}
	state.reference_sources.insert(index, anchor)
	owner.get().state.replace(state.clone())
	mut position := owner.get().host.get().invoke(Call{ kind: .text_anchor_for_offset, objects: [snapshot.buffer.clone()], offsets: [head] })!
	defer { position.drop() }
	if position.positions.len == 0 || snapshot.workspace.len == 0 { return TaskList{} }
	mut project := owner.get().host.get().one_native(Call{ kind: .workspace_project, objects: [snapshot.workspace[0].clone()] })!
	defer { project.drop() }
	mut query := owner.get().host.get().invoke(Call{
		kind:    .references
		objects: [
			project.clone(),
			position.positions[0].buffer.clone(),
		]
		anchors: [position.positions[0].anchor]
	})!
	defer { query.drop() }
	mut task := task_for(owner, .references)
	defer { task.drop() }
	task.tasks = query.native.clone()
	task.workspace = snapshot.workspace.clone()
	task.buffer = [position.positions[0].buffer.clone()]
	task.selection = PointRange{ start: point.start, end: point.end }
	task.source_anchor = anchor
	task.always_open_multibuffer = always_open_multibuffer
	// Transfer cleanup responsibility only to the returned continuation.
	mut result := task.clone()
	result.cleanup = [arc.new(ReferenceCleanup{ editor: owner.downgrade(), anchor: anchor, completed: share(false) })]
	return TaskList{ values: [result] }
}

fn source_index(anchors &[]Anchor, snapshot &Native, target Anchor, host &Backend) !(int, bool) {
	mut lo := 0
	mut hi := anchors.len
	for lo < hi {
		mid := lo + (hi - lo) / 2
		order := host.compare(snapshot, anchors[mid], target)!
		if order < 0 {
			lo = mid + 1
		} else if order > 0 {
			hi = mid
		} else {
			return mid, true
		}
	}
	return lo, false
}

pub fn open_url(owner &arc.Arc[Editor]) ! {
	mut snapshot := owner.get().snapshot()!
	defer { snapshot.drop() }
	selection := snapshot.newest_anchor()!
	mut start := owner.get().host.get().invoke(Call{ kind: .text_anchor_for_anchor, objects: [snapshot.buffer.clone()], anchors: [selection.head()] })!
	defer { start.drop() }
	if start.positions.len == 0 { return }
	mut task := task_for(owner, .url)
	defer { task.drop() }
	task.buffer = [start.positions[0].buffer.clone()]
	task.head = start.positions[0].anchor
	if selection.head() != selection.tail() {
		mut end := owner.get().host.get().invoke(Call{ kind: .text_anchor_for_anchor, objects: [snapshot.buffer.clone()], anchors: [selection.tail()] })!
		defer { end.drop() }
		if end.positions.len == 0 { return }
		task.source_anchor = end.positions[0].anchor
		task.query_present = true
	}
	task.clone().detach()!
}

pub fn open_selected_filename(owner &arc.Arc[Editor]) ! {
	mut snapshot := owner.get().snapshot()!
	defer { snapshot.drop() }
	if snapshot.workspace.len == 0 { return }
	mut position := owner.get().host.get().invoke(Call{ kind: .text_anchor_for_anchor, objects: [snapshot.buffer.clone()], anchors: [snapshot.newest_anchor()!.head()] })!
	defer { position.drop() }
	if position.positions.len == 0 { return }
	mut task := task_for(owner, .file)
	defer { task.drop() }
	task.workspace = snapshot.workspace.clone()
	task.project = snapshot.project.clone()
	task.buffer = [position.positions[0].buffer.clone()]
	task.head = position.positions[0].anchor
	// The sibling find_file future is started by the continuation, as in the source.
	task.clone().detach()!
}

pub fn go_to_symbol_by_offset(owner &arc.Arc[Editor], offset i8) !NavigationTask {
	mut snapshot := owner.get().snapshot()!
	defer { snapshot.drop() }
	if snapshot.singleton.len == 0 { return ready_task(&owner.get().host) }
	mut task := task_for(owner, .symbol)
	defer { task.drop() }
	task.head = snapshot.newest_anchor()!.head()
	task.symbol_offset = offset
	return task.clone()
}

pub fn go_to_next_symbol(owner &arc.Arc[Editor]) ! {
	task := go_to_symbol_by_offset(owner, 1)!
	task.detach()!
}

pub fn go_to_previous_symbol(owner &arc.Arc[Editor]) ! {
	task := go_to_symbol_by_offset(owner, -1)!
	task.detach()!
}

pub fn open_location(owner &arc.Arc[Editor], location Location, split bool) !NavigationTask {
	mut owned := location
	defer { owned.drop() }
	mut snapshot := owner.get().snapshot()!
	defer { snapshot.drop() }
	mut origin := owner.get().navigation_entry(snapshot.newest_anchor()!.head())!
	defer { origin.drop() }
	return navigate_to_hover_links(owner, none, [HoverLink{ kind: .text, text: [LocationLink{ target: owned.clone() }] }], origin.values.clone(), split)!
}

pub fn compute_target_location(owner &arc.Arc[Editor], location LspLocation) !NavigationTask {
	mut input := location
	defer { input.drop() }
	mut snapshot := owner.get().snapshot()!
	defer { snapshot.drop() }
	if snapshot.project.len == 0 { return ready_task(&owner.get().host) }
	mut task := task_for(owner, .compute_location)
	defer { task.drop() }
	task.project = snapshot.project.clone()
	task.lsp = [input.clone()]
	return task.clone()
}

pub fn navigate_to_hover_links(owner &arc.Arc[Editor], kind ?DefinitionKind, definitions []HoverLink, origin []Native, split bool) !NavigationTask {
	mut links := LinkBatch{ values: definitions }
	defer { links.drop() }
	mut origins := NativeBatch{ values: origin }
	defer { origins.drop() }
	mut task := task_for(owner, .hover)
	defer { task.drop() }
	task.definition_kind = kind
	task.split = split
	task.origin = origins.values.clone()
	for i in 0 .. links.values.len {
		match links.values[i].kind {
			.text {
				mut ready := ready_task(&owner.get().host)
				defer { ready.drop() }
				ready.result_locations = [links.values[i].text[0].target.clone()]
				task.children << ready.clone()
			}
			.lsp {
				task.children << compute_target_location(owner, links.values[i].lsp[0].clone())!
			}
			.url, .file { task.first_link = [links.values[i].clone()] }
		}
	}
	mut snapshot := owner.get().snapshot()!
	defer { snapshot.drop() }
	task.workspace = snapshot.workspace.clone()
	settings := owner.get().host.get().get_settings()!
	task.excerpt_context_lines = settings.excerpt_context_lines
	return task.clone()
}

pub fn (cleanup &ReferenceCleanup) run() ! {
	if cleanup.completed.snapshot() { return }
	cleanup.completed.replace(true)
	if acquired := cleanup.editor.upgrade() {
		mut owner := acquired
		defer { owner.drop() }
		mut snapshot := owner.get().snapshot()!
		defer { snapshot.drop() }
		mut state := owner.get().state.snapshot()
		defer { state.drop() }
		index, found := source_index(&state.reference_sources, &snapshot.native, cleanup.anchor, owner.get().host.get())!
		if found {
			state.reference_sources.delete(index)
			owner.get().state.replace(state.clone())
		}
	}
}
