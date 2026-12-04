// SPDX-License-Identifier: GPL-3.0-or-later
// Hover targets, grouping, excerpt coalescing and source/destination history tags.
module editornavigation

import sync.arc

fn (mut task NavigationTask) poll_hover() !bool {
	if task.stage == .opening {
		if !task.children[0].poll()! { return false }
		task.navigated = task.children[0].navigated
		return true
	}
	mut pending := false
	for i in 0 .. task.children.len {
		done := task.children[i].poll() or {
			task.children[i].error_message = err.msg()
			true
		}
		if !done { pending = true }
	}
	if pending { return false }
	for i in 0 .. task.children.len {
		if task.children[i].error_message.len > 0 {
			return error('location tasks: ${task.children[i].error_message}')
		}
		task.locations << task.children[i].result_locations.clone()
	}
	task.children.clear()
	mut groups := group_locations(&task.locations, task.host.get(), none, PointRange{})!
	defer { groups.drop() }
	mut total := 0
	for i in 0 .. groups.values.len {
		merge_ranges(mut groups.values[i].ranges)
		mut fits := true
		for j in 1 .. groups.values[i].ranges.len {
			if groups.values[i].ranges[j].start.row - groups.values[i].ranges[j - 1].end.row > 2 * task.excerpt_context_lines {
				fits = false
				break
			}
		}
		total += if fits { 1 } else { groups.values[i].ranges.len }
	}
	if total > 1 {
		kind := task.definition_kind or { DefinitionKind.symbol }
		tab := match kind {
			.implementation { 'Implementations' }
			.symbol { 'Definitions' }
			.declaration { 'Declarations' }
			.type_definition { 'Types' }
		}
		mut owner := task.owner() or { return error('buffer title: ${err.msg()}') }
		defer { owner.drop() }
		title := locations_title(&groups.values, task.host.get(), tab.clone(), '${tab} for ')!
		if task.workspace.len == 0 { return true }
		if !task.host.get().flag(Call{ kind: .window_available, objects: [task.workspace[0].clone()], window_id: task.window_id })! {
			return true
		}
		settings := task.host.get().get_settings()!
		mut opened := open_locations_in_multibuffer(&task.workspace[0], groups.values.clone(), title, task.split, settings.preview.allow_multibuffer_preview, .first, &task.host, task.window_id)!
		defer { opened.drop() }
		if opened.editors.len > 0 && opened.panes.len > 0 {
			mut history := task.host.get().one_native(Call{ kind: .pane_history, objects: [opened.panes[0].clone()], editors: [opened.editors[0].clone()] })!
			defer { history.drop() }
			push_destination_tag(&opened.editors[0], &history, &task.origin)!
		}
		task.navigated = true
		return true
	}
	if total == 0 {
		if task.first_link.len == 0 { return true }
		if task.first_link[0].kind == .url {
			open_native_url(task.host.get(), &task.first_link[0].url, task.window_id)!
			task.navigated = true
			return true
		}
		if task.workspace.len == 0 { return true }
		task.children = [NavigationTask{ kind: .file, host: task.host.clone(), window_id: task.window_id, workspace: task.workspace.clone(), files: task.first_link[0].file.clone() }]
		task.stage = .opening
		return false
	}
	if groups.values.len == 0 { return true }
	mut owner := task.owner()!
	defer { owner.drop() }
	mut snapshot := owner.get().snapshot()!
	defer { snapshot.drop() }
	mut target_ranges := []PointRange{}
	for range in groups.values[0].ranges {
		target_ranges << if snapshot.collapse_matches || range.start.row != range.end.row {
			PointRange{ start: range.start, end: range.start }
		} else {
			range
		}
	}
	if !task.split && snapshot.singleton.len > 0 && snapshot.singleton[0].resource().id == groups.values[0].buffer.resource().id {
		ranges := convert_buffer_ranges(&snapshot.buffer, &groups.values[0].buffer, &target_ranges, task.host.get())!
		if ranges.len == 0 { return true }
		task.host.get().perform(Call{ kind: .change_selections, objects: [owner.get().native.clone()], window_id: task.window_id, space: .anchor, anchor_ranges: ranges, effects: SelectionEffects{ scroll: .go_to_definition, offset: snapshot.cursor_top_offset, nav_history: true, unfold: true } })!
		mut after := owner.get().snapshot()!
		defer { after.drop() }
		mut target := owner.get().navigation_entry(after.newest_anchor()!.head())!
		defer { target.drop() }
		mut state := owner.get().state.snapshot()
		defer { state.drop() }
		if state.nav_history.len > 0 {
			task.host.get().perform(Call{ kind: .history_push_tag, objects: [state.nav_history[0].clone()], origins: task.origin.clone(), targets: target.values.clone() })!
		}
	} else {
		if task.workspace.len == 0 { return true }
		mut pane := task.host.get().one_native(Call{ kind: .active_pane, objects: [task.workspace[0].clone()] })!
		defer { pane.drop() }
		DeferredNavigation{ kind: .definition, host: task.host.clone(), workspace: task.workspace[0].clone(), source_pane: pane.clone(), buffer: groups.values[0].buffer.clone(), ranges: target_ranges, origin: task.origin.clone(), split: task.split, offset: snapshot.cursor_top_offset, window_id: task.window_id }.schedule()!
	}
	task.navigated = true
	return true
}

