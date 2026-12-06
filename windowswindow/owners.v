// SPDX-License-Identifier: GPL-3.0-or-later
module windowswindow

import sync.arc

// Handles identify native objects, while a resource owns the release action
// and its captured payload. Copies require an explicit retained Arc owner.
pub interface NativeResource {
	id() u64
	release()
}

struct ResourceOwner implements Drop {
mut:
	native []NativeResource
}

@[markused]
fn (mut owner ResourceOwner) drop() {
	if owner.native.len > 0 {
		native := owner.native.pop()
		native.release()
		drop_owned(native)
	}
	owner.native = []NativeResource{}
}

pub struct Resource implements Owned, IClone, Drop {
mut:
	owner arc.Arc[ResourceOwner]
}

pub fn resource(native NativeResource) Resource {
	return Resource{ owner: arc.new(ResourceOwner{ native: [native] }) }
}

pub fn (value &Resource) clone() Resource { return Resource{ owner: value.owner.clone() } }

pub fn (value &'a Resource) borrow['a]() &'a NativeResource { return &value.owner.get().native[0] }

pub fn (value &Resource) id() u64 { return value.borrow().id() }

pub fn (value &Resource) strong_count() u64 { return value.owner.strong_count() }

pub fn (value &Resource) downgrade() WeakResource {
	return WeakResource{ owner: value.owner.downgrade() }
}

@[markused]
pub fn (mut value Resource) drop() { value.owner.drop() }

pub struct WeakResource implements Owned, IClone, Drop {
mut:
	owner arc.Weak[ResourceOwner]
}

pub fn (value &WeakResource) clone() WeakResource {
	return WeakResource{ owner: value.owner.clone() }
}

pub fn (value &WeakResource) upgrade() ?Resource {
	return Resource{ owner: value.owner.upgrade() or { return none } }
}

@[markused]
pub fn (mut value WeakResource) drop() { value.owner.drop() }

struct ApiOwner implements Drop {
mut:
	native []NativeApi
}

@[markused]
fn (mut owner ApiOwner) drop() {
	if owner.native.len > 0 {
		native := owner.native.pop()
		drop_owned(native)
	}
	owner.native = []NativeApi{}
}

pub struct Api implements Owned, IClone, Drop {
mut:
	owner arc.Arc[ApiOwner]
}

pub fn api(native NativeApi) Api { return Api{ owner: arc.new(ApiOwner{ native: [native] }) } }

pub fn (value &Api) clone() Api { return Api{ owner: value.owner.clone() } }

pub fn (value &'a Api) borrow['a]() &'a NativeApi { return &value.owner.get().native[0] }

@[markused]
pub fn (mut value Api) drop() { value.owner.drop() }

pub interface NativeCallback {
	invoke(event CallbackEvent) CallbackResult
}

pub struct Callback implements Owned, Drop {
mut:
	native []NativeCallback
}

pub fn callback(native NativeCallback) Callback { return Callback{ native: [native] } }

pub fn (value &Callback) invoke(event CallbackEvent) CallbackResult {
	return value.native[0].invoke(event)
}

@[markused]
pub fn (mut value Callback) drop() {
	if value.native.len > 0 {
		native := value.native.pop()
		drop_owned(native)
	}
	value.native = []NativeCallback{}
}

pub struct WindowLease implements Owned, IClone, Drop {
	core arc.Arc[WindowsWindowInner]
}

pub fn (value &WindowLease) clone() WindowLease { return WindowLease{ core: value.core.clone() } }

pub fn (value &'a WindowLease) borrow['a]() &'a WindowsWindowInner { return value.core.get() }

pub fn (value &WindowLease) downgrade() WeakWindow {
	return WeakWindow{ core: value.core.downgrade() }
}

pub fn (value &WindowLease) strong_count() u64 { return value.core.strong_count() }

@[markused]
pub fn (mut value WindowLease) drop() { value.core.drop() }

pub struct WeakWindow implements Owned, IClone, Drop {
	core arc.Weak[WindowsWindowInner]
}

pub fn (value &WeakWindow) clone() WeakWindow { return WeakWindow{ core: value.core.clone() } }

pub fn (value &WeakWindow) upgrade() ?WindowLease {
	return WindowLease{ core: value.core.upgrade() or { return none } }
}

@[markused]
pub fn (mut value WeakWindow) drop() { value.core.drop() }

pub struct WindowsWindow implements Owned, Drop {
mut:
	owners []WindowLease
}

pub fn (window &'a WindowsWindow) deref['a]() &'a WindowLease { return &window.owners[0] }

pub fn (window &WindowsWindow) downgrade() WeakWindow { return window.deref().downgrade() }

pub struct BorrowedWindowHandle['a] {
	owner &'a WindowLease
}

pub fn (value &BorrowedWindowHandle) hwnd() u64 { return value.owner.borrow().hwnd }

pub fn (window &'a WindowsWindow) window_handle['a]() BorrowedWindowHandle['a] {
	return BorrowedWindowHandle['a]{ owner: window.deref() }
}

pub enum DisplayHandle {
	windows
}

pub fn (_ &WindowsWindow) display_handle() DisplayHandle { return .windows }

// PlatformWindow::display returns a new Rc<dyn PlatformDisplay> containing the
// Copy display descriptor, independently owned after the state guard releases.
pub struct DisplayLease implements Owned, IClone, Drop {
	owner arc.Arc[Display]
}

pub fn display_lease(value Display) DisplayLease { return DisplayLease{ owner: arc.new(value) } }

pub fn (value &DisplayLease) clone() DisplayLease {
	return DisplayLease{ owner: value.owner.clone() }
}

pub fn (value &'a DisplayLease) borrow['a]() &'a Display { return value.owner.get() }

@[markused]
pub fn (mut value DisplayLease) drop() { value.owner.drop() }
