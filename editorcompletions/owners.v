// SPDX-License-Identifier: GPL-3.0-or-later
module editorcompletions

import sync.arc

// Typed native leases are the boundary to GPUI entities and the untranslated
// buffer, project, text-system and menu modules. A protocol id is never an owner.
pub interface NativeEntity {
	release()
}

struct EntityOwner implements Drop {
mut:
	native []NativeEntity
}

@[markused]
fn (mut value EntityOwner) drop() {
	if value.native.len == 0 { return }
	native := value.native.pop()
	native.release()
	drop_owned(native)
	value.native = []NativeEntity{}
}

pub struct Entity implements IClone, Drop {
mut:
	owner arc.Arc[EntityOwner]
}

pub fn entity(native NativeEntity) Entity {
	return Entity{ owner: arc.new(EntityOwner{ native: [native] }) }
}

pub fn (value &Entity) clone() Entity { return Entity{ owner: value.owner.clone() } }

pub fn (value &'a Entity) borrow['a]() &'a NativeEntity { return &value.owner.get().native[0] }

pub fn (value &Entity) strong_count() u64 { return value.owner.strong_count() }

pub fn (value &Entity) downgrade() WeakEntity {
	return WeakEntity{ owner: value.owner.downgrade() }
}

@[markused]
pub fn (mut value Entity) drop() { value.owner.drop() }

pub struct WeakEntity implements IClone, Drop {
mut:
	owner arc.Weak[EntityOwner]
}

pub fn (value &WeakEntity) clone() WeakEntity { return WeakEntity{ owner: value.owner.clone() } }

pub fn (value &WeakEntity) upgrade() ?Entity {
	return Entity{ owner: value.owner.upgrade() or { return none } }
}

@[markused]
pub fn (mut value WeakEntity) drop() { value.owner.drop() }

struct ApiOwner implements Drop {
mut:
	native []EditorApi
}

@[markused]
fn (mut value ApiOwner) drop() {
	if value.native.len == 0 { return }
	native := value.native.pop()
	drop_owned(native)
	value.native = []EditorApi{}
}

pub struct Api implements IClone, Drop {
mut:
	owner arc.Arc[ApiOwner]
}

pub fn api(native EditorApi) Api { return Api{ owner: arc.new(ApiOwner{ native: [native] }) } }

pub fn (value &Api) clone() Api { return Api{ owner: value.owner.clone() } }

pub fn (value &'a Api) borrow['a]() &'a EditorApi { return &value.owner.get().native[0] }

pub fn (value &Api) strong_count() u64 { return value.owner.strong_count() }

@[markused]
pub fn (mut value Api) drop() { value.owner.drop() }

struct SnapshotOwner implements Drop {
mut:
	native []NativeSnapshot
}

@[markused]
fn (mut value SnapshotOwner) drop() {
	if value.native.len == 0 { return }
	native := value.native.pop()
	native.release()
	drop_owned(native)
	value.native = []NativeSnapshot{}
}

pub struct Snapshot implements IClone, Drop {
mut:
	owner arc.Arc[SnapshotOwner]
}

pub fn snapshot(native NativeSnapshot) Snapshot {
	return Snapshot{ owner: arc.new(SnapshotOwner{ native: [native] }) }
}

pub fn (value &Snapshot) clone() Snapshot { return Snapshot{ owner: value.owner.clone() } }

pub fn (value &'a Snapshot) borrow['a]() &'a NativeSnapshot { return &value.owner.get().native[0] }

@[markused]
pub fn (mut value Snapshot) drop() { value.owner.drop() }

struct ProviderOwner implements Drop {
mut:
	native []CompletionProvider
}

@[markused]
fn (mut value ProviderOwner) drop() {
	if value.native.len == 0 { return }
	native := value.native.pop()
	drop_owned(native)
	value.native = []CompletionProvider{}
}

// Rust Rc<dyn CompletionProvider> becomes one shared payload. Cloning never
// copies the callback function or its captured native state.
pub struct Provider implements IClone, Drop {
mut:
	owner arc.Arc[ProviderOwner]
}

pub fn provider(native CompletionProvider) Provider {
	return Provider{ owner: arc.new(ProviderOwner{ native: [native] }) }
}

pub fn (value &Provider) clone() Provider { return Provider{ owner: value.owner.clone() } }

pub fn (value &'a Provider) borrow['a]() &'a CompletionProvider {
	return &value.owner.get().native[0]
}

pub fn (value &Provider) strong_count() u64 { return value.owner.strong_count() }

@[markused]
pub fn (mut value Provider) drop() { value.owner.drop() }

pub interface NativeConfirm {
	confirm(intent CompletionIntent, context &Entity) bool
}

struct ConfirmOwner implements Drop {
mut:
	native []NativeConfirm
}

@[markused]
fn (mut value ConfirmOwner) drop() {
	if value.native.len == 0 { return }
	native := value.native.pop()
	drop_owned(native)
	value.native = []NativeConfirm{}
}

pub struct Confirmation implements IClone, Drop {
mut:
	owner arc.Arc[ConfirmOwner]
}

pub fn confirmation(native NativeConfirm) Confirmation {
	return Confirmation{ owner: arc.new(ConfirmOwner{ native: [native] }) }
}

pub fn (value &Confirmation) clone() Confirmation {
	return Confirmation{ owner: value.owner.clone() }
}

pub fn (value &Confirmation) confirm(intent CompletionIntent, context &Entity) bool {
	return value.owner.get().native[0].confirm(intent, context)
}

@[markused]
pub fn (mut value Confirmation) drop() { value.owner.drop() }

pub interface NativeOperation {
	wait() !OperationOutput
	cancel()
	release()
}

// A pending operation owns the native future. Taking its output does not move
// borrowed captures; its native future is released on success, error or cancel.
pub struct Operation implements Drop {
mut:
	native   []NativeOperation
	ready    []OperationOutput
	finished bool
}

pub fn operation(native NativeOperation) Operation { return Operation{ native: [native] } }

pub fn ready_operation(output OperationOutput) Operation { return Operation{ ready: [output] } }

pub fn (mut value Operation) wait() !OperationOutput {
	if value.finished { return error('operation already consumed') }
	value.finished = true
	if value.ready.len > 0 { return value.ready.pop() }
	native := value.native.pop()
	defer {
		native.release()
		drop_owned(native)
		value.native = []NativeOperation{}
	}
	return native.wait()
}

@[markused]
pub fn (mut value Operation) drop() {
	if value.native.len > 0 {
		native := value.native.pop()
		if !value.finished { native.cancel() }
		native.release()
		drop_owned(native)
	}
	value.native = []NativeOperation{}
	value.ready = []OperationOutput{}
}

pub interface NativeTask {
	cancel()
	release()
}

pub struct Task implements Drop {
mut:
	native []NativeTask
}

pub fn task(native NativeTask) Task { return Task{ native: [native] } }

@[markused]
pub fn (mut value Task) drop() {
	if value.native.len == 0 { return }
	native := value.native.pop()
	native.cancel()
	native.release()
	drop_owned(native)
	value.native = []NativeTask{}
}
