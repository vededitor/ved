// SPDX-License-Identifier: GPL-3.0-or-later
module workspacedock

import sync
import sync.arc

// GPUI resources, entity callbacks, subscriptions, and native adapter contexts
// have real release functions. The zero handle represents an absent resource.
pub struct NativeResource implements Owned, Drop {
pub:
	handle  u64
	context voidptr
	release fn (voidptr, u64) = empty_release
mut:
	released bool
}

fn empty_release(_ voidptr, _ u64) {}

@[markused]
fn (mut r NativeResource) drop() {
	if r.released { return }
	r.released = true
	if r.handle != 0 { r.release(r.context, r.handle) }
}

pub struct PanelObject implements Owned, Drop {
pub:
	id       u64
	type_key string
	api      PanelApi
	resource NativeResource
}

@[markused]
fn (mut p PanelObject) drop() {
	unsafe { p.type_key.free() }
	p.resource.drop()
}

pub struct PanelHandle implements IClone, Drop {
mut:
	owner arc.Arc[workspacedock.PanelObject]
}

pub fn new_panel(id u64, type_key string, api PanelApi, resource NativeResource) PanelHandle {
	return PanelHandle{ owner: arc.new(PanelObject{ id: id, type_key: type_key, api: api, resource: resource }) }
}

pub fn (p &PanelHandle) clone() PanelHandle { return PanelHandle{ owner: p.owner.clone() } }

@[markused]
fn (mut p PanelHandle) drop() { p.owner.drop() }

pub fn (p &PanelHandle) strong_count() u64 { return p.owner.strong_count() }

pub struct PanelView['a] implements Owned, Drop {
	panel &'a PanelHandle
}

pub fn (p &'a PanelHandle) view['a]() PanelView['a] { return unsafe { PanelView{ panel: p } } }

@[markused]
fn (mut v PanelView) drop() {}

pub fn (v &'a PanelView['a]) handle['a]() &'a PanelHandle { return v.panel }

pub struct AnyView implements Owned, Drop {
pub:
	panel PanelHandle
}

@[markused]
fn (mut v AnyView) drop() { v.panel.drop() }

pub fn any_view_from_panel(p &PanelHandle) AnyView { return p.to_any() }

pub struct Subscription implements Owned, Drop {
mut:
	resource NativeResource
	captures []PanelHandle
}

@[markused]
fn (mut s Subscription) drop() {
	s.resource.drop()
	for s.captures.len > 0 {
		mut capture := s.captures.pop()
		capture.drop()
	}
	unsafe { s.captures.free() }
}

pub struct WorkspaceObject implements Owned, Drop {
pub:
	resource NativeResource
	api      WorkspaceApi
}

@[markused]
fn (mut w WorkspaceObject) drop() { w.resource.drop() }

pub struct WorkspaceHandle implements IClone, Drop {
mut:
	owner arc.Arc[workspacedock.WorkspaceObject]
}

pub fn new_workspace(resource NativeResource, api WorkspaceApi) WorkspaceHandle {
	return WorkspaceHandle{ owner: arc.new(WorkspaceObject{ resource: resource, api: api }) }
}

pub fn (w &WorkspaceHandle) clone() WorkspaceHandle {
	return WorkspaceHandle{ owner: w.owner.clone() }
}

pub fn (w &WorkspaceHandle) downgrade() WeakWorkspace {
	return WeakWorkspace{ owner: w.owner.downgrade() }
}

@[markused]
fn (mut w WorkspaceHandle) drop() { w.owner.drop() }

pub struct WeakWorkspace implements IClone, Drop {
mut:
	owner arc.Weak[workspacedock.WorkspaceObject]
}

pub fn (w &WeakWorkspace) clone() WeakWorkspace { return WeakWorkspace{ owner: w.owner.clone() } }

pub fn (w &WeakWorkspace) upgrade() ?WorkspaceHandle {
	value := w.owner.upgrade() or { return none }
	return WorkspaceHandle{ owner: value }
}

@[markused]
fn (mut w WeakWorkspace) drop() { w.owner.drop() }

pub struct EnvironmentObject implements Owned, Drop {
pub:
	resource NativeResource
	api      HostApi
}

@[markused]
fn (mut e EnvironmentObject) drop() { e.resource.drop() }

pub struct Environment implements IClone, Drop {
mut:
	owner arc.Arc[workspacedock.EnvironmentObject]
}

pub fn new_environment(resource NativeResource, api HostApi) Environment {
	return Environment{ owner: arc.new(EnvironmentObject{ resource: resource, api: api }) }
}

pub fn (e &Environment) clone() Environment { return Environment{ owner: e.owner.clone() } }

@[markused]
fn (mut e Environment) drop() { e.owner.drop() }

fn (e &Environment) notify() {
	s := e.owner.get()
	s.api.notify(&s.resource)
}

fn (e &Environment) focus(f FocusHandle) {
	s := e.owner.get()
	s.api.focus(&s.resource, f)
}

fn (e &Environment) contains_focused(f FocusHandle) bool {
	s := e.owner.get()
	return s.api.contains_focused(&s.resource, f)
}

fn (e &Environment) settings() WorkspaceSettings {
	s := e.owner.get()
	return s.api.settings(&s.resource)
}

fn (e &Environment) subscribe(kind SubscriptionKind, id u64, captures []PanelHandle) Subscription {
	s := e.owner.get()
	return Subscription{ resource: s.api.subscribe(&s.resource, kind, id), captures: captures }
}

fn (e &Environment) defer_persist(task PersistTask) {
	s := e.owner.get()
	s.api.defer_persist(&s.resource, task)
}

fn (e &Environment) log_error(message &string) {
	s := e.owner.get()
	s.api.log_error(&s.resource, message)
}

struct DockCell implements Owned, Drop {
mut:
	mutex sync.Mutex
	dock  Dock
}

@[markused]
fn (mut c DockCell) drop() {
	c.dock.drop()
	c.mutex.destroy()
}

pub struct DockHandle implements IClone, Drop {
mut:
	owner arc.Arc[workspacedock.DockCell]
}

pub fn dock_handle(dock Dock) DockHandle {
	owner := arc.new(DockCell{ dock: dock })
	mut cell := unsafe { owner.get() }
	cell.mutex.init()
	return DockHandle{ owner: owner }
}

pub fn (d &DockHandle) clone() DockHandle { return DockHandle{ owner: d.owner.clone() } }

@[markused]
fn (mut d DockHandle) drop() { d.owner.drop() }

pub struct DockView['a] implements Owned, Drop {
mut:
	cell   &'a DockCell
	locked bool = true
}

pub fn (d &'a DockHandle) view['a]() DockView['a] {
	mut cell := unsafe { d.owner.get() }
	cell.mutex.lock()
	return unsafe { DockView{ cell: cell } }
}

@[markused]
fn (mut v DockView) drop() {
	if v.locked {
		mut cell := unsafe { v.cell }
		cell.mutex.unlock()
		v.locked = false
	}
}

pub fn (v &'a DockView['a]) dock['a]() &'a Dock { return &v.cell.dock }
