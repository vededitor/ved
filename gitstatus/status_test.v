// vtest vflags: -ownership
module gitstatus

import sync.arc

fn test_stage_status_and_status_algebra() {
	assert StageStatus.staged.is_fully_staged()
	assert StageStatus.unstaged.is_fully_unstaged()
	assert StageStatus.partially_staged.has_staged() && StageStatus.partially_staged.has_unstaged()
	assert StageStatus.partially_staged.as_bool() == none
	assert StageStatus.staged.as_bool() or { false }
	staged := file_status_index(.modified)
	assert staged.staging() == .staged && staged.is_modified()
	unstaged := file_status_worktree(.deleted)
	assert unstaged.staging() == .unstaged && unstaged.is_deleted()
	created := from_tracked(TrackedStatus{ index_status: .deleted, worktree_status: .added })
	assert !created.is_deleted() && created.is_created() && created.staging() == .partially_staged
}

fn test_every_porcelain_conflict_pair() {
	for text in ['DD', 'AU', 'UD', 'UA', 'DU', 'AA', 'UU'] {
		status := file_status_from_bytes([text[0], text[1]]!) or { panic(err) }
		assert status.is_conflicted() && status.has_changes()
		assert status.summary().conflict == 1
	}
	ignored := file_status_from_bytes([u8(`!`), `!`]!) or { panic(err) }
	assert ignored.is_ignored() && !ignored.has_changes()
	if _ := file_status_from_bytes([u8(`X`), ` `]!) {
		assert false
	} else {
		assert err.msg().contains('Invalid status code')
	}
}

fn test_summary_accumulation_and_subtraction() {
	mut summary := summary_zero()
	added := file_status_index(.added).summary()
	summary.add_summary(&added)
	summary.add_assign(file_status_worktree(.type_changed).summary())
	summary.add_assign(git_conflict)
	assert summary.count == 3 && summary.index.added == 1 && summary.worktree.modified == 1
	assert summary.sub(git_conflict).count == 2
	assert tracked_added.add(tracked_modified).sub(tracked_modified) == tracked_added
}

fn test_status_parser_sort_directory_skip_and_recreation() {
	input := '?? z\x00D  a\x00?? a\x00?? dir/\x00broken\x00XX bad\x00?? z\x00'
	status := git_status_from_str(&input) or { panic(err) }
	entries := status.entries.get()
	assert entries.len == 2
	assert (*entries)[0].path.value == 'a' && (*entries)[1].path.value == 'z'
	assert (*entries)[0].status.tracked.index_status == .deleted
	assert (*entries)[0].status.tracked.worktree_status == .added
	assert !(*entries)[0].status.is_deleted()
}

fn test_shared_status_clones_share_arc_and_drop_last_owner() {
	input := '?? a\x00'
	first := git_status_from_str(&input) or { panic(err) }
	second := first.clone()
	assert arc.ptr_eq(&first.entries, &second.entries)
	assert first.entries.strong_count() == 2
	assert (*second.entries.get())[0].path.value == 'a'
	assert status_weak_after_scope().upgrade() == none
}

fn status_weak_after_scope() arc.Weak[[]StatusEntry] {
	input := '?? a\x00'
	status := git_status_from_str(&input) or { panic(err) }
	return status.entries.downgrade()
}

fn test_tree_diff_parses_added_deleted_modified_and_errors() {
	input := ':000000 100644 0000000000000000000000000000000000000000 0062c311b8727c3a2e3cd7a41bc9904feacf8f98 A\x00.zed/settings.json\x00' +
		':100644 000000 bb3e9ed2e97a8c02545bae243264d342c069afb3 0000000000000000000000000000000000000000 D\x00README.md\x00' +
		':100644 100644 42f097005a1f21eb2260fad02ec8c991282beee8 a437d85f63bb8c62bd78f83f40c506631fabf005 M\x00parallel.go\x00'
	diff := tree_diff_from_str(&input) or { panic(err) }
	assert diff.entries.len == 3
	assert diff.entries['.zed/settings.json'].kind == .added
	assert diff.entries['README.md'].kind == .deleted
	assert diff.entries['parallel.go'].old.bytes[0] == 0x42
	bad := ':a b invalid d M\x00x\x00'
	if _ := tree_diff_from_str(&bad) {
		assert false
	} else {
		assert err.msg().contains('object id')
	}
}

fn test_numstat_filters_binary_malformed_overflow_and_deduplicates() {
	input := '10\t5\tz.rs\n-\t-\timage.png\n10\t5\n7\t3\ta.rs\n0\t0\tz.rs\n4294967296\t0\toverflow\n1\t2\t../escape\n'
	stats := parse_numstat(&input)
	assert stats.entries.get().len == 2
	assert (*stats.entries.get())[0].path.value == 'a.rs'
	assert (*stats.entries.get())[0].stat == DiffStat{ added: 7, deleted: 3 }
	assert (*stats.entries.get())[1].stat == DiffStat{ added: 10, deleted: 5 }
}

fn test_repo_path_adapter_and_empty_default() {
	value := './dir/file/'
	path := new_repo_path(&value) or { panic(err) }
	assert path.value == 'dir/file'
	invalid := '/absolute'
	if _ := new_repo_path(&invalid) {
		assert false
	} else {
		assert err.msg().contains('absolute')
	}
	assert default_git_status().entries.get().len == 0
	assert default_git_diff_stat().entries.get().len == 0
}

fn test_numstat_rust_lines_and_unicode_trim() {
	input := '1\t2\tpart\rname.rs\n\u00a0 3\t4\tunicode.rs\u3000\n'
	stats := parse_numstat(&input)
	entries := stats.entries.get()
	assert entries.len == 2
	assert (*entries)[0].path.value == 'part\rname.rs'
	assert (*entries)[1].path.value == 'unicode.rs'
	assert (*entries)[1].stat.added == 3
}

fn test_repo_path_sort_orders_components_before_punctuation() {
	input := '?? a.z\x00?? a/child\x00?? a-z\x00?? a\x00'
	status := git_status_from_str(&input) or { panic(err) }
	entries := status.entries.get()
	assert (*entries)[0].path.value == 'a'
	assert (*entries)[1].path.value == 'a/child'
	assert (*entries)[2].path.value == 'a-z'
	assert (*entries)[3].path.value == 'a.z'
}
