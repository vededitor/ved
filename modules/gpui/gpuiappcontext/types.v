// SPDX-License-Identifier: Apache-2.0
module gpuiappcontext

import modules.gpui.platformscheduler as native
import sync.arc

pub type Handle = native.NativeHandle
pub type TypeId = u64
pub type EntityId = u64
pub type WindowId = u64

pub fn empty_handle() Handle { return native.empty_handle() }

pub fn native_handle(payload voidptr, destroy fn (voidptr)) Handle {
	return native.native_handle(payload, destroy)
}

// A native entity allocation has the same strong/weak lifetime as Entity<T>.
// The App's lease operation enforces exclusive access to its erased T value.
pub struct Entity implements Owned, IClone, Drop {
pub:
	id   EntityId
	kind TypeId
pub mut:
	owner Handle @[required]
}

pub fn entity(id EntityId, kind TypeId, owner Handle) Entity {
	return Entity{ id: id, kind: kind, owner: owner }
}

pub fn (value &Entity) clone() Entity { return entity(value.id, value.kind, value.owner.clone()) }

fn (mut value Entity) drop() { value.owner.resource.drop() }

pub fn (value &Entity) downgrade() WeakEntity {
	return WeakEntity{ id: value.id, kind: value.kind, owner: value.owner.resource.downgrade() }
}

pub struct WeakEntity implements Owned, IClone, Drop {
pub:
	id   EntityId
	kind TypeId
mut:
	owner arc.Weak[native.NativeResource] @[required]
}

pub fn (value &WeakEntity) clone() WeakEntity {
	return WeakEntity{ id: value.id, kind: value.kind, owner: value.owner.clone() }
}

fn (mut value WeakEntity) drop() { value.owner.drop() }

pub fn (value &WeakEntity) upgrade() ?Entity {
	owner := value.owner.upgrade() or { return none }
	return entity(value.id, value.kind, Handle{ resource: owner })
}

pub fn (value &WeakEntity) is_alive() bool {
	if current := value.upgrade() {
		alive := current.id == value.id
		drop_owned(current)
		return alive
	}
	return false
}

pub struct Value implements Owned, IClone, Drop {
pub:
	kind TypeId
pub mut:
	owner Handle @[required]
}

pub fn value(kind TypeId, owner Handle) Value { return Value{ kind: kind, owner: owner } }

pub fn unit() Value { return value(0, empty_handle()) }

pub fn (v &Value) clone() Value { return value(v.kind, v.owner.clone()) }

fn (mut v Value) drop() { v.owner.resource.drop() }

pub enum Kind {
	observe
	observe_self
	subscribe
	subscribe_self
	release
	observe_release
	global
	restart
	quit
	observe_in
	subscribe_in
	release_in
	observe_release_in
	bounds
	activation
	visibility
	appearance
	display
	button_layout
	keystrokes
	pending_input
	focus
	focus_in
	blur
	focus_lost
	focus_out
	global_in
	action
	listener
	processor
	next_frame
	deferred
	focus_self
	spawned
	dropped
}

pub enum DispatchPhase {
	capture
	bubble
}

pub enum Visibility {
	hidden
	visible
	occluded
}

pub enum Priority {
	low
	normal
	high
}

pub enum Schedule {
	deferred
	next_frame
	window_deferred
	foreground
	window_foreground
	background
}

pub struct Delivery implements Owned, IClone, Drop {
pub mut:
	window              WindowId
	event_type          TypeId
	phase               DispatchPhase
	visibility          Visibility
	previous_focus_path []u64
	current_focus_path  []u64
	events              []Value
	released            []Value
	emitters            []Entity
}

pub fn (d &Delivery) clone() Delivery {
	mut events := []Value{}
	mut released := []Value{}
	mut emitters := []Entity{}
	for i in 0 .. d.events.len { events << d.events[i].clone() }
	for i in 0 .. d.released.len { released << d.released[i].clone() }
	for i in 0 .. d.emitters.len { emitters << d.emitters[i].clone() }
	return Delivery{
		window:              d.window
		event_type:          d.event_type
		phase:               d.phase
		visibility:          d.visibility
		previous_focus_path: d.previous_focus_path.clone()
		current_focus_path:  d.current_focus_path.clone()
		events:              events
		released:            released
		emitters:            emitters
	}
}

