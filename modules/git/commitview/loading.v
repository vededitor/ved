module commitview

import sync.arc

pub fn init(mut runtime Runtime) {
	runtime.observing_workspaces = true
	runtime.registrations << ['ApplyCurrentStash', 'DropCurrentStash', 'PopCurrentStash']
}

pub fn open(commit_sha string, repository Shared[Repository], options CommitViewOptions, owner arc.Arc[Backend], mut runtime Runtime) {
	open_with_options(commit_sha, repository, options, false, owner, mut runtime)
}

pub fn (view &'a CommitView) commit_sha['a]() &'a string {
	return &view.core.get().commit.get().sha
}

pub fn (view &CommitView) repository() Shared[Repository] {
	return view.core.get().repository.clone()
}

pub fn open_with_options(commit_sha string, repository Shared[Repository], options CommitViewOptions, ignore_shallow_boundary bool, owner arc.Arc[Backend], mut runtime Runtime) {
	if !runtime.repository_alive { return }
	load_diff := owner.get().load_diff
	show_commit := owner.get().show_commit
	mut diff_error := ?string(none)
	mut commit_error := ?string(none)
	mut diff := load_diff(LoadRequest{ repository: repository.clone(), sha: commit_sha.clone(), ignore_shallow_boundary: ignore_shallow_boundary }) or {
		diff_error = err.msg()
		CommitDiff{}
	}
	commit := show_commit(LoadRequest{ repository: repository.clone(), sha: commit_sha.clone() }) or {
		commit_error = err.msg()
		CommitDetails{}
	}
	if message := diff_error {
		runtime.errors << message
		return
	}
	if message := commit_error {
		runtime.errors << message
		return
	}
	// Filter to specific file if requested
	filter_options := &options
	if filter := filter_options.file_filter {
		mut retained := []CommitFile{}
		for file in diff.files { if file.path == filter { retained << file.clone() } }
		diff = CommitDiff{ files: retained, is_shallow_boundary: diff.is_shallow_boundary }
	}
	if !runtime.repository_alive || !runtime.workspace_alive { return }
	view := new_view(commit, diff, repository, runtime.project.clone(), options.clone(), owner, mut runtime)
	mut existing := -1
	for index, item in runtime.views {
		if *item.commit_sha() == commit_sha {
			existing = index
			break
		}
	}
	if existing >= 0 {
		runtime.views.delete(existing)
		runtime.views.insert(existing, view)
		runtime.active_view = existing
		runtime.pane_replacements << existing
	} else {
		runtime.views << view
		runtime.active_view = runtime.views.len - 1
	}
}

pub fn new_view(commit CommitDetails, commit_diff CommitDiff, repository Shared[Repository], project arc.Arc[Project], options CommitViewOptions, owner arc.Arc[Backend], mut runtime Runtime) CommitView {
	repository_snapshot := repository.snapshot()
	borrowed_repository := &repository_snapshot
	remote_url := if upstream := borrowed_repository.remote_upstream_url {
		?string(upstream.clone())
	} else {
		if origin := borrowed_repository.remote_origin_url { ?string(origin.clone()) } else { none }
	}
	mut remotes := []GitRemote{}
	if url := remote_url {
		parse := owner.get().parse_remote
		remotes = parse(RemoteRequest{ url: url }) or {
			runtime.errors << err.msg()
			[]GitRemote{}
		}
	}
	multibuffer := share(MultiBuffer{})
	mut core := arc.new(ViewCore{ owner: owner.clone(), id: runtime.allocate_id(), commit: arc.new(commit), repository: repository, project: project.clone(), multibuffer: multibuffer.clone(), options: options.clone(), remotes: remotes.clone(), is_shallow_boundary: commit_diff.is_shallow_boundary })
	defer { core.drop() }
	mut view := CommitView{ core: core.clone(), owner: owner, editor_core: arc.new(EditorCore{ id: runtime.allocate_id(), multibuffer: multibuffer, project: project }), editor: EditorState{ style: runtime.diff_style, focus: 'commit-editor-${core.get().id}' }, message: core.get().commit.get().message.clone(), message_expanded: runtime.expand_description, message_scroll_id: runtime.allocate_id() }
	// A view filtered to a single file is opened to look at that file, so keep it expanded.
	collapse_files := !runtime.expand_files && options.file_filter == none
	view.load_files(commit_diff.files.clone(), collapse_files, mut runtime) or { view.load_error = err.msg() }
	return view
}

