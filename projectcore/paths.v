// SPDX-License-Identifier: GPL-3.0-or-later
module projectcore

fn (tree &Worktree) entry_for_path(path &string) ?Entry {
	for entry in tree.entries { if entry.path == *path { return entry.clone() } }
	return none
}

fn (tree &Worktree) entry_for_id(id u64) ?Entry {
	for entry in tree.entries { if entry.id == id { return entry.clone() } }
	return none
}

fn (tree &Worktree) is_path_ignored(path &string) bool {
	for prefix in tree.ignored_paths { if path_starts_with(path, &prefix, .unix) { return true } }
	if entry := tree.entry_for_path(path) { return entry.ignored }
	return false
}

pub fn (project &Project) path_style() PathStyle {
	reply := project.call(.worktree, .path_style, NativeRequest{}) or { panic(err.msg()) }
	return if reply.flag { PathStyle.windows } else { PathStyle.unix }
}

// project.rs adapted L2511:C103
// Collect all worktrees, including ones that don't appear in the project panel
// end project.rs adapted L2511:C103
pub fn (project &Project) worktrees() []Worktree {
	reply := project.call(.worktree, .worktrees, NativeRequest{}) or { panic(err.msg()) }
	return reply.worktrees.clone()
}

// project.rs adapted L2520:C104
// Collect all user-visible worktrees, the ones that appear in the project panel.
// end project.rs adapted L2520:C104
pub fn (project &Project) visible_worktrees() []Worktree {
	mut result := []Worktree{}
	for tree in project.worktrees() { if tree.visible { result << tree.clone() } }
	return result
}

pub fn (project &Project) worktree_for_id(id u64) ?Worktree {
	for tree in project.worktrees() { if tree.id == id { return tree.clone() } }
	return none
}

pub fn (project &Project) worktree_for_entry(entry_id u64) ?Worktree {
	for tree in project.worktrees() { if _ := tree.entry_for_id(entry_id) { return tree.clone() } }
	return none
}

pub fn (project &Project) worktree_id_for_entry(entry_id u64) Number {
	if tree := project.worktree_for_entry(entry_id) { return some_number(tree.id) }
	return Number{}
}

pub fn (project &Project) worktree_for_root_name(root_name &string) ?Worktree {
	for tree in project.visible_worktrees() {
		if tree.root_name == *root_name { return tree.clone() }
	}
	return none
}

pub fn (project &Project) worktree_root_names() []string {
	mut names := []string{}
	for tree in project.visible_worktrees() { names << tree.root_name.clone() }
	return names
}

// project.rs adapted L2605:C105
// Checks if the entry is the root of a worktree.
// end project.rs adapted L2605:C105
pub fn (project &Project) entry_is_worktree_root(entry_id u64) bool {
	if tree := project.worktree_for_entry(entry_id) {
		return tree.root_entry_id.present && tree.root_entry_id.value == entry_id
	}
	return false
}

pub fn Project.default_visible_worktree_paths(worktrees &[]Worktree) []string {
	mut directories := []string{}
	mut files := []string{}
	for tree in worktrees {
		if !tree.visible { continue }
		if tree.root_is_file {
			if parent := parent_path(&tree.abs_path, tree.path_style) { files << parent }
		} else {
			directories << tree.abs_path.clone()
		}
	}
	directories << files
	return directories
}

pub fn (project &Project) default_path_list() ![]string {
	trees := project.worktrees()
	roots := Project.default_visible_worktree_paths(&trees)
	if roots.len > 0 { return roots }
	home := project.call(.filesystem, .home_dir, NativeRequest{})!
	return [home.text.clone()]
}

pub fn (project &Project) worktree_paths() WorktreePaths {
	reply := project.call(.worktree, .paths, NativeRequest{}) or { panic(err.msg()) }
	return reply.worktree_paths.clone()
}

pub fn (mut project Project) emit_group_key_changed_if_needed() {
	next := project.worktree_paths()
	if next != project.last_worktree_paths {
		old := project.last_worktree_paths.clone()
		project.last_worktree_paths = next
		project.emit(Event{ kind: .worktree_paths_changed, worktree_paths: old })
	}
}

