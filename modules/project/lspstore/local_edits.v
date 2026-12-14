module lspstore

import json2
import os

fn compare_lsp_text_edits(a &TextEdit, b &TextEdit) int {
	order := point_cmp(a.range.start, b.range.start)
	if order != 0 { return order }
	return point_cmp(a.range.end, b.range.end)
}

struct RuneChange implements IClone {
	kind  int
	value rune
}

struct MinimalTextChange implements IClone {
	start int
	end   int
	text  string
}

// Myers' shortest edit script is used at the external language::text_diff boundary.
// Returning precise unchanged islands preserves anchors inside multiline rewrites.
fn minimal_text_changes(before string, after string) []MinimalTextChange {
	a := before.runes()
	b := after.runes()
	if a == b { return []MinimalTextChange{} }
	maximum := a.len + b.len
	offset := maximum + 1
	mut frontier := []int{len: 2 * maximum + 3}
	mut trace := [][]int{}
	mut distance := 0
	mut finished := false
	for d in 0 .. maximum + 1 {
		trace << frontier.clone()
		for k := -d; k <= d; k += 2 {
			mut x := if k == -d || (k != d && frontier[offset + k - 1] < frontier[offset + k + 1]) {
				frontier[offset + k + 1]
			} else {
				frontier[offset + k - 1] + 1
			}
			mut y := x - k
			for x < a.len && y < b.len && a[x] == b[y] {
				x++
				y++
			}
			frontier[offset + k] = x
			if x >= a.len && y >= b.len {
				distance = d
				finished = true
				break
			}
		}
		if finished { break }
	}
	mut x := a.len
	mut y := b.len
	mut reversed := []RuneChange{}
	for d := distance; d >= 0; d-- {
		prior := trace[d]
		k := x - y
		previous_k := if k == -d || (k != d && prior[offset + k - 1] < prior[offset + k + 1]) {
			k + 1
		} else {
			k - 1
		}
		previous_x := prior[offset + previous_k]
		previous_y := previous_x - previous_k
		for x > previous_x && y > previous_y {
			x--
			y--
			reversed << RuneChange{ kind: 0, value: a[x] }
		}
		if d == 0 { break }
		if x == previous_x {
			y--
			reversed << RuneChange{ kind: 1, value: b[y] }
		} else {
			x--
			reversed << RuneChange{ kind: -1, value: a[x] }
		}
	}
	reversed.reverse_in_place()
	mut changes := []MinimalTextChange{}
	mut old_offset := 0
	mut start := -1
	mut replacement := ''
	for change in reversed {
		if change.kind == 0 {
			if start >= 0 {
				changes << MinimalTextChange{ start: start, end: old_offset, text: replacement }
				start = -1
				replacement = ''
			}
			old_offset += change.value.str().len
		} else {
			if start < 0 { start = old_offset }
			if change.kind < 0 {
				old_offset += change.value.str().len
			} else {
				replacement += change.value.str()
			}
		}
	}
	if start >= 0 {
		changes << MinimalTextChange{ start: start, end: old_offset, text: replacement }
	}
	return changes
}