fn convert_buffer_ranges(multibuffer &Native, buffer &Native, ranges &[]PointRange, host &Backend) ![]AnchorRange {
	mut result := []AnchorRange{}
	for range in ranges {
		mut start := host.invoke(Call{
			kind:    .buffer_point_to_anchor
			objects: [
				multibuffer.clone(),
				buffer.clone(),
			]
			points:  [range.start]
		})!
		defer { start.drop() }
		if !start.present { continue }
		mut end := host.invoke(Call{
			kind:    .buffer_point_to_anchor
			objects: [
				multibuffer.clone(),
				buffer.clone(),
			]
			points:  [range.end]
		})!
		defer { end.drop() }
		if end.present { result << AnchorRange{ start: start.anchor, end: end.anchor } }
	}
	return result
}

fn push_destination_tag(target &arc.Arc[Editor], history &Native, origin &[]Native) ! {
	mut snapshot := target.get().snapshot()!
	defer { snapshot.drop() }
	mut data := target.get().navigation_data(snapshot.newest_anchor()!.head())!
	defer { data.drop() }
	mut entry := target.get().host.get().one_native(Call{ kind: .navigation_entry, objects: [history.clone()], navigation: [data.clone()] })!
	defer { entry.drop() }
	target.get().host.get().perform(Call{ kind: .history_push_tag, objects: [history.clone()], origins: origin.clone(), targets: [entry.clone()] })!
}

pub fn (mut operation DeferredNavigation) run() ! {
	if operation.completed { return }
	operation.completed = true
	mut requested := NativeBatch{}
	defer { requested.drop() }
	if operation.kind == .definition {
		requested.values << operation.host.get().one_native(Call{
			kind:      if operation.split {
				CallKind.adjacent_pane
			} else {
				CallKind.active_pane
			}
			objects:   [operation.workspace.clone()]
			window_id: operation.window_id
		})!
	}
	settings := operation.host.get().get_settings()!
	mut opened := operation.host.get().invoke(Call{
		kind:              .open_project_item
		objects:           [
			operation.workspace.clone(),
			operation.buffer.clone(),
		]
		targets:           if operation.kind == .definition && operation.split {
			[requested.values[0].clone()]
		} else {
			[]Native{}
		}
		activate:          true
		focus:             true
		keep_old_preview:  settings.preview.keep_old_preview
		allow_new_preview: settings.preview.allow_file_preview
		window_id:         operation.window_id
	})!
	defer { opened.drop() }
	if opened.editors.len == 0 { return error('project item opener returned no editor') }
	mut target := opened.editors[0].clone()
	defer { target.drop() }
	if operation.kind == .reference {
		operation.host.get().perform(Call{ kind: .disable_history, objects: [operation.source_pane.clone()] })!
		target.get().go_to_singleton_buffer_range(operation.ranges[0])!
		operation.host.get().perform(Call{ kind: .enable_history, objects: [operation.source_pane.clone()] })!
		return
	}
	mut pane_reply := operation.host.get().invoke(Call{ kind: .pane_for_item, objects: [operation.workspace.clone()], editors: [target.clone()] })!
	defer { pane_reply.drop() }
	mut pane := if pane_reply.native.len > 0 {
		pane_reply.native[0].clone()
	} else {
		requested.values[0].clone()
	}
	defer { pane.drop() }
	mut history := operation.host.get().one_native(Call{ kind: .pane_history, objects: [pane.clone()], editors: [target.clone()] })!
	defer { history.drop() }
	operation.host.get().perform(Call{ kind: .disable_history, objects: [operation.source_pane.clone()] })!
	mut snapshot := target.get().snapshot()!
	defer { snapshot.drop() }
	if snapshot.singleton.len == 0 { return }
	ranges := convert_buffer_ranges(&snapshot.buffer, &snapshot.singleton[0], &operation.ranges, operation.host.get())!
	if ranges.len == 0 { return }
	operation.host.get().perform(Call{ kind: .change_selections, objects: [target.get().native.clone()], window_id: operation.window_id, space: .anchor, anchor_ranges: ranges, effects: SelectionEffects{ scroll: .go_to_definition, offset: operation.offset, nav_history: true, unfold: true } })!
	push_destination_tag(&target, &history, &operation.origin)!
	operation.host.get().perform(Call{ kind: .enable_history, objects: [operation.source_pane.clone()] })!
}
