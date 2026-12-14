// SPDX-License-Identifier: Apache-2.0
module gpuiapp

import sync.arc
import sync

pub fn new_resource(id u64, release StaticResourceRelease) Resource {
	return Resource{ id: id, core: arc.new(ResourceCore{ id: id, release: release.call }) }
}

pub fn (resource &Resource) clone() Resource { return clone_resource(resource) }

fn clone_resource(resource &Resource) Resource {
	return Resource{ id: resource.id, core: resource.core.clone() }
}

@[markused]
fn (mut core ResourceCore) drop() { core.release(core.id) }

@[markused]
pub fn (mut resource Resource) drop() { resource.core.drop() }

pub fn (resource &Resource) downgrade() WeakResource {
	return WeakResource{ id: resource.id, core: resource.core.downgrade() }
}

pub fn (weak &WeakResource) clone() WeakResource { return clone_weak_resource(weak) }

fn clone_weak_resource(weak &WeakResource) WeakResource {
	return WeakResource{ id: weak.id, core: weak.core.clone() }
}

pub fn (weak &WeakResource) upgrade() []Resource {
	if core := weak.core.upgrade() { return [Resource{ id: weak.id, core: core }] }
	return []Resource{}
}

@[markused]
pub fn (mut weak WeakResource) drop() { weak.core.drop() }

pub fn (entity &Entity) clone() Entity { return clone_entity(entity) }

fn clone_entity(entity &Entity) Entity {
	return Entity{ id: entity.id, type_id: entity.type_id.clone(), owner: entity.owner.clone() }
}

pub fn (entity &Entity) downgrade() WeakEntity {
	return WeakEntity{ id: entity.id, type_id: entity.type_id.clone(), owner: entity.owner.downgrade() }
}

@[markused]
pub fn (mut entity Entity) drop() { entity.owner.drop() }

pub fn (weak &WeakEntity) clone() WeakEntity { return clone_weak_entity(weak) }

fn clone_weak_entity(weak &WeakEntity) WeakEntity {
	return WeakEntity{ id: weak.id, type_id: weak.type_id.clone(), owner: weak.owner.clone() }
}

pub fn (weak &WeakEntity) upgrade() []Entity {
	mut owners := weak.owner.upgrade()
	if owners.len == 0 { return []Entity{} }
	return [Entity{ id: weak.id, type_id: weak.type_id.clone(), owner: owners.pop() }]
}

@[markused]
pub fn (mut weak WeakEntity) drop() { weak.owner.drop() }

pub fn (focus &FocusHandle) clone() FocusHandle { return clone_focus(focus) }

fn clone_focus(focus &FocusHandle) FocusHandle {
	return FocusHandle{ id: focus.id, owner: focus.owner.clone() }
}

@[markused]
pub fn (mut focus FocusHandle) drop() { focus.owner.drop() }

// Synchronous scoped callbacks keep shared references behind the shared lock.
// The guard retains the same App allocation and releases its dynamic RefCell
// borrow group at scope exit. Unlike a Rust Ref, moving the original AppCell is
// safe: the guard owns a strong Arc, and exposes no escaping App reference.
pub fn (cell &AppCell) clone() AppCell { return clone_cell(cell) }

fn clone_cell(cell &AppCell) AppCell { return AppCell{ core: cell.core.clone() } }

@[markused]
pub fn (mut cell AppCell) drop() { cell.core.drop() }

@[markused]
pub fn (mut handle ApplicationHandle) drop() { handle.cell.drop() }

@[markused]
fn (mut core AppCore) drop() {
	lock core.state {
		clear_app(mut core.state)
	}
	core.borrow_count.drop()
}

fn clear_app(mut app App) {
	app.hot_reload.shutdown()
	app.windows_by_id.clear()
	app.window_handles.clear()
	app.entities.clear()
	app.pending_effects.clear()
	app.observers.clear()
	app.quit_observers.clear()
	app.global_action_listeners.clear()
	app.missing_glyph_callback.entry.clear()
	app.missing_glyph_callback.current.drop()
	app.hang_monitor_task.clear()
	app.active_drag.clear()
	app.platform_owned_drag.clear()
	app.loading_assets.clear()
	app.focus_handles.clear()
	app.keymap.clear()
	app.reopen_callbacks.clear()
	app.open_urls_callbacks.clear()
	app.notification_callbacks.clear()
	app.prompt_builder.clear()
	app.inspector_renderer.clear()
	app.inspector_elements.clear()
	app.owned_reopen_callbacks.clear()
	app.owned_open_urls_callbacks.clear()
	app.owned_notification_callbacks.clear()
	app.owned_prompt_builder.clear()
	app.owned_inspector_renderer.clear()
	app.owned_inspector_elements.clear()
	// Globals drop after entities, tasks and callbacks, matching tokio cancellation ordering.
	app.globals_by_type.clear()
	app.app_weak.clear()
	app.text_system_resource.drop()
	app.background.drop()
	app.foreground.drop()
	app.asset_source_resource.drop()
	app.svg_renderer_resource.drop()
	app.http_client_resource.drop()
	app.platform.drop()
}

pub fn (error &AppBorrowError) str() string {
	suffix := if error.origin.len > 0 {
		'existing ${error.existing_kind} borrow group began at ${error.origin}'
	} else {
		'origin unavailable'
	}
	return 'RefCell already borrowed: attempted ${error.kind} App borrow at ${error.attempted}; ${suffix}'
}