// project.rs adapted L2656:C106
// Don't exclude the worktree root itself, only actual subdirectories
// end project.rs adapted L2656:C106
// project.rs adapted L2658:C107
// Gitignored subtrees aren't scanned, so their contents don't
// end project.rs adapted L2658:C107
// project.rs adapted L2659:C108
// meaningfully belong to this project (e.g. nested checkouts
// end project.rs adapted L2659:C108
// project.rs adapted L2660:C109
// in an ignored directory). Treat such paths as not contained
// end project.rs adapted L2660:C109
// project.rs adapted L2661:C110
// so opening them behaves like opening an unrelated path.
// end project.rs adapted L2661:C110
pub fn (project &Project) visibility_for_path(path &string, exclude_sub_dirs bool) Flag {
	style := project.path_style()
	mut found := false
	mut visible := false
	sanitized := project.call(.filesystem, .sanitize_path, NativeRequest{ text: path.clone(), style: style }) or { panic(err.msg()) }
	for tree in project.worktrees() {
		suffix := strip_prefix(&sanitized.text, &tree.abs_path, style) or { continue }
		relative := relative_path(&suffix, style) or { continue }
		is_subpath := relative.len > 0
		// Ignored descendants are not meaningfully contained in this project.
		if is_subpath && tree.is_path_ignored(&relative) { continue }
		is_dir := if entry := tree.entry_for_path(&relative) { entry.is_dir } else { false }
		if !exclude_sub_dirs || !is_dir || !is_subpath {
			found = true
			visible = visible || tree.visible
		}
	}
	return Flag{ present: found, value: visible }
}

pub fn (project &Project) visibility_for_paths(paths &[]string, exclude_sub_dirs bool) Flag {
	mut result := Flag{}
	for path in paths {
		value := project.visibility_for_path(path, exclude_sub_dirs)
		if value.present { result = Flag{true, result.value || value.value} }
	}
	return result
}

pub fn (project &Project) visibility_for_subpath(path &string) Flag {
	style := project.path_style()
	mut result := Flag{}
	sanitized := project.call(.filesystem, .sanitize_path, NativeRequest{ text: path.clone(), style: style }) or { panic(err.msg()) }
	for tree in project.worktrees() {
		suffix := strip_prefix(&sanitized.text, &tree.abs_path, style) or { continue }
		relative := relative_path(&suffix, style) or { continue }
		if relative.len > 0 && !tree.is_path_ignored(&relative) {
			result = Flag{true, result.value || tree.visible}
		}
	}
	return result
}

pub fn (project &Project) visibility_for_subpaths(paths &[]string) Flag {
	mut result := Flag{}
	for path in paths {
		value := project.visibility_for_subpath(path)
		if value.present { result = Flag{true, result.value || value.value} }
	}
	return result
}

pub fn (project &Project) entry_for_path(path &ProjectPath) ?Entry {
	tree := project.worktree_for_id(path.worktree_id) or { return none }
	return tree.entry_for_path(&path.path)
}

pub fn (project &Project) path_for_entry(entry_id u64) ?ProjectPath {
	tree := project.worktree_for_entry(entry_id) or { return none }
	entry := tree.entry_for_id(entry_id) or { return none }
	return ProjectPath{ worktree_id: tree.id, path: entry.path.clone() }
}

pub fn (project &Project) absolute_path(path &ProjectPath) ?string {
	tree := project.worktree_for_id(path.worktree_id) or { return none }
	return join_path(&tree.abs_path, &path.path, tree.path_style)
}

pub fn (project &Project) project_path_for_absolute_path(path &string) ?ProjectPath {
	reply := project.call(.worktree, .project_path_for_absolute_path, NativeRequest{ text: path.clone() }) or { panic(err.msg()) }
	if reply.path.len > 0 { return reply.path[0].clone() }
	return none
}

