// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerclient

pub enum ElementKind {
	div
	horizontal
	vertical
	header
	headline
	label
	icon
	list_item
	separator
	button
	switch_control
	navigable
	picker
}

pub enum IconName {
	none
	box
	magnifying_glass
	return_icon
	warning
	check
	x_circle
	arrow_circle
	pencil
}

pub enum ColorRole {
	normal
	muted
	warning
}

pub struct Style {
pub:
	padding_scale      f32
	gap_scale          f32
	width_full         bool
	justify_start      bool
	border_top         int
	border_variant     bool
	whitespace_normal  bool
	inset              bool
	sparse             bool
	headline_xsmall    bool
	elevation          int
	width_rem          f32
	rotation_argument  int
	keybinding_size_px f32
}

pub enum Trigger {
	click
	confirm
	cancel
}

pub enum UiAction {
	search_templates
	go_back
	option_selected
	confirm_write
	dismiss
	dispatch_confirm
	dispatch_secondary
}

pub struct Callback implements Owned, Drop {
	host   Host
	action UiAction
pub:
	trigger Trigger
mut:
	modal        []WeakModal
	entries      []TemplateEntry
	notify_after bool
	released     bool
}

fn modal_callback(modal &Modal, trigger Trigger, action UiAction, entries []TemplateEntry, notify_after bool) Callback {
	return Callback{ host: modal.host().clone(), modal: [modal.downgrade()], trigger: trigger, action: action, entries: entries, notify_after: notify_after }
}

fn dispatch_callback(host &Host, secondary bool) Callback {
	return Callback{ host: host.clone(), trigger: .click, action: if secondary {
		UiAction.dispatch_secondary
	} else {
		UiAction.dispatch_confirm
	} }
}

pub fn (callback &Callback) run() ! {
	if callback.action == .dispatch_confirm {
		callback.host.discard(NativeRequest{ op: .dispatch_confirm })!
		return
	}
	if callback.action == .dispatch_secondary {
		callback.host.discard(NativeRequest{ op: .dispatch_secondary_confirm })!
		return
	}
	if callback.modal.len == 0 { return }
	modal := callback.modal[0].upgrade() or { return }
	defer { drop_owned(modal) }
	match callback.action {
		.search_templates { modal.accept_message(Message{ kind: .search_templates })! }
		.go_back { modal.accept_message(Message{ kind: .go_back })! }
		.option_selected {
			modal.accept_message(Message{ kind: .template_options_specified, entries: [callback.entries[0].clone()] })!
		}
		.confirm_write {
			modal.accept_message(Message{ kind: .confirm_write_dev_container, entries: [callback.entries[0].clone()] })!
		}
		.dismiss { modal.dismiss()! }
		else {}
	}
	if callback.notify_after { callback.host.notify()! }
}

@[markused]
pub fn (mut callback Callback) drop() {
	if callback.released { return }
	callback.released = true
	for callback.modal.len > 0 {
		mut value := callback.modal.pop()
		value.drop()
	}
	release_template_entries(mut callback.entries)
	unsafe { callback.modal.free() }
	callback.host.drop()
}

pub struct Element implements Owned, Drop {
pub mut:
	kind        ElementKind
	id          string
	text        string
	tooltip     []string
	key_context string
	key_binding []string
	icon        IconName
	color       ColorRole
	selected    ToggleState
	style       Style
	focus       []Object
	entries     []Object
	pickers     []Picker
	callbacks   []Callback
	children    []Element
mut:
	released bool
}

@[markused]
pub fn (mut element Element) drop() {
	if element.released { return }
	element.released = true
	for element.children.len > 0 {
		mut child := element.children.pop()
		child.drop()
	}
	for element.callbacks.len > 0 {
		mut callback := element.callbacks.pop()
		callback.drop()
	}
	release_pickers(mut element.pickers)
	release_objects(mut element.focus)
	release_objects(mut element.entries)
	release_strings(mut element.tooltip)
	release_strings(mut element.key_binding)
	unsafe {
		element.children.free()
		element.callbacks.free()
		element.id.free()
		element.text.free()
		element.key_context.free()
	}
}

pub fn (element &'a Element) find['a](id &string) ?&'a Element {
	if element.id == *id { return element }
	for i in 0 .. element.children.len { if found := element.children[i].find(id) { return found } }
	return none
}

pub fn (element &Element) trigger(trigger Trigger) !bool {
	for i in 0 .. element.callbacks.len {
		if element.callbacks[i].trigger == trigger {
			element.callbacks[i].run()!
			return true
		}
	}
	return false
}

fn label(text string) Element { return Element{ kind: .label, text: text } }

fn icon(name IconName, color ColorRole) Element {
	return Element{ kind: .icon, icon: name, color: color }
}

fn headline(text string) Element {
	return Element{ kind: .headline, text: text, style: Style{ headline_xsmall: true } }
}

fn separator() Element { return Element{ kind: .separator } }

fn header(modal &Modal, title string) Element {
	return Element{ kind: .div, focus: [modal.focus_handle()], children: [Element{ kind: .header, children: [headline(title)] }] }
}

fn toggle(value bool) ToggleState {
	return if value { ToggleState.selected } else { ToggleState.unselected }
}
