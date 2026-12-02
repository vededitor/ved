// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module actionlog

struct Fixture {
mut:
	buffers           map[u64]SnapshotData
	native_refs       map[string]int
	generations       map[string]u64
	weak_tokens       map[u64]WeakToken
	weak_releases     int
	next_weak         u64
	anchors           map[u64]AnchorRecord
	bases             map[u64]string
	hunks             []DiffHunk
	point_edits       []PointEdit
	committed         []RowEdit
	git_text          string
	entity_retain     int
	entity_release    int
	snapshots_retain  int
	snapshots_release int
	resources_release int
	host_release      int
	next_resource     u64 = 100
	next_anchor       u64 = 1
	next_task         u64 = 1000
	workers           map[u64]u64
	events            []string
	telemetry_events  []TelemetryEvent
	deleted           int
	transactions      int
	save_started      int
	save_waited       int
	task_cancelled    int
	task_released     int
	fail_save         bool
	fail_await        bool
	fail_edits        bool
	has_git           bool
	git_reads         int
}

struct WeakToken implements IClone {
	key        string
	identity   EntityIdentity
	generation u64
}

struct AnchorRecord implements Copy {
mut:
	offset int
	bias   Bias
}

__global fixture Fixture

fn fixture_retain(_ u64, kind EntityKind, id u64) ! {
	key := '${kind}:${id}'
	if fixture.native_refs[key] == 0 { fixture.generations[key]++ }
	fixture.native_refs[key]++
	fixture.entity_retain++
}

fn fixture_release(_ u64, kind EntityKind, id u64) {
	key := '${kind}:${id}'
	assert fixture.native_refs[key] > 0
	fixture.native_refs[key]--
	fixture.entity_release++
}

fn fixture_downgrade(_ u64, kind EntityKind, id u64) !u64 {
	key := '${kind}:${id}'
	assert fixture.native_refs[key] > 0
	fixture.next_weak++
	fixture.weak_tokens[fixture.next_weak] = WeakToken{ key: key.clone(), identity: EntityIdentity{ kind: kind, id: id }, generation: fixture.generations[key] }
	return fixture.next_weak
}

fn fixture_upgrade(_ u64, token u64) ?EntityIdentity {
	if token !in fixture.weak_tokens { return none }
	record := fixture.weak_tokens[token].clone()
	if fixture.native_refs[record.key] > 0 && fixture.generations[record.key] == record.generation {
		fixture.native_refs[record.key]++
		fixture.entity_retain++
		return record.identity
	}
	return none
}

fn fixture_release_weak(_ u64, token u64) {
	fixture.weak_tokens.delete(token)
	fixture.weak_releases++
}

fn fixture_retain_snapshot(_ u64, _ u64) ! { fixture.snapshots_retain++ }

fn fixture_release_snapshot(_ u64, _ u64) { fixture.snapshots_release++ }

fn fixture_read(_ u64, buffer u64) !SnapshotData {
	fixture.events << 'read:${buffer}'
	if buffer !in fixture.buffers { return error('closed buffer') }
	data := fixture.buffers[buffer].clone()
	return data.clone()
}

fn fixture_register(_ u64, _ u64, _ u64) !u64 {
	fixture.next_resource++
	return fixture.next_resource
}

fn fixture_worker(_ u64, _ u64, buffer u64) !u64 {
	fixture.next_resource++
	fixture.workers[buffer] = fixture.next_resource
	return fixture.next_resource
}

fn fixture_create_diff(_ u64, _ &SnapshotData) !u64 {
	fixture.next_resource++
	return fixture.next_resource
}

fn fixture_restore(_ u64, _ u64) ! {}

fn fixture_resource_release(_ u64, _ ResourceKind, _ u64) { fixture.resources_release++ }

fn fixture_wake(_ u64, _ u64, buffer u64) { fixture.events << 'wake:${buffer}' }

