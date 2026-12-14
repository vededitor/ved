module lspstore

import os

pub fn workspace_folder_uri(worktree &Worktree, path string) ?string {
	entry := worktree.entries[path] or { return none }
	if !entry.is_dir { return none }
	absolute := if path == '' {
		worktree.abs_path.clone()
	} else {
		os.join_path(worktree.abs_path, path)
	}
	return file_path_to_lsp_url(absolute) or { return none }
}

pub fn (mut local LocalLspStore) initialize_buffer(buffer_id u64, mut cx LspContext) {
	buffer := cx.buffers[buffer_id] or { return }
	file := buffer.file_snapshot() or { return }
	if !file.is_local { return }
	if worktree_diagnostics := local.diagnostics[file.worktree_id] {
		if diagnostics := worktree_diagnostics[file.path] {
			for server_diagnostics in diagnostics {
				local.update_buffer_diagnostics(buffer_id, server_diagnostics.server_id, false, none, none, none, [], server_diagnostics.diagnostics.clone(), mut cx) or { cx.log(err.msg()) }
			}
		}
	}
	if buffer.language_name.len == 0 || file.worktree_id !in cx.worktrees { return }
	for server_id in local.language_server_ids_for_project_path(file.worktree_id, file.path.clone(), buffer.language_name.clone(), &cx) {
		state := local.language_servers[server_id] or { continue }
		if state.kind != .running { continue }
		triggers := completion_trigger_characters_for_buffer(local, server_id, &state.adapter, &buffer, &cx)
		if mut current := cx.buffers[buffer_id] {
			current.completion_triggers[server_id] = triggers
			cx.buffers[buffer_id] = current
		}
	}
}

pub fn (mut local LocalLspStore) reset_buffer(buffer_id u64, old_file BufferFile, mut cx LspContext) {
	mut buffer := cx.buffers[buffer_id] or { return }
	if buffer.language_name.len == 0 { return }
	for server_id in local.language_server_ids_for_project_path(old_file.worktree_id, old_file.path, buffer.language_name.clone(), &cx) {
		buffer.diagnostics[server_id] = []DiagnosticEntry{}
		buffer.completion_triggers[server_id] = []string{}
	}
	cx.buffers[buffer_id] = buffer
}

fn compare_diagnostics(a &Diagnostic, b &Diagnostic) int {
	if a.is_primary != b.is_primary { return if a.is_primary { -1 } else { 1 } }
	if a.is_disk_based != b.is_disk_based { return if a.is_disk_based { 1 } else { -1 } }
	if a.severity != b.severity { return if int(a.severity) < int(b.severity) { -1 } else { 1 } }
	return compare_strings(a.message, b.message)
}

fn compare_diagnostic_entries(a &DiagnosticEntry, b &DiagnosticEntry) int {
	start := point_cmp(a.range.start, b.range.start)
	if start != 0 { return start }
	end := point_cmp(b.range.end, a.range.end)
	if end != 0 { return end }
	return compare_diagnostics(&a.diagnostic, &b.diagnostic)
}

struct PendingDiagnostic implements IClone {
	is_new bool
	entry  DiagnosticEntry
}

fn compare_pending_diagnostics(a &PendingDiagnostic, b &PendingDiagnostic) int {
	return compare_diagnostic_entries(&a.entry, &b.entry)
}

pub fn clip_snapshot_point_right(snapshot &BufferSnapshot, point PointUtf16) PointUtf16 {
	left := snapshot.clip_point(point)
	if left.row == point.row && left.column < point.column {
		offset := snapshot.offset_for_point(left)
		if offset < snapshot.text.len {
			remaining := snapshot.text[offset..].runes()
			if remaining.len > 0 && remaining[0] != `\n` {
				return snapshot.point_for_offset(offset + remaining[0].str().len)
			}
		}
	}
	return left
}

