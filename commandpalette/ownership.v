// SPDX-License-Identifier: GPL-3.0-or-later
module commandpalette

import sync
import sync.arc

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

struct ControlCell implements Owned {
mut:
	mutex    NativeMutex
	canceled bool
}

pub struct Control implements Owned, IClone, Drop {
mut:
	owner arc.Arc[commandpalette.ControlCell]
}

pub fn new_control() Control {
	owner := arc.new(ControlCell{})
	mut c := unsafe { owner.get() }
	c.mutex.value = sync.new_mutex()
	c.mutex.initialized = true
	return Control{ owner: owner }
}

pub fn (control &Control) clone() Control { return Control{ owner: control.owner.clone() } }

@[markused]
fn (mut control Control) drop() { control.owner.drop() }

pub fn (control &Control) cancel() {
	mut c := unsafe { control.owner.get() }
	c.mutex.value.lock()
	c.canceled = true
	c.mutex.value.unlock()
}

pub fn (control &Control) canceled() bool {
	mut c := unsafe { control.owner.get() }
	c.mutex.value.lock()
	value := c.canceled
	c.mutex.value.unlock()
	return value
}

pub struct Task implements Owned, Drop {
mut:
	control  Control
	native   Resource
	released bool
}

@[markused]
fn (mut task Task) drop() {
	if task.released { return }
	task.released = true
	task.control.cancel()
	task.native.drop()
	task.control.drop()
}

pub fn (task &Task) cancellation() Control { return task.control.clone() }

struct PaletteData implements Owned {
	native Resource
	picker Picker
}

pub struct Palette implements Owned, IClone, Drop {
mut:
	owner arc.Arc[commandpalette.PaletteData]
}

pub fn (palette &Palette) clone() Palette { return Palette{ owner: palette.owner.clone() } }

@[markused]
fn (mut palette Palette) drop() { palette.owner.drop() }

pub fn (palette &Palette) picker() Picker { return palette.owner.get().picker.clone() }

pub struct WeakPalette implements Owned, IClone, Drop {
mut:
	owner arc.Weak[commandpalette.PaletteData]
}

fn (palette &Palette) downgrade() WeakPalette {
	return WeakPalette{ owner: palette.owner.downgrade() }
}

fn (weak &WeakPalette) clone() WeakPalette { return WeakPalette{ owner: weak.owner.clone() } }

@[markused]
fn (mut weak WeakPalette) drop() { weak.owner.drop() }

fn (weak &WeakPalette) upgrade() ?Palette {
	if owner := weak.owner.upgrade() { return Palette{ owner: owner } }
	return none
}

struct UpdateBundle implements Owned {
	background Task
	receiver   Receiver
}

struct DelegateData implements Owned {
mut:
	latest_query   string
	palettes       []WeakPalette
	workspace      WeakEntity
	all_commands   []Command
	commands       []Command
	matches        []StringMatch
	selected_ix    int
	previous_focus Entity
	updating       []UpdateBundle
	query_history  QueryHistory
}

struct PickerCell implements Owned {
	host   HostOwner
	native Resource
mut:
	mutex NativeMutex
	data  DelegateData
}

struct PickerGuard['a] implements Owned, Drop {
mut:
	cell   &'a PickerCell
	data   &'a DelegateData
	locked bool = true
}

fn (cell &'a PickerCell) borrow_mut['a]() PickerGuard['a] {
	mut c := unsafe { cell }
	c.mutex.value.lock()
	return PickerGuard{ cell: cell, data: unsafe { &c.data } }
}

@[markused]
fn (mut guard PickerGuard) drop() {
	if guard.locked {
		mut c := unsafe { guard.cell }
		c.mutex.value.unlock()
		guard.locked = false
	}
}

pub struct Picker implements Owned, IClone, Drop {
mut:
	owner arc.Arc[commandpalette.PickerCell]
}

pub fn (picker &Picker) clone() Picker { return Picker{ owner: picker.owner.clone() } }

@[markused]
fn (mut picker Picker) drop() { picker.owner.drop() }

pub fn (picker &Picker) downgrade() WeakPicker {
	return WeakPicker{ owner: picker.owner.downgrade() }
}

pub struct WeakPicker implements Owned, IClone, Drop {
mut:
	owner arc.Weak[commandpalette.PickerCell]
}

pub fn (weak &WeakPicker) clone() WeakPicker { return WeakPicker{ owner: weak.owner.clone() } }

@[markused]
fn (mut weak WeakPicker) drop() { weak.owner.drop() }

pub fn (weak &WeakPicker) upgrade() ?Picker {
	if owner := weak.owner.upgrade() { return Picker{ owner: owner } }
	return none
}

pub fn (picker &Picker) id() u64 { return picker.owner.get().native.id }

pub struct PickerView['a] implements Owned, Drop {
mut:
	guard PickerGuard['a]
}

@[markused]
fn (mut view PickerView) drop() { view.guard.drop() }

pub fn (picker &'a Picker) view['a]() PickerView['a] {
	return PickerView{ guard: picker.owner.get().borrow_mut() }
}

pub fn (view &'a PickerView['a]) commands['a]() &'a []Command { return &view.guard.data.commands }

pub fn (view &'a PickerView['a]) matches['a]() &'a []StringMatch { return &view.guard.data.matches }

pub fn (view &'a PickerView['a]) latest_query['a]() &'a string {
	return &view.guard.data.latest_query
}

pub fn (view &PickerView['a]) updating['a]() bool { return view.guard.data.updating.len > 0 }

fn take_updates(mut updates []UpdateBundle) []UpdateBundle {
	mut result := []UpdateBundle{}
	for updates.len > 0 { result << updates.pop() }
	return result
}