fn fixture_git(_ u64, _ u64, _ u64) !u64 {
	if !fixture.has_git { return error('not in git') }
	return 900
}

fn fixture_git_base(_ u64, _ u64) !string {
	fixture.git_reads++
	fixture.events << 'git'
	return fixture.git_text.clone()
}

fn fixture_set_diff(_ u64, diff u64, base &string, snapshot &SnapshotData) ![]DiffHunk {
	fixture.events << 'diff:${snapshot.version.timestamp(1)}'
	fixture.bases[diff] = base.clone()
	if *base == snapshot.text { return []DiffHunk{} }
	return fixture.hunks.clone()
}

fn fixture_has_hunks(_ u64, _ u64, _ u64) !bool { return fixture.hunks.len > 0 }

fn fixture_counts(_ u64, _ u64) !DiffStats { return DiffStats{ lines_added: 2, lines_removed: 1 } }

fn fixture_edits(_ u64, _ &SnapshotData, _ &SnapshotData) ![]PointEdit {
	if fixture.fail_edits { return error('history unavailable') }
	return fixture.point_edits.clone()
}

fn fixture_lines(_ u64, _ &string, _ &string) ![]RowEdit { return fixture.committed.clone() }

fn fixture_anchor(_ u64, snapshot &SnapshotData, point Point, bias Bias) !Anchor {
	token := fixture.next_anchor
	fixture.next_anchor++
	fixture.anchors[token] = AnchorRecord{ offset: point_to_offset(&snapshot.text, point), bias: bias }
	return Anchor{ buffer_id: snapshot.buffer_id, token: token, bias: bias }
}

fn fixture_resolve(_ u64, buffer u64, anchor Anchor) !int {
	if buffer !in fixture.buffers { return error('closed buffer') }
	data := fixture.buffers[buffer].clone()
	if anchor.extreme == -1 { return 0 }
	if anchor.extreme == 1 { return data.text.len }
	record := fixture.anchors[anchor.token] or { return error('invalid anchor') }
	return record.offset
}

fn fixture_edit(_ u64, buffer u64, edits &[]AnchorEdit) ! {
	mut data := fixture.buffers[buffer].clone()
	mut index := edits.len - 1
	for index >= 0 {
		edit := &(*edits)[index]
		start := fixture_resolve(0, buffer, edit.range.start)!
		end := fixture_resolve(0, buffer, edit.range.end)!
		new_text := replace_bytes(&data.text, ByteRange{start, end}, &edit.text)
		data = snapshot_with_text(&data, new_text, data.version.clone())
		delta := edit.text.len - (end - start)
		for key in fixture.anchors.keys() {
			mut anchor := fixture.anchors[key]
			if anchor.offset > end {
				anchor.offset += delta
			} else if anchor.offset >= start {
				anchor.offset = if anchor.bias == .before { start } else { start + edit.text.len }
			}
			fixture.anchors[key] = anchor
		}
		index--
	}
	version := data.version.timestamp(1) + 1
	fixture.buffers[buffer] = snapshot_with_text(&data, data.text.clone(), version_of(version))
	fixture.events << 'edit:${buffer}'
}

fn fixture_set_text(_ u64, buffer u64, text &string) ! {
	data := fixture.buffers[buffer].clone()
	fixture.buffers[buffer] = snapshot_with_text(&data, text.clone(), version_of(data.version.timestamp(1) + 1))
	fixture.events << 'set:${buffer}'
}

fn fixture_transaction(id u64, buffer u64, text &string) ! {
	fixture.transactions++
	fixture_set_text(id, buffer, text)!
}

fn fixture_save(_ u64, _ u64, buffer u64) !u64 {
	fixture.save_started++
	fixture.events << 'save:${buffer}'
	if fixture.fail_save { return error('save adapter failed') }
	fixture.next_task++
	return fixture.next_task
}

