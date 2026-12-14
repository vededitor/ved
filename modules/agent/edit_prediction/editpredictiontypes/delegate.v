// SPDX-License-Identifier: GPL-3.0-or-later
module editpredictiontypes

import sync.arc

pub struct Ui2App { pub mut: identity u64 }
pub struct DebounceDuration implements Copy { pub: seconds u64 nanos u32 }

pub fn default_show_tab_accept_marker() bool { return false }
pub fn default_supports_jump_to_edit() bool { return true }
pub fn default_data_collection_state(_ u64, _ &Ui2App) DataCollectionState { return DataCollectionState{} }
pub fn default_usage(_ u64, _ &Ui2App) ?EditPredictionUsage { return none }
pub fn default_can_toggle_data_collection(_ u64, _ &Ui2App) bool { return true }
pub fn default_toggle_data_collection(_ u64, mut _ Ui2App) {}
pub fn default_did_show(_ u64, _ SuggestionDisplayType, mut _ Ui2App) {}

// Native UI2 supplies entity read/update operations as required callbacks.
// The only optional callbacks below are defaults present in the Rust trait.
pub struct DelegateCallbacks {
pub:
	@[required]
	name fn () string
	@[required]
	display_name fn () string
	@[required]
	show_predictions_in_menu fn () bool
	show_tab_accept_marker fn () bool = default_show_tab_accept_marker
	supports_jump_to_edit fn () bool = default_supports_jump_to_edit
	@[required]
	icons fn (u64, &Ui2App) EditPredictionIconSet
	data_collection_state fn (u64, &Ui2App) DataCollectionState = default_data_collection_state
	usage fn (u64, &Ui2App) ?EditPredictionUsage = default_usage
	can_toggle_data_collection fn (u64, &Ui2App) bool = default_can_toggle_data_collection
	toggle_data_collection fn (u64, mut Ui2App) = default_toggle_data_collection
	@[required]
	is_enabled fn (u64, &BufferEntity, Anchor, &Ui2App) bool
	@[required]
	is_refreshing fn (u64, &Ui2App) bool
	@[required]
	refresh fn (u64, BufferEntity, Anchor, DebounceDuration, EditPredictionRequestTrigger, mut Ui2App)
	@[required]
	accept fn (u64, mut Ui2App)
	@[required]
	discard fn (u64, EditPredictionDiscardReason, mut Ui2App)
	did_show fn (u64, SuggestionDisplayType, mut Ui2App) = default_did_show
	@[required]
	suggest fn (u64, &BufferEntity, Anchor, mut Ui2App) ?EditPrediction
}
struct DelegateCore implements Owned, Drop {
mut:
	lease NativeLease
	callbacks DelegateCallbacks
}
fn (mut core DelegateCore) drop() { core.lease.drop() }
pub struct DelegateHandle implements Owned, Drop {
mut:
	core arc.Arc[DelegateCore]
}
pub fn new_delegate(id u64, release fn (u64), callbacks DelegateCallbacks) DelegateHandle {
	return DelegateHandle{core: arc.new(DelegateCore{lease: NativeLease{id: id, release: release}, callbacks: callbacks})}
}
pub fn (handle &DelegateHandle) clone() DelegateHandle { return DelegateHandle{core: handle.core.clone()} }
pub fn (mut handle DelegateHandle) drop() { handle.core.drop() }
pub fn (handle &DelegateHandle) name() string { return handle.core.get().callbacks.name() }
pub fn (handle &DelegateHandle) display_name() string { return handle.core.get().callbacks.display_name() }
pub fn (handle &DelegateHandle) show_predictions_in_menu() bool { return handle.core.get().callbacks.show_predictions_in_menu() }
pub fn (handle &DelegateHandle) show_tab_accept_marker() bool { return handle.core.get().callbacks.show_tab_accept_marker() }
pub fn (handle &DelegateHandle) supports_jump_to_edit() bool { return handle.core.get().callbacks.supports_jump_to_edit() }
pub fn (handle &DelegateHandle) icons(cx &Ui2App) EditPredictionIconSet { return handle.core.get().callbacks.icons(handle.core.get().lease.id, cx) }
pub fn (handle &DelegateHandle) data_collection_state(cx &Ui2App) DataCollectionState { return handle.core.get().callbacks.data_collection_state(handle.core.get().lease.id, cx) }
pub fn (handle &DelegateHandle) usage(cx &Ui2App) ?EditPredictionUsage { return handle.core.get().callbacks.usage(handle.core.get().lease.id, cx) }
pub fn (handle &DelegateHandle) can_toggle_data_collection(cx &Ui2App) bool { return handle.core.get().callbacks.can_toggle_data_collection(handle.core.get().lease.id, cx) }
pub fn (handle &DelegateHandle) toggle_data_collection(mut cx Ui2App) { handle.core.get().callbacks.toggle_data_collection(handle.core.get().lease.id, mut cx) }
pub fn (handle &DelegateHandle) is_enabled(buffer &BufferEntity, position Anchor, cx &Ui2App) bool { return handle.core.get().callbacks.is_enabled(handle.core.get().lease.id, buffer, position, cx) }
pub fn (handle &DelegateHandle) is_refreshing(cx &Ui2App) bool { return handle.core.get().callbacks.is_refreshing(handle.core.get().lease.id, cx) }
// Duration preserves the full Rust seconds and subsecond nanoseconds range.
pub fn (handle &DelegateHandle) refresh(buffer BufferEntity, position Anchor, debounce DebounceDuration, trigger EditPredictionRequestTrigger, mut cx Ui2App) { handle.core.get().callbacks.refresh(handle.core.get().lease.id, buffer, position, debounce, trigger, mut cx) }
pub fn (handle &DelegateHandle) accept(mut cx Ui2App) { handle.core.get().callbacks.accept(handle.core.get().lease.id, mut cx) }
pub fn (handle &DelegateHandle) discard(reason EditPredictionDiscardReason, mut cx Ui2App) { handle.core.get().callbacks.discard(handle.core.get().lease.id, reason, mut cx) }
pub fn (handle &DelegateHandle) did_show(display SuggestionDisplayType, mut cx Ui2App) { handle.core.get().callbacks.did_show(handle.core.get().lease.id, display, mut cx) }
pub fn (handle &DelegateHandle) suggest(buffer &BufferEntity, position Anchor, mut cx Ui2App) ?EditPrediction { return handle.core.get().callbacks.suggest(handle.core.get().lease.id, buffer, position, mut cx) }
