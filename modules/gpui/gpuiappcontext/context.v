// SPDX-License-Identifier: Apache-2.0
// crates/gpui/src/app/context.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuiappcontext

// Context records its App origin and retains the native App. Captures keep only weak entities unless
// the source closure explicitly retains a strong handle.
@[heap]
pub struct Context['a] implements Owned, Drop {
	origin &'a App
mut:
	runtime      App        @[required]
	entity_state WeakEntity @[required]
}

pub fn new_context['a](app &'a App, entity_state WeakEntity) Context['a] {
	return Context['a]{ origin: app, runtime: new_app(app.owner.clone(), app.api), entity_state: entity_state }
}

pub fn (cx &Context['a]) deref['a]() App {
	return new_app(cx.runtime.owner.clone(), cx.runtime.api)
}

pub fn (mut cx Context['a]) deref_mut['a]() App {
	return new_app(cx.runtime.owner.clone(), cx.runtime.api)
}

pub fn (cx &Context['a]) borrow['a]() App {
	return new_app(cx.runtime.owner.clone(), cx.runtime.api)
}

pub fn (mut cx Context['a]) borrow_mut['a]() App {
	return new_app(cx.runtime.owner.clone(), cx.runtime.api)
}

pub fn (cx &Context['a]) entity_id['a]() EntityId { return cx.entity_state.id }

pub fn (cx &Context['a]) weak_entity['a]() WeakEntity { return cx.entity_state.clone() }

pub fn (cx &Context['a]) entity['a]() Entity {
	return cx.entity_state.upgrade() or { panic('The entity must be alive if we have a entity context') }
}

fn (cx &Context['a]) install['a](kind Kind, key u64, event_type TypeId, entity_type TypeId, window WindowId, focus_id u64, pending bool, once bool, peers []WeakEntity, callback Callback) Subscription {
	mut observers := []WeakEntity{}
	if kind !in [.observe_self, .subscribe_self, .release, .release_in] {
		observers << cx.weak_entity()
	}
	mut registration := cx.runtime.api.register(&cx.runtime.owner, Registration{
		kind:        kind
		key:         key
		event_type:  event_type
		entity_type: entity_type
		window:      window
		focus_id:    focus_id
		pending:     pending
		once:        once
		observers:   observers
		peers:       peers
		callback:    callback
	})
	assert registration.subscriptions.len == 1, 'observer registry must return one subscription'
	if pending {
		assert registration.activation.len == 1, 'pending observer must return an activation'
		activation := registration.activation.pop()
		cx.runtime.api.defer_work(&cx.runtime.owner, Work{ kind: .global, activation: [activation] }, .deferred)
	}
	return registration.subscriptions.pop()
}

pub fn (cx &Context['a]) observe['a](other &Entity, callback Callback) Subscription {
	return cx.install(.observe, other.id, 0, other.kind, 0, 0, false, false, [], callback)
}

pub fn (cx &Context['a]) observe_self['a](callback Callback) Subscription {
	this := entity_key(cx.entity())
	return cx.install(.observe_self, this.id, 0, this.kind, 0, 0, false, false, [], callback)
}

pub fn (cx &Context['a]) subscribe['a](other &Entity, event_type TypeId, callback Callback) Subscription {
	return cx.install(.subscribe, other.id, event_type, other.kind, 0, 0, false, false, [], callback)
}

pub fn (cx &Context['a]) subscribe_self['a](event_type TypeId, callback Callback) Subscription {
	this := entity_key(cx.entity())
	return cx.install(.subscribe_self, this.id, event_type, this.kind, 0, 0, false, false, [], callback)
}

pub fn (cx &Context['a]) on_release['a](callback Callback) Subscription {
	return cx.install(.release, cx.entity_id(), 0, cx.entity_state.kind, 0, 0, false, true, [], callback)
}

pub fn (cx &Context['a]) observe_release['a](other &Entity, callback Callback) Subscription {
	return cx.install(.observe_release, other.id, 0, other.kind, 0, 0, false, true, [], callback)
}

pub fn (cx &Context['a]) observe_global['a](global_type TypeId, callback Callback) Subscription {
	return cx.install(.global, global_type, 0, 0, 0, 0, true, false, [], callback)
}

pub fn (cx &Context['a]) on_app_restart['a](callback Callback) Subscription {
	return cx.install(.restart, 0, 0, 0, 0, 0, false, false, [], callback)
}

pub fn (cx &Context['a]) on_app_quit['a](callback Callback) Subscription {
	return cx.install(.quit, 0, 0, 0, 0, 0, false, false, [], callback)
}

pub fn (cx &Context['a]) notify['a]() { cx.runtime.api.notify(&cx.runtime.owner, cx.entity_id()) }

pub fn (cx &Context['a]) spawn_task['a](callback Callback) Task {
	return Task{ owner: cx.runtime.api.spawn_task(&cx.runtime.owner, Work{ kind: .spawned, weak_subjects: [cx.weak_entity()], callbacks: [callback] }, .foreground) }
}

pub fn (cx &Context['a]) listener['a](callback Callback) Registration {
	return make_listener(cx.entity(), callback)
}

pub fn (cx &Context['a]) processor['a](callback Callback) Work {
	return Work{ kind: .processor, strong_subjects: [cx.entity()], callbacks: [callback] }
}

pub fn (cx &Context['a]) on_drop['a](callback Callback) Deferred {
	return Deferred{ app: cx.runtime.to_async(), work: [Work{ kind: .dropped, weak_subjects: [cx.weak_entity()], callbacks: [callback] }] }
}

pub fn (cx &Context['a]) focus_view['a](view &Entity, window WindowId) {
	id := cx.runtime.api.focus_handle(&cx.runtime.owner, view, false)
	cx.runtime.api.focus(&cx.runtime.owner, window, id)
}

pub fn (cx &Context['a]) on_next_frame['a](window WindowId, callback Callback) {
	cx.runtime.api.defer_work(&cx.runtime.owner, Work{ kind: .next_frame, window: window, strong_subjects: [cx.entity()], callbacks: [callback] }, .next_frame)
}

pub fn (cx &Context['a]) defer_in['a](window WindowId, callback Callback) {
	cx.runtime.api.ensure_window(&cx.runtime.owner, cx.entity_id(), window)
	cx.runtime.api.defer_work(&cx.runtime.owner, Work{ kind: .deferred, weak_subjects: [cx.weak_entity()], callbacks: [callback] }, .deferred)
}

pub fn (cx &Context['a]) observe_in['a](other &Entity, window WindowId, callback Callback) Subscription {
	cx.runtime.api.ensure_window(&cx.runtime.owner, cx.entity_id(), window)
	return cx.install(.observe_in, other.id, 0, other.kind, window, 0, false, false, [other.downgrade()], callback)
}

pub fn (cx &Context['a]) subscribe_in['a](other &Entity, event_type TypeId, window WindowId, callback Callback) Subscription {
	cx.runtime.api.ensure_window(&cx.runtime.owner, cx.entity_id(), window)
	return cx.install(.subscribe_in, other.id, event_type, other.kind, window, 0, false, false, [other.downgrade()], callback)
}

pub fn (cx &Context['a]) on_release_in['a](window WindowId, callback Callback) Subscription {
	this := entity_key(cx.entity())
	return cx.install(.release_in, this.id, 0, this.kind, window, 0, false, true, [], callback)
}

pub fn (cx &Context['a]) observe_release_in['a](other &Entity, window WindowId, callback Callback) Subscription {
	return cx.install(.observe_release_in, other.id, 0, other.kind, window, 0, false, true, [], callback)
}

pub fn (cx &Context['a]) observe_window_bounds['a](window WindowId, callback Callback) Subscription {
	return cx.install(.bounds, window, 0, 0, window, 0, false, false, [], callback)
}

pub fn (cx &Context['a]) observe_window_activation['a](window WindowId, callback Callback) Subscription {
	return cx.install(.activation, window, 0, 0, window, 0, false, false, [], callback)
}

pub fn (cx &Context['a]) observe_window_visibility['a](window WindowId, callback Callback) Subscription {
	return cx.install(.visibility, window, 0, 0, window, 0, false, false, [], callback)
}

pub fn (cx &Context['a]) observe_window_appearance['a](window WindowId, callback Callback) Subscription {
	return cx.install(.appearance, window, 0, 0, window, 0, false, false, [], callback)
}

pub fn (cx &Context['a]) observe_window_display['a](window WindowId, callback Callback) Subscription {
	return cx.install(.display, window, 0, 0, window, 0, false, false, [], callback)
}

pub fn (cx &Context['a]) observe_button_layout_changed['a](window WindowId, callback Callback) Subscription {
	return cx.install(.button_layout, window, 0, 0, window, 0, false, false, [], callback)
}

pub fn (cx &Context['a]) observe_pending_input['a](window WindowId, callback Callback) Subscription {
	return cx.install(.pending_input, window, 0, 0, window, 0, false, false, [], callback)
}

pub fn (cx &Context['a]) observe_keystrokes['a](callback Callback) Subscription {
	return cx.install(.keystrokes, 0, 0, 0, 0, 0, false, false, [], callback)
}

pub fn (cx &Context['a]) on_focus['a](focus_id u64, window WindowId, callback Callback) Subscription {
	return cx.install(.focus, window, 0, 0, window, focus_id, true, false, [], callback)
}

pub fn (cx &Context['a]) on_focus_in['a](focus_id u64, window WindowId, callback Callback) Subscription {
	return cx.install(.focus_in, window, 0, 0, window, focus_id, true, false, [], callback)
}

pub fn (cx &Context['a]) on_blur['a](focus_id u64, window WindowId, callback Callback) Subscription {
	return cx.install(.blur, window, 0, 0, window, focus_id, true, false, [], callback)
}

pub fn (cx &Context['a]) on_focus_out['a](focus_id u64, window WindowId, callback Callback) Subscription {
	return cx.install(.focus_out, window, 0, 0, window, focus_id, true, false, [], callback)
}

pub fn (cx &Context['a]) on_focus_lost['a](window WindowId, callback Callback) Subscription {
	return cx.install(.focus_lost, window, 0, 0, window, 0, true, false, [], callback)
}

pub fn (cx &Context['a]) spawn_in['a](window WindowId, callback Callback) Task {
	return cx.spawn_in_with_priority(.normal, window, callback)
}

pub fn (cx &Context['a]) spawn_in_with_priority['a](priority Priority, window WindowId, callback Callback) Task {
	return Task{ owner: cx.runtime.api.spawn_task(&cx.runtime.owner, Work{ kind: .spawned, window: window, priority: priority, weak_subjects: [cx.weak_entity()], callbacks: [callback] }, .window_foreground) }
}

pub fn (cx &Context['a]) observe_global_in['a](global_type TypeId, window WindowId, callback Callback) Subscription {
	return cx.install(.global_in, global_type, 0, 0, window, 0, true, false, [], callback)
}

pub fn (cx &Context['a]) on_action['a](action_type TypeId, window WindowId, callback Callback) {
	cx.runtime.api.on_action(&cx.runtime.owner, Registration{ kind: .action, key: action_type, event_type: action_type, window: window, observers: [cx.weak_entity()], callback: callback })
}

pub fn (cx &Context['a]) focus_self['a](window WindowId) {
	cx.runtime.api.defer_work(&cx.runtime.owner, Work{ kind: .focus_self, window: window, strong_subjects: [cx.entity()] }, .window_deferred)
}

pub fn (cx &Context['a]) emit['a](event Value) {
	cx.runtime.api.emit(&cx.runtime.owner, cx.entity_id(), event)
}

pub fn (cx &Context['a]) new_entity['a](kind TypeId, callback Callback) !Value {
	return cx.runtime.api.dispatch(&cx.runtime.owner, AppCall{ operation: .new_entity, kind: kind, callbacks: [callback] })
}

pub fn (cx &Context['a]) reserve_entity['a](kind TypeId) !Value {
	return cx.runtime.api.dispatch(&cx.runtime.owner, AppCall{ operation: .reserve_entity, kind: kind })
}

pub fn (cx &Context['a]) insert_entity['a](reservation Value, callback Callback) !Value {
	return cx.runtime.api.dispatch(&cx.runtime.owner, AppCall{ operation: .insert_entity, kind: reservation.kind, values: [reservation], callbacks: [callback] })
}

pub fn (cx &Context['a]) update_entity['a](handle &Entity, callback Callback) !Value {
	return cx.runtime.api.dispatch(&cx.runtime.owner, AppCall{ operation: .update_entity, entities: [handle.clone()], callbacks: [callback] })
}

pub fn (cx &'b Context['a]) as_mut['a, 'b](handle &Entity) !Borrow['b] {
	lease := cx.runtime.api.dispatch(&cx.runtime.owner, AppCall{ operation: .as_mut, entities: [handle.clone()] })!
	return Borrow['b]{ origin: &cx.runtime, runtime: new_app(cx.runtime.owner.clone(), cx.runtime.api), lease: lease }
}

pub fn (cx &Context['a]) read_entity['a](handle &Entity, callback Callback) !Value {
	return cx.runtime.api.dispatch(&cx.runtime.owner, AppCall{ operation: .read_entity, entities: [handle.clone()], callbacks: [callback] })
}

pub fn (cx &Context['a]) update_window['a](window WindowId, callback Callback) !Value {
	return cx.runtime.api.dispatch(&cx.runtime.owner, AppCall{ operation: .update_window, key: window, callbacks: [callback] })
}

pub fn (cx &Context['a]) with_window['a](entity_id EntityId, callback Callback) ?Value {
	return cx.runtime.api.dispatch(&cx.runtime.owner, AppCall{ operation: .with_window, key: entity_id, callbacks: [callback] }) or { return none }
}

pub fn (cx &Context['a]) read_window['a](window WindowId, callback Callback) !Value {
	return cx.runtime.api.dispatch(&cx.runtime.owner, AppCall{ operation: .read_window, key: window, callbacks: [callback] })
}

pub fn (cx &Context['a]) background_spawn['a](future Value) Task {
	return Task{ owner: cx.runtime.api.background_spawn(&cx.runtime.owner, future) }
}

pub fn (cx &Context['a]) read_global['a](kind TypeId, callback Callback) !Value {
	return cx.runtime.api.dispatch(&cx.runtime.owner, AppCall{ operation: .read_global, kind: kind, callbacks: [callback] })
}

struct EntityKey implements Copy {
	id   EntityId
	kind TypeId
}

fn entity_key(entity Entity) EntityKey { return EntityKey{entity.id, entity.kind} }

fn make_listener(view Entity, callback Callback) Registration {
	return Registration{ kind: .listener, observers: [view.downgrade()], callback: callback }
}

fn (mut cx Context['a]) drop['a]() {
	cx.entity_state.drop()
	cx.runtime.drop()
}
