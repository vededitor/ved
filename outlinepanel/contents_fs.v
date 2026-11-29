// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

import math

struct DirectoryRecord implements IClone {
mut:
	project_path ContentsProjectPath
	entry        FsEntryPath
}

pub fn (mut panel OutlinePanel) update_fs_entries(active_editor u64, debounce ?u64, mut window Window, mut cx OutlineContext) {
	if !panel.active || (debounce != none && panel.fs_entries_update_pending) { return }
	if old := panel.contents.fs_task() {
		if waiting := old.waiting {
			cx.emit(HostEffect{ kind: 'task.cancel', id: waiting, panel_id: panel.id })
		}
	}
	panel.fs_entries_update_pending = true
	mut op := FsUpdateOperation{ id: cx.allocate_id(), editor_id: active_editor, debounce: debounce }
	if delay := debounce {
		op.waiting = cx.request(HostRequest{ kind: 'timer', panel_id: panel.id, window_id: window.id, number: f64(delay) })
	}
	panel.contents.fs_update = op.clone()
	panel.fs_entries_update_task = op.id
}

fn (mut panel OutlinePanel) advance_fs_entries(mut window Window, mut cx OutlineContext) {
	op := panel.contents.fs_task() or { return }
	if waiting := op.waiting {
		reply := cx.take_reply(waiting) or { return }
		if reply.cancelled || reply.failure != none {
			panel.contents.fs_update = none
			panel.fs_entries_update_task = none
			panel.fs_entries_update_pending = false
			return
		}
	}
	panel.fs_entries_update_pending = false
	editor := cx.editor(op.editor_id) or {
		panel.contents.fs_update = none
		panel.fs_entries_update_task = none
		return
	}
	collected := panel.collect_fs_entries(&editor, &cx) or {
		panel.contents.fs_update = none
		panel.fs_entries_update_task = none
		cx.emit(HostEffect{ kind: 'log.error', panel_id: panel.id, message: err.msg() })
		return
	}
	panel.contents.fs_update = none
	panel.fs_entries_update_task = none
	panel.new_entries_for_fs_update.clear()
	panel.buffers = collected.buffers.clone()
	panel.collapsed_entries = collected.collapsed_entries.clone()
	panel.unfolded_dirs = collected.unfolded_dirs.clone()
	panel.fs_entries = collected.entries.clone()
	panel.fs_children_count = collected.children_count.clone()
	panel.update_non_fs_items(mut window, mut cx)
	if panel.buffers_to_fetch(&cx).len == 0 {
		panel.update_cached_entries(op.debounce, mut window, mut cx)
	}
	cx.notify()
}

