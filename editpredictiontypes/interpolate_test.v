module editpredictiontypes

struct TestSnapshot {
	version_ u64
	text string
	user_edits []UserEdit
}
fn (snapshot &TestSnapshot) version() u64 { return snapshot.version_ }
fn (_ &TestSnapshot) anchor_offset(anchor Anchor) uint { return anchor.offset }
fn (snapshot &TestSnapshot) edits_since(version u64) []UserEdit {
	assert version == 1
	return snapshot.user_edits.clone()
}
fn (snapshot &TestSnapshot) text_for_range(range OffsetRange) string { return snapshot.text[range.start..range.end].clone() }
fn (_ &TestSnapshot) anchor_after(offset uint) Anchor { return Anchor{buffer_id: 5, offset: offset, bias: .after} }
fn predicted(start uint, end uint, text string) PredictedEdit {
	return PredictedEdit{range: AnchorRange{Anchor{buffer_id: 5, offset: start}, Anchor{buffer_id: 5, offset: end}}, new_text: new_shared_text(text)}
}
fn test_interpolation_prefix_suffix_anchors_and_remaining_shared_edits() {
	old := SnapshotReader(TestSnapshot{version_: 1})
	newer := SnapshotReader(TestSnapshot{version_: 2, text: 'abc', user_edits: [UserEdit{OffsetRange{4, 4}, OffsetRange{0, 3}}]})
	current := [predicted(0, 1, 'before'.to_owned()), predicted(4, 4, 'abcdef'.to_owned()), predicted(10, 11, 'after'.to_owned())]
	if true {
		result := interpolate_edits(&old, &newer, &current) or { panic('valid prefix rejected') }
		assert result.items.len == 3
		assert result.items[0].range == current[0].range
		assert *result.items[1].new_text.value.get() == 'def'
		assert result.items[1].range == AnchorRange{Anchor{5, 4, .after}, Anchor{5, 4, .after}}
		assert result.items[2].range == current[2].range
		assert current[0].new_text.value.strong_count() == 2
		assert current[1].new_text.value.strong_count() == 1
		assert current[2].new_text.value.strong_count() == 2
	}
	assert current[0].new_text.value.strong_count() == 1
	assert current[2].new_text.value.strong_count() == 1
}
fn test_complete_acceptance_and_no_changes() {
	old := SnapshotReader(TestSnapshot{version_: 1})
	newer := SnapshotReader(TestSnapshot{version_: 2, text: 'complete', user_edits: [UserEdit{OffsetRange{2, 5}, OffsetRange{0, 8}}]})
	current := [predicted(2, 5, 'complete'.to_owned())]
	accepted := interpolate_edits(&old, &newer, &current) or { panic('exact text rejected') }
	assert accepted.items.len == 0
	unchanged := SnapshotReader(TestSnapshot{version_: 2})
	retained := interpolate_edits(&old, &unchanged, &current) or { panic('unchanged text rejected') }
	assert retained.items.len == 1
	assert *retained.items[0].new_text.value.get() == 'complete'
}
fn test_interpolation_rejects_unrelated_and_boundary_edits() {
	old := SnapshotReader(TestSnapshot{version_: 1})
	current := [predicted(0, 4, 'first'.to_owned()), predicted(4, 4, 'hello'.to_owned())]
	boundary := SnapshotReader(TestSnapshot{version_: 2, text: 'he', user_edits: [UserEdit{OffsetRange{4, 4}, OffsetRange{0, 2}}]})
	// The source advances only when model.end < user.start; equality rejects.
	assert interpolate_edits(&old, &boundary, &current) == none
	unrelated := SnapshotReader(TestSnapshot{version_: 2, text: 'other', user_edits: [UserEdit{OffsetRange{0, 4}, OffsetRange{0, 5}}]})
	assert interpolate_edits(&old, &unrelated, &current) == none
	none_current := []PredictedEdit{}
	assert interpolate_edits(&old, &unrelated, &none_current) == none
}
fn test_multiple_prefixes_and_utf8() {
	old := SnapshotReader(TestSnapshot{version_: 1})
	newer := SnapshotReader(TestSnapshot{version_: 2, text: 'é中', user_edits: [UserEdit{OffsetRange{2, 2}, OffsetRange{0, 2}}, UserEdit{OffsetRange{8, 8}, OffsetRange{2, 5}}]})
	current := [predicted(2, 2, 'éclair'.to_owned()), predicted(8, 8, '中文'.to_owned())]
	result := interpolate_edits(&old, &newer, &current) or { panic('UTF-8 prefixes rejected') }
	assert result.items.len == 2
	assert *result.items[0].new_text.value.get() == 'clair'
	assert *result.items[1].new_text.value.get() == '文'
}