fn fixture_delete(_ u64, _ u64, _ u64) !OptionalTicket {
	fixture.deleted++
	fixture.next_task++
	return OptionalTicket{ present: true, id: fixture.next_task }
}

fn fixture_await(_ u64, _ u64) ! {
	fixture.save_waited++
	if fixture.fail_await { return error('disk full') }
}

fn fixture_cancel(_ u64, _ u64) { fixture.task_cancelled++ }

fn fixture_release_task(_ u64, _ u64) { fixture.task_released++ }

fn fixture_forward(_ u64, _ u64, kind ForwardKind, buffer u64, read_time bool) ! {
	assert !read_time
	fixture.events << 'forward:${kind}'
	if kind == .will_delete {
		empty := ''
		fixture_set_text(0, buffer, &empty)!
	}
}

fn fixture_notify(_ u64, _ u64) { fixture.events << 'notify' }

fn fixture_telemetry(_ u64, event &TelemetryEvent) { fixture.telemetry_events << event.clone() }

fn fixture_log_error(_ u64, message &string) { fixture.events << 'error:${*message}' }

fn fixture_host_release(_ u64) { fixture.host_release++ }

fn fixture_host() Host {
	return new_host(1, NativeApi{
		retain_entity:              fixture_retain
		release_entity:             fixture_release
		downgrade_entity:           fixture_downgrade
		upgrade_entity:             fixture_upgrade
		release_weak:               fixture_release_weak
		read_buffer:                fixture_read
		retain_snapshot:            fixture_retain_snapshot
		release_snapshot:           fixture_release_snapshot
		register_lsp:               fixture_register
		create_diff:                fixture_create_diff
		install_restore_operations: fixture_restore
		subscribe_buffer:           fixture_register
		start_maintainer:           fixture_worker
		subscribe_git:              fixture_register
		release_resource:           fixture_resource_release
		wake_maintainer:            fixture_wake
		open_git_diff:              fixture_git
		git_base:                   fixture_git_base
		set_diff_base:              fixture_set_diff
		has_diff_hunks:             fixture_has_hunks
		diff_counts:                fixture_counts
		edits_since:                fixture_edits
		line_diff:                  fixture_lines
		make_anchor:                fixture_anchor
		resolve_anchor:             fixture_resolve
		edit_buffer:                fixture_edit
		set_text:                   fixture_set_text
		restore_transaction:        fixture_transaction
		save_buffer:                fixture_save
		delete_entry:               fixture_delete
		await_task:                 fixture_await
		cancel_task:                fixture_cancel
		release_task:               fixture_release_task
		forward_buffer:             fixture_forward
		notify:                     fixture_notify
		telemetry:                  fixture_telemetry
		log_error:                  fixture_log_error
		release:                    fixture_host_release
	})
}

fn version_of(n u32) Version {
	return Version{ entries: [VersionEntry{ replica_id: 1, timestamp: n }] }
}

fn set_buffer(id u64, text string, version u32, exists bool) {
	fixture.buffers[id] = SnapshotData{
		buffer_id:       id
		text:            text
		version:         version_of(version)
		native_snapshot: u64(version)
		file:            FileInfo{ absolute_path: '/file${id}', is_local: true, exists: exists, mtime: i64(version), entry_id: id }
		language:        'V'
	}
}

fn new_log(host &Host) ActionLog {
	return new_action_log(new_entity(host, .project, 1) or { panic(err) }, 2)
}

fn tracked_rows(mut log ActionLog, old string, new string, old_range RowRange, new_range RowRange) {
	log.tracked_buffers[0].diff_base = old
	log.tracked_buffers[0].unreviewed_edits = [RowEdit{ old: old_range, new: new_range }]
	host := log.host().clone()
	log.tracked_buffers[0].snapshot = new_snapshot(&host, SnapshotData{ buffer_id: 10, text: new, version: version_of(2), native_snapshot: 2 }) or { panic(err) }
}

