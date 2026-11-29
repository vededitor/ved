module gitstore

import json2

fn model_snapshot() RepositorySnapshot {
	return RepositorySnapshot.empty(7, '/projects/demo', none, none, none, .posix)
}

fn test_status_protocol_preserves_full_codes_and_legacy_validation() {
	statuses := [FileStatus{ kind: .untracked }, FileStatus{ kind: .ignored },
		FileStatus{ kind: .unmerged, first_head: .deleted, second_head: .updated },
		FileStatus{ kind: .tracked, index_status: .renamed, worktree_status: .type_changed }]
	for status in statuses {
		assert status_from_proto(999, status_to_proto(status)) or { panic(err) } == status
	}
	assert (status_from_proto(0, none) or { panic(err) }).worktree_status == .added
	assert (status_from_proto(2, ProtoGitFileStatus{}) or { panic(err) }).is_conflicted()
	if _ := status_from_proto(8, none) {
		assert false
	} else {
		assert err.msg().contains('simple status')
	}
	if _ := status_from_proto(99, none) {
		assert false
	} else {
		assert err.msg().contains('Invalid git status code')
	}
	invalid := ProtoGitFileStatus{ variant: ProtoFileStatusVariant{ kind: .tracked, index_status: 2, worktree_status: 8 } }
	if _ := status_from_proto(0, invalid) {
		assert false
	} else {
		assert err.msg().contains('tracked status')
	}
	entry := StatusEntry.from_proto(ProtoStatusEntry{ repo_path: 'a.rs', simple_status: 1, diff_stat_added: 4, staged_diff_stat_added: 2, staged_diff_stat_deleted: 1 }) or { panic(err) }
	assert entry.diff_stat == none
	assert entry.staged_diff_stat == ?DiffStat(DiffStat{ added: 2, deleted: 1 })
	assert entry.to_proto().staged_diff_stat_deleted == ?u32(1)
}

fn test_snapshot_delta_merges_sorted_paths_and_only_compares_source_stat_fields() {
	mut old := model_snapshot()
	old.statuses_by_path = [
		StatusEntry{ repo_path: 'a', status: FileStatus.worktree(.modified), staged_diff_stat: DiffStat{ added: 1 } },
		StatusEntry{ repo_path: 'gone', status: FileStatus.worktree(.deleted) },
	]
	mut current := old.clone()
	current.statuses_by_path = [
		StatusEntry{ repo_path: 'a', status: FileStatus.worktree(.modified), staged_diff_stat: DiffStat{ added: 99 } },
		StatusEntry{ repo_path: 'new', status: FileStatus.worktree(.added) },
	]
	update := current.build_update(&old, 55)
	assert update.entry_ids.len == 0
	assert update.updated_statuses.map(it.repo_path) == ['new']
	assert update.removed_statuses == ['gone']
	assert current.initial_update(55).entry_ids == [u64(7)]
	for _ in 0 .. 2 {
		assert current.status_for_path('a') != none
		assert current.statuses_by_path.len == 2
	}
}

fn test_snapshot_identity_and_worktree_name_boundaries() {
	mut ordinary := model_snapshot()
	assert ordinary.main_worktree_abs_path() == ?string('/projects/demo')
	assert ordinary.path_for_new_linked_worktree('feature', '.worktrees') or { panic(err) } == '/projects/demo/.worktrees/feature/demo'
	if _ := ordinary.path_for_new_linked_worktree('../escape', '.worktrees') {
		assert false
	}
	ordinary.repository_dir_abs_path = '/projects/demo/.git/worktrees/feature'
	ordinary.common_dir_abs_path = '/projects/demo/.git'
	assert ordinary.is_linked_worktree()
	assert ordinary.main_worktree_abs_path() == ?string('/projects/demo')
	ordinary.common_dir_abs_path = '/projects/demo/.bare'
	assert ordinary.main_worktree_abs_path() == none
	assert ordinary.linked_worktree_anchor_path() == '/projects/demo'
	assert repo_identity_path('/store/demo.git', .posix) == '/store/demo.git'
}

