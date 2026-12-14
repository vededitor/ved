// SPDX-License-Identifier: GPL-3.0-or-later
// Zed rank 998: crates/edit_prediction/src/zed_edit_prediction_delegate.rs.
// Pinned upstream: 1ee5d079e0c70319134f3579db345be210b808bb.
module zedpredictiondelegate

import sync.arc

// Entity is a strong shared identity, matching Rust GPUI Entity/Arc ownership.
// The ui2 host keeps the associated native object alive while an identity is held.
pub struct EntityIdentity implements Drop {
pub:
	id u64
	release fn (u64) = release_identity_only
}

fn release_identity_only(id u64) {}
pub fn (mut identity EntityIdentity) drop() { identity.release(identity.id) }

pub struct Entity {
	owner arc.Arc[EntityIdentity]
}

pub fn new_entity(id u64) Entity { return Entity{owner: arc.new(EntityIdentity{id: id})} }
pub fn new_native_entity(id u64, release fn (u64)) Entity {
	return Entity{owner: arc.new(EntityIdentity{id: id, release: release})}
}
pub fn (entity &Entity) clone() Entity { return Entity{owner: entity.owner.clone()} }
pub fn (entity &Entity) id() u64 { return entity.owner.get().id }
pub fn (entity &Entity) downgrade() arc.Weak[EntityIdentity] { return entity.owner.downgrade() }

pub struct Anchor { pub: id u64 }
pub struct EditRange { pub: start Anchor end Anchor }
pub struct PredictedCursorPosition { pub: anchor Anchor offset u64 }
pub struct Duration { pub: seconds u64 nanoseconds u32 }

pub struct Edit implements IClone {
pub:
	range EditRange
	replacement arc.Arc[string]
}

pub fn new_edit(range EditRange, text string) Edit {
	return Edit{range: range, replacement: arc.new(text)}
}

pub struct EditPreview implements IClone {
pub:
	owners []Entity
	id u64
	text string
}

// Sibling BufferSnapshot is represented by an owned, immutable snapshot payload.
// Native anchor lookup belongs to Host and is tied to this revision.
pub struct BufferSnapshot implements IClone {
pub:
	revision u64
	text string
	anchor_rows map[u64]u32
}

pub enum PredictionKind { local jump }

pub struct Prediction implements IClone {
pub:
	kind PredictionKind
	id string
	snapshot BufferSnapshot
	edits []Edit
	cursor_position ?PredictedCursorPosition
	edit_preview EditPreview
}

pub struct PredictionLookup { pub: predictions []Prediction }
pub struct Interpolation { pub: valid bool edits []Edit }
// Zero or one strong native File identity. A path alone cannot distinguish
// worktrees, private files, remote files, or their license-watcher state.
pub struct BufferFile { pub: files []Entity }
pub struct Usage { pub: used u64 limit u64 }
pub struct UsageValue { pub: value ?Usage }
pub struct IconSet implements IClone { pub: base string disabled string up string down string error string }
pub struct AccountEligibility { pub: account_too_young bool overdue_invoices bool excluded_from_plan bool }
pub struct DataCollectionState { pub: enabled bool is_project_open_source bool }
pub enum CollectionChoice { no yes }
pub struct CollectionPatch { pub: initialize_edit_predictions bool = true choice CollectionChoice }
pub struct EditPredictionSettings implements IClone {
pub mut:
	allow_data_collection ?CollectionChoice
	other_settings map[string]string
}
pub struct SettingsContent {
pub mut:
	// Zero or one settings value at project.all_languages.edit_predictions.
	edit_predictions []EditPredictionSettings
}

// Executable counterpart of update_settings_file's source-local closure.
// The host performs the native read/write and invokes this mutation atomically.
pub fn apply_collection_patch(mut settings SettingsContent, patch CollectionPatch) ! {
	if settings.edit_predictions.len == 0 {
		if !patch.initialize_edit_predictions { return error('edit prediction settings are absent') }
		settings.edit_predictions << EditPredictionSettings{}
	}
	settings.edit_predictions[0].allow_data_collection = patch.choice
}
pub enum DiscardReason { rejected ignored }
pub enum RejectReason { rejected discarded interpolate_failed interpolated_empty }
pub enum DisplayType { ghost_text diff_popover jump }
pub enum RequestTrigger {
	other
	diagnostic_navigation
	explicit
	buffer_edit
	lsp_completion_accepted
	prediction_accepted
	prediction_partially_accepted
	editor_created
	provider_changed
	user_info_changed
	vim_mode_changed
	settings_changed
}

pub struct EditPrediction implements IClone {
pub:
	kind PredictionKind
	id ?string
	snapshot BufferSnapshot
	target Anchor
	edits []Edit
	cursor_position ?PredictedCursorPosition
	edit_previews []EditPreview
}

pub struct Suggestion { pub: predictions []EditPrediction }