// project.rs adapted L5556:C170
// Attempts to find a `ProjectPath` corresponding to the given path. If the path
// end project.rs adapted L5556:C170
// project.rs adapted L5557:C171
// is a *full path*, meaning it starts with the root name of a worktree, we'll locate
// end project.rs adapted L5557:C171
// project.rs adapted L5558:C172
// it in that worktree. Otherwise, we'll attempt to find it as a relative path in
// end project.rs adapted L5558:C172
// project.rs adapted L5559:C173
// the first visible worktree that has an entry for that relative path.
// end project.rs adapted L5559:C173
// project.rs adapted L5560:C174
// Source paragraph separator.
// end project.rs adapted L5560:C174
// project.rs adapted L5561:C175
// We use this to resolve edit steps, when there's a chance an LLM may omit the workree
// end project.rs adapted L5561:C175
// project.rs adapted L5562:C176
// root name from paths.
// end project.rs adapted L5562:C176
// project.rs adapted L5563:C177
// Source paragraph separator.
// end project.rs adapted L5563:C177
// project.rs adapted L5564:C178
// # Arguments
// end project.rs adapted L5564:C178
// project.rs adapted L5565:C179
// Source paragraph separator.
// end project.rs adapted L5565:C179
// project.rs adapted L5566:C180
// * `path` - An absolute path, or a full path that starts with a worktree root name, or a
// end project.rs adapted L5566:C180
// project.rs adapted L5567:C181
// relative path within a visible worktree.
// end project.rs adapted L5567:C181
// project.rs adapted L5568:C182
// * the host context - A reference to the `AppContext`.
// end project.rs adapted L5568:C182
// project.rs adapted L5569:C183
// Source paragraph separator.
// end project.rs adapted L5569:C183
// project.rs adapted L5570:C184
// # Returns
// end project.rs adapted L5570:C184
// project.rs adapted L5571:C185
// Source paragraph separator.
// end project.rs adapted L5571:C185
// project.rs adapted L5572:C186
// Returns an owning ProjectPath result if a matching worktree is found, otherwise an absent value.
// end project.rs adapted L5572:C186
// project.rs adapted L5592:C187
// First pass: for each worktree, try two interpretations of the path and
// end project.rs adapted L5592:C187
// project.rs adapted L5593:C188
// return whichever finds an existing entry first:
// end project.rs adapted L5593:C188
// project.rs adapted L5594:C189
// (a) Strip the worktree root name as a prefix.
// end project.rs adapted L5594:C189
// project.rs adapted L5595:C190
// (b) Treat the path as a literal worktree-relative path.
// end project.rs adapted L5595:C190
// project.rs adapted L5617:C191
// Second pass: strip the worktree root name prefix without requiring the
// end project.rs adapted L5617:C191
// project.rs adapted L5618:C192
// entry to exist, to allow resolving paths that don't exist yet.
// end project.rs adapted L5618:C192
pub fn (project &Project) find_project_path(path &string) ?ProjectPath {
	style := project.path_style()
	trees := project.visible_worktrees()
	if has_root(path, style) {
		for tree in trees {
			suffix := strip_prefix(path, &tree.abs_path, style) or { continue }
			relative := relative_path(&suffix, style) or { continue }
			return ProjectPath{ worktree_id: tree.id, path: relative }
		}
	} else {
		// Each tree tries root-prefixed and literal relative interpretations before
		// the next tree. The fallback pass permits a path that does not yet exist.
		for tree in trees {
			if suffix := strip_prefix(path, &tree.root_name, style) {
				if relative := relative_path(&suffix, style) {
					if entry := tree.entry_for_path(&relative) {
						return ProjectPath{ worktree_id: tree.id, path: entry.path.clone() }
					}
				}
			}
			if relative := relative_path(path, style) {
				if entry := tree.entry_for_path(&relative) {
					return ProjectPath{ worktree_id: tree.id, path: entry.path.clone() }
				}
			}
		}
		for tree in trees {
			suffix := strip_prefix(path, &tree.root_name, style) or { continue }
			relative := relative_path(&suffix, style) or { continue }
			return ProjectPath{ worktree_id: tree.id, path: relative }
		}
	}
	return none
}

// project.rs adapted L5635:C193
// If there's only one visible worktree, returns the given worktree-relative path with no prefix.
// end project.rs adapted L5635:C193
// project.rs adapted L5636:C194
// Source paragraph separator.
// end project.rs adapted L5636:C194
// project.rs adapted L5637:C195
// Otherwise, returns the full path for the project path (obtained by prefixing the worktree-relative path with the name of the worktree).
// end project.rs adapted L5637:C195
pub fn (project &Project) short_full_path_for_project_path(path &ProjectPath) ?string {
	style := project.path_style()
	if project.visible_worktrees().len < 2 {
		return if style == .windows { path.path.replace('/', '\\') } else { path.path.clone() }
	}
	tree := project.worktree_for_id(path.worktree_id) or { return none }
	return join_path(&tree.root_name, &path.path, style)
}