fn test_worktree_directory_and_path_style_rules() {
	assert worktrees_directory_for_repo('/home/project', '../worktrees', .posix) or { panic(err) } == '/home/worktrees/project'
	for value in ['', '..', '///', '/tmp', '../../outside'] {
		if _ := worktrees_directory_for_repo('/home/project', value, .posix) {
			assert false
		}
	}
	assert worktrees_directory_for_repo('C:\\repos\\demo', '..\\trees', .windows) or { panic(err) } == 'C:\\repos\\trees\\demo'
	assert PathStyle.windows.has_root('\\rooted')
	assert !PathStyle.windows.has_root('C:relative')
	assert PathStyle.windows.join('C:\\repos\\demo', '\\other') == 'C:\\other'
	assert PathStyle.posix.normalize_lexically('/a/../../b') == '/b'
	assert PathStyle.posix.parent('./a') == ?string('.')
	assert !PathStyle.posix.starts_with('a', '.')
	assert PathStyle.posix.file_name('./.') == none
	assert !PathStyle.posix.starts_with('/ab', '/a')
	assert repo_path_from_native('one/../two', .posix) or { panic(err) } == 'two'
	if _ := repo_path_from_proto('one/../two') {
		assert false
	}
	assert repo_path_from_proto('./two/') or { panic(err) } == 'two'
}

fn test_labels_disambiguate_remote_paths_and_delta_names() {
	assert disambiguated_display_names(['/first/src', '/second/src', '/first/lib'], .posix) == [
		'first/src',
		'second/src',
		'lib',
	]
	assert disambiguated_display_names(['C:\\one\\src', 'D:\\two\\src'], .windows) == [
		'one\\src',
		'two\\src',
	]
	assert disambiguated_display_names(['/same', '/same'], .posix) == ['same', 'same']
	clone := DeltaClone{ path: '/store/acme/demo.git', checkout_path: '/checkout/acme/demo' }
	assert delta_checkout_short_name(&clone, '/unused', .posix) == ?string('acme')
	duplicate := DeltaClone{ path: '/store/acme/demo-2.git', checkout_path: '/checkout/acme/demo-2' }
	assert delta_checkout_short_name(&duplicate, '/unused', .posix) == ?string('acme/demo-2')
	assert linked_worktree_short_name('/home/demo', '/trees/branch/demo', .posix) == ?string('branch')
	assert is_numbered_mount_name('demo-22')
	assert !is_numbered_mount_name('demo-')
	assert is_delta_directory_name('0123456789ab')
	assert !is_delta_directory_name('0123456789il')
}

fn test_merge_details_retain_resolved_conflicts_until_heads_change() {
	mut merge := MergeDetails{}
	input := MergeDetailsInput{
		message: 'merge'
		heads:   [
			OptionalString{ value: 'first' },
			OptionalString{},
		]
	}
	assert merge.update(input.clone(), ['a'])
	assert !merge.update(input.clone(), []string{})
	assert 'a' in merge.merge_heads_by_conflicted_path
	assert merge.update(MergeDetailsInput{ heads: [OptionalString{ value: 'next' }] }, []string{})
	assert merge.merge_heads_by_conflicted_path.len == 0
	assert merge.update(MergeDetailsInput{ heads_failure: 'native failure' }, ['b'])
	assert merge.merge_heads_by_conflicted_path['b'].len == 0
	assert merge.update(MergeDetailsInput{}, []string{})
}

fn test_oid_support_preserves_short_sha1_and_full_sha256() {
	assert oid_from_str('aB1') or { panic(err) } == 'ab1' + '0'.repeat(37)
	sha256 := 'af'.repeat(32)
	assert oid_from_bytes(oid_bytes(sha256.clone())) or { panic(err) } == sha256
	if _ := oid_from_str('a'.repeat(41)) {
		assert false
	}
	if _ := oid_from_str('0g') {
		assert false
	}
	if _ := oid_from_bytes([u8(1)]) {
		assert false
	}
}

