module windowsplatform

import sync
import sync.arc
import sync.stdatomic

struct NativeMutex implements Drop {
mut:
	value       sync.Mutex
	initialized bool
}

@[markused]
fn (mut mutex NativeMutex) drop() {
	if mutex.initialized {
		mutex.value.destroy()
		mutex.initialized = false
	}
}

struct NativeRwMutex implements Drop {
mut:
	value       sync.RwMutex
	initialized bool
}

@[markused]
fn (mut mutex NativeRwMutex) drop() {
	if mutex.initialized {
		mutex.value.destroy()
		mutex.initialized = false
	}
}

struct AtomicFlag {
	value u64
}

pub fn new_flag(value bool) Flag {
	return Flag{ owner: arc.new(AtomicFlag{ value: if value { 1 } else { 0 } }) }
}

pub fn (flag &Flag) load() bool { return stdatomic.load_u64(&flag.owner.get().value) != 0 }

pub fn (flag &Flag) store(value bool) {
	stdatomic.store_u64(&flag.owner.get().value, if value { 1 } else { 0 })
}

pub fn (flag &Flag) swap(value bool) bool {
	for {
		old := stdatomic.load_u64(&flag.owner.get().value)
		if stdatomic.compare_and_swap_u64(&flag.owner.get().value, old, if value { 1 } else { 0 }) {
			return old != 0
		}
	}
	return false
}

@[markused]
fn (mut flag Flag) drop() { flag.owner.drop() }

struct PlatformData {
mut:
	initial         []WindowingRequest
	stops           []Flag
	suspend_handles []u64
	power_handles   []u64
	identities      []AppIdentity
}

struct PlatformCell {
	backend                    Environment
	inner                      Inner
	windows                    WindowCollection
	foreground                 Object
	background                 Object
	text                       Object
	headless                   bool
	icon                       u64
	handle                     u64
	drop_target_helpers        []Object
	invalidate                 Flag
	disable_direct_composition bool
	has_package_identity       bool
	notifications              Object
mut:
	data  PlatformData
	mutex NativeMutex
}

struct InnerState {
mut:
	callbacks        []CallbackSlot
	menus            []Menu
	dock             []DockMenu
	recent           []WorkspaceEntry
	jump_list        Object
	current_cursor   ?u64
	cursor_visible   Flag
	draw_coordinator Object
	devices          []Object
	low_power        bool
}

struct InnerCell {
	backend    Environment
	windows    WeakWindows
	validation u64
	receiver   Object
	dispatcher Object
mut:
	data  InnerState
	mutex NativeMutex
}

struct WindowsData {
mut:
	windows []TrackedWindow
}

struct WindowsCell {
mut:
	data  WindowsData
	mutex NativeRwMutex
}

struct ResultData {
mut:
	complete bool
	results  []TaskResult
	errors   []string
}

struct ResultCell {
mut:
	data  ResultData
	mutex NativeMutex
}

struct JobPayload {
	kind      JobKind
	text      string
	paths     []NativeString
	entries   []WorkspaceEntry
	dock      []DockDescription
	commands  []CommandSpec
	writes    []CredentialsWrite
	dialogs   []DialogRequest
	arguments []NativeString
	pid       u64
}

struct JobData {
mut:
	payloads []JobPayload
	running  bool
}

struct JobCell {
	backend Environment
	result  arc.Arc[windowsplatform.ResultCell]
	cancel  Flag
mut:
	data  JobData
	mutex NativeMutex
}

@[markused]
fn (mut inner Inner) drop() { inner.owner.drop() }

@[markused]
fn (mut inner WeakInner) drop() { inner.owner.drop() }

@[markused]
fn (mut windows WindowCollection) drop() { windows.owner.drop() }

@[markused]
fn (mut windows WeakWindows) drop() { windows.owner.drop() }

@[markused]
fn (mut job Job) drop() { job.owner.drop() }

@[markused]
fn (mut job WeakJob) drop() { job.owner.drop() }

pub fn (inner &Inner) downgrade() WeakInner { return WeakInner{ owner: inner.owner.downgrade() } }

pub fn (inner &WeakInner) upgrade() ?Inner {
	if owner := inner.owner.upgrade() { return Inner{ owner: owner } }
	return none
}

pub fn (windows &WindowCollection) downgrade() WeakWindows {
	return WeakWindows{ owner: windows.owner.downgrade() }
}