pub fn (project &Project) find_worktree(path &string) ?(Worktree, string) {
	reply := project.call(.worktree, .find_worktree, NativeRequest{ text: path.clone() }) or { panic(err.msg()) }
	if reply.worktrees.len == 0 { return none }
	return reply.worktrees[0].clone(), reply.text.clone()
}

pub fn (project &Project) find_or_create_worktree(path &string, visible bool) !(Worktree, string) {
	reply := project.call(.worktree, .find_or_create_worktree, NativeRequest{ text: path.clone(), flag: visible })!
	if reply.worktrees.len == 0 { return error('worktree store returned no worktree') }
	return reply.worktrees[0].clone(), reply.text.clone()
}

pub fn (project &Project) create_worktree(path &string, visible bool) !Worktree {
	reply := project.call(.worktree, .create_worktree, NativeRequest{ text: path.clone(), flag: visible })!
	if reply.worktrees.len == 0 { return error('worktree store returned no worktree') }
	return reply.worktrees[0].clone()
}

// project.rs adapted L5051:C154
// Attempts to convert the input path to a WSL path if this is a wsl remote project and the input path is a host windows path.
// end project.rs adapted L5051:C154
pub fn (project &Project) try_windows_path_to_wsl(path &string) !string {
	$if windows {
		if project.is_via_remote_server() && project.is_via_wsl() {
			reply := project.call(.remote, .abs_windows_path_to_wsl_path, NativeRequest{ text: path.clone() })!
			return reply.text.clone()
		}
	}
	return path.clone()
}

pub fn (project &Project) resolve_abs_path(path &string) ?ResolvedPath {
	mut result := NativeReply{}
	if project.is_local() {
		expanded := project.call(.filesystem, .expand_tilde, NativeRequest{ text: path.clone() }) or { return none }
		result = project.call(.filesystem, .metadata, NativeRequest{ text: expanded.text.clone() }) or { return none }
		if result.present {
			return ResolvedPath{ absolute: true, path: expanded.text.clone(), directory: result.flag }
		}
	} else if project.is_via_remote_server() {
		result = project.call(.remote, .get_path_metadata, NativeRequest{ id: remote_server_project_id, text: path.clone(), flag: false }) or {
			project.log(err.msg())
			return none
		}
		if result.present {
			return ResolvedPath{ absolute: true, path: result.text.clone(), directory: result.flag }
		}
	}
	return none
}

pub fn (project &Project) resolve_abs_file_path(path &string) ?ResolvedPath {
	result := project.resolve_abs_path(path) or { return none }
	if result.is_file() { return result }
	return none
}

pub fn (project &Project) resolve_abs_file_path_canonical(path &string) ![]ResolvedPath {
	if project.is_local() {
		expanded := project.call(.filesystem, .expand_tilde, NativeRequest{ text: path.clone() })!
		metadata := project.call(.filesystem, .metadata, NativeRequest{ text: expanded.text.clone() })!
		if !metadata.present || metadata.flag { return []ResolvedPath{} }
		canonical := project.call(.filesystem, .canonicalize_utf8, NativeRequest{ text: expanded.text.clone() })!
		return [ResolvedPath{ absolute: true, path: canonical.text.clone(), directory: false }]
	}
	if project.is_via_remote_server() {
		result := project.call(.remote, .get_path_metadata, NativeRequest{ id: remote_server_project_id, text: path.clone(), flag: true })!
		if result.present && !result.flag {
			return [ResolvedPath{ absolute: true, path: result.text.clone() }]
		}
	}
	return []ResolvedPath{}
}

pub fn (project &Project) resolve_abs_file_link(path &string) ![]ResolvedPath {
	resolved := project.resolve_abs_file_path_canonical(path)!
	if resolved.len == 0 { return []ResolvedPath{} }
	mut lexical := path.clone()
	if project.is_local() {
		expanded := project.call(.filesystem, .expand_tilde, NativeRequest{ text: lexical.clone() })!
		lexical = expanded.text.clone()
	}
	if lexical.starts_with('~') {
		expanded := project.resolve_abs_path(&lexical) or { return resolved }
		if !expanded.absolute { return resolved }
		lexical = expanded.path.clone()
	}
	normalized := project.call(.filesystem, .normalize_lexically, NativeRequest{ text: lexical, style: project.path_style() })!
	candidate := project.project_path_for_absolute_path(&normalized.text) or { return resolved }
	absolute := project.absolute_path(&candidate) or { return resolved }
	canonical := project.resolve_abs_file_path_canonical(&absolute) or {
		project.log('validating file link alias ${absolute}: ${err}')
		return resolved
	}
	now := project.absolute_path(&candidate) or { return resolved }
	if now == absolute && canonical.len > 0 && canonical[0].abs_path() == resolved[0].abs_path() {
		return [ResolvedPath{ project: candidate, directory: false }]
	}
	return resolved
}

