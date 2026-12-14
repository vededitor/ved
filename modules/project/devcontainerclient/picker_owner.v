// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerclient

import sync.arc

pub enum PickerKind {
	templates
	features
}

struct PickerData {
mut:
	templates []TemplatePickerDelegate
	features  []FeaturePickerDelegate
}

struct PickerCell {
	host  Host
	kind  PickerKind
	focus Object
mut:
	data  PickerData
	mutex NativeMutex
}

pub struct Picker implements Owned, IClone, Drop {
	owner arc.Arc[devcontainerclient.PickerCell]
}

pub struct WeakPicker implements Owned, IClone, Drop {
	owner arc.Weak[devcontainerclient.PickerCell]
}

pub struct PickerCallbacks implements Owned, IClone {
	owner WeakPicker
}

pub fn (callbacks &PickerCallbacks) clone() PickerCallbacks {
	return PickerCallbacks{ owner: callbacks.owner.clone() }
}

pub fn (callbacks &PickerCallbacks) upgrade() ?Picker { return callbacks.owner.upgrade() }

pub fn (picker &Picker) clone() Picker { return Picker{ owner: picker.owner.clone() } }

pub fn (picker &Picker) downgrade() WeakPicker {
	return WeakPicker{ owner: picker.owner.downgrade() }
}

pub fn (picker &WeakPicker) clone() WeakPicker { return WeakPicker{ owner: picker.owner.clone() } }

pub fn (picker &WeakPicker) upgrade() ?Picker {
	owner := picker.owner.upgrade() or { return none }
	return Picker{ owner: owner }
}

@[markused]
pub fn (mut picker Picker) drop() { picker.owner.drop() }

@[markused]
pub fn (mut picker WeakPicker) drop() { picker.owner.drop() }

pub fn (picker &Picker) focus_handle() Object { return picker.owner.get().focus.clone() }

pub fn (picker &Picker) kind() PickerKind { return picker.owner.get().kind }

fn new_template_picker(delegate TemplatePickerDelegate, host &Host) !Picker {
	focus := host.object(NativeRequest{ op: .new_picker, flag: true, text: 'templates'.clone() })!
	return finish_picker(PickerCell{ host: host.clone(), kind: .templates, focus: focus, data: PickerData{ templates: [delegate] } })!
}

fn new_feature_picker(delegate FeaturePickerDelegate, host &Host) !Picker {
	focus := host.object(NativeRequest{ op: .new_picker, flag: true, text: 'features'.clone() })!
	return finish_picker(PickerCell{ host: host.clone(), kind: .features, focus: focus, data: PickerData{ features: [delegate] } })!
}

fn finish_picker(cell_value PickerCell) !Picker {
	owner := arc.new(cell_value)
	mut cell := unsafe { owner.get() }
	cell.mutex.value.init()
	cell.mutex.initialized = true
	picker := Picker{ owner: owner }
	picker.update_matches(''.clone())
	picker.owner.get().host.discard(NativeRequest{ op: .bind_picker, objects: [picker.owner.get().focus.clone()], picker_callbacks: [PickerCallbacks{ owner: picker.downgrade() }] })!
	return picker
}

struct PickerGuard['a] implements Owned, Drop {
	cell &'a PickerCell
mut:
	data     &'a PickerData
	released bool
}

fn (picker &'a Picker) borrow_mut['a]() PickerGuard['a] {
	mut cell := unsafe { picker.owner.get() }
	cell.mutex.value.lock()
	return PickerGuard{ cell: cell, data: &cell.data }
}

@[markused]
fn (mut guard PickerGuard) drop() {
	if guard.released { return }
	guard.released = true
	mut cell := unsafe { guard.cell }
	cell.mutex.value.unlock()
}

pub fn (picker &Picker) update_matches(query string) {
	mut guard := picker.borrow_mut()
	if picker.kind() == .templates {
		guard.data.templates[0].update_matches(query)
	} else {
		guard.data.features[0].update_matches(query)
	}
	drop_owned(guard)
}

pub fn (picker &Picker) set_selected_index(index int) {
	mut guard := picker.borrow_mut()
	if picker.kind() == .templates {
		guard.data.templates[0].set_selected_index(index)
	} else {
		guard.data.features[0].set_selected_index(index)
	}
	drop_owned(guard)
}

pub fn (picker &Picker) match_count() int {
	guard := picker.borrow_mut()
	count := if picker.kind() == .templates {
		guard.data.templates[0].match_count()
	} else {
		guard.data.features[0].match_count()
	}
	drop_owned(guard)
	return count
}

pub fn (picker &Picker) confirm(secondary bool) ! {
	mut guard := picker.borrow_mut()
	if picker.kind() == .templates {
		snapshot := guard.data.templates[0].clone()
		drop_owned(guard)
		defer { drop_owned(snapshot) }
		snapshot.confirm(secondary, &picker.owner.get().host)!
		return
	}
	if secondary {
		mut snapshot := guard.data.features[0].clone()
		drop_owned(guard)
		defer { drop_owned(snapshot) }
		snapshot.confirm(true, &picker.owner.get().host)!
	} else {
		valid := guard.data.features[0].toggle_selected()
		drop_owned(guard)
		if !valid {
			message := 'Selected index not in range of matches'
			picker.owner.get().host.log_error(&message)
		}
	}
}

pub fn (picker &Picker) dismissed() ! {
	guard := picker.borrow_mut()
	weak := if picker.kind() == .templates {
		guard.data.templates[0].modal.clone()
	} else {
		guard.data.features[0].modal.clone()
	}
	drop_owned(guard)
	defer { drop_owned(weak) }
	modal := weak.upgrade() or { return }
	defer { drop_owned(modal) }
	modal.dismiss()!
}

pub fn (picker &Picker) template_snapshot() !TemplatePickerDelegate {
	if picker.kind() != .templates { return error('Not a template picker') }
	guard := picker.borrow_mut()
	value := guard.data.templates[0].clone()
	drop_owned(guard)
	return value
}

pub fn (picker &Picker) feature_snapshot() !FeaturePickerDelegate {
	if picker.kind() != .features { return error('Not a feature picker') }
	guard := picker.borrow_mut()
	value := guard.data.features[0].clone()
	drop_owned(guard)
	return value
}
