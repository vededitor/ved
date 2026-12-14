// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

pub fn (mut self Workspace) open_workspace_for_paths(mode OpenMode, paths []string, mut window Window, mut cx WorkspaceContext) !u64 {
	mut open_mode := mode
	if !self.project.via_collab && self.project.worktrees.len == 0 && !self.items().any(it.dirty) {
		open_mode = .activate
	}
	result := open_paths(paths, self.app_state.clone(), OpenOptions{ requesting_window: if window.multi_workspace {
		?u64(window.id)
	} else {
		?u64(none)
	}, open_mode: open_mode, workspace_matching: if open_mode == .new_window {
		WorkspaceMatching.none
	} else {
		WorkspaceMatching.match_exact
	} }, mut cx)!
	return result.workspace_id
}

pub fn (mut self Workspace) open_paths(paths []string, options OpenOptions, pane ?u64, mut window Window, mut cx WorkspaceContext) []PathOpenResult {
	mut indexed := []IndexedOpenPath{}
	for index, path in paths { indexed << IndexedOpenPath{ index: index, path: path.clone() } }
	// Add parent worktrees before their children while preserving caller order.
	indexed.sort(a.path < b.path)
	mut results := []PathOpenResult{len: paths.len}
	mut has_pending := false
	for request in indexed {
		path := request.path
		mut result := PathOpenResult{ path: path.clone() }
		metadata := self.path_metadata(path)
		visibility := options.visible or { OpenVisible.none }
		if metadata.error != '' && visibility in [.only_files, .only_directories] {
			cx.emit('log.error', self.id, {
				'message': metadata.error
			})
			results[request.index] = result
			continue
		}
		visible := match visibility {
			.all { true }
			.none { false }
			.only_files { !metadata.is_dir }
			.only_directories { metadata.is_dir }
		}
		project_path := project_path_for_path(mut self.project, path, visible, mut cx) or {
			result.error = err.msg()
			result.pending = result.error == 'worktree creation pending'
			has_pending = has_pending || result.pending
			results[request.index] = result
			continue
		}
		mut is_directory := metadata.is_dir
		if tree := self.project.worktree_for_id(project_path.worktree_id) {
			if entry := tree.entry_for_path(project_path.path) {
				is_directory = entry.is_dir
			} else if !tree.local {
				is_directory = false
			}
		}
		if is_directory {
			// Directory opens do not race to choose the project panel's active entry.
			result.directory = true
		} else {
			item := self.open_path(project_path, pane, options.focus or { true }, mut window, mut cx) or {
				result.error = err.msg()
				result.pending = result.error == 'project item load pending'
				has_pending = has_pending || result.pending
				results[request.index] = result
				continue
			}
			result.item = item
		}
		results[request.index] = result
	}
	if has_pending {
		id := cx.allocate_id()
		self.item_ops.open_batches[id] = PendingOpenBatch{ id: id, paths: paths.clone(), options: options.clone(), pane_id: pane, results: results.clone() }
		cx.emit('workspace.open_paths_pending', self.id, {
			'batch_id': id.str()
		})
	} else {
		self.select_open_paths_winner(paths, options, mut cx)
	}
	return results.clone()
}

struct IndexedOpenPath implements IClone {
	index int
	path  string
}

fn (self &Workspace) path_metadata(path &string) PathMetadata {
	if metadata := self.project.metadata[*path] { return metadata.clone() }
	if project_path := self.project.project_path_for_absolute_path(path) {
		if tree := self.project.worktree_for_id(project_path.worktree_id) {
			if entry := tree.entry_for_path(project_path.path) {
				return PathMetadata{ exists: true, is_dir: entry.is_dir }
			}
		}
	}
	return PathMetadata{}
}

fn (mut self Workspace) select_open_paths_winner(paths []string, options OpenOptions, mut cx WorkspaceContext) {
	// The abstract filesystem decides the winner. Prefer the last file; if there
	// are no files, retain the last directory. Emit once after every open settles.
	mut winner := ''
	mut winner_is_dir := false
	for index := paths.len - 1; index >= 0; index-- {
		path := paths[index]
		metadata := self.path_metadata(path)
		if metadata.exists && metadata.error == '' {
			if !metadata.is_dir {
				winner = path.clone()
				winner_is_dir = false
				break
			}
			if winner == '' {
				winner = path.clone()
				winner_is_dir = true
			}
		} else if winner == '' {
			winner = path.clone()
			winner_is_dir = false
		}
	}
	if winner == '' { return }
	visibility := options.visible or { OpenVisible.none }
	visible := match visibility {
		.all { true }
		.none { false }
		.only_files { !winner_is_dir }
		.only_directories { winner_is_dir }
	}
	path := project_path_for_path(mut self.project, winner, visible, mut cx) or { return }
	if tree := self.project.worktree_for_id(path.worktree_id) {
		if entry := tree.entry_for_path(path.path) {
			self.project.active_entry_id = entry.id
			cx.emit('project.active_entry_changed', self.project.id, {
				'entry_id': entry.id.str()
			})
		}
	}
}