fn (mut view CommitView) load_files(files []CommitFile, collapse_files bool, mut runtime Runtime) ! {
	mut remaining := files.clone()
	mut statuses := map[u64]FileStatus{}
	// In case there's a file we should scroll to, i.e.,
	// `CommitViewOptions::reveal_file` is set, we'll append that file
	// first and immediately set the scroll anchor to its buffer
	// header.
	mut target_index := -1
	if target := view.core.get().options.reveal_file {
		for index, file in remaining {
			if file.path == target {
				target_index = index
				break
			}
		}
	}
	if target_index >= 0 {
		file := remaining[target_index].clone()
		remaining.delete(target_index)
		// We'll only want to collapse the target file if it is a
		// binary file, otherwise we'll always want it expanded,
		// regardless of the `CommitView` settings.
		is_binary := file.is_binary
		id, status := view.append_commit_file(file, is_binary, mut runtime)!
		statuses[id] = status
		// Establish the scroll anchor before inserting files that may
		// end up being sorted before it.
		view.reveal_first_file(id, mut runtime)!
	}
	for file in remaining {
		fold := file.is_binary || collapse_files
		id, status := view.append_commit_file(file.clone(), fold, mut runtime)!
		statuses[id] = status
	}
	view.addons = [CommitDiffAddon{ file_statuses: statuses, view: view.core.downgrade() }]
}

pub fn (addon &'a CommitDiffAddon) to_any['a]() &'a CommitDiffAddon { return addon }

pub fn (addon &CommitDiffAddon) override_status_for_buffer_id(buffer_id u64) ?FileStatus {
	if buffer_id in addon.file_statuses { return addon.file_statuses[buffer_id] }
	return none
}

pub fn (addon &CommitDiffAddon) extend_buffer_header_context_menu(menu UiNode, buffer &Buffer, runtime &Runtime) UiNode {
	mut result := menu.clone()
	mut core := addon.view.upgrade() or { return result }
	defer { core.drop() }
	if !runtime.workspace_alive { return result }
	repository := core.get().repository.snapshot()
	path := buffer.blob.get().path()
	if *path !in repository.path_mappings { return result }
	project_path := repository.path_mappings[*path].clone()
	mut exists := false
	for entry in runtime.project.get().entries {
		if entry.worktree_id == project_path.worktree_id && entry.path == project_path.path {
			exists = true
			break
		}
	}
	if exists {
		result.children << UiNode{ kind: 'menu_entry', label: 'Open File in Project', action: 'OpenFileAtHead', payload: path.clone() }
	}

	return result
}

pub fn (view &CommitView) calculate_changed_lines() (u32, u32) {
	return changed_lines(&view.core)
}

fn changed_lines(core &arc.Arc[ViewCore]) (u32, u32) {
	snapshot := core.get().multibuffer.snapshot()
	mut additions := u32(0)
	mut deletions := u32(0)
	for file in snapshot.files {
		additions += file.diff.additions
		deletions += file.diff.deletions
	}
	return additions, deletions
}

pub fn (mut view CommitView) open_file_at_head(file &GitBlob, mut runtime Runtime) {
	repository := view.core.get().repository.snapshot()
	path := file.path()
	project_path := if *path in repository.path_mappings {
		repository.path_mappings[*path].clone()
	} else {
		ProjectPath{ worktree_id: file.worktree, path: path.clone() }
	}
	if !runtime.workspace_alive {
		runtime.errors << 'workspace closed before opening file'
		return
	}
	request := OpenPathRequest{ path: project_path }
	open_path := view.owner.get().open_path
	open_path(request.clone()) or {
		runtime.errors << err.msg()
		return
	}
	runtime.opened_paths << request
}

pub fn (mut view CommitView) open_file_at_head_action(mut runtime Runtime) {
	snapshot := view.core.get().multibuffer.snapshot()
	for file in snapshot.files {
		if file.buffer.get().id == view.editor.active_buffer_id {
			view.open_file_at_head(file.buffer.get().blob.get(), mut runtime)
			return
		}
	}
}
