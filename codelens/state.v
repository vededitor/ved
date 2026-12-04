// SPDX-License-Identifier: GPL-3.0-or-later
module codelens

import sync.arc

pub fn (mut editor Editor) refresh_code_lenses(for_buffer ?u64, host &Host) {
	if !editor.lsp_data_enabled || !editor.enabled { return }
	project := project_for(&editor) or { return }
	buffers := host.lsp_data_buffers(&editor, for_buffer)
	if buffers.len == 0 { return }
	mut tasks := []FetchTask{cap: buffers.len}
	for i in 0 .. buffers.len {
		tasks << FetchTask{
			editor: editor.identity.downgrade()
			project: project.downgrade()
			buffer: buffers[i].clone()
			buffer_id: buffers[i].get().id
		}
	}
	host.spawn_fetches(mut editor, for_buffer, tasks)
}

// The executor runs this consuming continuation after spawn_fetches has
// registered cancellation. Native awaits are host operations; their ordering,
// Weak upgrades, error handling and reconciliation are source-local logic.
pub fn run_fetch(task FetchTask, mut editor Editor, host &Host) {
	host.debounce()
	project := task.project.upgrade() or { return }
	result := host.fetch_actions(project.get(), task.buffer.get()) or {
		message := 'Failed to fetch code lenses for buffer ${task.buffer_id}: ${err.msg()}'
		host.log_error(&message)
		return
	}
	if !result.has_actions { return }
	target := task.editor.upgrade() or { return }
	if !arc.ptr_eq(&target, &editor.identity) { return }
	snapshot := host.snapshot(&editor)
	editor.apply_lens_actions_for_buffer(task.buffer_id, result.actions, &snapshot, host)
	editor.resolve_visible_code_lenses(host)
}

// Reconcile blocks for buffer_id against the latest actions.
//
// Lenses without a command cannot be rendered, as it is the only textual data in CodeLens.
// Worst case, we can know it only after asynchronously issuing a resolve request to the server.
// To avoid flickering during typing, keep a placeholder block for each lens and replace it with a resolved command's block when available,
// or with a synthetic "0 references" title if the server resolve did not return a command.
//
// Also keep the old block until the fresh resolve lands, to avoid flickering during typing.
pub fn (mut editor Editor) apply_lens_actions_for_buffer(buffer_id u64, actions map[u64]CodeAction, snapshot &Snapshot, host &Host) {
	mut lenses := []PositionedLens{}
	mut ids := actions.keys()
	ids.sort()
	for id in ids {
		action := actions[id].clone()
		position := host.anchor_in_excerpt(snapshot, action.range.start) or { continue }
		if action.kind != .code_lens { continue }
		mut title := ?arc.Arc[string](none)
		if command := action.command {
			if command.title.len > 0 { title = arc.new(command.title.clone()) }
		}
		lenses << PositionedLens{position: position, item: CodeLensItem{title: title, action: action.clone()}}
	}
	lines := group_lenses_by_row(lenses, snapshot, host)
	mut new_lines := map[u32]CodeLensLine{}
	for i in 0 .. lines.len {
		line := &lines[i]
		row := host.point(snapshot, line.position).row
		new_lines[row] = line.clone()
	}
	editor.enabled = true
	mut old_blocks := []CodeLensBlock{}
	if blocks := editor.state.blocks[buffer_id] {
		for i in 0 .. blocks.len { old_blocks << blocks[i].clone() }
	}
	editor.state.blocks.delete(buffer_id)
	mut kept := []CodeLensBlock{}
	mut replacements := []RendererReplacement{}
	mut removed := []u64{}
	mut covered := map[u32]bool{}
	for i in 0 .. old_blocks.len {
		old := old_blocks[i].clone()
		row := host.point(snapshot, old.anchor).row
		new_line := copy_line_at(&new_lines, row) or {
			removed << old.block_id
			continue
		}
		new_lines.delete(row)
		covered[row] = true
		mut new_all_pending := true
		for j in 0 .. new_line.items.len {
			item := &new_line.items[j]
			if item.title != none || item.action.resolved { new_all_pending = false; break }
		}
		mut old_has_rendered := false
		for j in 0 .. old.line.items.len {
			if title := displayed_title(&old.line.items[j]) {
				_ = title.get().len
				old_has_rendered = true
				break
			}
		}
		if new_all_pending && old_has_rendered {
			kept << old.clone()
			continue
		}
		if rendered_text_matches(&old.line, &new_line) {
			kept << old.clone()
		} else {
			kept << CodeLensBlock{block_id: old.block_id, anchor: old.anchor, line: new_line.clone()}
			replacements << RendererReplacement{
				block_id: old.block_id
				render: build_code_lens_renderer(new_line, editor.identity.downgrade())
			}
		}
	}
	mut props := []BlockProperties{}
	mut metadata := []CodeLensLine{}
	for row, line in new_lines {
		if row in covered { continue }
		props << BlockProperties{
			above: line.position
			render: build_code_lens_renderer(line.clone(), editor.identity.downgrade())
		}
		metadata << line.clone()
	}
	if removed.len > 0 { host.remove_blocks(mut editor, &removed) }
	if replacements.len > 0 { host.replace_blocks(mut editor, replacements) }
	if props.len > 0 {
		block_ids := host.insert_blocks(mut editor, props)
		for i in 0 .. int_min(block_ids.len, metadata.len) {
			kept << CodeLensBlock{
				block_id: block_ids[i]
				anchor: metadata[i].position
				line: metadata[i].clone()
			}
		}
	}
	if actions.len == 0 {
		editor.state.actions.delete(buffer_id)
	} else {
		editor.state.actions[buffer_id] = actions
	}
	if kept.len == 0 {
		editor.state.blocks.delete(buffer_id)
	} else {
		editor.state.blocks[buffer_id] = kept
	}
	host.notify(mut editor)
}