// Only missing sibling/native operations are delegated. The translated methods
// below keep eligibility, refresh suppression, rejection and edit-window logic.
pub interface Host {
mut:
	global_store(client &Entity, user_store &Entity) !Entity
	register_project(store &Entity, project &Entity) !
	observe_store(store &Entity, delegate_id u64) !
	notify(delegate_id u64) !
	icons(store &Entity) !IconSet
	buffer_file(buffer &Entity) !BufferFile
	is_file_open_source(store &Entity, project &Entity, file &Entity) !bool
	data_collection_enabled(store &Entity) !bool
	is_staff() !bool
	collection_allowed_by_organization(store &Entity) !bool
	write_collection_choice(patch CollectionPatch) !
	usage(store &Entity) !UsageValue
	is_refreshing(store &Entity, project &Entity) !bool
	account_eligibility(store &Entity) !AccountEligibility
	prediction_at(store &Entity, buffer &Entity, cursor Anchor, project &Entity) !PredictionLookup
	buffer_snapshot(buffer &Entity) !BufferSnapshot
	interpolate(prediction &Prediction, snapshot &BufferSnapshot) !Interpolation
	refresh_context(store &Entity, project &Entity, buffer &Entity, cursor Anchor) !
	refresh_prediction(store &Entity, project Entity, buffer Entity, cursor Anchor, debounce Duration, trigger RequestTrigger) !
	accept_prediction(store &Entity, project &Entity) !
	reject_prediction(store &Entity, project &Entity, reason RejectReason) !
	did_show_prediction(store &Entity, project &Entity, display_type DisplayType) !
	anchor_row(anchor Anchor, snapshot &BufferSnapshot) !u32
	buffer_anchor_row(anchor Anchor, buffer &Entity) !u32
}

pub struct ZedEditPredictionDelegate {
	store Entity
	project Entity
	singleton_buffers []Entity
	delegate_id u64
}

pub fn new(project Entity, singleton_buffers []Entity, client &Entity, user_store &Entity,
	delegate_id u64, mut host Host) !ZedEditPredictionDelegate {
	if singleton_buffers.len > 1 { return error('a delegate can have at most one singleton buffer') }
	store := host.global_store(client, user_store)!
	host.register_project(&store, &project)!
	host.observe_store(&store, delegate_id)!
	return ZedEditPredictionDelegate{
		store: store
		project: project
		singleton_buffers: singleton_buffers
		delegate_id: delegate_id
	}
}

// The ui2 observer invokes this callback whenever the observed store changes.
pub fn (delegate &ZedEditPredictionDelegate) store_changed(mut host Host) ! {
	host.notify(delegate.delegate_id)!
}

pub fn name() string { return 'zed-predict' }
pub fn display_name() string { return "Zed's Edit Predictions" }
pub fn show_predictions_in_menu() bool { return true }
pub fn show_tab_accept_marker() bool { return true }

pub fn (delegate &ZedEditPredictionDelegate) icons(mut host Host) !IconSet {
	return host.icons(&delegate.store)!
}

pub fn (delegate &ZedEditPredictionDelegate) data_collection_state(mut host Host) !DataCollectionState {
	if delegate.singleton_buffers.len > 0 {
		file := host.buffer_file(&delegate.singleton_buffers[0])!
		if file.files.len > 0 {
			open_source := host.is_file_open_source(&delegate.store, &delegate.project, &file.files[0])!
			enabled := host.data_collection_enabled(&delegate.store)!
			return DataCollectionState{enabled: enabled, is_project_open_source: open_source}
		}
	}
	return DataCollectionState{}
}

pub fn (delegate &ZedEditPredictionDelegate) can_toggle_data_collection(mut host Host) !bool {
	if host.is_staff()! { return false }
	return host.collection_allowed_by_organization(&delegate.store)!
}

pub fn (mut delegate ZedEditPredictionDelegate) toggle_data_collection(mut host Host) ! {
	enabled := host.data_collection_enabled(&delegate.store)!
	// update_settings_file initializes project.all_languages.edit_predictions
	// when absent and sets allow_data_collection to the explicit Yes/No choice.
	host.write_collection_choice(CollectionPatch{choice: if enabled { .no } else { .yes }})!
}

pub fn (delegate &ZedEditPredictionDelegate) usage(mut host Host) !UsageValue { return host.usage(&delegate.store)! }
pub fn (delegate &ZedEditPredictionDelegate) is_enabled(buffer &Entity, cursor Anchor) bool { return true }
pub fn (delegate &ZedEditPredictionDelegate) is_refreshing(mut host Host) !bool {
	return host.is_refreshing(&delegate.store, &delegate.project)!
}

