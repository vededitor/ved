// SPDX-License-Identifier: GPL-3.0-or-later
// V's concrete sum protocol replaces the external Rust ToOffset trait.
module foldmap

pub type BufferPosition = Anchor | MultiBufferOffset | Point | int

pub struct PositionRange implements IClone {
pub:
	start BufferPosition
	end   BufferPosition
}

pub struct PositionFoldInput implements Owned, IClone, Drop {
pub:
	range       PositionRange
	placeholder FoldPlaceholder
}

pub fn (input &PositionFoldInput) clone() PositionFoldInput {
	return PositionFoldInput{ range: input.range.clone(), placeholder: input.placeholder.clone() }
}

@[markused]
pub fn (mut input PositionFoldInput) drop() { input.placeholder.drop() }

pub fn (snapshot &InlaySnapshot) resolve_position(position &BufferPosition) int {
	return match position {
		Anchor { snapshot.resolve(position) }
		MultiBufferOffset { position.value }
		Point { snapshot.buffer_offset_for_point(position) }
		int { position }
	}
}

pub fn (snapshot &InlaySnapshot) resolve_range(range &PositionRange) OffsetRange {
	return OffsetRange{snapshot.resolve_position(&range.start), snapshot.resolve_position(&range.end)}
}

struct PositionInputBatch implements Owned, Drop {
mut:
	values []PositionFoldInput
}

@[markused]
fn (mut batch PositionInputBatch) drop() {
	batch.values.clear()
	unsafe { batch.values.free() }
}

pub fn (mut writer FoldMapWriter) fold_positions(ranges []PositionFoldInput) SyncResult {
	mut batch := PositionInputBatch{ values: ranges }
	defer { batch.drop() }
	mut inputs := []FoldInput{}
	for input in &batch.values {
		inputs << FoldInput{ range: writer.state.snapshot.inlay_snapshot.resolve_range(&input.range), placeholder: input.placeholder.clone() }
	}
	return writer.fold(inputs)
}

pub fn (mut writer FoldMapWriter) remove_fold_positions(ranges &[]PositionRange, type_id u64) SyncResult {
	mut offsets := []OffsetRange{}
	for range in ranges { offsets << writer.state.snapshot.inlay_snapshot.resolve_range(range) }
	return writer.remove_folds(&offsets, type_id)
}

pub fn (mut writer FoldMapWriter) unfold_intersecting_positions(ranges &[]PositionRange, inclusive bool) SyncResult {
	mut offsets := []OffsetRange{}
	for range in ranges { offsets << writer.state.snapshot.inlay_snapshot.resolve_range(range) }
	return writer.unfold_intersecting(&offsets, inclusive)
}

pub fn (snapshot &FoldSnapshot) folds_in_positions(range &PositionRange) FoldsInRange {
	return snapshot.folds_in_range(snapshot.inlay_snapshot.resolve_range(range))
}

pub fn (snapshot &FoldSnapshot) intersects_fold_position(position &BufferPosition) bool {
	return snapshot.intersects_fold(snapshot.inlay_snapshot.resolve_position(position))
}