fn test_protocol_filters_invalid_blame_records_and_preserves_branch_presence() {
	sha := oid_from_str('a') or { panic(err) }
	entry := BlameEntry{ sha: sha.clone(), start_line: 4, end_line: 8, filename: 'src/main.v', author: 'Ada', boundary: true }
	good := serialize_blame_entry(entry)
	decoded := blame_from_proto([ProtoBlameEntry{ sha: [u8(1)] }, good], [
		ProtoCommitMessage{ oid: oid_bytes(sha.clone()), message: 'message' },
		ProtoCommitMessage{ oid: []u8{}, message: 'drop' },
	], []ProtoCommitTagNames{})
	assert decoded.entries.len == 1 && decoded.entries[0].boundary
	assert decoded.messages[sha] == 'message'
	assert deserialize_blame_buffer_response(BlameBufferResponse{}) == none
	branch := proto_to_branch(&ProtoBranch{ ref_name: 'main', upstream: ProtoGitUpstream{ ref_name: 'origin/main' }, most_recent_commit: ProtoCommitSummary{ sha: 'literal-summary-sha', commit_timestamp: -1 } })
	assert branch.upstream or { panic('missing upstream') }.tracking.kind == .gone
	assert branch.most_recent_commit or { panic('missing commit') }.has_parent
	assert branch_to_proto(&branch).unix_timestamp == ?u64(u64(-1))
	assert log_source_from_proto(ProtoGitLogSource{ source: ProtoLogSourceValue{ kind: .sha, value: 'abc' } }) or { panic(err) } == LogSource{ kind: .sha, value: 'abc' + '0'.repeat(37) }
}

fn test_filesystem_queries_remain_pending_and_resolve_linked_worktree_identity() {
	mut fs := PathHost{}
	for _ in 0 .. 2 {
		assert !resolve_git_worktree_to_main_repo('/tree', mut fs).ready
	}
	assert fs.requests.len == 1
	fs.supply('fs.metadata', '/tree/.git', '', PathNativeResult{ metadata: PathMetadata{ is_dir: false } })
	fs.supply('fs.load', '/tree/.git', '', PathNativeResult{ text: 'gitdir: /repo/.git/worktrees/tree\n' })
	fs.supply('fs.canonicalize', '/repo/.git/worktrees/tree', '', PathNativeResult{ text: '/repo/.git/worktrees/tree' })
	fs.supply('fs.load', '/repo/.git/worktrees/tree/commondir', '', PathNativeResult{ text: '../..\n' })
	fs.supply('fs.canonicalize', '/repo/.git/worktrees/tree/../..', '', PathNativeResult{ text: '/repo/.git' })
	for _ in 0 .. 2 {
		result := resolve_git_worktree_to_main_repo('/tree', mut fs)
		assert result.ready && result.value == ?string('/repo')
	}
	fs.supply('fs.canonicalize', '/repo/.git/worktrees/tree', '', PathNativeResult{ text: '/repo/.git/modules/sub' })
	assert resolve_git_worktree_to_main_repo('/tree', mut fs).value == none
}

fn test_ancestor_removal_stops_at_base_and_consumes_native_completions_once() {
	mut fs := PathHost{}
	started := remove_empty_managed_worktree_ancestors('/managed/ns/branch/project', '/managed', mut fs)
	assert !started.ready
	assert fs.requests.last().path == '/managed/ns/branch'
	first := fs.requests.last().id
	for _ in 0 .. 2 {
		assert !resume_remove_empty_managed_worktree_ancestors(started.request_id, mut fs).ready
	}
	assert fs.requests.len == 1
	fs.complete(first, PathNativeResult{})
	assert !resume_remove_empty_managed_worktree_ancestors(started.request_id, mut fs).ready
	assert fs.requests.last().path == '/managed/ns'
	fs.complete(fs.requests.last().id, PathNativeResult{ failure: 'not empty' })
	assert resume_remove_empty_managed_worktree_ancestors(started.request_id, mut fs).ready
	assert resume_remove_empty_managed_worktree_ancestors(started.request_id, mut fs).ready
	assert fs.requests.len == 2
	assert fs.logs.map(it.level) == ['info', 'debug']
}

