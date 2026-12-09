// SPDX-License-Identifier: GPL-3.0-or-later
module zedpredictiondelegate

// Explicit placeholders for the untranslated sibling/native service boundary.
// They cannot manufacture successful edits, settings writes, or UI events.
pub struct MissingHost {}

pub fn (mut host MissingHost) global_store(client &Entity, user_store &Entity) !Entity {
	return error('edit prediction host: global_store is not connected')
}

pub fn (mut host MissingHost) register_project(store &Entity, project &Entity) ! {
	return error('edit prediction host: register_project is not connected')
}

pub fn (mut host MissingHost) observe_store(store &Entity, delegate_id u64) ! {
	return error('edit prediction host: observe_store is not connected')
}

pub fn (mut host MissingHost) notify(delegate_id u64) ! {
	return error('edit prediction host: notify is not connected')
}

pub fn (mut host MissingHost) icons(store &Entity) !IconSet {
	return error('edit prediction host: icons is not connected')
}

pub fn (mut host MissingHost) buffer_file(buffer &Entity) !BufferFile {
	return error('edit prediction host: buffer_file is not connected')
}

pub fn (mut host MissingHost) is_file_open_source(store &Entity, project &Entity, file &Entity) !bool {
	return error('edit prediction host: is_file_open_source is not connected')
}

pub fn (mut host MissingHost) data_collection_enabled(store &Entity) !bool {
	return error('edit prediction host: data_collection_enabled is not connected')
}

pub fn (mut host MissingHost) is_staff() !bool {
	return error('edit prediction host: is_staff is not connected')
}

pub fn (mut host MissingHost) collection_allowed_by_organization(store &Entity) !bool {
	return error('edit prediction host: collection_allowed_by_organization is not connected')
}

pub fn (mut host MissingHost) write_collection_choice(patch CollectionPatch) ! {
	return error('edit prediction host: write_collection_choice is not connected')
}

pub fn (mut host MissingHost) usage(store &Entity) !UsageValue {
	return error('edit prediction host: usage is not connected')
}

pub fn (mut host MissingHost) is_refreshing(store &Entity, project &Entity) !bool {
	return error('edit prediction host: is_refreshing is not connected')
}

pub fn (mut host MissingHost) account_eligibility(store &Entity) !AccountEligibility {
	return error('edit prediction host: account_eligibility is not connected')
}

pub fn (mut host MissingHost) prediction_at(store &Entity, buffer &Entity, cursor Anchor, project &Entity) !PredictionLookup {
	return error('edit prediction host: prediction_at is not connected')
}

pub fn (mut host MissingHost) buffer_snapshot(buffer &Entity) !BufferSnapshot {
	return error('edit prediction host: buffer_snapshot is not connected')
}

pub fn (mut host MissingHost) interpolate(prediction &Prediction, snapshot &BufferSnapshot) !Interpolation {
	return error('edit prediction host: interpolate is not connected')
}

pub fn (mut host MissingHost) refresh_context(store &Entity, project &Entity, buffer &Entity, cursor Anchor) ! {
	return error('edit prediction host: refresh_context is not connected')
}

pub fn (mut host MissingHost) refresh_prediction(store &Entity, project Entity, buffer Entity, cursor Anchor, debounce Duration, trigger RequestTrigger) ! {
	return error('edit prediction host: refresh_prediction is not connected')
}

pub fn (mut host MissingHost) accept_prediction(store &Entity, project &Entity) ! {
	return error('edit prediction host: accept_prediction is not connected')
}

pub fn (mut host MissingHost) reject_prediction(store &Entity, project &Entity, reason RejectReason) ! {
	return error('edit prediction host: reject_prediction is not connected')
}

pub fn (mut host MissingHost) did_show_prediction(store &Entity, project &Entity, display_type DisplayType) ! {
	return error('edit prediction host: did_show_prediction is not connected')
}

pub fn (mut host MissingHost) anchor_row(anchor Anchor, snapshot &BufferSnapshot) !u32 {
	return error('edit prediction host: anchor_row is not connected')
}

pub fn (mut host MissingHost) buffer_anchor_row(anchor Anchor, buffer &Entity) !u32 {
	return error('edit prediction host: buffer_anchor_row is not connected')
}