pub fn (error &AppBorrowError) debug() string { return error.str() }

fn borrow_error(cell &AppCell, location &string, kind string) string {
	core := cell.core.get()
	rlock core.origin {
		return AppBorrowError{ attempted: location.clone(), kind: kind.clone(), origin: core.origin.location.clone(), existing_kind: core.origin.kind.clone() }.str()
	}
}

pub fn (cell &AppCell) borrow(location string) !AppRef {
	core := cell.core.get()
	trace_borrow('borrowed')
	for {
		count := core.borrow_count.load()
		if count < 0 { return error(borrow_error(cell, &location, 'shared')) }
		if core.borrow_count.compare_and_swap(count, count + 1) {
			if count == 0 {
				lock core.origin {
					core.origin.location = location.clone()
					core.origin.kind = 'shared'
				}
			}
			return AppRef{ core: cell.core.clone() }
		}
	}
	return error('unreachable')
}

pub fn (cell &AppCell) try_borrow_mut(location string) !AppRefMut {
	core := cell.core.get()
	trace_borrow('borrowed')
	if !core.borrow_count.compare_and_swap(0, -1) {
		return error(borrow_error(cell, &location, 'mutable'))
	}
	lock core.origin {
		core.origin.location = location.clone()
		core.origin.kind = 'mutable'
	}
	return AppRefMut{ core: cell.core.clone() }
}

pub fn (cell &AppCell) borrow_mut(location string) AppRefMut {
	return cell.try_borrow_mut(location) or { panic(err) }
}

pub fn (borrow &AppRef) read[R](callback fn (&App) R) R {
	validate_scoped_result[R]()
	core := borrow.core.get()
	rlock core.state {
		return callback(&core.state)
	}
}

pub fn (borrow &AppRefMut) update[R](callback fn (mut App) R) R {
	validate_scoped_result[R]()
	core := borrow.core.get()
	lock core.state {
		return callback(mut core.state)
	}
}

@[markused]
pub fn (mut borrow AppRef) drop() {
	if !borrow.active { return }
	borrow.active = false
	trace_borrow('dropped borrow from')
	borrow.core.get().borrow_count.sub(1)
	borrow.core.drop()
}

@[markused]
pub fn (mut borrow AppRefMut) drop() {
	if !borrow.active { return }
	borrow.active = false
	trace_borrow('dropped')
	borrow.core.get().borrow_count.store(0)
	borrow.core.drop()
}

pub fn (handle &ApplicationHandle) update[R](callback fn (mut App) R) R {
	mut borrow := handle.cell.borrow_mut(@FILE_LINE)
	result := borrow.update(callback)
	borrow.drop()
	return result
}

pub fn (handle &ApplicationHandle) to_async() AsyncApp {
	return handle.update(fn (mut app App) AsyncApp { return app.to_async() })
}

pub fn (app &App) to_async() AsyncApp {
	assert app.app_weak.len > 0, 'App is not attached to an AppCell'
	return AsyncApp{ core: app.app_weak[0].clone(), background: app.background.clone(), foreground: app.foreground.clone() }
}

pub fn (app &AsyncApp) clone() AsyncApp { return clone_async(app) }

fn clone_async(app &AsyncApp) AsyncApp {
	return AsyncApp{ core: app.core.clone(), background: app.background.clone(), foreground: app.foreground.clone() }
}

@[markused]
pub fn (mut app AsyncApp) drop() {
	app.core.drop()
	app.background.drop()
	app.foreground.drop()
}

pub fn (app &AsyncApp) update[R](callback fn (mut App) R) !R {
	core := app.core.upgrade() or { return error('application has been released') }
	cell := AppCell{ core: core }
	mut borrow := cell.try_borrow_mut(@FILE_LINE)!
	result := borrow.update(callback)
	borrow.drop()
	return result
}

pub fn (mut subscription Subscription) detach() { subscription.detached = true }

@[markused]
pub fn (mut subscription Subscription) drop() {
	if !subscription.detached {
		subscription.active.store(-1)
		for index in 0 .. subscription.capture_owners.len {
			subscription.capture_owners[index].cancel()
		}
	}
	subscription.capture_owners.clear()
	subscription.active.drop()
}

@[markused]
pub fn (mut subscription MissingGlyphSubscription) drop() {
	if !subscription.detached {
		subscription.active.store(-1)
		for index in 0 .. subscription.capture_owners.len {
			subscription.capture_owners[index].cancel()
		}
	}
	if !subscription.detached && subscription.current.compare_and_swap(subscription.id, u64(0)) {
		subscription.platform.command(.disable_missing_glyphs)
	}
	subscription.capture_owners.clear()
	subscription.active.drop()
	subscription.current.drop()
	subscription.platform.drop()
}

pub fn (mut subscription MissingGlyphSubscription) detach() { subscription.detached = true }

fn trace_borrow(message string) {
	$if track_thread_borrows ? {
		eprintln('${message} ${sync.thread_id()}')
	}
}

@[markused]
pub fn (mut value ResourceValue) drop() { value.resource.drop() }

// Probe weak liveness without retaining a temporary strong owner. The explicit
// clear is necessary because this compiler misses plain array-return cleanup.
pub fn (weak &WeakResource) is_alive() bool {
	mut owners := weak.upgrade()
	live := owners.len > 0
	owners.clear()
	return live
}

pub fn (weak &WeakEntity) is_alive() bool { return weak.owner.is_alive() }