pub fn project_path_for_path(mut project Project, absolute string, visible bool, mut cx WorkspaceContext) !ProjectPath {
	if path := project.project_path_for_absolute_path(absolute) {
		for mut tree in project.worktrees {
			if tree.id == path.worktree_id && visible { tree.visible = true }
		}
		return path
	}
	cx.emit('project.find_or_create_worktree', project.id, {
		'path':    absolute
		'visible': visible.str()
	})
	return error('worktree creation pending')
}

pub fn (mut self Workspace) complete_worktree_creation(tree Worktree, mut window Window, mut cx WorkspaceContext) {
	mut existing := -1
	for index, current in self.project.worktrees {
		if current.id == tree.id {
			existing = index
			break
		}
	}
	if existing >= 0 {
		self.project.worktrees[existing] = tree.clone()
	} else {
		self.project.worktrees << tree.clone()
	}
	self.resume_open_batches(mut window, mut cx)
	self.resume_navigation_fallbacks(mut window, mut cx)
}

fn (mut self Workspace) resume_open_batches(mut window Window, mut cx WorkspaceContext) {
	ids := self.item_ops.open_batches.keys()
	for id in ids {
		mut batch := self.item_ops.open_batches[id] or { continue }
		if batch.completed { continue }
		mut pending := false
		for index, previous in batch.results {
			if !previous.pending { continue }
			path := batch.paths[index]
			project_path := self.project.project_path_for_absolute_path(path) or {
				pending = true
				continue
			}
			metadata := self.path_metadata(path)
			if metadata.exists && metadata.is_dir {
				batch.results[index] = PathOpenResult{ path: path.clone(), directory: true }
				continue
			}
			item := self.open_path(project_path, batch.pane_id, batch.options.focus or { true }, mut window, mut cx) or {
				message := err.msg()
				is_pending := message == 'project item load pending'
				batch.results[index] = PathOpenResult{ path: path.clone(), error: message, pending: is_pending }
				pending = pending || is_pending
				continue
			}
			batch.results[index] = PathOpenResult{ path: path.clone(), item: item }
		}
		batch.completed = !pending
		self.item_ops.open_batches[id] = batch.clone()
		if !pending {
			self.select_open_paths_winner(batch.paths, batch.options, mut cx)
			cx.emit('workspace.open_paths_completed', self.id, {
				'batch_id': id.str()
			})
		}
	}
}

pub struct ResolvedPath implements IClone {
pub mut:
	project_path  ?ProjectPath
	absolute_path string
}

pub fn (mut self Workspace) open_resolved_path(path ResolvedPath, mut window Window, mut cx WorkspaceContext) !Item {
	if project_path := path.project_path {
		return self.open_path(project_path, none, true, mut window, mut cx)
	}
	return self.open_abs_path(path.absolute_path, OpenOptions{ visible: .none }, mut window, mut cx)
}

pub fn (self &Workspace) absolute_path_of_worktree(worktree_id u64) ?string {
	// TODO: choose between the worktree's absolute path and root directory.
	if tree := self.project.worktree_for_id(worktree_id) { return tree.abs_path.clone() }
	return none
}

pub fn (mut self Workspace) add_folder_to_project(mut window Window, mut cx WorkspaceContext) ?u64 {
	if self.project.via_collab {
		cx.emit('workspace.show_error', self.id, {
			'message': "You cannot add folders to someone else's project"
		})
		return none
	}
	id := self.prompt_for_open_path(PathPromptOptions{ directories: true, multiple: true }, self.project.local, .select_path, mut window, mut cx)
	cx.emit('workspace.await_add_folder_prompt', self.id, {
		'prompt_id': id.str()
	})
	return id
}