// project.rs adapted L5281:C156
// Like [`resolve_abs_path`], but reports errors. Returns an absent value for collab guests,
// end project.rs adapted L5281:C156
// project.rs adapted L5282:C157
// who can't check the host.
// end project.rs adapted L5282:C157
pub fn (project &Project) host_path_is_dir(path &string) ![]Flag {
	if project.is_local() {
		result := project.call(.filesystem, .metadata, NativeRequest{ text: path.clone() })!
		return [Flag{result.present, result.flag}]
	}
	if project.is_via_remote_server() {
		result := project.call(.remote, .get_path_metadata, NativeRequest{ id: remote_server_project_id, text: path.clone(), flag: false })!
		return [Flag{result.present, result.flag}]
	}
	return []Flag{}
}

// project.rs adapted L5103:C155
// Returns the resolved version of `path`, that was found in `buffer`, if it exists.
// end project.rs adapted L5103:C155
pub fn (project &Project) resolve_path_in_buffer(path &string, buffer &Buffer) ?ResolvedPath {
	if has_root(path, project.path_style()) || path.starts_with('~') {
		return project.resolve_abs_path(path)
	}
	return project.resolve_path_in_worktrees(path, buffer)
}

pub fn (project &Project) resolve_path_in_worktrees(path &string, buffer &Buffer) ?ResolvedPath {
	style := project.path_style()
	mut candidates := []string{}
	if relative := relative_path(path, style) { candidates << relative }
	if buffer.file.len > 0 {
		if parent := parent_path(&buffer.file[0].path, style) {
			joined := join_path(&parent, path, style)
			if relative := relative_path(&joined, style) { candidates << relative }
		}
	}
	trees := project.worktrees()
	buffer_tree := if buffer.file.len > 0 {
		some_number(buffer.file[0].worktree_id)
	} else {
		Number{}
	}
	if buffer_tree.present {
		for tree in trees {
			if tree.id == buffer_tree.value {
				for candidate in candidates {
					if found := Project.resolve_path_in_worktree(&tree, &candidate) { return found }
				}
			}
		}
	}
	for tree in trees {
		if buffer_tree.present && tree.id == buffer_tree.value { continue }
		for candidate in candidates {
			if found := Project.resolve_path_in_worktree(&tree, &candidate) { return found }
		}
	}
	return none
}

pub fn Project.resolve_path_in_worktree(tree &Worktree, path &string) ?ResolvedPath {
	entry := tree.entry_for_path(path) or { return none }
	return ResolvedPath{ project: ProjectPath{ worktree_id: tree.id, path: entry.path.clone() }, directory: entry.is_dir }
}

pub fn (project &Project) list_directory(query string) ![]DirectoryItem {
	if project.is_local() { return DirectoryLister{ local: true }.list_directory(project, query) }
	if project.is_via_remote_server() {
		reply := project.call(.remote, .list_remote_directory, NativeRequest{ id: remote_server_project_id, text: query, flag: true })!
		return reply.directories.clone()
	}
	return error('cannot list directory in remote project')
}

pub fn (lister &DirectoryLister) fmt() string {
	return if lister.local { 'DirectoryLister::Local' } else { 'DirectoryLister::Project' }
}

pub fn (lister &DirectoryLister) is_local(project &Project) bool {
	return lister.local || project.is_local()
}

pub fn (lister &DirectoryLister) resolve_tilde(project &Project, path &string) !string {
	if lister.is_local(project) {
		reply := project.call(.filesystem, .expand_tilde, NativeRequest{ text: path.clone() })!
		return reply.text.clone()
	}
	return path.clone()
}

// project.rs adapted L1175:C078
// A local lister browses this machine's file system, even for a remote project.
// end project.rs adapted L1175:C078
pub fn (lister &DirectoryLister) path_style(project &Project) PathStyle {
	if lister.local {
		$if windows {
			return .windows
		} $else {
			return .unix
		}
	}
	return project.path_style()
}