fn test_directory_filter_skips_symlinks_and_honors_native_completion_order() {
	mut fs := PathHost{}
	fs.supply('fs.is_dir', '/store', '', PathNativeResult{ flag: true })
	fs.supply('fs.read_dir', '/store', '', PathNativeResult{
		entries: [
			PathDirectoryEntry{ path: '/store/0123456789ab' },
			PathDirectoryEntry{ path: '/store/abcdefghjkmn' },
			PathDirectoryEntry{ path: '/store/link' },
			PathDirectoryEntry{ path: '/store/not-a-delta' },
		]
	})
	fs.supply('fs.read_link', '/store/0123456789ab', '', PathNativeResult{ failure: 'not link' })
	fs.supply('fs.is_dir', '/store/0123456789ab', '', PathNativeResult{ flag: true, completed_at: 20 })
	fs.supply('fs.read_link', '/store/abcdefghjkmn', '', PathNativeResult{ failure: 'not link' })
	fs.supply('fs.is_dir', '/store/abcdefghjkmn', '', PathNativeResult{ flag: true, completed_at: 10 })
	result := read_directory_paths('/store', true, mut fs)
	assert result.ready
	assert result.value or { []string{} } == ['/store/abcdefghjkmn', '/store/0123456789ab']
	assert fs.requests.len == 0
	fs.supply('fs.read_link', '/link', '', PathNativeResult{ text: '/target' })
	assert is_plain_directory('/link', mut fs).value == ?bool(false)
}

fn test_verified_delta_checkouts_require_confirmed_group_membership() {
	mut fs := PathHost{}
	for path in ['/one', '/two', '/three'] {
		fs.supply('fs.canonicalize', path.clone(), '', PathNativeResult{ text: path.clone() })
	}
	fs.supply('worktree.discover_confirmed_root_repo_metadata', '/one', '', PathNativeResult{ repository_metadata: ConfirmedRootRepoMetadata{ common_dir: '/repo/.git', repository_dir: '/repo/.git/worktrees/one', is_linked_worktree: true }, completed_at: 10 })
	fs.supply('worktree.discover_confirmed_root_repo_metadata', '/two', '', PathNativeResult{ repository_metadata: ConfirmedRootRepoMetadata{ common_dir: '/other/.git', repository_dir: '/other/.git/worktrees/two', is_linked_worktree: true } })
	fs.supply('worktree.discover_confirmed_root_repo_metadata', '/three', '', PathNativeResult{ repository_metadata: ConfirmedRootRepoMetadata{ common_dir: '/three/.git', repository_dir: '/three/.git' } })
	result := verified_delta_checkouts(['/one', '/two', '/three'], '/repo', mut fs)
	assert result.ready
	values := result.value or { []DeltaCheckout{} }
	assert values.len == 1 && values[0].clone.checkout_path == ?string('/one')
}

fn test_registry_permalink_rebases_file_after_native_manifest_and_provider_results() {
	mut fs := PathHost{}
	fs.supply('fs.load', '/pkg/src/.cargo_vcs_info.json', '', PathNativeResult{ failure: 'missing' })
	fs.supply('fs.load', '/pkg/.cargo_vcs_info.json', '', PathNativeResult{ text: '{"git":{"sha1":"abc"},"path_in_vcs":"crates/pkg"}' })
	fs.supply('fs.load', '/pkg/Cargo.toml', '', PathNativeResult{ text: '[package]\nrepository="https://example/repo"' })
	first := get_permalink_in_rust_registry_src('/pkg/src/lib.rs', 3, 7, 9, mut fs)
	assert !first.ready && fs.requests.last().kind == 'toml.parse_cargo_manifest'
	fs.complete(first.request_id, PathNativeResult{ text: 'https://example/repo' })
	second := get_permalink_in_rust_registry_src('/pkg/src/lib.rs', 3, 7, 9, mut fs)
	assert !second.ready && fs.requests.last().kind == 'hosting.parse_git_remote_url'
	fs.complete(second.request_id, PathNativeResult{
		data: {
			'provider': 'native-provider'
			'remote':   'native-remote'
		}
	})
	third := get_permalink_in_rust_registry_src('/pkg/src/lib.rs', 3, 7, 9, mut fs)
	assert !third.ready && fs.requests.last().kind == 'hosting.build_permalink'
	input := json2.decode[RegistryPermalinkInput](fs.requests.last().payload) or { panic(err) }
	assert input.path == 'crates/pkg/src/lib.rs'
	assert input.sha == 'abc' && input.start == 3 && input.end == 7
	fs.complete(third.request_id, PathNativeResult{ text: 'https://example/permalink' })
	final := get_permalink_in_rust_registry_src('/pkg/src/lib.rs', 3, 7, 9, mut fs)
	assert final.ready && final.value == ?string('https://example/permalink')
}