pub fn (mut local LocalLspStore) edits_from_lsp(buffer_id u64, lsp_edits []TextEdit, server_id u64, version ?int, cx &LspContext) ![]TextEdit {
	snapshot := local.buffer_snapshot_for_lsp_version(buffer_id, server_id, version, cx)!
	mut ordered := []TextEdit{}
	for edit in lsp_edits {
		ordered << TextEdit{ range: edit.range.clone(), new_text: edit.new_text.replace('\r\n', '\n').replace('\r', '\n'), annotation_id: edit.annotation_id }
	}
	ordered.sort_with_compare(compare_lsp_text_edits)
	mut edits := []TextEdit{}
	mut index := 0
	for index < ordered.len {
		current := ordered[index].clone()
		mut range := LspRange{ start: snapshot.clip_point(current.range.start), end: snapshot.clip_point(current.range.end) }
		mut replacement := current.new_text.clone()
		index++
		// Combine adjacent edits and edits separated by only an unchanged newline.
		// Edits cancelling one another must become one diff input.
		for index < ordered.len {
			next := ordered[index].clone()
			if point_cmp(next.range.start, range.end) > 0 {
				line_end := snapshot.clip_point(PointUtf16{ row: range.end.row, column: 2147483647 })
				if next.range.start.row > range.end.row + 1 || next.range.start.column > 0 || point_cmp(line_end, range.end) > 0 {
					break
				}
				replacement += '\n'
			}
			range.end = snapshot.clip_point(next.range.end)
			replacement += next.new_text
			index++
		}
		if range.end.row > range.start.row {
			offset := snapshot.offset_for_point(range.start)
			end := snapshot.offset_for_point(range.end)
			old := snapshot.text[offset..end]
			for change in minimal_text_changes(old, replacement) {
				edits << TextEdit{ range: LspRange{ start: snapshot.point_for_offset(offset + change.start), end: snapshot.point_for_offset(offset + change.end) }, new_text: change.text }
			}
		} else {
			edits << TextEdit{ range: range, new_text: replacement }
		}
	}
	current_buffer := cx.buffers[buffer_id] or { return error('buffer removed during LSP edit conversion') }
	if snapshot.version < current_buffer.version {
		for index, edit in edits {
			mut rebased := edit.clone()
			is_insertion := point_cmp(edit.range.start, edit.range.end) == 0
			rebased.range.start = map_snapshot_anchor(edit.range.start, true, current_buffer.edits.clone(), snapshot.version, current_buffer.version)
			rebased.range.end = map_snapshot_anchor(edit.range.end, is_insertion, current_buffer.edits.clone(), snapshot.version, current_buffer.version)
			edits[index] = rebased
		}
	}
	return edits
}

pub fn (mut local LocalLspStore) deserialize_text_edits(buffer_id u64, edits []TextEdit, push_to_history bool, server_id u64, mut cx LspContext) !Pending[Transaction] {
	converted := local.edits_from_lsp(buffer_id, edits, server_id, none, &cx)!
	return apply_lsp_buffer_edits(buffer_id, converted, push_to_history, mut cx)
}

fn apply_lsp_buffer_edits(buffer_id u64, edits []TextEdit, push_to_history bool, mut cx LspContext) !Pending[Transaction] {
	if edits.len == 0 { return Pending[Transaction]{} }
	buffer := cx.buffers[buffer_id] or { return error('buffer ${buffer_id} not found') }
	mut changed := false
	for edit in edits {
		start := buffer.offset_for_point(edit.range.start)
		end := buffer.offset_for_point(edit.range.end)
		if start > end || buffer.text[start..end] != edit.new_text {
			changed = true
			break
		}
	}
	if !changed { return Pending[Transaction]{} }
	transaction := apply_text_edits(buffer_id, edits, mut cx)!
	if !push_to_history {
		mut current := cx.buffers[buffer_id] or { return error('buffer ${buffer_id} removed during edit') }
		current.undo_transactions = current.undo_transactions.filter(it.id != transaction.id)
		cx.buffers[buffer_id] = current
	}
	return Pending[Transaction]{ value: transaction }
}

pub fn (mut local LocalLspStore) deserialize_workspace_edit(edit WorkspaceEdit, push_to_history bool, server_id u64, mut cx LspContext) !u64 {
	if _ := local.language_server_for_id(server_id) {
	} else {
		return error('language server not found')
	}
	mut operations := []WorkspaceDocumentChange{}
	if document_changes := edit.document_changes {
		operations = document_changes.clone()
	} else if changes := edit.changes {
		for uri, text_edits in changes {
			mut wrapped := []WorkspaceTextEdit{}
			for text_edit in text_edits { wrapped << WorkspaceTextEdit{ edit: text_edit.clone() } }
			operations << WorkspaceDocumentChange{ uri: uri.clone(), edits: wrapped }
		}
	}
	id := cx.allocate_id()
	local.workspace_edit_operations[id] = WorkspaceEditOperation{ id: id, server_id: server_id, push_to_history: push_to_history, operations: operations }
	return id
}

fn find_buffer_for_uri(uri string, cx &LspContext) ?u64 {
	path := lsp_uri_to_path(uri) or { return none }
	for id, buffer in cx.buffers {
		file := buffer.file_snapshot() or { continue }
		if file.abs_path == path { return id }
	}
	return none
}

