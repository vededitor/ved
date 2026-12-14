// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/workspace/src/modal_layer.rs.
module workspacemodallayer

import sync.arc
import modules.gpui.gpuicolor

pub enum DecisionKind { dismiss pending }
pub struct DismissDecision implements Copy {
pub:
	kind DecisionKind
	should_dismiss bool = true
}
pub fn default_on_before_dismiss() DismissDecision { return DismissDecision{} }
pub fn default_fade_out_background() bool { return false }
pub struct FocusLease implements Owned, Drop {
pub:
	id u64
	release fn (u64) @[required]
}
pub fn (mut lease FocusLease) drop() { lease.release(lease.id) }
pub struct FocusHandle implements Owned, Drop { owner arc.Arc[FocusLease] }
pub fn new_focus_handle(id u64, release fn (u64)) FocusHandle { return FocusHandle{owner: arc.new(FocusLease{id: id, release: release})} }
pub fn (mut handle FocusHandle) drop() { handle.owner.drop() }
pub fn (handle &FocusHandle) clone() FocusHandle { return FocusHandle{owner: handle.owner.clone()} }
pub fn (handle &FocusHandle) id() u64 { return handle.owner.get().id }
pub fn (handle &FocusHandle) strong_count() u64 { return handle.owner.strong_count() }
pub struct WeakFocusHandle implements Owned, Drop { id u64 owner arc.Weak[FocusLease] }
pub fn (mut handle WeakFocusHandle) drop() { handle.owner.drop() }
pub fn (handle &FocusHandle) downgrade() WeakFocusHandle { return WeakFocusHandle{id: handle.id(), owner: handle.owner.downgrade()} }
pub fn (weak &WeakFocusHandle) upgrade() ?FocusHandle {
	owner := weak.owner.upgrade() or { return none }
	return FocusHandle{owner: owner}
}
fn (weak &WeakFocusHandle) is_alive() bool {
	mut handle := weak.upgrade() or { return false }
	defer { handle.drop() }
	return true
}
pub struct App implements Owned {
mut:
	reopenable_handles []WeakFocusHandle
}
pub fn register_reopenable_picker(focus &FocusHandle, mut app App) {
	mut index := 0
	for index < app.reopenable_handles.len {
		if !app.reopenable_handles[index].is_alive() { app.reopenable_handles.delete(index) }
		else { index++ }
	}
	for existing_index in 0 .. app.reopenable_handles.len { if app.reopenable_handles[existing_index].id == focus.id() { return } }
	app.reopenable_handles << focus.downgrade()
}
pub fn deregister_reopenable_picker(focus &FocusHandle, mut app App) {
	mut index := 0
	for index < app.reopenable_handles.len {
		if !app.reopenable_handles[index].is_alive() || app.reopenable_handles[index].id == focus.id() { app.reopenable_handles.delete(index) }
		else { index++ }
	}
}
pub fn focus_handle_is_reopenable(focus &FocusHandle, app &App) bool {
	for index in 0 .. app.reopenable_handles.len {
		if app.reopenable_handles[index].id == focus.id() && app.reopenable_handles[index].is_alive() { return true }
	}
	return false
}
pub fn (app &App) registered_count() int { return app.reopenable_handles.len }