fn test_native_repository_reference_and_submodule_rules() {
	assert Upstream{ ref_name: 'refs/remotes/origin/main' }.remote_name() == ?string('origin')
	assert Upstream{ ref_name: 'origin/main' }.remote_name() == none
	assert Upstream{ ref_name: 'refs/remotes/' }.remote_name() == ?string('')
	assert Branch{ ref_name: 'refs/remotes/upstream/topic' }.remote_name() == ?string('upstream')
	assert is_submodule_git_dir('/Foo/foo.git/modules/Bar')
	assert is_submodule_git_dir('/Foo/.git/modules/nested/modules/Baz')
	assert !is_submodule_git_dir('/Foo/.git/../modules/Bar')
	assert !is_submodule_git_dir('/Foo/modules/Bar')
	assert !is_submodule_git_dir('')
}

fn test_windows_prefixes_parent_slices_and_verbatim_joins_follow_native_paths() {
	assert PathStyle.windows.parent('C:/repo/dir/.git') == ?string('C:/repo/dir')
	assert PathStyle.posix.parent('/a//b/c') == ?string('/a//b')
	assert PathStyle.windows.starts_with('c:\\repo\\a', 'C:')
	assert PathStyle.windows.strip_prefix('c:\\repo\\a', 'C:') == ?string('\\repo\\a')
	assert PathStyle.posix.starts_with('/a', '')
	assert PathStyle.windows.has_root('\\\\?\\C:')
	assert PathStyle.windows.normalize_lexically('\\\\?\\C:') == '\\\\?\\C:'
	assert PathStyle.windows.file_name('\\\\?\\C:\\a/b') == ?string('a/b')
	assert PathStyle.windows.join('\\\\?\\C:', 'foo') == '\\\\?\\C:\\foo'
	assert PathStyle.windows.join('\\\\?\\C:\\bar', '../../foo') == '\\\\?\\C:\\foo'
	assert PathStyle.windows.join('\\\\?\\A:\\x\\y', '/foo') == '\\\\?\\A:\\foo'
	assert PathStyle.windows.join('\\\\server\\share\\foo', '\\bar') == '\\\\server\\share\\bar'
	assert PathStyle.windows.join('\\\\.\\device\\foo', '\\bar') == '\\\\.\\device\\bar'
}

fn test_delta_probe_streams_bound_whole_native_futures_at_sixteen() {
	mut fs := PathHost{}
	paths := []string{len: 20, init: '/checkout-${index}'}
	first := verified_delta_checkouts(paths.clone(), '/repo', mut fs)
	assert !first.ready && fs.requests.len == 16
	fs.complete(fs.requests[0].id, PathNativeResult{ text: paths[0].clone() })
	second := verified_delta_checkouts(paths.clone(), '/repo', mut fs)
	assert !second.ready && fs.requests.len == 17
	assert fs.requests.last().kind == 'worktree.discover_confirmed_root_repo_metadata'
	// Finishing only canonicalization does not admit the seventeenth checkout.
	assert !fs.requests.any(it.path == '/checkout-16')
	fs.complete(fs.requests.last().id, PathNativeResult{})
	third := verified_delta_checkouts(paths.clone(), '/repo', mut fs)
	assert !third.ready && fs.requests.len == 18
	assert fs.requests.last().path == '/checkout-16'
}
