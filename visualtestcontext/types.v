// SPDX-License-Identifier: Apache-2.0
module visualtestcontext

import sync.arc

pub interface Payload {
	identity() u64
}

pub struct StaticRelease {
	call fn (u64) = no_release
}

fn no_release(_ u64) {}

// The function owns no closure environment. The ID identifies retained native state.
@[unsafe]
pub fn static_release(call fn (u64)) StaticRelease { return StaticRelease{ call: call } }

pub struct NativeToken implements Owned, Drop {
pub:
	id      u64
	release StaticRelease
mut:
	released bool
}

pub fn (token &NativeToken) identity() u64 { return token.id }

pub fn (mut token NativeToken) drop() {
	if !token.released {
		token.released = true
		token.release.call(token.id)
	}
}

pub struct Resource implements Owned, Drop {
mut:
	inner arc.Arc[Payload] @[required]
}

// The caller must ensure the concrete payload owns all retained data and has no
// borrowed local references. V currently loses lifetime provenance at interface erasure.
@[unsafe]
pub fn resource(value Payload) Resource { return Resource{ inner: arc.new(value) } }

pub fn native_resource(id u64, release StaticRelease) Resource {
	return unsafe { resource(NativeToken{ id: id, release: release }) }
}

pub fn (value &Resource) clone() Resource { return Resource{ inner: value.inner.clone() } }

pub fn (value &Resource) id() u64 { return value.inner.get().identity() }

pub fn (value &'a Resource) payload['a]() &'a Payload { return value.inner.get() }

pub fn (value &Resource) downgrade() arc.Weak[Payload] { return value.inner.downgrade() }

pub fn (mut value Resource) drop() { value.inner.drop() }

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub struct Size implements Copy {
pub:
	width  f32
	height f32
}

pub struct Bounds implements Copy {
pub:
	origin Point
	size   Size
}

pub struct WindowOptions implements Copy {
pub:
	bounds ?Bounds
	focus  bool = true
	show   bool = true
}

pub struct WindowHandle implements Copy {
pub:
	id u64
}

pub struct Modifiers implements Copy {
pub:
	control  bool
	alt      bool
	shift    bool
	platform bool
	function bool
}

pub enum MouseButton {
	left
	right
	middle
	back
	forward
}

pub enum MouseEventKind {
	move
	down
	up
}

pub struct MouseEvent implements Copy {
pub:
	kind        MouseEventKind
	position    Point
	modifiers   Modifiers
	button      ?MouseButton
	click_count int
	first_mouse bool
}

pub struct Keystroke implements Owned, IClone {
pub:
	modifiers Modifiers
	key       string
	key_char  ?string
}

pub struct Action implements Owned, IClone {
pub:
	type_id string
	data    string
}

pub struct ClipboardItem implements Owned, IClone {
pub:
	text  ?string
	bytes []u8
}

pub struct Image implements Owned, IClone {
pub:
	width  u32
	height u32
	rgba   []u8
}

pub enum GpuiMode {
	normal
	test
}

pub struct Entity implements Owned, Drop {
pub:
	id u64
pub mut:
	type_id string
	owner   Resource @[required]
}

pub fn (entity &Entity) clone() Entity {
	return Entity{ id: entity.id, type_id: entity.type_id.clone(), owner: entity.owner.clone() }
}

pub fn (mut entity Entity) drop() {
	entity.owner.drop()
	entity.type_id = ''
}

pub struct Reservation implements Owned, Drop {
pub:
	id u64
pub mut:
	type_id string
	owner   Resource @[required]
}

pub fn (mut reservation Reservation) drop() {
	reservation.owner.drop()
	reservation.type_id = ''
}

pub struct Value implements Owned, Drop {
pub mut:
	owner Resource @[required]
}

pub fn (mut value Value) drop() { value.owner.drop() }

pub struct GlobalLease implements Owned, Drop {
pub mut:
	owner Resource @[required]
	value Value    @[required]
}

pub fn (mut lease GlobalLease) drop() {
	lease.value.drop()
	lease.owner.drop()
}

pub struct EntityLease implements Owned, Drop {
pub mut:
	owner Resource @[required]
	value Value    @[required]
}

pub fn (mut lease EntityLease) drop() {
	lease.value.drop()
	lease.owner.drop()
}

pub struct Window implements Owned, Drop {
pub:
	id u64
pub mut:
	owner Resource @[required]
	root  Entity   @[required]
}

pub fn (mut window Window) drop() {
	window.root.drop()
	window.owner.drop()
}

// The explicit capture is the owned closure environment. Native adapters consume
// these once-only builders/futures and must keep captures alive until completion.
pub struct StaticWindowBuilder {
	call fn (&Resource, mut Window, mut App) Entity @[required]
}

@[unsafe]
pub fn window_builder_dispatch(call fn (&Resource, mut Window, mut App) Entity) StaticWindowBuilder {
	return StaticWindowBuilder{ call: call }
}

pub struct WindowBuilder implements Owned, Drop {
pub mut:
	capture Resource @[required]
pub:
	dispatch StaticWindowBuilder @[required]
}