pub fn (mut self Workspace) complete_add_folder_prompt(prompt_id u64, mut window Window, mut cx WorkspaceContext) []PathOpenResult {
	prompt := self.item_ops.prompts[prompt_id] or { return [] }
	if !prompt.completed || prompt.cancelled { return [] }
	return self.open_paths(prompt.paths, OpenOptions{ visible: .all }, none, mut window, mut cx)
}

pub fn (mut self Workspace) open_abs_path(path string, options OpenOptions, mut window Window, mut cx WorkspaceContext) !Item {
	results := self.open_paths([path.clone()], options, none, mut window, mut cx)
	if results.len != 1 {
		return error('open abs path ${path} task returned incorrect number of results')
	}
	result := results[0]
	if result.error != '' { return error(result.error) }
	if item := result.item { return item }
	return error('open abs path ${path} task returned None')
}

pub fn (mut self Workspace) split_abs_path(path string, visible bool, mut window Window, mut cx WorkspaceContext) !Item {
	project_path := project_path_for_path(mut self.project, path, visible, mut cx)!
	return self.split_path(project_path, mut window, mut cx)
}

// An explicit pane restricts reuse to that pane. Without one, reveal_if_open
// may reuse a matching singleton in another center pane.
pub fn (mut self Workspace) open_path(path ProjectPath, pane_id ?u64, focus_item bool, mut window Window, mut cx WorkspaceContext) !Item {
	return self.open_path_preview(path, pane_id, focus_item, false, true, mut window, mut cx)
}

pub fn (mut self Workspace) open_path_preview(path ProjectPath, pane_id ?u64, focus_item bool, allow_preview bool, activate bool, mut window Window, mut cx WorkspaceContext) !Item {
	reveal := pane_id == none && self.item_ops.reveal_if_open
	requested := pane_id or { self.last_active_center_pane or {
		if self.panes.len == 0 { return error('There must be an active pane') }
		self.panes[0].id
	} }
	loaded := self.load_path(path, mut window, mut cx) or {
		if err.msg() == 'project item load pending' {
			self.item_ops.opens << PendingOpen{ path: path.clone(), pane_id: requested, focus_item: focus_item, allow_preview: allow_preview, activate: activate, reveal_if_open: reveal }
		}
		return err
	}
	mut target := requested
	if reveal {
		if found := self.pane_containing_project_item(requested, loaded.entry_id, path) {
			target = found.id
		}
	}
	return self.open_loaded_item(target, path, loaded, focus_item, allow_preview, activate, mut window, mut cx)
}

pub fn (self &Workspace) pane_containing_project_item(requested u64, entry_id ?u64, path &ProjectPath) ?Pane {
	if pane := self.pane_for_entity_id(requested) {
		if pane_contains_path(pane, entry_id, path) { return pane }
	}
	for pane in self.panes {
		if pane.id != requested && pane_contains_path(pane, entry_id, path) { return pane.clone() }
	}
	return none
}

fn pane_contains_path(pane &Pane, entry_id ?u64, path &ProjectPath) bool {
	for item in pane.items {
		if !item.singleton { continue }
		if id := entry_id {
			if item.entry_ids == [id] { return true }
		} else {
			if candidate := item.project_path {
				if candidate == path { return true }
			}
		}
	}
	return false
}

pub fn (mut self Workspace) load_path(path &ProjectPath, mut window Window, mut cx WorkspaceContext) !LoadedProjectItem {
	registry := cx.project_item_registry.clone()
	return registry.open_path(self.project, path.clone(), mut window, mut cx)
}

pub fn (mut self Workspace) complete_load_path(path &ProjectPath, loaded LoadedProjectItem, mut window Window, mut cx WorkspaceContext) {
	self.project.path_loads[path.key()] = loaded.clone()
	mut pending := self.item_ops.opens.clone()
	self.item_ops.opens.clear()
	for operation in pending {
		if operation.path != path {
			self.item_ops.opens << operation
			continue
		}
		if entry := operation.navigation {
			item := if loaded.error == '' { ?Item(loaded.item.clone()) } else { ?Item(none) }
			self.complete_history_load(operation.pane_id, entry, operation.navigation_mode, item, loaded.error, mut window, mut cx)
			continue
		}
		if loaded.error != '' {
			if operation.fallback_url != '' {
				cx.emit('app.open_url', self.id, {
					'url': operation.fallback_url
				})
			}
			continue
		}
		mut target := operation.pane_id
		if operation.split {
			target = self.split_pane(target, operation.direction, mut window, mut cx)
		} else if operation.reveal_if_open {
			if pane := self.pane_containing_project_item(target, loaded.entry_id, path) {
				target = pane.id
			}
		}
		self.open_loaded_item(target, path, loaded, operation.focus_item, operation.allow_preview, operation.activate, mut window, mut cx) or {}
	}
	self.resume_open_batches(mut window, mut cx)
	self.resume_navigation_fallbacks(mut window, mut cx)
	if self.item_ops.readme_pending { self.advance_readme(mut window, mut cx) }
}

