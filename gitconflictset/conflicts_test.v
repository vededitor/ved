// vtest vflags: -ownership
module gitconflictset

struct FixedSnapshot {
	value string
	id u64 = 1
}
fn (s &FixedSnapshot) text() string { return s.value.clone() }
fn (s &FixedSnapshot) byte_len() int { return s.value.len }
fn (s &FixedSnapshot) remote_id() u64 { return s.id }
fn (_ &FixedSnapshot) anchor_before(p int) Anchor { return Anchor{p, .before} }
fn (_ &FixedSnapshot) anchor_after(p int) Anchor { return Anchor{p, .after} }
fn (_ &FixedSnapshot) compare(a Anchor, b Anchor) int {
	if a.position < b.position { return -1 }; if a.position > b.position { return 1 }
	return int(a.bias) - int(b.bias)
}
fn (_ &FixedSnapshot) offset(a Anchor) int { return a.position }
struct Events { mut: values []ConflictSetUpdate }
fn (mut events Events) emit(update ConflictSetUpdate) { events.values << update }
struct Edits { text string mut: deletions []IndexRange }
fn (edits &Edits) snapshot() SnapshotHost { return FixedSnapshot{value: edits.text.clone()} }
fn (mut edits Edits) edit(ranges []IndexRange) { edits.deletions = ranges }

fn test_parse_diff3_empty_sides_and_owned_snapshot_clone() {
	buffer := SnapshotHost(FixedSnapshot{value: '<<<<<<< left\n||||||| base\nbase\n=======\nright\n>>>>>>> right'})
	snapshot := parse(&buffer)
	copy := snapshot.clone()
	assert snapshot.conflicts.strong_count() == 2
	regions := snapshot.conflicts.get()
	assert regions.len == 1
	assert (*regions)[0].ours_branch_name == 'left'
	assert (*regions)[0].theirs_branch_name == 'right'
	assert (*regions)[0].ours.start.bias == .before
	assert (*regions)[0].ours.end.bias == .after
	assert (*regions)[0].base?.start.position == 26
	assert (*copy.conflicts.get())[0].range.end.position == buffer.byte_len()
}

fn test_compare_query_and_clear_event() {
	buffer := SnapshotHost(FixedSnapshot{value: '<<<<<<< A\nx\n=======\ny\n>>>>>>> B\n'})
	snapshot := parse(&buffer)
	mut set := new(1, true)
	update := set.snapshot_data.compare(&snapshot, &buffer)
	assert update.old_range == IndexRange{0, 0}
	assert update.new_range == IndexRange{0, 1}
	mut events := Events{}
	set.set_snapshot(snapshot, update, mut events)
	copy := set.snapshot()
	assert copy.compare(&set.snapshot_data, &buffer).buffer_range == none
	query := AnchorRange{Anchor{0, .before}, Anchor{buffer.byte_len(), .after}}
	assert copy.conflicts_in_range(query, &buffer).len == 1
	assert set.set_has_conflict(false, mut events)
	assert !set.set_has_conflict(false, mut events)
	assert events.values.len == 2
	assert events.values[1].old_range == IndexRange{0, 1}
	assert copy.conflicts.get().len == 1
	assert set.snapshot_data.conflicts.get().len == 0
}

fn test_resolve_keeps_selected_side_and_removes_markers() {
	text := '<<<<<<< A\nx\n=======\ny\n>>>>>>> B\n'
	buffer := SnapshotHost(FixedSnapshot{value: text.clone()})
	snapshot := parse(&buffer)
	regions := snapshot.conflicts.get()
	mut edits := Edits{text: text.clone()}
	kept := [(*regions)[0].ours]
	(*regions)[0].resolve(&kept, mut edits)
	assert edits.deletions == [IndexRange{0, 10}, IndexRange{12, text.len}]
}

fn test_crlf_offsets_and_incomplete_markers() {
 buffer := SnapshotHost(FixedSnapshot{value: '<<<<<<< A\r\nx\r\n=======\r\ny\r\n>>>>>>> B\r\n'})
 snapshot := parse(&buffer)
 regions := snapshot.conflicts.get()
 assert regions.len == 1
 assert (*regions)[0].ours.start.position == 11
 assert (*regions)[0].ours.end.position == 14
 assert (*regions)[0].range.end.position == buffer.byte_len()
 incomplete := SnapshotHost(FixedSnapshot{value: '<<<<<<< A\nx\n=======\ny'})
 assert parse(&incomplete).conflicts.get().len == 0
}