pub fn map_point_through_buffer_edits(point PointUtf16, edits []BufferEdit, after_version u64, through_version u64) PointUtf16 {
	return map_snapshot_anchor(point, false, edits, after_version, through_version)
}

fn compare_anchor_rebase_edits(a &BufferEdit, b &BufferEdit) int {
	if a.version != b.version { return if a.version < b.version { -1 } else { 1 } }
	return point_cmp(b.old_range.start, a.old_range.start)
}

fn replacement_end_point(start PointUtf16, replacement string) PointUtf16 {
	mut end := start
	for ch in replacement.runes() {
		if ch == `\n` {
			end.row++
			end.column = 0
		} else {
			end.column += if u32(ch) > 0xffff { 2 } else { 1 }
		}
	}
	return end
}

pub fn map_snapshot_anchor(point PointUtf16, bias_after bool, edits []BufferEdit, after_version u64, through_version u64) PointUtf16 {
	mut applicable := edits.filter(it.version > after_version && it.version <= through_version)
	// Edits within one transaction share old coordinates. Applying that patch
	// backwards keeps every remaining edit's coordinates valid during rebasing.
	applicable.sort_with_compare(compare_anchor_rebase_edits)
	mut mapped := point
	for edit in applicable {
		start_order := point_cmp(mapped, edit.old_range.start)
		if start_order < 0 { continue }
		end_order := point_cmp(mapped, edit.old_range.end)
		new_end := replacement_end_point(edit.old_range.start, edit.text.clone())
		if start_order == 0 && !bias_after {
			mapped = edit.old_range.start.clone()
		} else if end_order < 0 {
			mapped = if bias_after { new_end } else { edit.old_range.start.clone() }
		} else if mapped.row == edit.old_range.end.row {
			mapped = PointUtf16{ row: new_end.row, column: new_end.column + mapped.column - edit.old_range.end.column }
		} else {
			mapped.row += new_end.row - edit.old_range.end.row
		}
	}
	return mapped
}