fn (mut self Workspace) open_loaded_item(pane_id u64, path ProjectPath, loaded LoadedProjectItem, focus_item bool, allow_preview bool, activate bool, mut window Window, mut cx WorkspaceContext) !Item {
	index := self.pane_index(pane_id) or { return error('pane was dropped') }
	for item_index, item in self.panes[index].items {
		mut matches := false
		if entry_id := loaded.entry_id {
			matches = item.singleton && item.entry_ids == [entry_id]
		} else if candidate := item.project_path {
			matches = item.singleton && candidate == path
		}
		if matches {
			self.activate_pane_item(index, item_index, activate, focus_item, mut window, mut cx)
			if !allow_preview { self.panes[index].items[item_index].preview = false }
			return self.panes[index].items[item_index].clone()
		}
	}
	mut item := loaded.item.clone()
	if item.id == 0 { item.id = cx.allocate_id() }
	if item.focus_id == 0 { item.focus_id = item.id }
	item.project_path = path.clone()
	if item.singleton { item.single_file_path = path.clone() }
	if entry_id := loaded.entry_id { item.entry_ids = [entry_id] }
	item.preview = allow_preview
	mut destination := ?int(none)
	if allow_preview {
		for item_index, existing in self.panes[index].items {
			if existing.preview && !existing.dirty && !existing.pinned {
				self.panes_by_item.delete(existing.id)
				self.panes[index].items.delete(item_index)
				destination = item_index
				break
			}
		}
	}
	self.add_item(pane_id, item.clone(), destination, activate, focus_item, mut window, mut cx)
	return item
}

pub fn (mut self Workspace) open_url_or_file(url_or_path string, base_path ?string, mut window Window, mut cx WorkspaceContext) {
	if colon := url_or_path.index(':') {
		scheme := url_or_path[..colon].to_lower()
		if colon > 0 && scheme[0] >= `a` && scheme[0] <= `z` && scheme.bytes().all((it >= `a` && it <= `z`) || (it >= `0` && it <= `9`) || it in [
			`+`,
			`-`,
			`.`,
		]) {
			if scheme == 'file' {
				mut path := url_or_path[colon + 1..].clone()
				if path.starts_with('//') {
					path = path[2..].clone()
					if slash := path.index('/') { path = path[slash..].clone() }
				}
				self.open_link_path(path, url_or_path, mut window, mut cx)
			} else {
				cx.emit('app.open_url', self.id, {
					'url': url_or_path
				})
			}
			return
		}
	}
	// Non-URLs are paths. Absolute paths take precedence over base/worktree lookup.
	if is_absolute_project_path(url_or_path) {
		self.open_link_path(url_or_path, url_or_path, mut window, mut cx)
		return
	}
	mut from_base := ?string(none)
	if base := base_path {
		resolved := path_join(base, url_or_path)
		if self.project.local {
			if self.path_metadata(resolved).exists {
				self.open_link_path(resolved, url_or_path, mut window, mut cx)
				return
			}
		} else {
			from_base = resolved
		}
	}
	mut project_path := ?ProjectPath(none)
	if path := from_base { project_path = self.project.project_path_for_absolute_path(path) }
	if project_path == none {
		for tree in self.project.worktrees {
			if tree.visible {
				if _ := tree.entry_for_path(url_or_path) {
					project_path = ProjectPath{ worktree_id: tree.id, path: url_or_path.clone() }
					break
				}
			}
		}
	}
	if path := project_path {
		self.open_path(path.clone(), none, true, mut window, mut cx) or {
			if err.msg() == 'project item load pending' {
				self.attach_url_fallback(path, url_or_path)
			} else {
				cx.emit('app.open_url', self.id, {
					'url': url_or_path
				})
			}
		}
		return
	}
	// The OS may handle a path or URI which project resolution could not resolve.
	cx.emit('app.open_url', self.id, {
		'url': url_or_path
	})
}