// These are the missing ManagedView/entity operations. The layer owns the real
// view value through ModalCore, so stashing retains its complete mutable state.
pub interface ModalView {
	focus_handle() FocusHandle
	fade_out_background() bool
mut:
	on_before_dismiss(mut app App, mut host Host) DismissDecision
}
struct ModalState {
mut:
	views []ModalView
}
pub struct ModalCore implements Owned, Drop {
mut:
	type_name string
	state shared ModalState
}
@[markused]
fn (mut core ModalCore) drop() {
	lock core.state { core.state.views.clear() }
	core.type_name = ''
}
pub struct ModalEntity implements Owned, Drop { core arc.Arc[ModalCore] }
pub fn new_modal(type_name string, view ModalView) ModalEntity {
	shared state := ModalState{views: [view]}
	return ModalEntity{core: arc.new(ModalCore{type_name: type_name, state: state})}
}
pub fn (mut entity ModalEntity) drop() { entity.core.drop() }
pub fn (entity &ModalEntity) clone() ModalEntity { return ModalEntity{core: entity.core.clone()} }
pub fn (entity &ModalEntity) strong_count() u64 { return entity.core.strong_count() }
pub fn (entity &ModalEntity) is_type(type_name &string) bool { return entity.core.get().type_name == *type_name }
pub fn (entity &ModalEntity) on_before_dismiss(mut app App, mut host Host) DismissDecision {
	core := entity.core.get()
	lock core.state { return core.state.views[0].on_before_dismiss(mut app, mut host) }
}
pub fn (entity &ModalEntity) view() ModalEntity { return entity.clone() }
pub fn (entity &ModalEntity) focus_handle() FocusHandle {
	core := entity.core.get()
	rlock core.state { return core.state.views[0].focus_handle() }
}
pub fn (entity &ModalEntity) fade_out_background() bool {
	core := entity.core.get()
	rlock core.state { return core.state.views[0].fade_out_background() }
}
pub fn (entity &ModalEntity) subscribe_dismiss(target arc.Weak[LayerCore], mut host Host) !Subscription {
	return host.subscribe_dismiss(entity, target)!
}