fn test_row_conversion_and_utf8() {
	old := 'éx\ny\n'
	new := 'éx\nnew\ny\n'
	assert point_to_offset(&old, Point{ row: 0, column: 2 }) == 2
	assert max_point(&old) == Point{ row: 2 }
	eol := PointEdit{ old: PointRange{Point{0, 3}, Point{0, 3}}, new: PointRange{Point{0, 3}, Point{1, 3}} }
	assert point_to_row_edit(eol, &old, &new) == RowEdit{ old: RowRange{1, 1}, new: RowRange{1, 2} }
	final_old := 'x'
	final_new := 'x\ny'
	final_edit := PointEdit{ old: PointRange{Point{0, 1}, Point{0, 1}}, new: PointRange{Point{0, 1}, Point{1, 1}} }
	assert point_to_row_edit(final_edit, &final_old, &final_new) == RowEdit{ old: RowRange{0, 1}, new: RowRange{0, 2} }
	whole := PointEdit{ old: PointRange{Point{0, 0}, Point{1, 0}}, new: PointRange{Point{0, 0}, Point{2, 0}} }
	assert point_to_row_edit(whole, &old, &new) == RowEdit{ old: RowRange{0, 1}, new: RowRange{0, 2} }
	edits := [
		PointEdit{ old: PointRange{Point{0, 0}, Point{1, 0}}, new: PointRange{Point{0, 0}, Point{1, 0}} },
		PointEdit{ old: PointRange{Point{1, 0}, Point{2, 0}}, new: PointRange{Point{1, 0}, Point{2, 0}} },
	]
	assert merge_snapshot_edits(&edits, &old, &new) == [RowEdit{ old: RowRange{0, 2}, new: RowRange{0, 2} }]
}

fn test_user_rebase_touching_overlap_and_empty_ranges() {
	patch := [RowEdit{ old: RowRange{1, 2}, new: RowRange{1, 2} }]
	before := 'A\nB\nc\n'
	applied := apply_non_conflicting_edits(&patch, [RowEdit{ old: RowRange{0, 1}, new: RowRange{0, 1} }], 'a\nb\nc\n', &before)
	assert applied.changed && applied.text == 'A\nb\nc\n'
	after := 'a\nB\nC\n'
	later := apply_non_conflicting_edits(&patch, [RowEdit{ old: RowRange{2, 3}, new: RowRange{2, 3} }], 'a\nb\nc\n', &after)
	assert later.changed && later.text == 'a\nb\nC\n'
	conflict := apply_non_conflicting_edits(&patch, [RowEdit{ old: RowRange{1, 2}, new: RowRange{1, 2} }], 'a\nb\nc\n', &after)
	assert !conflict.changed && conflict.text == 'a\nb\nc\n'
	deletion := [RowEdit{ old: RowRange{1, 2}, new: RowRange{1, 1} }]
	touching_empty := apply_non_conflicting_edits(&deletion, [RowEdit{ old: RowRange{0, 1}, new: RowRange{0, 1} }], 'a\nb\nc\n', &after)
	assert !touching_empty.changed
	inserted := [RowEdit{ old: RowRange{1, 1}, new: RowRange{1, 2} }]
	shifted := 'a\nAI\nB\nc\n'
	rebase := apply_non_conflicting_edits(&inserted, [RowEdit{ old: RowRange{2, 3}, new: RowRange{2, 3} }], 'a\nb\nc\n', &shifted)
	assert rebase.text == 'a\nB\nc\n'
}

fn test_matching_commits_require_same_replacement() {
	base := 'a\nb\nc\n'
	agent := 'a\nB\nc\n'
	different := 'a\nX\nc\n'
	unreviewed := [RowEdit{ old: RowRange{1, 2}, new: RowRange{1, 2} }]
	assert keep_matching_committed_edits(&base, &different, &agent, &unreviewed, &unreviewed) == base
	assert keep_matching_committed_edits(&base, &agent, &agent, &unreviewed, &unreviewed) == agent
	git := 'a\nB\nc\n'
	buffer := 'a\nB\nC\n'
	assert keep_matching_committed_edits(&base, &git, &buffer, &unreviewed, &unreviewed) == git
}