pub fn (lister &DirectoryLister) default_query(project &Project) !string {
	style := project.path_style()
	trees := project.visible_worktrees()
	mut query := ''
	if trees.len > 0 {
		tree := &trees[0]
		query = if tree.root_is_file {
			parent_path(&tree.abs_path, style) or { tree.abs_path.clone() }
		} else {
			tree.abs_path.clone()
		}
	} else {
		home := project.call(.filesystem, .home_dir, NativeRequest{})!
		if home.present { query = home.text.clone() }
	}
	if query.len == 0 { return if style == .windows { 'C:\\' } else { '~/' } }
	if !(query.ends_with('/') || (style == .windows && query.ends_with('\\'))) {
		query += if style == .windows { '\\' } else { '/' }
	}
	return query
}

pub fn (lister &DirectoryLister) list_directory(project &Project, path string) ![]DirectoryItem {
	if !lister.local { return project.list_directory(path) }
	expanded := lister.resolve_tilde(project, &path)!
	entries := project.call(.filesystem, .read_dir, NativeRequest{ text: expanded })!
	mut results := []DirectoryItem{}
	for entry in entries.directories {
		name := file_name(&entry.path, lister.path_style(project)) or { continue }
		directory := project.call(.filesystem, .is_dir, NativeRequest{ text: entry.path.clone() })!
		results << DirectoryItem{ path: name, is_dir: directory.flag }
	}
	return results
}

pub fn (mut project Project) set_active_path(paths []ProjectPath) ! {
	mut next := Number{}
	if paths.len > 0 {
		if entry := project.entry_for_path(&paths[0]) { next = some_number(entry.id) }
	}
	if next != project.active_entry_id {
		project.active_entry_id = next
		project.call(.lsp, .set_active_entry, NativeRequest{ optional_id: next })!
		project.emit(Event{ kind: .active_entry_changed, optional_id: next })
	}
}

// project.rs adapted L6627:C218
// Iterator of all open buffers that have unsaved changes
// end project.rs adapted L6627:C218
pub fn (project &Project) dirty_buffers() ![]ProjectPath {
	mut paths := []ProjectPath{}
	for buffer in project.opened_buffers()! {
		if buffer.is_dirty() {
			if path := buffer.project_path() { paths << path }
		}
	}
	return paths
}

pub fn (project &Project) set_worktrees_from_proto(worktrees []Worktree) ! {
	project.call(.worktree, .set_worktrees_from_proto, NativeRequest{ worktrees: worktrees, id: project.replica_id() })!
}

// project.rs adapted L5435:C158
// Returns a task that resolves when the given worktree's native Entity lease is
// end project.rs adapted L5435:C158
// project.rs adapted L5436:C159
// fully dropped (all strong references released), not merely when
// end project.rs adapted L5436:C159
// project.rs adapted L5437:C160
// `remove_worktree` is called. `remove_worktree` drops the store's
// end project.rs adapted L5437:C160
// project.rs adapted L5438:C161
// reference and emits `WorktreeRemoved`, but other code may still
// end project.rs adapted L5438:C161
// project.rs adapted L5439:C162
// hold a strong handle — the worktree isn't safe to delete from
// end project.rs adapted L5439:C162
// project.rs adapted L5440:C163
// disk until every handle is gone.
// end project.rs adapted L5440:C163
// project.rs adapted L5441:C164
// Source paragraph separator.
// end project.rs adapted L5441:C164
// project.rs adapted L5442:C165
// We use `observe_release` on the specific entity rather than
// end project.rs adapted L5442:C165
// project.rs adapted L5443:C166
// listening for `WorktreeReleased` events because it's simpler at
// end project.rs adapted L5443:C166
// project.rs adapted L5444:C167
// the call site (one awaitable task, no subscription / channel /
// end project.rs adapted L5444:C167
// project.rs adapted L5445:C168
// ID filtering).
// end project.rs adapted L5445:C168
pub fn (project &Project) wait_for_worktree_release(worktree_id u64) ! {
	tree := project.worktree_for_id(worktree_id) or { return }
	// The release observer, rather than store removal, resolves this wait. The
	// returned subscription is uniquely owned until the notification arrives.
	observer := project.call(.project, .observe_worktree_release, NativeRequest{ id: worktree_id, handles: tree.native.clone() })!
	subscription := project.host_api.native(observer.id)
	project.call(.project, .wait_worktree_release, NativeRequest{ id: observer.id, handles: [subscription.clone()] })!
}