pub struct Subscription implements Owned, Drop {
pub:
	id u64
	active arc.Atomic[bool]
	cancel fn (u64) @[required]
}
pub fn subscription(id u64, cancel fn (u64)) Subscription {
	return Subscription{id: id, active: arc.new_atomic(true), cancel: cancel}
}
pub fn (mut token Subscription) drop() {
	token.active.store(false)
	token.cancel(token.id)
	token.active.drop()
}
pub interface Host {
mut:
	focused() ![]FocusHandle
	new_focus_handle() !FocusHandle
	contains_focused(handle &FocusHandle) bool
	focus(handle &FocusHandle) !
	defer_focus(task FocusTask) !
	subscribe_dismiss(modal &ModalEntity, target arc.Weak[LayerCore]) !Subscription
	on_focus_out(focus &FocusHandle, target arc.Weak[LayerCore]) !Subscription
	notify()
	emit_modal_opened()
	stop_propagation()
}
pub interface ModalFactory {
	modal_type_name() string
mut:
	build(mut app App, mut host Host) !ModalEntity
}
pub struct FocusTask implements Owned { focus FocusHandle }
pub fn (task FocusTask) run(mut host Host) ! { execute_focus(task, mut host)! }
fn execute_focus(task FocusTask, mut host Host) ! {
	mut owned := task
	defer { owned.focus.drop() }
	host.focus(&owned.focus)!
}
pub struct ActiveModal implements Owned {
	modal ModalEntity
	subscriptions []Subscription
	previous_focus []FocusHandle
	focus FocusHandle
}
struct LayerState {
mut:
	active []ActiveModal
	stashed []ModalEntity
	reveal_stash_when_free bool
	dismiss_on_focus_lost bool
}
pub struct LayerCore implements Owned, Drop { state shared LayerState }
@[markused]
fn (mut core LayerCore) drop() {
	lock core.state {
		core.state.active.clear()
		core.state.stashed.clear()
	}
}
pub struct ModalLayer implements Owned, Drop { core arc.Arc[LayerCore] }
pub fn new() ModalLayer {
	shared state := LayerState{}
	return ModalLayer{core: arc.new(LayerCore{state: state})}
}
pub fn default_layer() ModalLayer { return new() }
pub fn (mut layer ModalLayer) drop() { layer.core.drop() }
pub fn (layer &ModalLayer) clone() ModalLayer { return ModalLayer{core: layer.core.clone()} }
pub fn (layer &ModalLayer) strong_count() u64 { return layer.core.strong_count() }
pub fn (layer &ModalLayer) downgrade() arc.Weak[LayerCore] { return layer.core.downgrade() }
fn upgrade_layer(weak &arc.Weak[LayerCore]) ?ModalLayer {
	core := weak.upgrade() or { return none }
	return ModalLayer{core: core}
}
fn copy_focus(handles &[]FocusHandle) []FocusHandle {
	mut result := []FocusHandle{}
	for index in 0 .. handles.len { result << (*handles)[index].clone() }
	return result
}
fn factory_type_name(factory &ModalFactory) string { return factory.modal_type_name() }
pub fn (layer &ModalLayer) toggle_modal(factory ModalFactory, mut app App, mut host Host) ! {
	mut builder := factory
	defer { drop_owned(builder) }
	type_name := factory_type_name(&builder)
	defer { drop_owned(type_name) }
	core := layer.core.get()
	mut target := layer.core.downgrade()
	defer { target.drop() }
	lock core.state {
		core.state.reveal_stash_when_free = false
		mut previous := host.focused()!
		if core.state.active.len > 0 {
			should_close := core.state.active[0].modal.is_type(&type_name)
			previous = copy_focus(&core.state.active[0].previous_focus)
			did_close := hide_state(mut core.state, &target, mut app, mut host)!
			if should_close || !did_close { return }
		}
		modal := builder.build(mut app, mut host)!
		assert modal.is_type(&type_name), 'ModalFactory returned the wrong concrete view type'
		show_state(mut core.state, modal, previous, &target, mut host)!
		host.emit_modal_opened()
	}
}
fn show_state(mut state LayerState, modal ModalEntity, previous_focus []FocusHandle, target &arc.Weak[LayerCore], mut host Host) ! {
	focus := host.new_focus_handle()!
	modal_focus := modal.focus_handle()
	dismiss := modal.subscribe_dismiss(target.clone(), mut host)!
	focus_out := host.on_focus_out(&focus, target.clone())!
	state.active = [ActiveModal{modal: modal, subscriptions: [dismiss, focus_out], previous_focus: previous_focus, focus: focus}]
	host.defer_focus(FocusTask{focus: modal_focus})!
	host.notify()
}
pub fn (layer &ModalLayer) show_modal(modal ModalEntity, previous_focus []FocusHandle, mut host Host) ! {
	core := layer.core.get()
	mut target := layer.core.downgrade()
	defer { target.drop() }
	lock core.state { show_state(mut core.state, modal, previous_focus, &target, mut host)! }
}
fn reveal_state(mut state LayerState, target &arc.Weak[LayerCore], mut host Host) !bool {
	if state.stashed.len == 0 { return false }
	if state.active.len > 0 {
		state.reveal_stash_when_free = true
		return false
	}
	modal := state.stashed.pop()
	previous := host.focused()!
	show_state(mut state, modal, previous, target, mut host)!
	host.emit_modal_opened()
	return true
}
pub fn (layer &ModalLayer) reveal_stashed_modal(mut host Host) !bool {
	core := layer.core.get()
	mut target := layer.core.downgrade()
	defer { target.drop() }
	lock core.state { return reveal_state(mut core.state, &target, mut host)! }
}
fn hide_state(mut state LayerState, target &arc.Weak[LayerCore], mut app App, mut host Host) !bool {
	if state.active.len == 0 { state.dismiss_on_focus_lost = false; return false }
	decision := state.active[0].modal.on_before_dismiss(mut app, mut host)
	if decision.kind == .pending { state.dismiss_on_focus_lost = false; return false }
	if !decision.should_dismiss { state.dismiss_on_focus_lost = true; return false }
	{
		active := state.active.pop()
		mut modal_focus := active.modal.focus_handle()
		defer { modal_focus.drop() }
		reopenable := focus_handle_is_reopenable(&modal_focus, &app)
		if active.previous_focus.len > 0 && host.contains_focused(&active.focus) { host.focus(&active.previous_focus[0])! }
		// Retain the same entity before the active record releases its subscriptions.
		// Explicit clone/release avoids a current compiler conditional partial-move
		// cleanup that would otherwise drop the entity stored in the stash.
		if reopenable { state.stashed = [active.modal.clone()] }
		host.notify()
	}
	state.dismiss_on_focus_lost = false
	if state.reveal_stash_when_free && state.active.len == 0 {
		state.reveal_stash_when_free = false
		reveal_state(mut state, target, mut host)!
	}
	return true
}
pub fn (layer &ModalLayer) hide_modal(mut app App, mut host Host) !bool {
	core := layer.core.get()
	mut target := layer.core.downgrade()
	defer { target.drop() }
	lock core.state { return hide_state(mut core.state, &target, mut app, mut host)! }
}
pub fn (layer &ModalLayer) active_modal(type_name &string) ?ModalEntity {
	core := layer.core.get()
	rlock core.state {
		if core.state.active.len == 0 || !core.state.active[0].modal.is_type(type_name) { return none }
		return core.state.active[0].modal.view()
	}
}
pub fn (layer &ModalLayer) has_active_modal() bool {
	core := layer.core.get()
	rlock core.state { return core.state.active.len > 0 }
}
pub fn (layer &ModalLayer) has_stashed_modal() bool {
	core := layer.core.get()
	rlock core.state { return core.state.stashed.len > 0 }
}
pub fn (layer &ModalLayer) dismisses_on_focus_lost() bool {
	core := layer.core.get()
	rlock core.state { return core.state.dismiss_on_focus_lost }
}

