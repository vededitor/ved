// vtest vflags: -ownership
module zedpredictiondelegate

struct ProbeHost {
	MissingHost
mut:
	events []string
	eligibility AccountEligibility
	staff bool
	enabled bool = true
	predictions []Prediction
	interpolated_edits []Edit
	interpolation_valid bool = true
	settings SettingsContent
}

fn (mut host ProbeHost) global_store(client &Entity, user &Entity) !Entity { return new_entity(10) }
fn (mut host ProbeHost) register_project(store &Entity, project &Entity) ! { host.events << 'registered:${project.id()}' }
fn (mut host ProbeHost) observe_store(store &Entity, delegate_id u64) ! { host.events << 'observed:${delegate_id}' }
fn (mut host ProbeHost) notify(delegate_id u64) ! { host.events << 'notified:${delegate_id}' }
fn (mut host ProbeHost) buffer_file(buffer &Entity) !BufferFile { return BufferFile{files: [new_entity(90)]} }
fn (mut host ProbeHost) is_file_open_source(store &Entity, project &Entity, file &Entity) !bool {
	assert file.id() == 90
	host.events << 'file:${file.id()}:project:${project.id()}'
	return true
}
fn (mut host ProbeHost) data_collection_enabled(store &Entity) !bool { return host.enabled }
fn (mut host ProbeHost) is_staff() !bool { return host.staff }
fn (mut host ProbeHost) collection_allowed_by_organization(store &Entity) !bool { return true }
fn (mut host ProbeHost) write_collection_choice(patch CollectionPatch) ! { apply_collection_patch(mut host.settings, patch)! }
fn (mut host ProbeHost) account_eligibility(store &Entity) !AccountEligibility { return host.eligibility }
fn (mut host ProbeHost) prediction_at(store &Entity, buffer &Entity, cursor Anchor, project &Entity) !PredictionLookup {
	host.events << 'prediction'
	if host.predictions.len == 0 { return PredictionLookup{} }
	return PredictionLookup{predictions: [host.predictions[0].clone()]}
}
fn (mut host ProbeHost) buffer_snapshot(buffer &Entity) !BufferSnapshot {
	return BufferSnapshot{revision: 1, anchor_rows: {u64(1): u32(1), 2: 5, 3: 6, 4: 7, 5: 8}}
}
fn (mut host ProbeHost) interpolate(prediction &Prediction, snapshot &BufferSnapshot) !Interpolation {
	return Interpolation{valid: host.interpolation_valid, edits: host.interpolated_edits.clone()}
}
fn (mut host ProbeHost) refresh_context(store &Entity, project &Entity, buffer &Entity, cursor Anchor) ! { host.events << 'context' }
fn (mut host ProbeHost) refresh_prediction(store &Entity, project Entity, buffer Entity, cursor Anchor, debounce Duration, trigger RequestTrigger) ! {
	assert debounce == Duration{seconds: 1, nanoseconds: 123}
	assert trigger == .buffer_edit
	host.events << 'refresh'
}
fn (mut host ProbeHost) reject_prediction(store &Entity, project &Entity, reason RejectReason) ! { host.events << 'reject:${reason}' }
fn (mut host ProbeHost) anchor_row(anchor Anchor, snapshot &BufferSnapshot) !u32 {
	return snapshot.anchor_rows[anchor.id] or { return error('unknown anchor') }
}
fn (mut host ProbeHost) buffer_anchor_row(anchor Anchor, buffer &Entity) !u32 {
	match anchor.id { 4 { return 7 } 5 { return 8 } else { return error('unexpected live anchor query') } }
}

fn test_data_collection_keeps_native_file_identity_and_updates_optional_settings() {
	mut host := ProbeHost{}
	client := new_entity(1)
	user := new_entity(2)
	mut delegate := new(new_entity(3), [new_entity(4)], &client, &user, 5, mut host)!
	state := delegate.data_collection_state(mut host)!
	assert state.enabled && state.is_project_open_source
	assert host.events == ['registered:3', 'observed:5', 'file:90:project:3']
	assert delegate.can_toggle_data_collection(mut host)!
	host.staff = true
	assert !delegate.can_toggle_data_collection(mut host)!
	delegate.toggle_data_collection(mut host)!
	assert host.settings.edit_predictions[0].allow_data_collection? == .no
	host.settings.edit_predictions[0].other_settings['keep'] = 'yes'
	host.enabled = false
	delegate.toggle_data_collection(mut host)!
	assert host.settings.edit_predictions[0].allow_data_collection? == .yes
	assert host.settings.edit_predictions[0].other_settings['keep'] == 'yes'
	delegate.store_changed(mut host)!
	assert host.events.last() == 'notified:5'
	assert delegate.data_collection_state(mut host)!.is_project_open_source
}

fn test_refresh_gates_and_context_order_and_suggestion_preserve_cursor_offset() {
	mut host := ProbeHost{}
	client := new_entity(1)
	user := new_entity(2)
	mut delegate := new(new_entity(3), [], &client, &user, 5, mut host)!
	buffer := new_entity(4)
	assert !delegate.data_collection_state(mut host)!.enabled
	host.eligibility = AccountEligibility{account_too_young: true}
	delegate.refresh(buffer.clone(), Anchor{id: 3}, Duration{1, 123}, .buffer_edit, mut host)!
	assert host.events.len == 2
	host.eligibility = AccountEligibility{}
	delegate.refresh(buffer.clone(), Anchor{id: 3}, Duration{1, 123}, .buffer_edit, mut host)!
	assert host.events[2..] == ['prediction', 'context', 'refresh']
	host.predictions << Prediction{id: 'p1', cursor_position: PredictedCursorPosition{anchor: Anchor{id: 2}, offset: 9}, edit_preview: EditPreview{text: 'preview'}}
	host.interpolated_edits << new_edit(EditRange{Anchor{id: 2}, Anchor{id: 3}}, 'first')
	host.interpolated_edits << new_edit(EditRange{Anchor{id: 4}, Anchor{id: 4}}, 'adjacent')
	host.interpolated_edits << new_edit(EditRange{Anchor{id: 5}, Anchor{id: 5}}, 'far')
	mut suggestion := delegate.suggest(&buffer, Anchor{id: 3}, mut host)!
	prediction := suggestion.predictions.pop()
	assert prediction.edits.len == 2
	assert prediction.cursor_position?.offset == 9
	assert prediction.edit_previews[0].text == 'preview'
	assert *prediction.edits[0].replacement.get() == 'first'
	before := host.events.len
	delegate.refresh(buffer.clone(), Anchor{id: 3}, Duration{1, 123}, .buffer_edit, mut host)!
	assert host.events.len == before + 1
	host.interpolation_valid = false
	assert delegate.suggest(&buffer, Anchor{id: 3}, mut host)!.predictions.len == 0
	assert host.events.last() == 'reject:interpolate_failed'
}
