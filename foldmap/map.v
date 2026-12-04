// SPDX-License-Identifier: GPL-3.0-or-later
module foldmap

pub fn new_fold_map(inlay_snapshot InlaySnapshot) (FoldMap, FoldSnapshot) {
	summary := inlay_snapshot.text_summary()
	state := FoldMap{ snapshot: FoldSnapshot{ inlay_snapshot: inlay_snapshot, transforms: [Transform{ value: TransformSummary{ input: summary, output: summary } }] } }
	snapshot := state.snapshot.clone()
	return state, snapshot
}

pub fn (mut state FoldMap) read(inlay_snapshot InlaySnapshot, edits []InlayEdit) SyncResult {
	fold_edits := state.sync(inlay_snapshot, edits)
	state.check_invariants()
	return SyncResult{ snapshot: state.snapshot.clone(), edits: fold_edits }
}

// Transfer the state into an exclusive owned writer. finish() returns the state.
// This avoids retaining an escaping aggregate mutable reference in current V.
pub fn (state FoldMap) write(inlay_snapshot InlaySnapshot, edits []InlayEdit) (FoldMapWriter, SyncResult) {
	mut owned := state
	result := owned.read(inlay_snapshot, edits)
	return FoldMapWriter{ state: owned }, result
}

pub fn (writer FoldMapWriter) finish() FoldMap {
	return writer.state
}

pub fn (state &FoldMap) snapshot_clone() FoldSnapshot { return state.snapshot.clone() }

pub fn (writer &FoldMapWriter) snapshot_clone() FoldSnapshot {
	return writer.state.snapshot.clone()
}

pub fn (state &FoldMap) check_invariants() {
	total := prefix(&state.snapshot.transforms, state.snapshot.transforms.len)
	assert total.input.len == state.snapshot.inlay_snapshot.length
	mut previous_isomorphic := false
	for transform in &state.snapshot.transforms {
		assert transform.is_fold() || !previous_isomorphic, 'adjacent isomorphic transforms'
		previous_isomorphic = !transform.is_fold()
	}
	for index in 1 .. state.snapshot.folds.len {
		assert state.snapshot.folds[index - 1].range.cmp(&state.snapshot.folds[index].range, &state.snapshot.inlay_snapshot) <= 0
	}
}

struct FoldInputBatch implements Owned, Drop {
mut:
	values []FoldInput
}

@[markused]
fn (mut batch FoldInputBatch) drop() {
	batch.values.clear()
	unsafe { batch.values.free() }
}

pub fn (mut writer FoldMapWriter) fold(ranges []FoldInput) SyncResult {
	mut batch := FoldInputBatch{ values: ranges }
	defer { batch.drop() }
	mut edits := []InlayEdit{}
	mut new_folds := []Fold{}
	mut snapshot := writer.state.snapshot.inlay_snapshot.clone()
	defer { snapshot.drop() }
	for item in &batch.values {
		if item.range.start == item.range.end { continue }
		anchors := AnchorRange{snapshot.anchor_at(item.range.start, .right), snapshot.anchor_at(item.range.end, .left)}
		if !snapshot.same_buffer(anchors) { continue }
		id := FoldId{writer.state.next_fold_id}
		writer.state.next_fold_id++
		new_folds << Fold{ id: id, range: FoldRange{anchors}, placeholder: item.placeholder.clone() }
		inlay_range := OffsetRange{snapshot.to_inlay_offset(item.range.start), snapshot.to_inlay_offset(item.range.end)}
		edits << InlayEdit{ old: inlay_range, new: inlay_range }
	}
	// Stable insertion realizes the source's range ordering (start ascending,
	// end descending). Equal source keys have no promised unstable tie order.
	for index in 1 .. new_folds.len {
		mut cursor := index
		for cursor > 0 && new_folds[cursor].range.cmp(&new_folds[cursor - 1].range, &snapshot) < 0 {
			left := new_folds[cursor - 1].clone()
			new_folds[cursor - 1] = new_folds[cursor].clone()
			new_folds[cursor] = left
			cursor--
		}
	}
	mut combined := []Fold{}
	mut old_index := 0
	for fold in &new_folds {
		writer.state.snapshot.metadata[fold.id.value] = FoldMetadata{ range: fold.range }
		for old_index < writer.state.snapshot.folds.len && writer.state.snapshot.folds[old_index].range.cmp(&fold.range, &snapshot) <= 0 {
			combined << writer.state.snapshot.folds[old_index].clone()
			old_index++
		}
		combined << fold.clone()
	}
	for old_index < writer.state.snapshot.folds.len {
		combined << writer.state.snapshot.folds[old_index].clone()
		old_index++
	}
	writer.state.snapshot.folds.clear()
	writer.state.snapshot.folds = combined
	new_folds.clear()
	consolidated := consolidate_inlay_edits(edits)
	return writer.state.read(snapshot.clone(), consolidated)
}