pub enum CallbackKind { dismiss focus_out }
pub struct LayerCallback implements Owned {
pub:
	kind CallbackKind
	target arc.Weak[LayerCore]
	active arc.Atomic[bool]
}
pub fn (callback &LayerCallback) invoke(mut app App, mut host Host) ! {
	if !callback.active.load() { return }
	mut layer := upgrade_layer(&callback.target) or { return }
	defer { layer.drop() }
	if callback.kind == .dismiss || layer.dismisses_on_focus_lost() { layer.hide_modal(mut app, mut host)! }
}
pub struct Overlay implements Owned {
pub:
	visible bool
	absolute bool
	size_full bool
	inset_zero bool
	occlude bool
	background ?gpuicolor.Hsla
	content_height_pixels f32
	content_top_rems f32
	content_items_center bool
	inner_row bool
	inner_occlude bool
	modal []ModalEntity
	focus []FocusHandle
mut:
	target []arc.Weak[LayerCore]
}
pub fn (layer &ModalLayer) render(elevated_surface_background gpuicolor.Hsla) Overlay {
	core := layer.core.get()
	rlock core.state {
		if core.state.active.len == 0 { return Overlay{} }
		mut background := ?gpuicolor.Hsla(none)
		if core.state.active[0].modal.fade_out_background() {
			mut color := elevated_surface_background
			color.fade_out(0.2)
			background = color
		}
		return Overlay{visible: true, absolute: true, size_full: true, inset_zero: true, occlude: true, background: background,
			content_height_pixels: 0, content_top_rems: 5, content_items_center: true, inner_row: true, inner_occlude: true,
			modal: [core.state.active[0].modal.view()], focus: [core.state.active[0].focus.clone()], target: [layer.core.downgrade()]}
	}
}
pub fn (overlay &Overlay) mouse_down(is_inner bool, is_left_button bool, mut app App, mut host Host) ! {
	if !overlay.visible || !is_left_button { return }
	if is_inner { host.stop_propagation(); return }
	mut layer := upgrade_layer(&overlay.target[0]) or { return }
	defer { layer.drop() }
	layer.hide_modal(mut app, mut host)!
}
pub interface Renderer { render(Overlay) ! }
pub struct MissingRenderer {}
pub fn (_ MissingRenderer) render(_ Overlay) ! { return error('GPUI workspace modal-layer renderer adapter is unavailable') }
