module gitconflictview

import sync.arc

struct Store {]
	mut:
	set arc.Arc[ConflictSet]
	open_count int
	subscribe_count int
	resolved bool
	ranges []Range
}
fn (mut store Store) open_conflict_set(_ u64) !arc.Arc[ConflictSet] { store.open_count++; return store.set.clone() }
fn (mut store Store) subscribe(id u64) Subscription { store.subscribe_count++; return Subscription{id: id} }
fn (mut store Store) resolve(_ &ConflictRegion, ranges &[]Range) { store.resolved = true; store.ranges = ranges.clone() }

fn conflict_set() arc.Arc[ConflictSet] {
	return arc.new(ConflictSet{buffer_id: 1 conflicts: [ConflictRegion{buffer_id: 1 range: Range{0, 20} ours: Range{3, 7} theirs: Range{11, 16} ours_branch_name: 'HEAD' theirs_branch_name: 'origin'}]})
}

fn editor_state() EditorState {
	return EditorState{buffers: [BufferSnapshot{id: 1 text: '01234567890123456789' local_file_path: '/project/file'}]
	projections: [Projection{buffer_id: 1 buffer_range: Range{0, 20} start: 100}]}
}

fn test_registration_gates_and_reuses_existing_subscription() {
	mut store := Store{set: conflict_set()}
	mut editor := editor_state()
	buffer := arc.new(BufferIdentity{id: 1})
	buffers := [buffer.clone()]
	editor.read_only = true
	register_editor(mut editor, &buffers, mut store) or { panic(err) }
	assert !editor.addon_registered
	editor.read_only = false
	register_editor(mut editor, &buffers, mut store) or { panic(err) }
	assert editor.addon_registered && store.open_count == 1 && store.subscribe_count == 1
	open_conflict_set_for_buffer(mut editor, &buffer, mut store) or { panic(err) }
	assert store.open_count == 1 && store.subscribe_count == 1
	assert editor.blocks.len == 1 && editor.highlights.len == 6
}

fn test_highlights_convert_ranges_and_obsolete_blocks_are_removed() {
	mut store := Store{set: conflict_set()}
	mut editor := editor_state()
	editor.addon_registered = true
	buffer_ranges_updated(mut editor, store.set.clone(), mut store) or { panic(err) }
	assert editor.highlights[0].range == Range{100, 116}
	assert editor.highlights[2].range == Range{103, 107}
	first_id := editor.blocks[0].id
	conflicts_updated(mut editor, &store.set, ConflictSetUpdate{old_range: Range{0, 1} new_range: Range{0, 1}}) or { panic(err) }
	assert editor.blocks.len == 1 && editor.blocks[0].id != first_id
	assert editor.highlights.len == 6
	assert editor.addon.buffers[0].block_ids.len == 1
}

fn test_invalid_old_range_is_clamped_and_invalid_new_range_fails() {
	mut store := Store{set: conflict_set()}
	mut editor := editor_state()
	editor.addon_registered = true
	buffer_ranges_updated(mut editor, store.set.clone(), mut store) or { panic(err) }
	conflicts_updated(mut editor, &store.set, ConflictSetUpdate{old_range: Range{0, 100} new_range: Range{0, 1}}) or { panic(err) }
	assert editor.diagnostics.len == 1 && editor.blocks.len == 1
	if _ := conflicts_updated(mut editor, &store.set, ConflictSetUpdate{new_range: Range{0, 3}}) { assert false } else { assert err.msg().contains('out of bounds') }
}

fn test_resolution_checks_weak_lifetime_and_clears_block_and_highlights() {
	mut store := Store{set: conflict_set()}
	mut editor := editor_state()
	editor.addon_registered = true
	buffer_ranges_updated(mut editor, store.set.clone(), mut store) or { panic(err) }
	identity := arc.new(EditorIdentity{id: 4})
	weak := identity.downgrade()
	region := store.set.get().conflicts[0].clone()
	resolve_conflict(mut editor, &weak, region, [Range{3, 7}, Range{11, 16}], mut store)
	assert store.resolved && store.ranges.len == 2
	assert editor.blocks.len == 0 && editor.highlights.len == 0
}

fn test_button_choices_conflict_content_and_buffer_removal() {
	mut store := Store{set: conflict_set()}
	mut editor := editor_state()
	editor.addon_registered = true
	buffer_ranges_updated(mut editor, store.set.clone(), mut store) or { panic(err) }
	buttons := render_conflict_buttons(&store.set.get().conflicts[0], true)
	assert buttons.len == 4 && buttons[2].ranges == [Range{3, 7}, Range{11, 16}]
	content := conflict_content(&editor, &store.set.get().conflicts[0]) or { panic('missing') }
	assert content.conflict_text == '01234567890123456789' && content.file_path == '/project/file'
	ids := [u64(1)]
	buffers_removed(mut editor, &ids)
	assert editor.blocks.len == 0 && editor.addon.buffers.len == 0
}

fn test_conflict_indicator_filters_current_status_and_reset_only_on_changed_set() {
	paths := [[RepositoryPath{recorded_merge_head: true currently_conflicted: true project_path: 'one'}, RepositoryPath{recorded_merge_head: true currently_conflicted: false project_path: 'resolved'}, RepositoryPath{recorded_merge_head: true currently_conflicted: true project_path: none}]]
	mut indicator := new_indicator(&paths, Subscription{})
	mut settings := AgentSettings{}
	assert indicator.conflicted_paths == ['one']
	assert indicator.render(&settings).message == 'Resolve Merge Conflict with Agent'
	indicator.dismiss()
	indicator.on_git_store_event(.statuses_changed, &settings, false, &paths)
	assert indicator.dismissed
	new_paths := [[RepositoryPath{recorded_merge_head: true currently_conflicted: true project_path: 'two'}]]
	indicator.on_git_store_event(.conflicts_updated, &settings, true, &new_paths)
	assert indicator.dismissed
	indicator.on_git_store_event(.conflicts_updated, &settings, false, &new_paths)
	assert !indicator.dismissed
	assert indicator.resolve_with_agent() == ['two']
	assert indicator.dismissed
	indicator.hide_setting(mut settings)
	assert !settings.show_merge_conflict_indicator
}