fn test_linked_tracking_and_deletion_order() {
	fixture = Fixture{}
	set_buffer(10, 'old\n', 1, true)
	host := fixture_host()
	mut log := new_log(&host).with_linked_action_log(new_entity(&host, .action_log, 99) or { panic(err) })
	buffer := new_entity(&host, .buffer, 10) or { panic(err) }
	log.buffer_read(&buffer) or { panic(err) }
	path := '/file10'
	assert log.file_read_time(&path) == ?i64(1)
	assert fixture.events[0] == 'forward:read'
	set_buffer(10, 'agent\n', 2, true)
	log.buffer_edited(&buffer) or { panic(err) }
	assert log.file_read_time(&path) == ?i64(2)
	fixture.events.clear()
	log.will_delete_buffer(&buffer) or { panic(err) }
	assert log.file_read_time(&path) == none
	forward_index := fixture.events.index('forward:will_delete')
	set_index := fixture.events.index('set:10')
	wake_index := fixture.events.index('wake:10')
	assert forward_index >= 0 && set_index > forward_index && wake_index > set_index
	assert log.tracked_buffers[0].updates.last().snapshot.data_ref().text == ''
	assert log.tracked_buffers[0].status.kind == .deleted
}

fn test_new_file_reject_preserves_user_changes() {
	fixture = Fixture{}
	set_buffer(10, 'agent\n', 1, false)
	host := fixture_host()
	mut log := new_log(&host)
	buffer := new_entity(&host, .buffer, 10) or { panic(err) }
	log.buffer_created(&buffer) or { panic(err) }
	set_buffer(10, 'agent and user\n', 2, true)
	mut result := log.reject_edits_in_ranges(&buffer, [], none) or { panic(err) }
	result.task.wait() or { panic(err) }
	assert fixture.deleted == 0
	assert fixture.buffers[10].text == 'agent and user\n'
	assert log.tracked_buffers.len == 0 && result.undo.len == 0
}

fn test_new_file_with_unchanged_content_is_deleted() {
	fixture = Fixture{}
	set_buffer(10, 'agent\n', 1, false)
	host := fixture_host()
	mut log := new_log(&host)
	buffer := new_entity(&host, .buffer, 10) or { panic(err) }
	log.buffer_created(&buffer) or { panic(err) }
	mut result := log.reject_edits_in_ranges(&buffer, [], none) or { panic(err) }
	assert fixture.deleted == 1 && fixture.save_waited == 0
	result.task.wait() or { panic(err) }
	assert fixture.save_waited == 1 && result.undo.len == 0
}

fn test_overwritten_file_reject_and_undo_even_when_save_fails() {
	fixture = Fixture{}
	set_buffer(10, 'original\n', 1, true)
	host := fixture_host()
	mut log := new_log(&host)
	buffer := new_entity(&host, .buffer, 10) or { panic(err) }
	log.buffer_created(&buffer) or { panic(err) }
	set_buffer(10, 'agent\n', 2, true)
	fixture.fail_save = true
	mut result := log.reject_edits_in_ranges(&buffer, [], none) or { panic(err) }
	assert fixture.transactions == 1 && fixture.buffers[10].text == 'original\n'
	result.task.wait() or { assert err.msg() == 'save adapter failed' }
	undo := result.undo_info() or { panic('missing overwritten-file undo') }
	assert undo.status.kind == .created && undo.status.had_existing_content
	log.set_last_reject_undo(LastRejectUndo{ buffers: [undo.clone()] })
	assert log.has_pending_undo()
	fixture.fail_save = false
	mut saved := log.undo_last_reject() or { panic(err) }
	assert fixture.buffers[10].text == 'agent\n' && !log.has_pending_undo()
	assert log.tracked_buffers.len == 1
	saved.wait() or { panic(err) }
}

