// vtest vflags: -ownership
module projectbookmarks

import sync.arc

fn load(_ &ProjectToken, forget bool) ![]Bookmark {
	assert forget
	buffer := arc.new(Buffer{ id: 7, text: 'first\nsecond\nthird', path: 'src/a.v', rooted_path: 'root/src/a.v', file_present: true, worktree_id: 1 })
	other := arc.new(Buffer{ id: 8, text: 'unknown', file_present: false })
	return [Bookmark{ label: 'second', path: 'backup/a.v', buffer: buffer, anchor: Anchor{7} },
		Bookmark{ label: 'fallback', path: 'lost/a.v', buffer: other, anchor: Anchor{0} }]
}

fn matcher(candidates &[]Candidate, query &string) ![]FuzzyMatch {
	mut result := []FuzzyMatch{}
	for c in candidates {
		if query.len == 0 || c.label.contains(*query) {
			result << FuzzyMatch{ candidate_id: c.id, text: c.label.clone(), positions: [0] }
		}
	}
	result << FuzzyMatch{ candidate_id: 99, text: 'invalid' }
	return result
}

fn open_secondary(request &OpenRequest) ! {
	assert request.workspace_id == 2 && request.buffer_id == 7 && !request.focus
	assert request.activate && request.reuse && request.show
	assert request.point == Point{1, 1}
}

fn test_match_paths_rows_labels_and_preview() {
	workspace := arc.new(WorkspaceToken{2})
	mut d := new_delegate(workspace.downgrade(), arc.new(ProjectToken{3}), load)
	task := d.update_matches(''.to_owned())
	visible := [u64(1)]
	task.run(mut d, &visible, matcher)!
	assert d.match_count() == 2 && d.selected_index() == 0
	view := d.render_match(0, true)?
	assert view.labels.display_path == 'src/a.v'
	assert view.labels.line_suffix == ':2'
	assert view.labels.label == 'second' && view.icon == 'Bookmark'
	assert d.render_match(1, false)?.labels.display_path == 'lost/a.v'
	preview := d.try_get_preview_data_for_match()?
	assert preview.buffer.get().id == 7
	assert preview.start_anchor.offset == 6 && preview.end_anchor.offset == 13
	assert preview.range_start == 7 && preview.range_end == 7
	assert d.confirm(true, open_secondary)!
	assert d.dismiss_count() == 1
}

fn test_multiple_or_invisible_worktrees_include_root() {
	workspace := arc.new(WorkspaceToken{2})
	mut d := new_delegate(workspace.downgrade(), arc.new(ProjectToken{3}), load)
	task := d.update_matches('second'.to_owned())
	visible := [u64(1), 2]
	task.run(mut d, &visible, matcher)!
	assert d.render_match(0, false)?.labels.display_path == 'root/src/a.v'
	d.set_selected_index(20)
	assert d.render_match(20, false) == none
	assert d.try_get_preview_data_for_match() == none
	assert !d.confirm(false, open_secondary)!
}

fn failed_loader(_ &ProjectToken, _ bool) ![]Bookmark { return error('load failed') }

fn test_load_failure_and_unconnected_matcher() {
	workspace := arc.new(WorkspaceToken{2})
	mut d := new_delegate(workspace.downgrade(), arc.new(ProjectToken{3}), failed_loader)
	task := d.update_matches(''.to_owned())
	visible := []u64{}
	task.run(mut d, &visible, matcher)!
	assert d.match_count() == 0
	task2 := d.update_matches(''.to_owned())
	task2.run(mut d, &visible, unavailable_matcher) or {
		assert err.msg().contains('not connected')
		return
	}
	assert false
}

fn expired_workspace() arc.Weak[WorkspaceToken] {
	workspace := arc.new(WorkspaceToken{2})
	return workspace.downgrade()
}

fn test_expired_workspace_does_not_open_or_dismiss() {
	mut d := new_delegate(expired_workspace(), arc.new(ProjectToken{3}), load)
	task := d.update_matches(''.to_owned())
	visible := []u64{}
	task.run(mut d, &visible, matcher)!
	assert !d.confirm(true, open_secondary)!
	assert d.dismiss_count() == 0
}

fn test_bookmark_shared_snapshot_is_retained_by_task() {
	workspace := arc.new(WorkspaceToken{2})
	d := new_delegate(workspace.downgrade(), arc.new(ProjectToken{3}), load)
	task := d.update_matches('x'.to_owned())
	assert d.bookmarks.strong_count() == 2
	assert task.bookmarks.get().values.len == 2
}

fn released_buffer() arc.Weak[Buffer] {
	workspace := arc.new(WorkspaceToken{2})
	d := new_delegate(workspace.downgrade(), arc.new(ProjectToken{3}), load)
	return d.bookmarks.get().values[0].buffer.downgrade()
}

fn test_bookmark_collection_releases_buffer_owners() {
	weak := released_buffer()
	assert weak.upgrade() == none
}