fn worktree_for_local_path(path string, cx &LspContext) ?ProjectPath {
	mut found := ?ProjectPath(none)
	mut longest := -1
	for id, worktree in cx.worktrees {
		root := worktree.abs_path.trim_right('/')
		if path == root || path.starts_with(root + '/') {
			if root.len > longest {
				longest = root.len
				found = ProjectPath{ worktree_id: id, path: path[root.len..].trim_left('/') }
			}
		}
	}
	return found
}

fn begin_resource_operation(change &WorkspaceDocumentChange, server_id u64, mut cx LspContext) !u64 {
	path := lsp_uri_to_path(change.uri.clone())!
	return match change.kind {
		.create {
			cx.begin_request(server_id, if change.uri.ends_with('/') {
				'host.createDir'
			} else {
				'host.createFile'
			}, json2.encode({
				'path':             path
				'overwrite':        change.overwrite.str()
				'ignore_if_exists': change.ignore_if_exists.str()
			}))
		}
		.rename {
			cx.begin_request(server_id, 'host.rename', json2.encode({
				'source':           path
				'target':           lsp_uri_to_path(change.new_uri.clone())!
				'overwrite':        change.overwrite.str()
				'ignore_if_exists': change.ignore_if_exists.str()
				'create_parents':   'true'
			}))
		}
		.delete {
			cx.begin_request(server_id, if change.uri.ends_with('/') {
				'host.removeDir'
			} else {
				'host.removeFile'
			}, json2.encode({
				'path':                 path
				'recursive':            change.recursive.str()
				'ignore_if_not_exists': change.ignore_if_not_exists.str()
			}))
		}
		.edit { return error('text edit is not a filesystem operation') }
	}
}