fn is_absolute_project_path(path string) bool {
	return path.starts_with('/') || path.starts_with('\\') || (path.len >= 3 && path[1] == `:` && path[2] in [
		`/`,
		`\\`,
	])
}

fn (mut self Workspace) attach_url_fallback(path ProjectPath, url string) {
	for mut pending in self.item_ops.opens {
		if pending.path == path { pending.fallback_url = url.clone() }
	}
}

fn (mut self Workspace) open_link_path(path string, url string, mut window Window, mut cx WorkspaceContext) {
	self.open_abs_path(path.clone(), OpenOptions{ visible: .none }, mut window, mut cx) or {
		if err.msg() == 'project item load pending' {
			if project_path := self.project.project_path_for_absolute_path(path) {
				self.attach_url_fallback(project_path, url)
			}
		} else {
			cx.emit('app.open_url', self.id, {
				'url': url
			})
		}
	}
}

pub fn (mut self Workspace) split_path(path ProjectPath, mut window Window, mut cx WorkspaceContext) !Item {
	return self.split_path_preview(path, false, none, mut window, mut cx)
}

pub fn (mut self Workspace) split_path_preview(path ProjectPath, allow_preview bool, direction ?SplitDirection, mut window Window, mut cx WorkspaceContext) !Item {
	pane_id := self.last_active_center_pane or {
		if self.panes.len == 0 { return error('There must be an active pane') }
		self.panes[0].id
	}
	if self.center.pane_ids.len == 1 {
		if pane := self.pane_for_entity_id(self.center.pane_ids[0]) {
			if pane.items.len == 0 {
				return self.open_path(path, pane_id, true, mut window, mut cx)
			}
		}
	}
	loaded := self.load_path(path, mut window, mut cx) or {
		if err.msg() == 'project item load pending' {
			self.item_ops.opens << PendingOpen{ path: path.clone(), pane_id: pane_id, focus_item: true, allow_preview: allow_preview, activate: true, split: true, direction: direction or { SplitDirection.right } }
		}
		return err
	}
	if _ := self.pane_index(pane_id) {} else { return error('pane was dropped') }
	new_pane := self.split_pane(pane_id, direction or { SplitDirection.right }, mut window, mut cx)
	return self.open_loaded_item(new_pane, path, loaded, true, allow_preview, true, mut window, mut cx)
}

pub fn (mut self Workspace) open_readme(mut window Window, mut cx WorkspaceContext) {
	if !self.item_ops.on_new_window_readme || self.items().len > 0 { return }
	self.item_ops.readme_candidates.clear()
	for tree in self.project.worktrees {
		if !tree.visible { continue }
		for name in ['README.md', 'readme.md', 'Readme.md', 'README', 'readme', 'Readme', 'README.txt',
			'readme.txt', 'Readme.txt'] {
			self.item_ops.readme_candidates << ProjectPath{ worktree_id: tree.id, path: name }
		}
	}
	self.item_ops.readme_pending = true
	self.item_ops.readme_index = 0
	self.item_ops.readme_pane_id = self.active_pane_id
	self.advance_readme(mut window, mut cx)
}

fn (mut self Workspace) advance_readme(mut window Window, mut cx WorkspaceContext) {
	for self.item_ops.readme_index < self.item_ops.readme_candidates.len {
		if !self.item_ops.on_new_window_readme || self.items().len > 0 {
			self.item_ops.readme_pending = false
			return
		}
		path := self.item_ops.readme_candidates[self.item_ops.readme_index].clone()
		absolute := self.project.absolute_path(path) or {
			self.item_ops.readme_index++
			continue
		}
		metadata := self.path_metadata(absolute)
		if !metadata.exists || metadata.is_dir {
			self.item_ops.readme_index++
			continue
		}
		if _ := self.pane_index(self.item_ops.readme_pane_id) {
		} else {
			self.item_ops.readme_pending = false
			return
		}
		loaded := self.load_path(path, mut window, mut cx) or {
			if err.msg() == 'project item load pending' { return }
			cx.emit('log.debug', self.id, {
				'message': 'Skipping README candidate ${path.path}: ${err.msg()}'
			})
			self.item_ops.readme_index++
			continue
		}
		focus := self.owns_window_chrome()
		self.open_loaded_item(self.item_ops.readme_pane_id, path, loaded, focus, true, true, mut window, mut cx) or {}
		self.item_ops.readme_pending = false
		return
	}
	self.item_ops.readme_pending = false
}