pub fn (mut builder WindowBuilder) drop() { builder.capture.drop() }

pub fn (builder WindowBuilder) run(mut window Window, mut app App) Entity {
	mut owned := builder
	defer { owned.drop() }
	return owned.dispatch.call(&owned.capture, mut window, mut app)
}

pub struct StaticEntityBuilder {
	call fn (&Resource, &Entity, mut App) Value @[required]
}

@[unsafe]
pub fn entity_builder_dispatch(call fn (&Resource, &Entity, mut App) Value) StaticEntityBuilder {
	return StaticEntityBuilder{ call: call }
}

pub struct EntityBuilder implements Owned, Drop {
pub mut:
	capture Resource @[required]
pub:
	dispatch StaticEntityBuilder @[required]
}

pub fn (mut builder EntityBuilder) drop() { builder.capture.drop() }

pub fn (builder EntityBuilder) run(entity &Entity, mut app App) Value {
	mut owned := builder
	defer { owned.drop() }
	return owned.dispatch.call(&owned.capture, entity, mut app)
}

pub struct StaticFuture {
	call fn (&Resource) Resource @[required]
}

@[unsafe]
pub fn future_dispatch(call fn (&Resource) Resource) StaticFuture {
	return StaticFuture{ call: call }
}

pub struct Future implements Owned, Drop {
pub mut:
	capture Resource @[required]
pub:
	dispatch StaticFuture @[required]
mut:
	pending bool = true
}

pub fn (mut future Future) drop() {
	future.pending = false
	future.capture.drop()
}

pub fn (future Future) execute() Resource {
	mut owned := future
	defer { owned.drop() }
	return owned.execute_once()
}

// A scheduler can consume the operation while borrowing its queue entry. This
// clears the actual stored capture before the queue entry is later destroyed,
// instead of partially moving a Drop field out of a containing owner.
pub fn (mut future Future) execute_once() Resource {
	assert future.pending, 'future already completed or cancelled'
	future.pending = false
	defer { future.capture.drop() }
	return future.dispatch.call(&future.capture)
}

pub struct StaticPredicate {
	call fn (&Resource, &Value) bool @[required]
}

@[unsafe]
pub fn predicate_dispatch(call fn (&Resource, &Value) bool) StaticPredicate {
	return StaticPredicate{ call: call }
}

pub struct Predicate implements Owned, Drop {
pub mut:
	capture Resource @[required]
pub:
	dispatch StaticPredicate @[required]
}

pub fn (mut predicate Predicate) drop() { predicate.capture.drop() }

pub struct App implements Owned, Drop {
pub mut:
	native Resource @[required]
	mode   GpuiMode
pub:
	api AppApi
}

pub fn (mut app App) drop() { app.native.drop() }

struct AppCore implements Owned, Drop {
	state     shared App
	borrowers arc.Atomic[int]
}

fn (mut core AppCore) drop() {
	lock core.state {
		core.state.drop()
	}
	core.borrowers.drop()
}

pub struct AppCell implements Owned, Drop {
mut:
	core arc.Arc[AppCore] @[required]
}

pub fn app_cell(app App) AppCell {
	return AppCell{ core: arc.new(AppCore{ state: app, borrowers: arc.new_atomic(0) }) }
}

pub fn (cell &AppCell) clone() AppCell { return AppCell{ core: cell.core.clone() } }

pub fn (mut cell AppCell) drop() { cell.core.drop() }

pub fn (cell &AppCell) borrow_count() int { return cell.core.get().borrowers.load() }

fn (cell &AppCell) enter_read() {
	borrowers := &cell.core.get().borrowers
	for {
		count := borrowers.load()
		if count < 0 { panic('AppCell already mutably borrowed') }
		if borrowers.compare_and_swap(count, count + 1) { return }
	}
}

fn (cell &AppCell) leave_read() { cell.core.get().borrowers.sub(1) }

fn (cell &AppCell) enter_write() {
	if !cell.core.get().borrowers.compare_and_swap(0, -1) { panic('AppCell already borrowed') }
}

fn (cell &AppCell) leave_write() { cell.core.get().borrowers.store(0) }

fn scoped_result[R]() {
	$if R !is int && R !is i64 && R !is u64 && R !is bool && R !is string && R !is f32 && R !is f64 && R !is Resource && R !is Entity && R !is WindowHandle && R !is Image && R !is []string {
		$compile_error('scoped callback result must be a supported owned value; borrowed references and unchecked aggregates cannot escape')
	}
}

pub fn (cell &AppCell) read[R](callback fn (&App) R) R {
	scoped_result[R]()
	cell.enter_read()
	defer { cell.leave_read() }
	core := cell.core.get()
	rlock core.state {
		return callback(&core.state)
	}
}

pub fn (cell &AppCell) update[R](callback fn (mut App) R) R {
	scoped_result[R]()
	cell.enter_write()
	defer { cell.leave_write() }
	core := cell.core.get()
	lock core.state {
		return callback(mut core.state)
	}
}
