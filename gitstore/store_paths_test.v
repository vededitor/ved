module gitstore

fn test_worktree_absolutize_obeys_remote_separators_and_preserves_empty_root() {
	windows := WorktreeSnapshot{ id: 1, abs_path: 'C:\\work\\repo', path_style: .windows, is_local: false }
	assert store_worktree_absolutize(&windows, 'src/main.rs') == 'C:\\work\\repo\\src\\main.rs'
	assert store_worktree_absolutize(&windows, '') == windows.abs_path
	unix := WorktreeSnapshot{ id: 2, abs_path: '/work/repo', path_style: .posix }
	assert store_worktree_absolutize(&unix, 'name\\part/file') == '/work/repo/name\\part/file'
	assert PathStyle.posix.starts_with('/work/./repo/file', '/work/repo')
	assert !PathStyle.posix.starts_with('/work/repository', '/work/repo')
	$if !windows {
		assert !store_path_is_under('/work/repo\\sub', '/work/repo')
		assert store_path_is_under('/work//repo/./sub', '/work/repo')
		assert store_relative_path('/work/repo/sub', '/work/repo') == ?string('sub')
		assert store_path_depth('/work/./repo') == 3
	}
}

fn test_remote_repository_routing_chooses_nested_windows_repository() {
	mut cx := GitContext{}
	cx.worktrees[4] = WorktreeSnapshot{ id: 4, abs_path: 'C:\\work\\repo', path_style: .windows, is_local: false }
	mut store := GitStore{}
	store.repositories[1] = Repository{ snapshot_data: RepositorySnapshot.empty(1, 'C:\\work\\repo', none, none, none, .windows) }
	store.repositories[2] = Repository{ snapshot_data: RepositorySnapshot.empty(2, 'C:\\work\\repo\\src', none, none, none, .windows) }
	for _ in 0 .. 2 {
		mapping := store.repository_and_path_for_project_path(ProjectPath{ worktree_id: 4, path: 'src/main.rs' }, &cx) or { panic('missing nested repository') }
		assert mapping.repository_id == 2 && mapping.repo_path == 'main.rs'
	}
	assert store.repositories.len == 2 && cx.worktrees.len == 1
}

fn test_parking_checks_component_depth_active_ancestors_and_open_buffers() {
	mut cx := GitContext{}
	worktree := WorktreeSnapshot{ id: 1, abs_path: '/work', path_style: .posix, file_scan_depth: 1 }
	cx.worktrees[1] = worktree.clone()
	mut store := GitStore{}
	parked := ParkedRepository{ worktree_id: 1, work_directory_abs_path: '/work/group/repo' }
	assert store.should_park_repository(parked.clone(), worktree.clone(), &cx)
	assert !store.should_park_repository(ParkedRepository{ worktree_id: 1, work_directory_abs_path: '/work/repo' }, worktree.clone(), &cx)
	store.repositories[2] = Repository{ snapshot_data: RepositorySnapshot.empty(2, '/work/group', none, none, none, .posix) }
	assert !store.should_park_repository(parked.clone(), worktree.clone(), &cx)
	store.repositories.clear()
	cx.buffers[3] = BufferSnapshot{ id: 3, file: BufferFile{ worktree_id: 1, path: 'group/repo/src/a.rs' } }
	assert !store.should_park_repository(parked.clone(), worktree.clone(), &cx)
	cx.buffers.clear()
	rooted := WorktreeSnapshot{ id: 1, abs_path: '/work', path_style: .posix, file_scan_depth: 1, root_repo_common_dir: '/work/.git' }
	assert !store.should_park_repository(parked.clone(), rooted, &cx)
	assert store.should_park_repository(parked.clone(), worktree.clone(), &cx)
}

fn test_repo_path_coalescing_uses_unix_components_on_every_host() {
	assert GitStore.coalesce_repo_paths(['a/c', 'a\\b', 'a', 'other']) == ['a', 'a\\b', 'other']
	assert GitStore.coalesce_repo_paths(['a', '', 'b']) == ['']
}

fn test_updated_entries_route_each_path_to_the_deepest_remote_repository() {
	worktree := WorktreeSnapshot{ id: 4, abs_path: 'C:\\work\\repo', path_style: .windows, is_local: false }
	mut store := GitStore{}
	store.repositories[1] = Repository{ snapshot_data: RepositorySnapshot.empty(1, 'C:\\work\\repo', none, none, none, .windows) }
	store.repositories[2] = Repository{ snapshot_data: RepositorySnapshot.empty(2, 'C:\\work\\repo\\src', none, none, none, .windows) }
	result := store.process_updated_entries(worktree, [
		UpdatedEntry{ path: 'src/a.rs' },
		UpdatedEntry{ path: 'other/b.rs' },
	])
	assert result[2] == ['a.rs']
	assert result[1] == ['other/b.rs']
}

fn test_removing_one_worktree_keeps_repository_shared_with_another() {
	mut cx := GitContext{ fs_is_fake: true }
	mut store := GitStore{}
	store.repositories[1] = Repository{ snapshot_data: RepositorySnapshot.empty(1, '/repo', none, none, none, .posix) }
	store.worktree_ids[1] = [u64(10), u64(20)]
	store.active_repo_id = 1
	store.update_repositories_from_worktree(10, [UpdatedGitRepository{ old_work_directory_abs_path: '/repo' }], mut cx)
	assert 1 in store.repositories
	assert store.worktree_ids[1] == [u64(20)]
	assert store.active_repo_id == ?u64(1)
	store.update_repositories_from_worktree(20, [UpdatedGitRepository{ old_work_directory_abs_path: '/repo' }], mut cx)
	assert 1 !in store.repositories
	assert store.active_repo_id == none
	// The update path retains an empty membership entry; WorktreeRemoved's
	// separate cleanup path removes the map entry itself.
	assert 1 in store.worktree_ids && store.worktree_ids[1].len == 0
}