fn (panel &OutlinePanel) collect_fs_entries(editor &EditorSnapshot, cx &OutlineContext) !FsCollection {
	mut order := []u64{}
	mut buffer_excerpts := map[u64]BufferExcerpts{}
	mut new_buffers := map[u64]BufferOutlines{}
	for excerpt in editor.buffer.excerpts {
		buffer_id := excerpt.context.start.buffer_id
		buffer := editor.buffer.buffer_for_id(buffer_id) or { continue }
		if buffer_id !in buffer_excerpts {
			mut record := BufferExcerpts{
				is_new:    buffer_id in panel.new_entries_for_fs_update || buffer_id !in panel.buffers
				is_folded: editor.folded_buffers[buffer_id]
			}
			if file := (&buffer).file {
				if file.is_project {
					status := if supplied := cx.buffer_git_status[buffer_id] {
						?FileStatus(supplied)
					} else {
						?FileStatus(none)
					}
					record.is_deleted = is_deleted_file(&file, status, cx.buffer_base_text_exists[buffer_id])
					worktree := cx.worktree(file.worktree_id) or { return error('missing captured worktree snapshot ${file.worktree_id}') }
					indexed := if id := file.project_entry_id {
						worktree.entry_for_id(id)
					} else {
						none
					}
					if indexed != none || record.is_deleted {
						summary := if value := status {
							GitSummary(value.summary())
						} else {
							GitSummary{}
						}
						record.file = FsBufferFile{
							worktree: worktree.clone()
							entry:    FsEntryPath{
								path:        file.path.clone()
								git_summary: summary
								is_ignored:  if entry := indexed {
									entry.is_ignored
								} else {
									false
								}
							}
						}
					}
				}
			}
			order << buffer_id
			buffer_excerpts[buffer_id] = record.clone()
		}
		mut record := contents_u64_value(&buffer_excerpts, buffer_id) or { return error('missing buffer excerpts') }
		record.excerpts << excerpt
		buffer_excerpts[buffer_id] = record.clone()
		mut outline_buffer := if existing := contents_u64_value(&new_buffers, buffer_id) {
			existing.clone()
		} else {
			previous := panel.buffer_outlines(buffer_id) or { BufferOutlines{} }
			BufferOutlines{
				outlines: if previous.outlines.kind == .outlines {
					previous.outlines.clone()
				} else {
					OutlineState{}
				}
			}
		}
		outline_buffer.excerpts << excerpt
		new_buffers[buffer_id] = outline_buffer.clone()
	}

	mut entries := []FsEntry{}
	mut directories := map[string]DirectoryRecord{}
	mut parent_paths := []ContentsProjectPath{}
	mut collapsed := panel.collapsed_entries.clone()
	mut unfolded := panel.unfolded_dirs.clone()
	for buffer_id in order {
		buffer := contents_u64_value(&buffer_excerpts, buffer_id) or { return error('missing buffer excerpts') }
		collapsed_entry := if file := (&buffer).file {
			CollapsedEntry{ kind: .file, worktree_id: file.worktree.id, buffer_id: buffer_id }
		} else {
			CollapsedEntry{ kind: .external_file, buffer_id: buffer_id }
		}
		if buffer.is_folded {
			collapsed[collapsed_entry.key()] = collapsed_entry.clone()
		} else if buffer.is_new {
			collapsed.delete(collapsed_entry.key())
		}
		file := (&buffer).file or {
			parent_paths.clear()
			entries << FsEntry{ kind: .external_file, external_file: FsEntryExternalFile{ buffer_id: buffer_id, excerpts: buffer.excerpts.clone() } }
			continue
		}
		worktree_id := file.worktree.id
		ancestors := contents_ancestor_directories(file.entry.path)
		mut shared_depth := 0
		if parent_paths.len > 0 && ancestors.len > 0 && parent_paths.last().worktree_id == worktree_id {
			left := contents_components(parent_paths.last().path)
			right := contents_components(ancestors.last())
			for i in 0 .. math.min(left.len, right.len) {
				if left[i] != right[i] { break }
				shared_depth++
			}
			shared_depth++
		}
		if shared_depth < parent_paths.len { parent_paths = parent_paths[..shared_depth].clone() }
		for depth, path in ancestors {
			ancestor := if depth < parent_paths.len {
				parent_paths[depth].clone()
			} else {
				ContentsProjectPath{ worktree_id: worktree_id, path: path.clone() }
			}
			if buffer.is_new {
				collapsed.delete(CollapsedEntry{ kind: .dir, worktree_id: worktree_id, path: ancestor.path.clone() }.key())
			}
			if depth < shared_depth { continue }
			key := contents_directory_key(worktree_id, ancestor.path.clone())
			mut directory := if existing := contents_string_value(&directories, key.clone()) {
				existing.entry.clone()
			} else {
				FsEntryPath{ path: ancestor.path.clone() }
			}
			if key !in directories {
				if indexed := file.worktree.entry_for_path(ancestor.path.clone()) {
					if indexed.is_dir {
						directory.git_summary = cx.directory_git_summary(worktree_id, ancestor.path.clone())
						directory.is_ignored = indexed.is_ignored
					}
				}
				directories[key.clone()] = DirectoryRecord{ project_path: ancestor.clone(), entry: directory.clone() }
			}
			entries << FsEntry{ kind: .directory, directory: FsEntryDirectory{ worktree_id: worktree_id, first_buffer_id: buffer_id, entry: directory.clone() } }
			parent_paths << ancestor.clone()
		}
		entries << FsEntry{ kind: .file, file: FsEntryFile{ worktree_id: worktree_id, entry: file.entry.clone(), buffer_id: buffer_id, excerpts: buffer.excerpts.clone(), is_deleted: buffer.is_deleted } }
	}
	for key in collapsed.keys() {
		entry := contents_string_value(&collapsed, key.clone()) or { continue }
		if entry.kind == .dir && contents_directory_key(entry.worktree_id, entry.path) !in directories {
			collapsed.delete(key)
		}
	}
	for worktree_id in unfolded.keys() {
		paths := contents_u64_value(&unfolded, worktree_id) or { continue }
		mut retained := []string{}
		for path in paths {
			if contents_directory_key(worktree_id, path.clone()) in directories {
				retained << path.clone()
			}
		}
		if retained.len == 0 {
			unfolded.delete(worktree_id)
		} else {
			unfolded[worktree_id] = retained.clone()
		}
	}
	mut children := map[u64]map[string]FsChildren{}
	for key in directories.keys() {
		directory := contents_string_value(&directories, key) or { continue }
		if parent := contents_parent(directory.project_path.path) {
			mut by_path := if current := contents_u64_value(&children, directory.project_path.worktree_id) {
				current.clone()
			} else {
				map[string]FsChildren{}
			}
			mut count := by_path[parent]
			count.dirs++
			by_path[parent] = count
			children[directory.project_path.worktree_id] = by_path.clone()
		}
	}
	for entry in entries {
		if entry.kind == .file {
			if parent := contents_parent(entry.file.entry.path) {
				mut by_path := if current := contents_u64_value(&children, entry.file.worktree_id) {
					current.clone()
				} else {
					map[string]FsChildren{}
				}
				mut count := by_path[parent]
				count.files++
				by_path[parent] = count
				children[entry.file.worktree_id] = by_path.clone()
			}
		}
	}
	if cx.settings.auto_fold_dirs {
		for entry in entries {
			if entry.kind != .directory { continue }
			directory := entry.directory.clone()
			mut paths := if current := contents_u64_value(&unfolded, directory.worktree_id) {
				current.clone()
			} else {
				[]string{}
			}
			count := if counts := contents_u64_value(&children, directory.worktree_id) {
				counts[directory.entry.path]
			} else {
				FsChildren{}
			}
			parent_unfolded := if parent := contents_parent(directory.entry.path) {
				parent in paths
			} else {
				true
			}
			if directory.entry.path.len == 0 || !count.may_be_fold_part() || (count.dirs == 0 && parent_unfolded) {
				if directory.entry.path !in paths { paths << directory.entry.path.clone() }
			}
			unfolded[directory.worktree_id] = paths.clone()
		}
	}
	return FsCollection{ buffers: new_buffers, entries: entries, children_count: children, collapsed_entries: collapsed, unfolded_dirs: unfolded }
}