pub fn (mut local LocalLspStore) resume_workspace_edit(id u64, mut cx LspContext) !Pending[ProjectTransaction] {
	mut operation := local.workspace_edit_operations[id] or { return error('workspace edit ${id} not found') }
	if operation.stage == .failed { return error(operation.error) }
	for operation.index < operation.operations.len {
		mut change := operation.operations[operation.index].clone()
		match operation.stage {
			.waiting_buffer {
				local.workspace_edit_operations[id] = operation
				return Pending[ProjectTransaction]{}
			}
			.waiting_snippet {
				result := cx.request_result(operation.request_id) or {
					change.edits[operation.snippet_index].snippet_invalid = true
					Pending[string]{ value: 'null' }
				}
				if encoded := result.value {
					if encoded != 'null' {
						change.edits[operation.snippet_index].parsed_snippet = json2.decode[ParsedWorkspaceSnippet](encoded)!
					} else {
						change.edits[operation.snippet_index].snippet_invalid = true
					}
					operation.operations[operation.index] = change
					operation.stage = .next_operation
				} else {
					local.workspace_edit_operations[id] = operation
					return Pending[ProjectTransaction]{}
				}
			}
			.waiting_parent {
				cx.request_result(operation.request_id)!.value or {
					local.workspace_edit_operations[id] = operation
					return Pending[ProjectTransaction]{}
				}
				operation.request_id = begin_resource_operation(&change, operation.server_id, mut cx)!
				operation.stage = .waiting_resource
			}
			.waiting_save {
				cx.request_result(operation.request_id)!.value or {
					local.workspace_edit_operations[id] = operation
					return Pending[ProjectTransaction]{}
				}
				if mut buffer := cx.buffers[operation.active_buffer_id] {
					buffer.saved_text = buffer.text.clone()
					buffer.saved_version = buffer.version
					buffer.dirty = false
					cx.buffers[buffer.id] = buffer
				}
				operation.request_id = begin_resource_operation(&change, operation.server_id, mut cx)!
				operation.stage = .waiting_resource
			}
			.waiting_resource {
				cx.request_result(operation.request_id)!.value or {
					local.workspace_edit_operations[id] = operation
					return Pending[ProjectTransaction]{}
				}
				if change.kind == .rename {
					source_path := lsp_uri_to_path(change.uri.clone())!
					target_path := lsp_uri_to_path(change.new_uri.clone())!
					if source := worktree_for_local_path(source_path.clone(), &cx) {
						if target := worktree_for_local_path(target_path.clone(), &cx) {
							if source.worktree_id == target.worktree_id && cx.worktrees[target.worktree_id].is_local {
								// Preserve entry identity across same-worktree renames.
								operation.request_id = cx.begin_request(operation.server_id, 'host.refreshWorktreeEntry', json2.encode({
									'worktree_id': target.worktree_id.str()
									'target_path': target.path.clone()
									'source_path': source.path.clone()
								}))
								operation.stage = .waiting_refresh
								continue
							}
						}
					}
				}
				operation.index++
				operation.stage = .next_operation
			}
			.waiting_refresh {
				cx.request_result(operation.request_id)!.value or {
					local.workspace_edit_operations[id] = operation
					return Pending[ProjectTransaction]{}
				}
				source_path := lsp_uri_to_path(change.uri.clone())!
				target_path := lsp_uri_to_path(change.new_uri.clone())!
				if source := worktree_for_local_path(source_path.clone(), &cx) {
					if target := worktree_for_local_path(target_path.clone(), &cx) {
						mut worktree := cx.worktrees[source.worktree_id]
						if mut entry := worktree.entries[source.path] {
							worktree.entries.delete(source.path)
							entry.path = target.path.clone()
							worktree.entries[target.path.clone()] = entry
							cx.worktrees[source.worktree_id] = worktree
						}
						for buffer_id, candidate in cx.buffers {
							if candidate.abs_path == source_path {
								mut buffer := candidate.clone()
								buffer.abs_path = target_path.clone()
								buffer.relative_path = target.path.clone()
								if mut file := buffer.file {
									file.abs_path = target_path.clone()
									file.path = target.path.clone()
									buffer.file = file
								}
								cx.buffers[buffer_id] = buffer
							}
						}
					}
				}
				operation.index++
				operation.stage = .next_operation
			}
			.next_operation {
				match change.kind {
					.create {
						path := lsp_uri_to_path(change.uri.clone())!
						parent := os.dir(path)
						operation.request_id = cx.begin_request(operation.server_id, 'host.createDir', json2.encode({
							'path': parent
						}))
						operation.stage = .waiting_parent
					}
					.rename {
						// A rename-symbol edit can leave in-memory text dirty. Save it
						// before renaming, otherwise the old disk content is moved.
						if buffer_id := find_buffer_for_uri(change.uri.clone(), &cx) {
							if cx.buffers[buffer_id].dirty {
								operation.active_buffer_id = buffer_id
								operation.request_id = cx.begin_request(operation.server_id, 'host.saveBuffer', json2.encode({
									'buffer_id': buffer_id.str()
								}))
								operation.stage = .waiting_save
								continue
							}
						}
						operation.request_id = begin_resource_operation(&change, operation.server_id, mut cx)!
						operation.stage = .waiting_resource
					}
					.delete {
						operation.request_id = begin_resource_operation(&change, operation.server_id, mut cx)!
						operation.stage = .waiting_resource
					}
					.edit {
						buffer_id := find_buffer_for_uri(change.uri.clone(), &cx) or {
							operation.stage = .waiting_buffer
							local.workspace_edit_operations[id] = operation
							return Pending[ProjectTransaction]{}
						}
						buffer := cx.buffers[buffer_id]
						mut active := false
						if active_entry := operation.active_entry {
							if file := buffer.file_snapshot() {
								if worktree := cx.worktrees[file.worktree_id] {
									if entry := worktree.entries[file.path] {
										active = entry.id == active_entry
									}
								}
							}
						}
						mut pending_snippet := false
						for snippet_index, wrapped in change.edits {
							if wrapped.is_snippet && !wrapped.snippet_invalid && wrapped.parsed_snippet == none {
								operation.snippet_index = snippet_index
								operation.request_id = cx.begin_request(operation.server_id, 'host.parseSnippet', wrapped.edit.new_text.clone())
								operation.stage = .waiting_snippet
								pending_snippet = true
								break
							}
						}
						if pending_snippet { continue }
						mut edits := []TextEdit{}
						mut snippets := []WorkspaceTextEdit{}
						for wrapped in change.edits {
							if wrapped.snippet_invalid { continue }
							if wrapped.is_snippet {
								parsed := wrapped.parsed_snippet or { continue }
								if active {
									snippets << wrapped.clone()
								} else {
									edit := TextEdit{ range: wrapped.edit.range.clone(), new_text: parsed.text.clone() }
									if edit !in edits { edits << edit }
								}
							} else if wrapped.edit !in edits {
								edits << wrapped.edit.clone()
							}
						}
						if snippets.len > 0 {
							mut has_version := true
							if version := change.version {
								local.buffer_snapshot_for_lsp_version(buffer_id, operation.server_id, version, &cx) or { has_version = false }
							}
							// Only emit when the triggering edit has an identity.
							if has_version {
								if recent := buffer.most_recent_edit {
									cx.emit('snippet_edit', buffer_id, {
										'edits':            json2.encode(snippets)
										'most_recent_edit': recent.str()
									})
								}
							}
						}
						converted := local.edits_from_lsp(buffer_id, edits, operation.server_id, change.version, &cx)!
						applied := apply_lsp_buffer_edits(buffer_id, converted, operation.push_to_history, mut cx)!
						if transaction := applied.value {
							operation.transaction.transactions[buffer_id] = transaction
						}
						operation.index++
						operation.stage = .next_operation
					}
				}
			}
			.complete { return Pending[ProjectTransaction]{ value: operation.transaction } }
			.failed { return error(operation.error) }
		}
	}
	operation.stage = .complete
	transaction := operation.transaction.clone()
	local.workspace_edit_operations[id] = operation
	return Pending[ProjectTransaction]{ value: transaction }
}