pub fn (mut writer FoldMapWriter) remove_folds(ranges &[]OffsetRange, type_id u64) SyncResult {
	return writer.remove_folds_with(ranges, fn [type_id] (fold &Fold) bool {
		tag := fold.placeholder.type_tag or { return false }
		return tag == type_id
	}, false)
}

pub fn (mut writer FoldMapWriter) unfold_intersecting(ranges &[]OffsetRange, inclusive bool) SyncResult {
	return writer.remove_folds_with(ranges, fn (_ &Fold) bool { return true }, inclusive)
}

pub fn (mut writer FoldMapWriter) remove_folds_with(ranges &[]OffsetRange, should_unfold fn (&Fold) bool, inclusive bool) SyncResult {
	mut edits := []InlayEdit{}
	mut indices := []int{}
	mut snapshot := writer.state.snapshot.inlay_snapshot.clone()
	defer { snapshot.drop() }
	for range in ranges {
		for index in intersecting_folds(&snapshot, &writer.state.snapshot.folds, *range, inclusive) {
			fold := &writer.state.snapshot.folds[index]
			start := snapshot.resolve(fold.range.range.start)
			end := snapshot.resolve(fold.range.range.end)
			if should_unfold(fold) {
				if end > start {
					inlay_range := OffsetRange{snapshot.to_inlay_offset(start), snapshot.to_inlay_offset(end)}
					edits << InlayEdit{ old: inlay_range, new: inlay_range }
				}
				indices << index
				writer.state.snapshot.metadata.delete(fold.id.value)
			}
		}
	}
	indices.sort()
	mut kept := []Fold{}
	mut remove_index := 0
	for index, fold in &writer.state.snapshot.folds {
		for remove_index < indices.len && indices[remove_index] < index { remove_index++ }
		if remove_index < indices.len && indices[remove_index] == index { continue }
		kept << fold.clone()
	}
	writer.state.snapshot.folds.clear()
	writer.state.snapshot.folds = kept
	return writer.state.read(snapshot.clone(), consolidate_inlay_edits(edits))
}

pub fn (mut writer FoldMapWriter) update_fold_widths(new_widths &[]WidthUpdate) SyncResult {
	mut edits := []InlayEdit{}
	mut snapshot := writer.state.snapshot.inlay_snapshot.clone()
	defer { snapshot.drop() }
	for update in new_widths {
		if update.id.kind != .fold { continue }
		metadata := writer.state.snapshot.metadata[update.id.value] or { continue }
		if old_width := metadata.width {
			if old_width == update.width { continue }
		}
		start := snapshot.resolve(metadata.range.range.start)
		end := snapshot.resolve(metadata.range.range.end)
		range := OffsetRange{snapshot.to_inlay_offset(start), snapshot.to_inlay_offset(end)}
		edits << InlayEdit{ old: range, new: range }
		writer.state.snapshot.metadata[update.id.value] = FoldMetadata{ range: metadata.range, width: update.width }
	}
	return writer.state.read(snapshot.clone(), consolidate_inlay_edits(edits))
}
