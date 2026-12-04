// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiagnostics

pub fn (mut editor BufferDiagnosticsEditor) update_excerpts(buffer_id u64, context_lines int, mut host Host) ! {
	was_empty := editor.excerpts.len == 0
	snapshot_reply := host.execute(Command{ op: .snapshot, buffer_id: buffer_id })!
	snapshot := snapshot_reply.snapshot or { return error('buffer snapshot adapter returned no snapshot') }
	diagnostics_reply := host.execute(Command{ op: .diagnostics, buffer_id: buffer_id, snapshot: snapshot.clone(), point_range: PointRange{ end: snapshot.get().max_point } })!
	new_diagnostics := diagnostics_reply.diagnostics.clone()
	if editor.diagnostics_are_unchanged(&new_diagnostics, &snapshot, mut host)! { return }
	editor.set_diagnostics(&new_diagnostics)
	mut groups := map[u64][]DiagnosticEntry{}
	for entry in new_diagnostics { groups[entry.group_id] << entry.clone() }
	mut blocks := []DiagnosticBlock{}
	maximum := max_diagnostics_severity(editor.include_warnings_value)
	for _, group in groups {
		mut minimum := Severity.hint
		for entry in group { if int(entry.severity) < int(minimum) { minimum = entry.severity } }
		if group.len == 0 || int(minimum) > int(maximum) { continue }
		rendered := host.execute(Command{ op: .render_group, project_id: editor.project.get().id, editor_id: editor.identity.get().id, buffer_id: snapshot.get().remote_id, snapshot: snapshot.clone(), diagnostics: group.clone() })!
		for block in rendered.diagnostic_blocks {
			mut index := 0
			for index < blocks.len {
				cmp_start := point_cmp(blocks[index].initial_range.start, block.initial_range.start)
				if cmp_start < 0 || (cmp_start == 0 && point_cmp(blocks[index].initial_range.end, block.initial_range.end) > 0) {
					index++
				} else {
					break
				}
			}
			blocks.insert(index, block.clone())
		}
	}
	mut excerpts := []ExcerptRange{}
	for block in blocks {
		context := host.execute(Command{ op: .context_range, point_range: block.initial_range, snapshot: snapshot.clone(), context_lines: context_lines })!
		range := ExcerptRange{ context: context.point_range, primary: block.initial_range }
		mut index := 0
		for index < excerpts.len && excerpt_cmp(excerpts[index], range) < 0 { index++ }
		excerpts.insert(index, range)
	}
	host.execute(Command{ op: .remove_blocks, editor_id: editor.editor.get().id, block_ids: editor.blocks.clone() })!
	host.execute(Command{ op: .set_excerpts, buffer_id: buffer_id, editor_id: editor.multibuffer.get().id, path: editor.project_path.clone(), snapshot: snapshot.clone(), excerpts: excerpts.clone() })!
	mut anchors := []AnchorRange{}
	for range in excerpts {
		mapped := host.execute(Command{ op: .anchor_in_buffer, editor_id: editor.multibuffer.get().id, snapshot: snapshot.clone(), point_range: range.primary })!
		if mapped.anchor != none {
			anchors << AnchorRange{ start: mapped.anchor or { Anchor{} }, end: Anchor{ id: mapped.id } }
		}
	}
	if was_empty && anchors.len > 0 {
		host.execute(Command{ op: .select_anchor, editor_id: editor.editor.get().id, anchor: anchors[0].start })!
		if editor.container_focused {
			host.execute(Command{ op: .focus_editor, editor_id: editor.editor.get().id })!
		}
	}
	mut properties := []BlockProperties{}
	for i in 0 .. mini(anchors.len, blocks.len) {
		properties << BlockProperties{ placement: anchors[i].start, block: blocks[i].clone(), editor: editor.editor.downgrade() }
	}
	inserted := host.execute(Command{ op: .insert_blocks, editor_id: editor.editor.get().id, blocks: properties })!
	editor.blocks = inserted.block_ids.clone()
	editor.excerpts = excerpts
	host.execute(Command{ op: .notify })!
}

pub fn (mut editor BufferDiagnosticsEditor) set_diagnostics(diagnostics &[]DiagnosticEntry) {
	editor.diagnostics = diagnostics.clone()
}

pub fn (editor &BufferDiagnosticsEditor) diagnostics_are_unchanged(diagnostics &[]DiagnosticEntry, snapshot &Snapshot, mut host Host) !bool {
	if editor.diagnostics.len != diagnostics.len { return false }
	for i, previous in editor.diagnostics {
		new_entry := diagnostics[i].clone()
		if previous.severity != new_entry.severity || previous.is_primary != new_entry.is_primary {
			return false
		}
		message_equal := host.execute(Command{ op: .message_equal, data: previous.message.clone(), path: new_entry.message.clone() })!
		if !message_equal.flag { return false }
		old_range := host.execute(Command{ op: .resolve_range, range: previous.range, snapshot: snapshot.clone() })!
		new_range := host.execute(Command{ op: .resolve_range, range: new_entry.range, snapshot: snapshot.clone() })!
		if old_range.point_range != new_range.point_range { return false }
	}
	return true
}