pub fn (editor &Editor) supports_code_lens(host &Host) bool {
	project := project_for(editor) or { return false }
	capabilities := host.provider_capabilities(project.get())
	for enabled in capabilities { if enabled { return true } }
	return false
}

pub fn (editor &Editor) code_lens_enabled() bool { return editor.enabled }

pub fn (mut editor Editor) toggle_code_lens_action(host &Host) {
	editor.toggle_code_lens(!editor.enabled, host)
}

pub fn (mut editor Editor) toggle_code_lens(enabled bool, host &Host) {
	if enabled {
		editor.enabled = true
		editor.refresh_code_lenses(none, host)
	} else {
		editor.clear_code_lenses(host)
	}
}

pub fn (mut editor Editor) resolve_visible_code_lenses(host &Host) {
	if !editor.lsp_data_enabled || !editor.enabled { return }
	project := project_for(&editor) or { return }
	visible := host.visible_ranges(&editor)
	snapshot := host.snapshot(&editor)
	mut requests := []ResolveRequest{}
	for range in visible {
		buffer := host.buffer(&editor, range.buffer_id) or { continue }
		actions := (editor.state.actions[range.buffer_id] or { continue }).clone()
		for lens_id, action in actions {
			if action.resolved { continue }
			if action.kind == .code_lens && action.command != none { continue }
			offset := host.buffer_offset(&snapshot, action.range.start)
			if offset < range.range.start || offset > range.range.end { continue }
			task := host.resolve_code_lens(project.get(), buffer.get(), action.server_id, lens_id)
			requests << ResolveRequest{buffer_id: range.buffer_id, task: task}
		}
	}
	if requests.len == 0 { return }
	batch := ResolveBatch{editor: editor.identity.downgrade(), requests: requests}
	editor.state.resolve_task = host.spawn_resolves(batch)
}

pub fn run_resolves(batch ResolveBatch, mut editor Editor, host &Host) {
	mut pending := batch
	for {
		completed := host.next_resolve(mut pending) or { break }
		if !completed.has_action { continue }
		target := pending.editor.upgrade() or { continue }
		if !arc.ptr_eq(&target, &editor.identity) { continue }
		if !editor.enabled { continue }
		mut actions := copy_buffer_actions(&editor.state, completed.buffer_id) or { continue }
		if completed.lens_id in actions {
			actions[completed.lens_id] = completed.action.clone()
		}
		snapshot := host.snapshot(&editor)
		editor.apply_lens_actions_for_buffer(completed.buffer_id, actions, &snapshot, host)
	}
}

pub fn (mut editor Editor) remove_invalid_code_lenses(buffer_ids &[]u64, buffers_removed bool, snapshot &Snapshot, host &Host) {
	if !editor.enabled { return }
	mut removed := []u64{}
	for buffer_index in 0 .. buffer_ids.len {
		buffer_id := buffer_ids[buffer_index]
		if buffer_id !in snapshot.buffer_ids { editor.state.actions.delete(buffer_id) }
		blocks := copy_buffer_blocks(&editor.state, buffer_id) or { continue }
		mut retained := []CodeLensBlock{}
		for i in 0 .. blocks.len {
			block := &blocks[i]
			mut valid := !buffers_removed
			if valid && block.anchor.raw_text_anchor {
				valid = host.anchor_in_excerpt(snapshot, block.anchor) != none
			}
			if valid { retained << block.clone() } else { removed << block.block_id }
		}
		if retained.len == 0 {
			editor.state.blocks.delete(buffer_id)
		} else {
			editor.state.blocks[buffer_id] = retained
		}
	}
	if editor.state.actions.len == 0 { editor.state.resolve_task = none }
	if removed.len > 0 { host.remove_blocks(mut editor, &removed) }
}

pub fn (mut editor Editor) clear_code_lenses(host &Host) {
	if editor.enabled {
		mut removed := []u64{}
		for _, blocks in editor.state.blocks {
			for i in 0 .. blocks.len {
				if blocks[i].block_id !in removed { removed << blocks[i].block_id }
			}
		}
		editor.enabled = false
		editor.state = default_code_lens_state()
		if removed.len > 0 { host.remove_blocks(mut editor, &removed) }
		host.notify(mut editor)
	}
	host.clear_lsp_tasks(mut editor)
}

fn copy_actions(source &map[u64]CodeAction) map[u64]CodeAction {
	mut result := map[u64]CodeAction{}
	ids := source.keys()
	for id in ids { result[id] = source[id].clone() }
	return result
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn project_for(editor &Editor) ?arc.Arc[NativeResource] {
	if project := editor.project { return project.clone() }
	return none
}

fn workspace_for(editor &Editor) ?arc.Arc[NativeResource] {
	if workspace := editor.workspace { return workspace.clone() }
	return none
}

fn copy_line_at(lines &map[u32]CodeLensLine, row u32) ?CodeLensLine {
	return (lines[row] or { return none }).clone()
}

fn copy_buffer_actions(state &CodeLensState, buffer_id u64) ?map[u64]CodeAction {
	actions := (state.actions[buffer_id] or { return none }).clone()
	return copy_actions(&actions)
}

fn copy_buffer_blocks(state &CodeLensState, buffer_id u64) ?[]CodeLensBlock {
	blocks := (state.blocks[buffer_id] or { return none }).clone()
	mut copied := []CodeLensBlock{cap: blocks.len}
	for i in 0 .. blocks.len { copied << blocks[i].clone() }
	return copied
}