pub struct WeakFocusHandle implements Owned, Drop {
pub:
	id u64
mut:
	owner arc.Weak[native.NativeResource] @[required]
}

pub fn (weak &WeakFocusHandle) is_alive() bool {
	if owner := weak.owner.upgrade() {
		drop_owned(owner)
		return true
	}
	return false
}

fn (mut weak WeakFocusHandle) drop() { weak.owner.drop() }

// Every Invocation owns its leased payload and strong handles for the duration
// of one call. Callback captures never contain a borrowed Context or App.
pub struct Invocation implements Owned, Drop {
pub:
	kind          Kind
	delivery      Delivery
	subjects      []Entity
	peers         []Entity
	weak_subjects []WeakEntity
	leases        []Handle
	blurred       []WeakFocusHandle
}

pub type Invoke = fn (&Handle, &Invocation, &App) Value

pub struct Callback implements Owned, Drop {
pub:
	capture Handle @[required]
	invoke  Invoke = missing_callback
}

fn missing_callback(_ &Handle, _ &Invocation, _ &App) Value {
	panic('GPUI callback is not connected')
}

pub struct Registration implements Owned, Drop {
pub:
	kind        Kind
	key         u64
	event_type  TypeId
	entity_type TypeId
	window      WindowId
	focus_id    u64
	pending     bool
	once        bool
	observers   []WeakEntity
	peers       []WeakEntity
	callback    Callback @[required]
}

pub struct Subscription implements Owned, Drop {
pub:
	owner Handle @[required]
}

pub struct PendingSubscription implements Owned, Drop {
pub mut:
	subscriptions []Subscription
	activation    []Handle
}

pub struct Work implements Owned, Drop {
pub:
	kind            Kind
	window          WindowId
	priority        Priority
	weak_subjects   []WeakEntity
	strong_subjects []Entity
	callbacks       []Callback
	activation      []Handle
}

pub struct Task implements Owned, Drop {
pub:
	owner Handle @[required]
}

pub enum Operation {
	new_entity
	reserve_entity
	insert_entity
	update_entity
	as_mut
	read_entity
	update_window
	with_window
	read_window
	read_global
}

pub struct AppCall implements Owned, Drop {
pub:
	operation Operation
	key       u64
	kind      TypeId
	entities  []Entity
	values    []Value
	callbacks []Callback
}

@[heap]
pub struct Borrow['a] implements Owned, Drop {
	origin &'a App
mut:
	runtime App @[required]
pub mut:
	lease Value @[required]
}