pub fn (mut store LspStore) resume_workspace_edit(id u64, mut cx LspContext) !Pending[ProjectTransaction] {
	for {
		mut operation := store.local.workspace_edit_operations[id] or { return error('workspace edit ${id} not found') }
		operation.active_entry = store.active_entry
		if operation.stage == .waiting_buffer {
			change := operation.operations[operation.index]
			if operation.open_request_id == 0 {
				operation.open_request_id = store.open_local_buffer_via_lsp(change.uri.clone(), operation.server_id, mut cx)!
			}
			opened := store.finish_open_local_buffer(operation.open_request_id, mut cx)!
			if buffer_id := opened.value {
				operation.active_buffer_id = buffer_id
				operation.open_request_id = 0
				operation.stage = .next_operation
			} else {
				store.local.workspace_edit_operations[id] = operation
				return Pending[ProjectTransaction]{}
			}
		}
		store.local.workspace_edit_operations[id] = operation
		result := store.local.resume_workspace_edit(id, mut cx)!
		if transaction := result.value { return Pending[ProjectTransaction]{ value: transaction } }
		pending := store.local.workspace_edit_operations[id]
		if pending.stage != .waiting_buffer { return Pending[ProjectTransaction]{} }
	}
	return Pending[ProjectTransaction]{}
}

pub fn (mut store LspStore) on_lsp_workspace_edit(edit WorkspaceEdit, server_id u64, mut cx LspContext) !u64 {
	return store.local.deserialize_workspace_edit(edit, true, server_id, mut cx)
}

pub fn (mut store LspStore) complete_on_lsp_workspace_edit(id u64, mut cx LspContext) !Pending[ApplyWorkspaceEditResponse] {
	transaction := store.resume_workspace_edit(id, mut cx) or {
		cx.log(err.msg())
		return Pending[ApplyWorkspaceEditResponse]{ value: ApplyWorkspaceEditResponse{ applied: true } }
	}
	if applied := transaction.value {
		operation := store.local.workspace_edit_operations[id]
		cx.emit('workspace_edit_applied', store.id, {
			'transaction': json2.encode(applied.clone())
		})
		store.local.last_workspace_edits_by_language_server[operation.server_id] = applied
		return Pending[ApplyWorkspaceEditResponse]{ value: ApplyWorkspaceEditResponse{ applied: true } }
	}
	return Pending[ApplyWorkspaceEditResponse]{}
}