fn test_modified_reject_and_anchor_undo() {
	fixture = Fixture{}
	set_buffer(10, 'a\nb\nc\n', 1, true)
	host := fixture_host()
	mut log := new_log(&host)
	buffer := new_entity(&host, .buffer, 10) or { panic(err) }
	log.buffer_read(&buffer) or { panic(err) }
	set_buffer(10, 'a\nB\nc\n', 2, true)
	tracked_rows(mut log, 'a\nb\nc\n', 'a\nB\nc\n', RowRange{1, 2}, RowRange{1, 2})
	telemetry := new_telemetry('agent', 'session')
	mut result := log.reject_edits_in_ranges(&buffer, [PointRange{ start: Point{ row: 1 }, end: Point{ row: 1 } }], &telemetry) or { panic(err) }
	assert fixture.buffers[10].text == 'a\nb\nc\n'
	assert fixture.telemetry_events[0].name == 'Agent Edits Rejected'
	assert fixture.telemetry_events[0].lines_added == 1 && fixture.telemetry_events[0].lines_removed == 1
	result.task.wait() or { panic(err) }
	undo := result.undo_info() or { panic('missing modified undo') }
	log.set_last_reject_undo(LastRejectUndo{ buffers: [undo.clone()] })
	mut restored := log.undo_last_reject() or { panic(err) }
	assert fixture.buffers[10].text == 'a\nB\nc\n'
	restored.wait() or { panic(err) }
}

fn test_keep_edit_boundaries_and_created_status() {
	fixture = Fixture{}
	set_buffer(10, 'a\nB\nc\n', 2, true)
	host := fixture_host()
	mut log := new_log(&host)
	buffer := new_entity(&host, .buffer, 10) or { panic(err) }
	log.buffer_read(&buffer) or { panic(err) }
	tracked_rows(mut log, 'a\nb\nc\n', 'a\nB\nc\n', RowRange{1, 2}, RowRange{1, 2})
	log.tracked_buffers[0].status = TrackedBufferStatus{ kind: .created }
	log.keep_edits_in_range(&buffer, PointRange{ start: Point{ row: 2 }, end: Point{ row: 2 } }, none) or { panic(err) }
	assert log.tracked_buffers[0].diff_base == 'a\nB\nc\n'
	assert log.tracked_buffers[0].unreviewed_edits.len == 0
	assert log.tracked_buffers[0].status.kind == .modified
}

fn test_diff_worker_buffer_priority_and_stale_generation() {
	fixture = Fixture{ has_git: true, git_text: 'a\n' }
	set_buffer(10, 'a\n', 1, true)
	host := fixture_host()
	mut log := new_log(&host)
	buffer := new_entity(&host, .buffer, 10) or { panic(err) }
	log.buffer_read(&buffer) or { panic(err) }
	worker := log.tracked_buffers[0].maintainer.id
	set_buffer(10, 'b\n', 2, true)
	log.buffer_edited(&buffer) or { panic(err) }
	set_buffer(10, 'c\n', 3, true)
	log.buffer_edited(&buffer) or { panic(err) }
	log.git_base_changed(10, worker)
	fixture.events.clear()
	log.maintain_diff(10, worker + 1) or { panic(err) }
	assert fixture.events.len == 0
	log.maintain_diff(10, worker) or { panic(err) }
	assert fixture.events.index('diff:2') < fixture.events.index('diff:3')
	assert fixture.events.index('diff:3') < fixture.events.index('git')
	assert fixture.git_reads == 1
	assert log.tracked_buffers[0].updates.len == 0
}

