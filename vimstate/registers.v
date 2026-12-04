// SPDX-License-Identifier: GPL-3.0-or-later
module vimstate

import sync.arc

pub fn empty_register() Register { return Register{ text: text_owner('') } }

pub fn register_from_string(text string) Register { return Register{ text: text_owner(text) } }

pub fn register_to_clipboard(register Register) ClipboardItem {
	result := ClipboardItem{ entries: [ClipboardEntry{ kind: .string_value, text: register.text.get().value.clone(), metadata: register.clipboard_selections.clone() }] }
	drop_owned(register)
	return result
}

pub fn register_from_clipboard(item ClipboardItem) Register {
	result := read_clipboard_register(&item)
	drop_owned(item)
	return result
}

fn read_clipboard_register(item &ClipboardItem) Register {
	for i in 0 .. item.entries.len {
		entry := &item.entries[i]
		if entry.kind == .string_value {
			return Register{ text: text_owner(entry.text.clone()), clipboard_selections: entry.metadata.clone() }
		}
	}
	return empty_register()
}

fn register_index(entries &[]NamedRegister, name rune) int {
	for i in 0 .. entries.len { if entries[i].name == name { return i } }
	return -1
}

fn (globals &VimGlobals) stored_register(name rune) []Register {
	index := register_index(&globals.registers, name)
	if index < 0 { return []Register{} }
	return [globals.registers[index].value.clone()]
}

fn (mut globals VimGlobals) put_register(name rune, value Register) []Register {
	index := register_index(&globals.registers, name)
	if index < 0 {
		globals.registers << NamedRegister{ name: name, value: value }
		return []Register{}
	}
	previous := globals.registers[index].value.clone()
	globals.registers[index] = NamedRegister{ name: name, value: value }
	return [previous]
}

fn (mut globals VimGlobals) store_register(name rune, value Register) {
	old := globals.put_register(name, value)
	drop_owned(old)
}

pub fn (mut globals VimGlobals) write_registers(content Register, register ?rune, is_yank bool, kind MotionKind, host &Host) {
	defer { drop_owned(content) }
	if name := register {
		lower := host.lowercase_first(name)
		if lower != name {
			current := globals.stored_register(lower)
			existing := if current.len > 0 { current[0].text.get().value.clone() } else { '' }
			text := existing + content.text.get().value
			// not clear how to support appending to registers with multiple cursors
			appended := register_from_string(text)
			globals.store_register(lower, appended.clone())
			globals.store_register(`"`, appended)
			drop_owned(current)
		} else {
			match lower {
				`_`, `:`, `.`, `%`, `#`, `=`, `/` {}
				`+` {
					globals.store_register(`"`, content.clone())
					host.write_clipboard(register_to_clipboard(content.clone()))
				}
				`*` {
					globals.store_register(`"`, content.clone())
					item := register_to_clipboard(content.clone())
					if host.platform() in [.linux, .freebsd] {
						host.write_primary(item)
					} else {
						host.write_clipboard(item)
					}
				}
				`"` {
					globals.store_register(`"`, content.clone())
					globals.store_register(`0`, content.clone())
				}
				else {
					globals.store_register(`"`, content.clone())
					globals.store_register(lower, content.clone())
				}
			}
		}
		return
	}
	setting := host.clipboard_setting()
	if setting == .always || setting == .on_yank && is_yank {
		globals.last_yank = [content.text.clone()]
		host.write_clipboard(register_to_clipboard(content.clone()))
	} else {
		clipboard := host.read_clipboard()
		if clipboard.len > 0 {
			text := host.clipboard_text(&clipboard[0])
			if text.present { globals.last_yank = [text_owner(text.text.clone())] }
		}
		drop_owned(clipboard)
	}
	globals.store_register(`"`, content.clone())
	if is_yank {
		globals.store_register(`0`, content.clone())
	} else {
		newline := content.text.get().value.contains('\n')
		if !newline { globals.store_register(`-`, content.clone()) }
		if kind.linewise || newline {
			mut rotating := content.clone()
			for code in int(`1`) .. int(`9`) + 1 {
				previous := globals.put_register(rune(code), rotating.clone())
				if previous.len == 0 {
					drop_owned(previous)
					break
				}
				rotating = previous[0].clone()
				drop_owned(previous)
			}
			drop_owned(rotating)
		}
	}
}

