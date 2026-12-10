module editpredictiontypes

import sync.arc

__global native_release_total u64
fn release_test_resource(id u64) { native_release_total += id }
fn provider_name() string { return 'test_provider' }
fn provider_display_name() string { return 'Test Provider' }
fn provider_menu() bool { return true }
fn provider_icons(id u64, _ &Ui2App) EditPredictionIconSet { return new_icon_set(IconName{id: u32(id)}) }
fn provider_enabled(id u64, buffer &BufferEntity, cursor Anchor, _ &Ui2App) bool { return id == 77 && buffer.owner.get().id == 9 && cursor.offset == 12 }
fn provider_refreshing(id u64, _ &Ui2App) bool { return id == 77 }
fn provider_refresh(id u64, buffer BufferEntity, cursor Anchor, debounce DebounceDuration, trigger EditPredictionRequestTrigger, mut cx Ui2App) {
	assert id == 77 && buffer.owner.get().id == 9
	assert cursor.offset == 12
	assert debounce.seconds == ~u64(0) && debounce.nanos == 999999999
	assert trigger == .buffer_edit
	cx.identity += 1
	drop_owned(buffer)
}
fn provider_accept(id u64, mut cx Ui2App) { assert id == 77; cx.identity += 2 }
fn provider_discard(id u64, reason EditPredictionDiscardReason, mut cx Ui2App) { assert id == 77 && reason == .rejected; cx.identity += 4 }
fn provider_suggest(id u64, buffer &BufferEntity, cursor Anchor, mut cx Ui2App) ?EditPrediction {
	assert id == 77 && buffer.owner.get().id == 9 && cursor.offset == 12
	cx.identity += 8
	return LocalPrediction{edits: [PredictedEdit{range: AnchorRange{cursor, cursor}, new_text: new_shared_text('insert'.to_owned())}]}
}
fn test_delegate_defaults_forwarding_and_final_release() {
	native_release_total = 0
	if true {
		handle := new_delegate(77, release_test_resource, DelegateCallbacks{
			name: provider_name, display_name: provider_display_name, show_predictions_in_menu: provider_menu,
			icons: provider_icons, is_enabled: provider_enabled, is_refreshing: provider_refreshing,
			refresh: provider_refresh, accept: provider_accept, discard: provider_discard, suggest: provider_suggest
		})
		mut cx := Ui2App{}
		buffer := new_buffer_entity(9, release_test_resource)
		cursor := Anchor{offset: 12}
		assert handle.name() == 'test_provider'
		assert handle.display_name() == 'Test Provider'
		assert handle.show_predictions_in_menu() && !handle.show_tab_accept_marker()
		assert handle.supports_jump_to_edit()
		assert handle.icons(&cx).base.id == 77
		assert !handle.data_collection_state(&cx).is_supported()
		assert handle.usage(&cx) == none
		assert handle.can_toggle_data_collection(&cx)
		handle.toggle_data_collection(mut cx)
		handle.did_show(.ghost_text, mut cx)
		assert cx.identity == 0
		assert handle.is_enabled(&buffer, cursor, &cx)
		assert handle.is_refreshing(&cx)
		if true {
			other := handle.clone()
			assert other.name() == 'test_provider'
			assert handle.core.strong_count() == 2
		}
		assert handle.core.strong_count() == 1
		handle.refresh(buffer.clone(), cursor, DebounceDuration{seconds: ~u64(0), nanos: 999999999}, .buffer_edit, mut cx)
		assert buffer.owner.strong_count() == 1
		handle.accept(mut cx)
		handle.discard(.rejected, mut cx)
		prediction := handle.suggest(&buffer, cursor, mut cx) or { panic('missing prediction') }
		assert cx.identity == 15
		if prediction is LocalPrediction { assert *prediction.edits[0].new_text.value.get() == 'insert' } else { assert false }
		assert native_release_total == 0
	}
	assert native_release_total == 86
}
fn test_prediction_clones_preserve_shared_resources_and_release() {
	native_release_total = 0
	if true {
		local := LocalPrediction{
			id: OptionalId{present: true, text: new_shared_text('id'.to_owned())},
			edits: [PredictedEdit{new_text: new_shared_text('text'.to_owned())}],
			edit_preview: EditPreview{owner: arc.new(NativeLease{id: 5, release: release_test_resource})}
		}
		if true {
			other := local.clone()
			assert *other.id.text.value.get() == 'id'
			assert local.edits[0].new_text.value.strong_count() == 2
			if other.edit_preview is EditPreview { assert other.edit_preview.owner.strong_count() == 2 }
		}
		assert local.edits[0].new_text.value.strong_count() == 1
		if local.edit_preview is EditPreview { assert local.edit_preview.owner.strong_count() == 1 }
		assert native_release_total == 0
	}
	assert native_release_total == 5
	if true {
		jump := JumpPrediction{snapshot: BufferSnapshot{owner: arc.new(NativeLease{id: 7, release: release_test_resource})}, target: Anchor{offset: 42}}
		other := jump.clone()
		assert other.target.offset == 42 && jump.snapshot.owner.strong_count() == 2
	}
	assert native_release_total == 12
}
fn test_icon_cursor_and_collection_values() {
	icons := new_icon_set(IconName{id: 9}).with_disabled(IconName{id: 10}).with_up(IconName{id: 11}).with_down(IconName{id: 12}).with_error(IconName{id: 13})
	assert icons.base.id == 9 && icons.disabled.id == 10 && icons.up.id == 11 && icons.down.id == 12 && icons.error.id == 13
	anchor := Anchor{offset: 42}
	assert at_anchor(anchor).offset == 0
	assert new_cursor_position(anchor, 5).offset == 5
	assert !DataCollectionState{}.is_supported()
	assert DataCollectionState{kind: .enabled}.is_enabled()
	assert DataCollectionState{kind: .disabled, open_source: true}.is_project_open_source()
}