pub fn (windows &WeakWindows) upgrade() ?WindowCollection {
	if owner := windows.owner.upgrade() { return WindowCollection{ owner: owner } }
	return none
}

pub fn (job &Job) downgrade() WeakJob { return WeakJob{ owner: job.owner.downgrade() } }

pub fn (job &WeakJob) upgrade() ?Job {
	if owner := job.owner.upgrade() { return Job{ owner: owner } }
	return none
}

pub fn (inner &Inner) strong_count() uint { return inner.owner.strong_count() }

pub fn (windows &WindowCollection) strong_count() uint { return windows.owner.strong_count() }

pub fn new_window_collection() WindowCollection {
	owner := arc.new(WindowsCell{})
	mut cell := unsafe { owner.get() }
	cell.mutex.value.init()
	cell.mutex.initialized = true
	return WindowCollection{ owner: owner }
}

pub fn (windows &WindowCollection) snapshot() []TrackedWindow {
	guard := windows.owner.get().borrow_read()
	mut result := []TrackedWindow{cap: guard.data.windows.len}
	for index in 0 .. guard.data.windows.len { result << guard.data.windows[index].clone() }
	drop_owned(guard)
	return result
}

struct WindowsReadGuard['a] implements Owned, Drop {
	data &'a WindowsData
	cell &'a WindowsCell
mut:
	released bool
}

fn (cell &'a WindowsCell) borrow_read['a]() WindowsReadGuard['a] {
	mut alias := unsafe { cell }
	alias.mutex.value.rlock()
	return WindowsReadGuard{ data: &alias.data, cell: cell }
}

@[markused]
fn (mut guard WindowsReadGuard) drop() {
	if guard.released { return }
	mut alias := unsafe { guard.cell }
	alias.mutex.value.runlock()
	guard.released = true
}

pub fn (windows &WindowCollection) add(window TrackedWindow) {
	mut guard := windows.owner.get().borrow_mut()
	guard.data.windows << window
	drop_owned(guard)
}

pub fn (platform &Platform) inner() Inner { return platform.owner.get().inner.clone() }

pub fn (platform &Platform) windows() WindowCollection {
	return platform.owner.get().windows.clone()
}

pub fn (platform &Platform) environment() Environment {
	return platform.owner.get().backend.clone()
}

pub fn (platform &Platform) snapshot() PlatformSnapshot {
	guard := platform.owner.get().borrow_mut()
	initial := if guard.data.initial.len > 0 {
		?WindowingMode(guard.data.initial[0].mode)
	} else {
		?WindowingMode(none)
	}
	identity := if guard.data.identities.len > 0 {
		?AppIdentity(guard.data.identities[0].clone())
	} else {
		?AppIdentity(none)
	}
	running := guard.data.stops.len > 0
	drop_owned(guard)
	inner := platform.owner.get().inner.owner.get().borrow_mut()
	value := PlatformSnapshot{
		headless:                   platform.owner.get().headless
		windowed:                   inner.data.devices.len > 0
		handle:                     platform.owner.get().handle
		icon:                       platform.owner.get().icon
		validation_number:          platform.owner.get().inner.owner.get().validation
		disable_direct_composition: platform.owner.get().disable_direct_composition
		has_package_identity:       platform.owner.get().has_package_identity
		initial_windowing:          initial
		vsync_running:              running
		low_power_mode:             inner.data.low_power
		current_cursor:             inner.data.current_cursor
		cursor_visible:             inner.data.cursor_visible.load()
		app_identity:               identity
	}
	drop_owned(inner)
	return value
}

fn (inner &Inner) set_callback(kind CallbackKind, callback Callback) {
	mut guard := inner.owner.get().borrow_mut()
	mut replaced := []arc.Arc[windowsplatform.Callback]{}
	for guard.data.callbacks[int(kind)].owners.len > 0 {
		replaced << guard.data.callbacks[int(kind)].owners.pop()
	}
	guard.data.callbacks[int(kind)].owners << arc.new(callback)
	drop_owned(guard)
	for replaced.len > 0 {
		mut old := replaced.pop()
		old.drop()
	}
}

fn (inner &Inner) take_callback(kind CallbackKind) []arc.Arc[windowsplatform.Callback] {
	mut guard := inner.owner.get().borrow_mut()
	if guard.data.callbacks[int(kind)].owners.len == 0 {
		drop_owned(guard)
		return []arc.Arc[windowsplatform.Callback]{}
	}
	owner := guard.data.callbacks[int(kind)].owners.pop()
	drop_owned(guard)
	return [owner]
}