fn test_stale_files_resurrection_and_stats() {
	fixture = Fixture{ hunks: [DiffHunk{}] }
	set_buffer(10, 'a', 1, true)
	host := fixture_host()
	mut log := new_log(&host)
	buffer := new_entity(&host, .buffer, 10) or { panic(err) }
	log.buffer_read(&buffer) or { panic(err) }
	set_buffer(10, 'b', 2, true)
	stale := log.stale_buffers() or { panic(err) }
	assert stale.len == 1 && stale[0].id() == 10
	assert log.diff_stats() or { panic(err) } == DiffStats{ lines_added: 2, lines_removed: 1 }
	log.tracked_buffers[0].status = TrackedBufferStatus{ kind: .deleted }
	old_worker := log.tracked_buffers[0].maintainer.id
	log.handle_buffer_event(&buffer, .file_handle_changed) or { panic(err) }
	assert log.tracked_buffers[0].status.kind == .modified
	assert log.tracked_buffers[0].maintainer.id != old_worker
	assert log.tracked_buffers[0].diff_base == 'b'
}

fn weak_after_scope(host &Host) WeakEntity {
	entity := new_entity(host, .buffer, 10) or { panic(err) }
	return entity.downgrade() or { panic(err) }
}

fn retain_drop_scope() {
	host := fixture_host()
	entity := new_entity(&host, .buffer, 10) or { panic(err) }
	other := entity.clone()
	assert entity.strong_count() == 2
	weak := other.downgrade() or { panic(err) }
	if strong := weak.upgrade() {
		assert strong.id() == 10
	} else {
		assert false
	}
	snapshot := new_snapshot(&host, SnapshotData{ buffer_id: 10, text: 'owned'.to_owned(), native_snapshot: 1 }) or { panic(err) }
	other_snapshot := snapshot.clone()
	assert other_snapshot.data_ref().text == 'owned'
}

fn test_native_lease_cleanup_and_weak_lifetime() {
	fixture = Fixture{}
	retain_drop_scope()
	assert fixture.entity_retain == 2 && fixture.entity_release == 2
	assert fixture.snapshots_retain == 1 && fixture.snapshots_release == 1
	assert fixture.host_release == 1
	host := fixture_host()
	weak := weak_after_scope(&host)
	assert weak.upgrade() == none
}

fn test_missing_adapters_are_explicit_errors() {
	host := new_host(1, NativeApi{})
	new_entity(&host, .project, 1) or {
		assert err.msg().contains('missing GPUI')
		return
	}
	assert false
}

fn weak_from_independent_wrapper(host &Host) WeakEntity {
	first := new_entity(host, .buffer, 10) or { panic(err) }
	return first.downgrade() or { panic(err) }
}

fn same_native_entity_scope(host &Host) WeakEntity {
	second := new_entity(host, .buffer, 10) or { panic(err) }
	weak := weak_from_independent_wrapper(host)
	if upgraded := weak.upgrade() {
		assert upgraded.id() == second.id()
	} else {
		assert false
	}
	return weak
}

fn test_weak_upgrade_uses_native_generation_not_wrapper_lifetime() {
	fixture = Fixture{}
	host := fixture_host()
	weak := same_native_entity_scope(&host)
	assert weak.upgrade() == none
	// Reusing a numeric ID must not revive a weak token for the old allocation.
	replacement := new_entity(&host, .buffer, 10) or { panic(err) }
	assert replacement.id() == 10
	assert weak.upgrade() == none
}

fn snapshot_with_text(data &SnapshotData, text string, version Version) SnapshotData {
	mut file := ?FileInfo(none)
	if present := data.file { file = present.clone() }
	return SnapshotData{ buffer_id: data.buffer_id, text: text, version: version, file: file, language: clone_optional_language(data), native_snapshot: data.native_snapshot }
}