pub fn (mut delegate ZedEditPredictionDelegate) refresh(buffer Entity, cursor Anchor,
	debounce Duration, trigger RequestTrigger, mut host Host) ! {
	account := host.account_eligibility(&delegate.store)!
	if account.account_too_young || account.overdue_invoices || account.excluded_from_plan { return }
	lookup := host.prediction_at(&delegate.store, &buffer, cursor, &delegate.project)!
	if lookup.predictions.len > 0 {
		current := &lookup.predictions[0]
		if current.kind == .local {
			snapshot := host.buffer_snapshot(&buffer)!
			interpolated := host.interpolate(current, &snapshot)!
			if interpolated.valid { return }
		}
	}
	host.refresh_context(&delegate.store, &delegate.project, &buffer, cursor)!
	host.refresh_prediction(&delegate.store, delegate.project.clone(), buffer, cursor, debounce, trigger)!
}

pub fn (mut delegate ZedEditPredictionDelegate) accept(mut host Host) ! {
	host.accept_prediction(&delegate.store, &delegate.project)!
}

pub fn (mut delegate ZedEditPredictionDelegate) discard(reason DiscardReason, mut host Host) ! {
	reject := match reason { .rejected { RejectReason.rejected } .ignored { RejectReason.discarded } }
	host.reject_prediction(&delegate.store, &delegate.project, reject)!
}

pub fn (mut delegate ZedEditPredictionDelegate) did_show(display_type DisplayType, mut host Host) ! {
	host.did_show_prediction(&delegate.store, &delegate.project, display_type)!
}

pub struct RowRange { pub: start u32 end u32 }
pub struct EditWindow { pub: start int end int }

fn row_distance(a u32, b u32) u32 { return if a > b { a - b } else { b - a } }

// Select the first edit at minimum endpoint distance. Expansion remains relative
// to that closest edit (not the previous neighbour), matching the Rust loops.
pub fn closest_edit_window(rows &[]RowRange, live_start_rows &[]u32, cursor_row u32) ?EditWindow {
	if rows.len == 0 || rows.len != live_start_rows.len { return none }
	closest := closest_edit_index(rows, cursor_row) or { return none }
	mut start := closest
	for i := closest - 1; i >= 0; i-- {
		if rows[closest].start - rows[i].end <= 1 { start-- } else { break }
	}
	mut end := closest + 1
	for i in closest + 1 .. rows.len {
		if live_start_rows[i] - rows[closest].end <= 1 { end++ } else { break }
	}
	return EditWindow{start: start, end: end}
}

fn closest_edit_index(rows &[]RowRange, cursor_row u32) ?int {
	if rows.len == 0 { return none }
	mut closest := 0
	mut distance := u32(0xffffffff)
	for i, row in rows {
		start_distance := row_distance(cursor_row, row.start)
		end_distance := row_distance(cursor_row, row.end)
		candidate := if start_distance < end_distance { start_distance } else { end_distance }
		if candidate < distance { closest = i; distance = candidate }
	}
	return closest
}

pub fn (mut delegate ZedEditPredictionDelegate) suggest(buffer &Entity, cursor Anchor,
	mut host Host) !Suggestion {
	mut lookup := host.prediction_at(&delegate.store, buffer, cursor, &delegate.project)!
	if lookup.predictions.len == 0 { return Suggestion{} }
	prediction := lookup.predictions.pop()
	if prediction.kind == .jump {
		if prediction.edits.len == 0 { return error('jump prediction has no target edit') }
		return Suggestion{predictions: [EditPrediction{
			kind: .jump
			id: prediction.id.clone()
			snapshot: prediction.snapshot.clone()
			target: prediction.edits[0].range.start
		}]}
	}
	snapshot := host.buffer_snapshot(buffer)!
	interpolation := host.interpolate(&prediction, &snapshot)!
	if !interpolation.valid {
		host.reject_prediction(&delegate.store, &delegate.project, .interpolate_failed)!
		return Suggestion{}
	}
	if interpolation.edits.len == 0 {
		host.reject_prediction(&delegate.store, &delegate.project, .interpolated_empty)!
		return Suggestion{}
	}
	cursor_row := host.anchor_row(cursor, &snapshot)!
	mut rows := []RowRange{}
	for edit in interpolation.edits {
		rows << RowRange{start: host.anchor_row(edit.range.start, &snapshot)!, end: host.anchor_row(edit.range.end, &snapshot)!}
	}
	closest := closest_edit_index(&rows, cursor_row) or { return Suggestion{} }
	mut live_starts := []u32{len: rows.len}
	// The source only consults live buffer rows after the closest edit and
	// stops at its first gap; do not ask the host to resolve unused anchors.
	for i in closest + 1 .. interpolation.edits.len {
		live_starts[i] = host.buffer_anchor_row(interpolation.edits[i].range.start, buffer)!
		if live_starts[i] - rows[closest].end > 1 { break }
	}
	window := closest_edit_window(&rows, &live_starts, cursor_row) or { return Suggestion{} }
	mut edits := []Edit{}
	for i in window.start .. window.end { edits << interpolation.edits[i].clone() }
	return Suggestion{predictions: [EditPrediction{
		kind: .local
		id: prediction.id.clone()
		edits: edits
		cursor_position: prediction.cursor_position
		edit_previews: [prediction.edit_preview.clone()]
	}]}
}
