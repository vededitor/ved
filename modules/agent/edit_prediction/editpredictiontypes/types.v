// SPDX-License-Identifier: GPL-3.0-or-later
// crates/edit_prediction_types/src/edit_prediction_types.rs (rank 886).
module editpredictiontypes

import sync.arc

pub enum EditPredictionDiscardReason { rejected ignored }
pub enum EditPredictionRequestTrigger {
	other diagnostic_navigation explicit buffer_edit lsp_completion_accepted prediction_accepted prediction_partially_accepted editor_created provider_changed user_info_changed vim_mode_changed settings_changed
}
pub enum SuggestionDisplayType { ghost_text diff_popover jump }
pub enum Direction { prev next }
pub enum EditPredictionGranularity { word line full }

// UI2/icon host identifiers replace Rust IconName without importing Rust UI.
pub struct IconName implements Copy { pub: id u32 }
pub const zed_predict_disabled = IconName{id: 1}
pub const zed_predict_up = IconName{id: 2}
pub const zed_predict_down = IconName{id: 3}
pub const zed_predict_error = IconName{id: 4}
pub struct EditPredictionIconSet implements Copy {
pub:
	base IconName
	disabled IconName
	up IconName
	down IconName
	error IconName
}
pub fn new_icon_set(base IconName) EditPredictionIconSet { return EditPredictionIconSet{base, zed_predict_disabled, zed_predict_up, zed_predict_down, zed_predict_error} }
pub fn (icons EditPredictionIconSet) with_disabled(value IconName) EditPredictionIconSet { return EditPredictionIconSet{...icons, disabled: value} }
pub fn (icons EditPredictionIconSet) with_up(value IconName) EditPredictionIconSet { return EditPredictionIconSet{...icons, up: value} }
pub fn (icons EditPredictionIconSet) with_down(value IconName) EditPredictionIconSet { return EditPredictionIconSet{...icons, down: value} }
pub fn (icons EditPredictionIconSet) with_error(value IconName) EditPredictionIconSet { return EditPredictionIconSet{...icons, error: value} }

pub enum Bias { before after }
// Anchor identity is interpreted by the external text snapshot adapter.
pub struct Anchor implements Copy { pub: buffer_id u64 offset uint bias Bias }
pub struct AnchorRange implements Copy { pub: start Anchor end Anchor }
pub struct OffsetRange implements Copy { pub: start uint end uint }
pub struct PredictedCursorPosition implements Copy { pub: anchor Anchor offset uint }
pub fn new_cursor_position(anchor Anchor, offset uint) PredictedCursorPosition { return PredictedCursorPosition{anchor, offset} }
pub fn at_anchor(anchor Anchor) PredictedCursorPosition { return PredictedCursorPosition{anchor: anchor} }
pub enum CollectionKind { unsupported enabled disabled }
pub struct DataCollectionState implements Copy { pub: kind CollectionKind open_source bool }
pub fn (state DataCollectionState) is_supported() bool { return state.kind != .unsupported }
pub fn (state DataCollectionState) is_enabled() bool { return state.kind == .enabled }
pub fn (state DataCollectionState) is_project_open_source() bool { return state.kind != .unsupported && state.open_source }
pub struct EditPredictionUsage implements Copy { pub: used u64 limit ?u64 }

pub struct SharedText implements Owned, Drop {
pub mut:
	value arc.Arc[string] = arc.new(''.to_owned())
}
pub fn new_shared_text(value string) SharedText { return SharedText{value: arc.new(value)} }
pub fn (text &SharedText) clone() SharedText { return SharedText{value: text.value.clone()} }
pub fn (mut text SharedText) drop() { text.value.drop() }
pub struct OptionalId implements Owned, Drop {
pub mut:
	present bool
	text SharedText
}
pub fn (id &OptionalId) clone() OptionalId { return OptionalId{present: id.present, text: id.text.clone()} }
pub fn (mut id OptionalId) drop() { id.text.drop() }

pub struct PredictedEdit implements Owned, Drop {
pub mut:
	range AnchorRange
	new_text SharedText
}
pub fn (edit &PredictedEdit) clone() PredictedEdit { return PredictedEdit{range: edit.range, new_text: edit.new_text.clone()} }
pub fn (mut edit PredictedEdit) drop() { edit.new_text.drop() }

// Entity, snapshot, and preview resources are native sibling dependencies.
// A real owner must supply its destructor; numeric IDs alone never own storage.
pub struct NativeLease implements Drop {
pub:
	id u64
	@[required]
	release fn (u64)
mut:
	active bool = true
}
pub fn (mut lease NativeLease) drop() {
	if lease.active { lease.active = false; lease.release(lease.id) }
}
pub struct BufferEntity implements Owned, Drop {
pub mut:
	@[required]
	owner arc.Arc[NativeLease]
}
pub fn new_buffer_entity(id u64, release fn (u64)) BufferEntity { return BufferEntity{owner: arc.new(NativeLease{id: id, release: release})} }
pub fn (entity &BufferEntity) clone() BufferEntity { return BufferEntity{owner: entity.owner.clone()} }
pub fn (mut entity BufferEntity) drop() { entity.owner.drop() }
pub struct BufferSnapshot implements Owned, Drop {
pub mut:
	@[required]
	owner arc.Arc[NativeLease]
}
pub fn (snapshot &BufferSnapshot) clone() BufferSnapshot { return BufferSnapshot{owner: snapshot.owner.clone()} }
pub fn (mut snapshot BufferSnapshot) drop() { snapshot.owner.drop() }
pub struct EditPreview implements Owned, Drop {
pub mut:
	@[required]
	owner arc.Arc[NativeLease]
}
pub fn (preview &EditPreview) clone() EditPreview { return EditPreview{owner: preview.owner.clone()} }
pub fn (mut preview EditPreview) drop() { preview.owner.drop() }
pub struct NoPreview {}
pub type Preview = EditPreview | NoPreview
pub struct LocalPrediction implements Owned, Drop {
pub mut:
	id OptionalId
	edits []PredictedEdit
	cursor_position ?PredictedCursorPosition
	edit_preview Preview = NoPreview{}
}
pub fn (mut prediction LocalPrediction) drop() {
	prediction.id.drop()
	prediction.edits.clear()
	if mut prediction.edit_preview is EditPreview { prediction.edit_preview.drop() }
}

pub struct JumpPrediction implements Owned, Drop {
pub mut:
	id OptionalId
	snapshot BufferSnapshot
	target Anchor
}
pub fn (mut prediction JumpPrediction) drop() { prediction.id.drop(); prediction.snapshot.drop() }
pub type EditPrediction = JumpPrediction | LocalPrediction

pub fn (prediction &LocalPrediction) clone() LocalPrediction {
	mut edits := []PredictedEdit{}
	for i in 0 .. prediction.edits.len { edits << prediction.edits[i].clone() }
	preview := match prediction.edit_preview { EditPreview { Preview(prediction.edit_preview.clone()) } NoPreview { Preview(NoPreview{}) } }
	return LocalPrediction{id: prediction.id.clone(), edits: edits, cursor_position: prediction.cursor_position, edit_preview: preview}
}
pub fn (prediction &JumpPrediction) clone() JumpPrediction { return JumpPrediction{id: prediction.id.clone(), snapshot: prediction.snapshot.clone(), target: prediction.target} }
pub fn clone_prediction(prediction &EditPrediction) EditPrediction {
	return match prediction { JumpPrediction { EditPrediction(prediction.clone()) } LocalPrediction { EditPrediction(prediction.clone()) } }
}