fn test_reject_all_joins_every_save_and_keeps_last_undo() {
	fixture = Fixture{ hunks: [DiffHunk{}] }
	set_buffer(10, 'old ten', 1, true)
	set_buffer(20, 'old twenty', 1, true)
	host := fixture_host()
	mut log := new_log(&host)
	ten := new_entity(&host, .buffer, 10) or { panic(err) }
	twenty := new_entity(&host, .buffer, 20) or { panic(err) }
	// Reverse insertion must still produce BTreeMap entity-ID order.
	log.buffer_created(&twenty) or { panic(err) }
	log.buffer_created(&ten) or { panic(err) }
	set_buffer(10, 'new ten', 2, true)
	set_buffer(20, 'new twenty', 2, true)
	fixture.events.clear()
	mut rejection := log.reject_all_edits(none) or { panic(err) }
	assert fixture.buffers[10].text == 'old ten' && fixture.buffers[20].text == 'old twenty'
	assert log.last_reject_undo.len == 1 && log.last_reject_undo[0].buffers.len == 2
	assert fixture.events.index('save:10') < fixture.events.index('save:20')
	assert fixture.save_started == 2 && fixture.save_waited == 0
	fixture.fail_await = true
	rejection.wait() or { panic('reject_all must log save errors and finish the join') }
	assert fixture.save_waited == 2
	mut errors := 0
	for event in fixture.events { if event.starts_with('error:') { errors++ } }
	assert errors == 2
	mut restore := log.undo_last_reject() or { panic(err) }
	assert fixture.buffers[10].text == 'new ten' && fixture.buffers[20].text == 'new twenty'
	restore.wait() or { panic('undo join deliberately ignores save errors') }
	assert fixture.save_waited == 4 && !log.has_pending_undo()
}

fn test_native_editor_owner_keeps_weak_upgrade_alive() {
	fixture = Fixture{}
	host := fixture_host()
	// A native editor retains the buffer without holding any V Entity wrapper.
	fixture_retain(1, .buffer, 10) or { panic(err) }
	weak := weak_from_independent_wrapper(&host)
	if entity := weak.upgrade() {
		assert entity.id() == 10
	} else {
		assert false
	}
	fixture_release(1, .buffer, 10)
	assert weak.upgrade() == none
}

fn tracker_drop_scope() {
	host := fixture_host()
	mut log := new_log(&host)
	buffer := new_entity(&host, .buffer, 10) or { panic(err) }
	log.buffer_read(&buffer) or { panic(err) }
	log.buffer_edited(&buffer) or { panic(err) }
}

fn test_dropping_tracker_cancels_resources_and_releases_queue() {
	fixture = Fixture{}
	set_buffer(10, 'buffer', 1, true)
	tracker_drop_scope()
	assert fixture.resources_release == 3
	assert fixture.entity_retain == fixture.entity_release
	assert fixture.snapshots_retain == fixture.snapshots_release
	assert fixture.host_release == 1
}

fn test_diff_worker_failure_closes_queue() {
	fixture = Fixture{ fail_edits: true }
	set_buffer(10, 'buffer', 1, true)
	host := fixture_host()
	mut log := new_log(&host)
	buffer := new_entity(&host, .buffer, 10) or { panic(err) }
	log.buffer_read(&buffer) or { panic(err) }
	log.buffer_edited(&buffer) or { panic(err) }
	log.buffer_edited(&buffer) or { panic(err) }
	worker := log.tracked_buffers[0].maintainer.id
	log.maintain_diff(10, worker) or { assert err.msg() == 'history unavailable' }
	assert log.tracked_buffers[0].diff_worker_failed
	assert log.tracked_buffers[0].updates.len == 0
	log.buffer_edited(&buffer) or { panic(err) }
	assert log.tracked_buffers[0].updates.len == 0
}

fn project_after_log_scope(host &Host) Entity {
	log := new_log(host)
	return log.project()
}

fn test_project_accessor_retains_independent_shared_lease() {
	fixture = Fixture{}
	host := fixture_host()
	project := project_after_log_scope(&host)
	assert project.id() == 1 && project.kind() == .project
	assert fixture.entity_retain == 1 && fixture.entity_release == 0
}