pub fn (mut local LocalLspStore) update_buffer_diagnostics(buffer_id u64, server_id u64, update_registration bool, registration_id ?string, result_id ?string, version ?int, new_diagnostics []DiagnosticEntry, reused_diagnostics []DiagnosticEntry, mut cx LspContext) ! {
	mut diagnostics := []PendingDiagnostic{}
	for entry in new_diagnostics { diagnostics << PendingDiagnostic{ is_new: true, entry: entry } }
	for entry in reused_diagnostics { diagnostics << PendingDiagnostic{ entry: entry } }
	diagnostics.sort_with_compare(compare_pending_diagnostics)
	snapshot := local.buffer_snapshot_for_lsp_version(buffer_id, server_id, version, &cx)!
	mut buffer := cx.buffers[buffer_id] or { return error('buffer ${buffer_id} not found') }
	mut sanitized := []DiagnosticEntry{}
	for diagnostic in diagnostics {
		mut entry := diagnostic.entry.clone()
		// Disk-based diagnostics follow unsaved edits. Reused diagnostics already
		// carry adjusted anchors and must not be shifted a second time.
		if diagnostic.is_new && entry.diagnostic.is_disk_based {
			entry.range.start = map_point_through_buffer_edits(entry.range.start, buffer.edits.clone(), buffer.saved_version, snapshot.version)
			entry.range.end = map_point_through_buffer_edits(entry.range.end, buffer.edits.clone(), buffer.saved_version, snapshot.version)
		}
		for info_index, original_info in entry.related_information {
			if !original_info.in_buffer { continue }
			mut info := original_info.clone()
			if diagnostic.is_new && entry.diagnostic.is_disk_based {
				info.range.start = map_point_through_buffer_edits(info.range.start, buffer.edits.clone(), buffer.saved_version, snapshot.version)
				info.range.end = map_point_through_buffer_edits(info.range.end, buffer.edits.clone(), buffer.saved_version, snapshot.version)
			}
			info.range.start = snapshot.clip_point(info.range.start)
			info.range.end = clip_snapshot_point_right(&snapshot, info.range.end)
			entry.related_information[info_index] = info
		}
		entry.range.start = snapshot.clip_point(entry.range.start)
		entry.range.end = clip_snapshot_point_right(&snapshot, entry.range.end)
		// Expand only the diagnostic's own range, never related locations.
		if point_cmp(entry.range.start, entry.range.end) == 0 {
			entry.range.end.column++
			entry.range.end = clip_snapshot_point_right(&snapshot, entry.range.end)
			if point_cmp(entry.range.start, entry.range.end) == 0 && entry.range.end.column > 0 {
				entry.range.start.column--
				entry.range.start = snapshot.clip_point(entry.range.start)
			}
		} else if entry.range.end.row == entry.range.start.row + 1 && entry.range.end.column == 0 {
			// A range containing only a line terminator has no glyph to underline.
			// Do not collapse genuinely multiline diagnostics beginning at line end.
			line_end := snapshot.clip_point(PointUtf16{ row: entry.range.start.row, column: 2147483647 })
			if point_cmp(entry.range.start, line_end) == 0 {
				entry.range.end = entry.range.start.clone()
				if entry.range.start.column > 0 {
					entry.range.start.column--
					entry.range.start = snapshot.clip_point(entry.range.start)
				}
			}
		}
		if snapshot.version < buffer.version {
			entry.range.start = map_snapshot_anchor(entry.range.start, true, buffer.edits.clone(), snapshot.version, buffer.version)
			entry.range.end = map_snapshot_anchor(entry.range.end, false, buffer.edits.clone(), snapshot.version, buffer.version)
			for info_index, original_info in entry.related_information {
				if !original_info.in_buffer { continue }
				mut info := original_info.clone()
				info.range.start = map_snapshot_anchor(info.range.start, true, buffer.edits.clone(), snapshot.version, buffer.version)
				info.range.end = map_snapshot_anchor(info.range.end, false, buffer.edits.clone(), snapshot.version, buffer.version)
				entry.related_information[info_index] = info
			}
		}
		sanitized << entry
	}
	if update_registration {
		if file := buffer.file_snapshot() {
			registration_key := optional_token_key(registration_id)
			mut registrations := local.buffer_pull_diagnostics_result_ids[server_id].clone()
			mut results := registrations[registration_key].clone()
			results[file.abs_path.clone()] = optional_token_key(result_id)
			registrations[registration_key] = results
			local.buffer_pull_diagnostics_result_ids[server_id] = registrations
		}
	}
	buffer.diagnostics[server_id] = sanitized
	cx.buffers[buffer_id] = buffer
	cx.emit('buffer.diagnostics_updated', buffer_id, {
		'server_id': server_id.str()
	})
}

pub fn (mut local LocalLspStore) register_language_server_for_invisible_worktree(worktree_id u64, language_server_id u64, cx &LspContext) {
	worktree := cx.worktrees[worktree_id] or { return }
	if worktree.visible { return }
	for key, state in local.language_server_ids {
		if state.id != language_server_id { continue }
		mut origin := local.language_server_seeds[key] or { continue }
		origin.worktree_id = worktree_id
		seed_key := origin.key()
		if seed_key !in local.language_server_ids {
			local.language_server_seeds[seed_key.clone()] = origin
			local.language_server_ids[seed_key] = UnifiedLanguageServer{ id: language_server_id }
		}
		return
	}
}

pub struct LineLengthLimit implements IClone {
pub mut:
	longest_line_length int
	maximum_line_length int
}

pub fn (local &LocalLspStore) language_server_line_length_limit_exceeded(buffer &Buffer) ?LineLengthLimit {
	mut longest := 0
	for line in buffer.text.split('\n') {
		count := line.runes().len
		if count > longest { longest = count }
	}
	if longest > local.max_buffer_line_length {
		return LineLengthLimit{ longest_line_length: longest, maximum_line_length: local.max_buffer_line_length }
	}
	return none
}