fn (inner &Inner) restore_callback(kind CallbackKind, owners []arc.Arc[windowsplatform.Callback]) {
	mut guard := inner.owner.get().borrow_mut()
	mut replaced := []arc.Arc[windowsplatform.Callback]{}
	for guard.data.callbacks[int(kind)].owners.len > 0 {
		replaced << guard.data.callbacks[int(kind)].owners.pop()
	}
	guard.data.callbacks[int(kind)].owners = owners
	drop_owned(guard)
	for replaced.len > 0 {
		mut old := replaced.pop()
		old.drop()
	}
}

pub fn (inner &Inner) with_callback(kind CallbackKind, event CallbackEvent) !CallbackReply {
	defer { drop_owned(event) }
	owners := inner.take_callback(kind)
	if owners.len == 0 { return CallbackReply{} }
	result := owners[0].get().invoke(&owners[0].get().resource, inner, &event) or {
		inner.restore_callback(kind, owners)
		return err
	}
	inner.restore_callback(kind, owners)
	return result
}

fn new_result() arc.Arc[windowsplatform.ResultCell] {
	owner := arc.new(ResultCell{})
	mut cell := unsafe { owner.get() }
	cell.mutex.value.init()
	cell.mutex.initialized = true
	return owner
}

struct PlatformGuard['a] implements Owned, Drop {
mut:
	data     &'a PlatformData
	cell     &'a PlatformCell
	released bool
}

fn (cell &'a PlatformCell) borrow_mut['a]() PlatformGuard['a] {
	mut alias := unsafe { cell }
	alias.mutex.value.lock()
	return PlatformGuard{ data: &alias.data, cell: cell }
}

@[markused]
fn (mut guard PlatformGuard) drop() {
	if guard.released { return }
	mut alias := unsafe { guard.cell }
	alias.mutex.value.unlock()
	guard.released = true
}

struct InnerGuard['a] implements Owned, Drop {
mut:
	data     &'a InnerState
	cell     &'a InnerCell
	released bool
}

fn (cell &'a InnerCell) borrow_mut['a]() InnerGuard['a] {
	mut alias := unsafe { cell }
	alias.mutex.value.lock()
	return InnerGuard{ data: &alias.data, cell: cell }
}

@[markused]
fn (mut guard InnerGuard) drop() {
	if guard.released { return }
	mut alias := unsafe { guard.cell }
	alias.mutex.value.unlock()
	guard.released = true
}

struct WindowsGuard['a] implements Owned, Drop {
mut:
	data     &'a WindowsData
	cell     &'a WindowsCell
	released bool
}

fn (cell &'a WindowsCell) borrow_mut['a]() WindowsGuard['a] {
	mut alias := unsafe { cell }
	alias.mutex.value.lock()
	return WindowsGuard{ data: &alias.data, cell: cell }
}

@[markused]
fn (mut guard WindowsGuard) drop() {
	if guard.released { return }
	mut alias := unsafe { guard.cell }
	alias.mutex.value.unlock()
	guard.released = true
}

struct ResultGuard['a] implements Owned, Drop {
mut:
	data     &'a ResultData
	cell     &'a ResultCell
	released bool
}

fn (cell &'a ResultCell) borrow_mut['a]() ResultGuard['a] {
	mut alias := unsafe { cell }
	alias.mutex.value.lock()
	return ResultGuard{ data: &alias.data, cell: cell }
}

@[markused]
fn (mut guard ResultGuard) drop() {
	if guard.released { return }
	mut alias := unsafe { guard.cell }
	alias.mutex.value.unlock()
	guard.released = true
}

struct JobGuard['a] implements Owned, Drop {
mut:
	data     &'a JobData
	cell     &'a JobCell
	released bool
}

fn (cell &'a JobCell) borrow_mut['a]() JobGuard['a] {
	mut alias := unsafe { cell }
	alias.mutex.value.lock()
	return JobGuard{ data: &alias.data, cell: cell }
}

@[markused]
fn (mut guard JobGuard) drop() {
	if guard.released { return }
	mut alias := unsafe { guard.cell }
	alias.mutex.value.unlock()
	guard.released = true
}