pub fn (globals &VimGlobals) read_register(register ?rune, editor &[]arc.Arc[vimstate.Resource], host &Host) []Register {
	mut name := rune(`"`)
	if value := register { name = value }
	if name == `"` {
		setting := host.clipboard_setting()
		if setting == .always || setting == .on_yank && globals.system_clipboard_is_newer(host) {
			items := host.read_clipboard()
			if items.len == 0 { return []Register{} }
			result := read_clipboard_register(&items[0])
			drop_owned(items)
			return [result]
		}
		return globals.stored_register(`"`)
	}
	lower := host.lowercase_first(name)
	match lower {
		`_`, `:`, `.`, `#`, `=` { return []Register{} }
		`+` { return clipboard_registers(host.read_clipboard()) }
		`*` {
			return clipboard_registers(if host.platform() in [.linux, .freebsd] {
				host.read_primary()
			} else {
				host.read_clipboard()
			})
		}
		`%` {
			if editor.len == 0 { return []Register{} }
			snapshot := host.editor_snapshot(editor[0].get())
			defer { drop_owned(snapshot) }
			buffer := host.multibuffer_snapshot(snapshot.multibuffer.get())
			defer { drop_owned(buffer) }
			anchor := host.anchor_to_buffer_anchor(buffer.owner.get(), snapshot.head) or { return []Register{} }
			handles := host.multibuffer_buffer(snapshot.multibuffer.get(), anchor.buffer_id)
			defer { drop_owned(handles) }
			if handles.len == 0 { return []Register{} }
			path := host.buffer_file_path_display(handles[0].get())
			if !path.present { return []Register{} }
			return [register_from_string(path.text.clone())]
		}
		else { return globals.stored_register(lower) }
	}
}

fn clipboard_registers(items []ClipboardItem) []Register {
	defer { drop_owned(items) }
	if items.len == 0 { return []Register{} }
	return [read_clipboard_register(&items[0])]
}

pub fn (globals &VimGlobals) system_clipboard_is_newer(host &Host) bool {
	items := host.read_clipboard()
	defer { drop_owned(items) }
	if items.len == 0 { return false }
	text := host.clipboard_text(&items[0])
	if !text.present { return false }
	return globals.last_yank.len == 0 || globals.last_yank[0].get().value != text.text
}

fn (mut globals VimGlobals) record_macro(name rune, action ReplayableAction) {
	for i in 0 .. globals.recordings.len {
		if globals.recordings[i].name == name {
			globals.recordings[i].actions << action
			return
		}
	}
	globals.recordings << NamedRecording{ name: name, actions: [action] }
}

fn pop_recording_action(mut globals VimGlobals) ReplayableAction {
	return globals.recording_actions.pop()
}

fn take_recording_actions(mut globals VimGlobals) []ReplayableAction {
	mut actions := []ReplayableAction{}
	for globals.recording_actions.len > 0 { actions << pop_recording_action(mut globals) }
	globals.recording_actions = []ReplayableAction{}
	actions.reverse_in_place()
	return actions
}

fn (mut globals VimGlobals) finish_dot_if_needed() {
	if !globals.stop_recording_after_next_action { return }
	globals.dot_recording = false
	globals.recorded_actions = take_recording_actions(mut globals)
	globals.recorded_count = globals.recording_count
	globals.recording_count = none
	globals.recorded_register_for_dot = globals.recording_register_for_dot
	globals.recording_register_for_dot = none
	globals.stop_recording_after_next_action = false
}

pub fn (mut globals VimGlobals) observe_action(action ActionBox) {
	if globals.dot_recording {
		globals.recording_actions << ReplayableAction{ kind: .action, actions: [action.clone()] }
		globals.finish_dot_if_needed()
	}
	if globals.replayer.len == 0 {
		if register := globals.recording_register {
			globals.record_macro(register, ReplayableAction{ kind: .action, actions: [action] })
			return
		}
	}
	drop_owned(action)
}

pub fn (mut globals VimGlobals) observe_insertion(text &arc.Arc[vimstate.SharedText], range_to_replace ?SignedRange) {
	if globals.ignore_current_insertion {
		globals.ignore_current_insertion = false
		return
	}
	if globals.dot_recording {
		globals.recording_actions << ReplayableAction{ kind: .insertion, text: [text.clone()], utf16_range_to_replace: range_to_replace }
		globals.finish_dot_if_needed()
	}
	if register := globals.recording_register {
		globals.record_macro(register, ReplayableAction{ kind: .insertion, text: [text.clone()], utf16_range_to_replace: range_to_replace })
	}
}

pub fn (globals &VimGlobals) focused_vim() []arc.Arc[vimstate.Resource] {
	if globals.focused.len > 0 {
		if owner := globals.focused[0].upgrade() { return [owner] }
	}
	return []arc.Arc[vimstate.Resource]{}
}