pub fn (mut local LocalLspStore) register_buffer_with_language_servers(buffer_id u64, only_register_servers []LanguageServerSelector, start_mode LanguageServerStartMode, mut cx LspContext) {
	buffer := cx.buffers[buffer_id] or { return }
	file := buffer.file_snapshot() or { return }
	if !file.is_local { return }
	if limit := local.language_server_line_length_limit_exceeded(&buffer) {
		cx.log('not registering ${file.abs_path}: longest line ${limit.longest_line_length} exceeds ${limit.maximum_line_length}')
		return
	}
	uri := file_path_to_lsp_url(file.abs_path.clone()) or {
		cx.log(err.msg())
		return
	}
	if buffer.language_name.len == 0 || file.worktree_id !in cx.worktrees { return }
	delegate := LocalLspAdapterDelegate.from_local_lsp(local, file.worktree_id, mut cx) or {
		cx.log(err.msg())
		return
	}
	mut nodes := local.reuse_existing_language_server(file.worktree_id, buffer.language_name.clone(), &cx)
	if nodes.len == 0 {
		parent := os.dir(file.path)
		for index, node in local.lsp_tree {
			if node.worktree_id != file.worktree_id || buffer.language_name !in node.languages {
				continue
			}
			if node.path.len > 0 && node.path != parent && !parent.starts_with(node.path + '/') {
				continue
			}
			nodes << index
		}
	}
	for index in nodes {
		mut node := local.lsp_tree[index].clone()
		if only_register_servers.len > 0 {
			if id := node.server_id {
				if !selector_list_has_id(only_register_servers, id) { continue }
			}
			if node.server_name != '' && !selector_list_has_name(only_register_servers, node.server_name.clone()) {
				continue
			}
		}
		mut server_id := node.server_id or { u64(0) }
		if server_id == 0 {
			server_id = local.get_or_insert_language_server(file.worktree_id, delegate.clone(), node.disposition.clone(), buffer.language_name.clone(), start_mode, mut cx) or { continue }
			node.server_id = server_id
			local.lsp_tree[index] = node.clone()
			worktree := cx.worktrees[file.worktree_id] or { continue }
			if folder := workspace_folder_uri(&worktree, node.disposition.path.clone()) {
				if mut state := local.language_servers[server_id] {
					state.add_workspace_folder(folder, mut cx)
					local.language_servers[server_id] = state
				}
			}
		}
		state := local.language_servers[server_id] or { continue }
		if state.kind != .running { continue }
		triggers := completion_trigger_characters_for_buffer(local, server_id, &state.adapter, &buffer, &cx)
		if mut current := cx.buffers[buffer_id] {
			current.completion_triggers[server_id] = triggers
			cx.buffers[buffer_id] = current
		}
		mut snapshots := local.buffer_snapshots[buffer_id].clone()
		registered := server_id !in snapshots
		if registered {
			snapshots[server_id] = [LspBufferSnapshot{ version: 0, snapshot: buffer.snapshot() }]
			local.buffer_snapshots[buffer_id] = snapshots
			cx.emit('lsp.register_buffer', server_id, {
				'uri':         uri.clone()
				'language_id': state.adapter.language_id(buffer.language_name.clone())
				'version':     '0'
				'text':        buffer.text.clone()
			})
		}
		mut opened := local.buffers_opened_in_servers[buffer_id].clone()
		opened[server_id] = true
		local.buffers_opened_in_servers[buffer_id] = opened
		if registered {
			cx.emit('language_server.registered_for_buffer', server_id, {
				'buffer_id':       buffer_id.str()
				'buffer_abs_path': file.abs_path.clone()
			})
		}
	}
}