pub fn (loan &Borrow['a]) app['a]() App {
	return new_app(loan.runtime.owner.clone(), loan.runtime.api)
}

fn (mut loan Borrow['a]) drop['a]() {
	loan.lease.drop()
	loan.runtime.drop()
}

pub type ActionFn = fn (&Handle, Registration)
pub type RegisterFn = fn (&Handle, Registration) PendingSubscription
pub type DeferFn = fn (&Handle, Work, Schedule)
pub type BackgroundFn = fn (&Handle, Value) Handle
pub type SpawnFn = fn (&Handle, Work, Schedule) Handle
pub type ActivateFn = fn (&Handle, Handle)
pub type NotifyFn = fn (&Handle, EntityId)
pub type EnsureWindowFn = fn (&Handle, EntityId, WindowId)
pub type CurrentWindowFn = fn (&Handle, EntityId) ?WindowId
pub type WindowFn = fn (&Handle, WindowId) []Handle
pub type LeaseFn = fn (&Handle, &Entity, bool) Handle
pub type DispatchFn = fn (&Handle, AppCall) !Value
pub type EmitFn = fn (&Handle, EntityId, Value)
pub type FocusHandleFn = fn (&Handle, &Entity, bool) u64
pub type FocusFn = fn (&Handle, WindowId, u64)
pub type FocusOwnersFn = fn (&Handle) Handle
pub type AwaitFn = fn (&Handle, Value)

// These operations belong to the absent App/Window/entity arena/executor
// modules. Their defaults fail explicitly; all Context decisions are local.
pub struct Bindings implements Copy {
pub:
	on_action        ActionFn        = missing_action
	register         RegisterFn      = missing_register
	defer_work       DeferFn         = missing_defer
	spawn_task       SpawnFn         = missing_spawn
	background_spawn BackgroundFn    = missing_background
	activate         ActivateFn      = missing_activate
	notify           NotifyFn        = missing_notify
	ensure_window    EnsureWindowFn  = missing_ensure
	current_window   CurrentWindowFn = missing_current
	window           WindowFn        = missing_window
	lease            LeaseFn         = missing_lease
	dispatch         DispatchFn      = missing_dispatch
	emit             EmitFn          = missing_emit
	focus_handle     FocusHandleFn   = missing_focus_handle
	focus            FocusFn         = missing_focus
	focus_owners     FocusOwnersFn   = missing_focus_owners
	await_future     AwaitFn         = missing_await
}

@[heap]
pub struct App implements Owned, Drop {
pub:
	owner Handle @[required]
	api   Bindings
}

pub fn new_app(owner Handle, api Bindings) App { return App{ owner: owner, api: api } }

fn (mut app App) drop() { app.owner.resource.drop() }

pub struct AsyncApp implements Owned, Drop {
	owner arc.Weak[native.NativeResource] @[required]
	api   Bindings
}

fn (app &App) to_async() AsyncApp {
	return AsyncApp{ owner: app.owner.resource.downgrade(), api: app.api }
}

pub struct Deferred implements Owned, Drop {
mut:
	app  AsyncApp @[required]
	work []Work
}

fn (mut guard Deferred) drop() {
	if owner := guard.app.owner.upgrade() {
		app := new_app(Handle{ resource: owner }, guard.app.api)
		if guard.work.len > 0 {
			work := guard.work.pop()
			result := work.run(&app, &Delivery{})
			drop_owned(result)
			drop_owned(work)
		}
		drop_owned(app)
	}
	guard.work = []Work{}
	guard.app.owner.drop()
}

fn missing_register(_ &Handle, _ Registration) PendingSubscription {
	panic('App observer registry is not connected')
}

fn missing_defer(_ &Handle, _ Work, _ Schedule) { panic('App deferred queue is not connected') }

fn missing_spawn(_ &Handle, _ Work, _ Schedule) Handle { panic('App executor is not connected') }

fn missing_activate(_ &Handle, _ Handle) {
	panic('App pending observer activation is not connected')
}

fn missing_notify(_ &Handle, _ EntityId) { panic('App notification effects are not connected') }

fn missing_ensure(_ &Handle, _ EntityId, _ WindowId) {
	panic('App entity window mapping is not connected')
}

fn missing_current(_ &Handle, _ EntityId) ?WindowId {
	panic('App entity window lookup is not connected')
}

fn missing_window(_ &Handle, _ WindowId) []Handle { panic('App window lease is not connected') }

fn missing_lease(_ &Handle, _ &Entity, _ bool) Handle { panic('App entity lease is not connected') }

fn missing_dispatch(_ &Handle, _ AppCall) !Value {
	return error('AppContext operation is not connected')
}

fn missing_emit(_ &Handle, _ EntityId, _ Value) {
	panic('App event arena/effect queue is not connected')
}

fn missing_focus_handle(_ &Handle, _ &Entity, _ bool) u64 {
	panic('Focusable entity is not connected')
}

fn missing_focus(_ &Handle, _ WindowId, _ u64) { panic('Window focus is not connected') }

fn missing_focus_owners(_ &Handle) Handle { panic('App focus handles are not connected') }

fn missing_await(_ &Handle, _ Value) { panic('App shutdown future polling is not connected') }

fn missing_action(_ &Handle, _ Registration) { panic('Window action dispatch is not connected') }

fn missing_background(_ &Handle, _ Value) Handle {
	panic('Background executor future is not connected')
}