pub fn (mut local LocalLspStore) reuse_existing_language_server(worktree_id u64, language_name string, cx &LspContext) []int {
	worktree := cx.worktrees[worktree_id] or { return []int{} }
	if worktree.visible { return []int{} }
	mut candidates := map[u64][]LanguageServerTreeNode{}
	for node in local.lsp_tree {
		origin := cx.worktrees[node.worktree_id] or { continue }
		if !origin.visible || language_name !in node.languages { continue }
		id := node.server_id or { continue }
		if id !in local.language_servers { continue }
		candidates[node.worktree_id] << node.clone()
	}
	mut largest := []LanguageServerTreeNode{}
	for _, nodes in candidates { if nodes.len > largest.len { largest = nodes.clone() } }
	mut indices := []int{}
	for node in largest {
		mut reused := node.clone()
		reused.worktree_id = worktree_id
		reused.path = ''
		reused.languages = [language_name.clone()]
		indices << local.lsp_tree.len
		local.lsp_tree << reused
	}
	return indices
}

pub fn (mut local LocalLspStore) unregister_old_buffer_from_language_servers(buffer_id u64, old_file BufferFile, mut cx LspContext) []u64 {
	if !old_file.is_local { return []u64{} }
	uri := file_path_to_lsp_url(old_file.abs_path) or { return []u64{} }
	return local.unregister_buffer_from_language_servers(buffer_id, uri, mut cx)
}

pub fn (mut local LocalLspStore) unregister_buffer_from_language_servers(buffer_id u64, file_url string, mut cx LspContext) []u64 {
	mut snapshots := local.buffer_snapshots[buffer_id].clone()
	local.buffer_snapshots.delete(buffer_id)
	mut detached := []u64{}
	for pair in local.language_servers_for_buffer(buffer_id, &cx) {
		server_id := pair.server.id
		if server_id in snapshots {
			snapshots.delete(server_id)
			cx.emit('lsp.unregister_buffer', server_id, {
				'uri': file_url.clone()
			})
			detached << server_id
		}
	}
	mut buffer := cx.buffers[buffer_id] or { return detached }
	for server_id in detached {
		buffer.completion_triggers[server_id] = []string{}
		mut opened := local.buffers_opened_in_servers[buffer_id].clone()
		opened.delete(server_id)
		local.buffers_opened_in_servers[buffer_id] = opened
		if abs_path := lsp_uri_to_path(file_url.clone()) {
			mut registrations := local.buffer_pull_diagnostics_result_ids[server_id].clone()
			for registration, results in registrations {
				mut updated := results.clone()
				updated.delete(abs_path)
				registrations[registration] = updated
			}
			local.buffer_pull_diagnostics_result_ids[server_id] = registrations
		}
	}
	cx.buffers[buffer_id] = buffer
	return detached
}

pub fn (mut local LocalLspStore) buffer_snapshot_for_lsp_version(buffer_id u64, server_id u64, version ?int, cx &LspContext) !BufferSnapshot {
	buffer := cx.buffers[buffer_id] or { return error('buffer ${buffer_id} not found') }
	if requested := version {
		mut by_server := local.buffer_snapshots[buffer_id].clone()
		mut snapshots := by_server[server_id] or {
			// Some servers report version zero before didOpen. Treat it as no version.
			if requested == 0 { return buffer.snapshot() }
			return error('no snapshots found for buffer ${buffer_id} and server ${server_id}')
		}
		mut low := 0
		mut high := snapshots.len
		for low < high {
			middle := low + (high - low) / 2
			if snapshots[middle].version < requested { low = middle + 1 } else { high = middle }
		}
		if low >= snapshots.len || snapshots[low].version != requested {
			return error('snapshot not found for buffer ${buffer_id} server ${server_id} at version ${requested}')
		}
		found := snapshots[low].snapshot.clone()
		snapshots = snapshots.filter(it.version + 10 >= requested)
		by_server[server_id] = snapshots
		local.buffer_snapshots[buffer_id] = by_server
		return found
	}
	return buffer.snapshot()
}
