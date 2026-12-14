// SPDX-License-Identifier: GPL-3.0-or-later
module settingsinput

import unicode
import sync.arc

pub const max_chars_per_text_run = 255

pub struct TextPosition {
pub:
	node            u64
	character_index int
}

pub struct TextSelection {
pub:
	anchor TextPosition
	focus  TextPosition
}

pub struct TextRun {
pub:
	id                u64
	value             string
	character_lengths []u8
	word_starts       []u8
	previous_on_line  ?u64
	next_on_line      ?u64
	left_to_right     bool = true
}

pub struct TextRuns {
pub:
	runs      []TextRun
	selection TextSelection
}

pub fn is_word_char(c rune) bool {
	return unicode.is_alphabetic(c) || unicode.is_number(c) || c == `_`
}

pub fn char_index_for_byte(text &string, byte_offset uint) int {
	mut bytes := uint(0)
	mut index := 0
	for c in text.runes() {
		if bytes >= byte_offset { break }
		bytes += uint(c.str().len)
		index++
	}
	return index
}

pub fn a11y_text_position(char_index int, synthetic_node_id fn (u64) u64) TextPosition {
	// A position landing exactly on a chunk boundary refers to the end of the
	// previous chunk rather than the start of the next one.
	chunk := if char_index > 0 && char_index % max_chars_per_text_run == 0 {
		char_index / max_chars_per_text_run - 1
	} else {
		char_index / max_chars_per_text_run
	}
	return TextPosition{ node: synthetic_node_id(u64(chunk)), character_index: char_index - chunk * max_chars_per_text_run }
}

pub fn build_a11y_text_runs(text &string, selection_tail uint, selection_head uint, synthetic_node_id fn (u64) u64) TextRuns {
	chars := text.runes()
	// Build at least one (possibly empty) run so the text pattern remains
	// supported when the field is empty.
	count := if chars.len == 0 {
		1
	} else {
		(chars.len + max_chars_per_text_run - 1) / max_chars_per_text_run
	}
	mut word_starts := []int{}
	mut was_word := false
	for index, c in chars {
		word := is_word_char(c)
		if word && !was_word { word_starts << index }
		was_word = word
	}
	mut runs := []TextRun{cap: count}
	for chunk in 0 .. count {
		start := chunk * max_chars_per_text_run
		end := if start + max_chars_per_text_run < chars.len {
			start + max_chars_per_text_run
		} else {
			chars.len
		}
		mut lengths := []u8{}
		for c in chars[start..end] { lengths << u8(c.str().len) }
		mut starts := []u8{}
		for word_start in word_starts {
			if word_start >= start && word_start < end { starts << u8(word_start - start) }
		}
		runs << TextRun{
			id:                synthetic_node_id(u64(chunk))
			value:             chars[start..end].string()
			character_lengths: lengths
			word_starts:       starts
			previous_on_line:  if chunk > 0 {
				?u64(synthetic_node_id(u64(chunk - 1)))
			} else {
				none
			}
			next_on_line:      if chunk + 1 < count {
				?u64(synthetic_node_id(u64(chunk + 1)))
			} else {
				none
			}
		}
	}
	return TextRuns{ runs: runs, selection: TextSelection{ anchor: a11y_text_position(char_index_for_byte(text, selection_tail), synthetic_node_id), focus: a11y_text_position(char_index_for_byte(text, selection_head), synthetic_node_id) } }
}

pub interface A11yBuilder {
	synthetic_node_id(u64) u64
mut:
	push_child(TextRun)
	set_selection(TextSelection)
}

pub fn push_a11y_text_runs(mut builder A11yBuilder, text &string, selection_tail uint, selection_head uint) {
	// The identity mapping builds the exact chunk arithmetic. The adapter supplies
	// the native node IDs, including previous/next and selection references.
	mut result := build_a11y_text_runs(text, selection_tail, selection_head, fn (index u64) u64 {
		return index
	})
	selection := TextSelection{ anchor: TextPosition{ node: builder.synthetic_node_id(result.selection.anchor.node), character_index: result.selection.anchor.character_index }, focus: TextPosition{ node: builder.synthetic_node_id(result.selection.focus.node), character_index: result.selection.focus.character_index } }
	for result.runs.len > 0 {
		run := result.runs.pop_left()
		builder.push_child(TextRun{
			id:                builder.synthetic_node_id(run.id)
			value:             run.value
			character_lengths: run.character_lengths
			word_starts:       run.word_starts
			previous_on_line:  if prev := run.previous_on_line {
				?u64(builder.synthetic_node_id(prev))
			} else {
				none
			}
			next_on_line:      if next := run.next_on_line {
				?u64(builder.synthetic_node_id(next))
			} else {
				none
			}
		})
	}
	builder.set_selection(selection)
}

pub struct ConfirmHandler implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = fn (_ u64) {}
}

pub fn (mut handler ConfirmHandler) drop() { handler.release(handler.id) }

pub interface ConfirmSink {
mut:
	confirm(u64, ?string)
}

pub struct EditorToken {
pub:
	id u64
}

struct EditorState {
mut:
	key              string
	owner            arc.Arc[EditorToken]
	text             string
	synced_text      ?string
	placeholder      ?string
	focused          bool
	selection_head   uint
	selection_tail   uint
	frozen_a11y      ?string
	focusout_handler ?arc.Arc[ConfirmHandler]
	buffer_font      bool
	color            ?string
}

struct DeferredText {
	owner arc.Weak[EditorToken]
	text  string
}

pub struct FieldHost {
mut:
	states   []EditorState
	deferred []DeferredText
	next_id  u64
pub mut:
	a11y_active bool
}

pub fn (host &FieldHost) index(key &string) ?int {
	for i in 0 .. host.states.len { if host.states[i].key == *key { return i } }
	return none
}

pub fn (mut host FieldHost) set_text(key &string, text string) {
	i := host.index(key) or { return }
	host.states[i].text = text
}

pub fn (host &FieldHost) text(key &string) ?string {
	i := host.index(key) or { return none }
	return host.states[i].text.clone()
}

pub fn (mut host FieldHost) set_focused(key &string, focused bool) {
	i := host.index(key) or { return }
	host.states[i].focused = focused
}

pub fn (mut host FieldHost) set_selection(key &string, tail uint, head uint) {
	i := host.index(key) or { return }
	host.states[i].selection_tail = tail
	host.states[i].selection_head = head
}

pub fn (mut host FieldHost) remove(key &string) {
	i := host.index(key) or { return }
	host.states.delete(i)
}

pub fn (mut host FieldHost) flush_deferred() {
	for host.deferred.len > 0 {
		item := host.deferred.pop_left()
		apply_deferred(item, mut host)
	}
}

fn apply_deferred(item DeferredText, mut host FieldHost) {
	strong := item.owner.upgrade() or { return }
	apply_live_deferred(strong, &item.text, mut host)
}

fn apply_live_deferred(owner arc.Arc[EditorToken], text &string, mut host FieldHost) {
	for i in 0 .. host.states.len {
		if host.states[i].owner.get().id == owner.get().id {
			host.states[i].text = text.clone()
			break
		}
	}
}

pub fn (mut host FieldHost) focus_out(key &string, mut sink ConfirmSink) {
	i := host.index(key) or { return }
	host.states[i].focused = false
	if host.states[i].focusout_handler != none {
		invoke_confirm(host.states[i].focusout_handler.clone(), host.states[i].text.clone(), mut sink)
	}
}

fn invoke_confirm(handler arc.Arc[ConfirmHandler], value ?string, mut sink ConfirmSink) {
	sink.confirm(handler.get().id, value)
}

pub struct A11yState {
pub:
	frozen_value string
	live_runs    ?TextRuns
}

pub fn text_field_a11y_state(key &string, mut host FieldHost) A11yState {
	if !host.a11y_active { return A11yState{} }
	i := host.index(key) or { return A11yState{} }
	text := host.states[i].text.clone()
	if host.states[i].frozen_a11y == none || !host.states[i].focused {
		host.states[i].frozen_a11y = text.clone()
	}
	frozen := if host.states[i].frozen_a11y != none {
		host.states[i].frozen_a11y.clone()
	} else {
		''
	}
	return A11yState{
		frozen_value: frozen.clone()
		live_runs:    build_a11y_text_runs(&text, host.states[i].selection_tail, host.states[i].selection_head, fn (index u64) u64 {
			return index
		})
	}
}

pub enum ActionKind {
	confirm
	clear
	set_value
}

pub struct FieldAction implements IClone {
	editor           arc.Weak[EditorToken]
	handler          ?arc.Arc[ConfirmHandler]
	kind             ActionKind
	clear_on_confirm bool
}

pub fn (action &FieldAction) dispatch(mut host FieldHost, value ?string, mut sink ConfirmSink) bool {
	strong := action.editor.upgrade() or { return false }
	return dispatch_to_editor(strong, action, mut host, value, mut sink)
}

fn dispatch_to_editor(strong arc.Arc[EditorToken], action &FieldAction, mut host FieldHost, value ?string, mut sink ConfirmSink) bool {
	mut index := -1
	for i in 0 .. host.states.len {
		if host.states[i].owner.get().id == strong.get().id {
			index = i
			break
		}
	}
	if index < 0 { return false }
	if action.kind == .clear {
		host.states[index].text = ''
		return true
	}
	if action.kind == .set_value {
		text := value or { return false }
		host.states[index].text = text.clone()
	}
	if action.handler != none {
		text := host.states[index].text.clone()
		invoke_confirm(action.handler.clone(), if text.len > 0 {
			?string(text.clone())
		} else {
			none
		}, mut sink)
		if action.kind == .confirm && action.clear_on_confirm { host.states[index].text = '' }
	}
	return true
}

pub struct RenderedField {
pub:
	editor           arc.Arc[EditorToken]
	id               string
	label            ?string
	description      ?string
	placeholder      ?string
	a11y             A11yState
	focused          bool
	confirm_visible  bool
	clear_visible    bool
	tab_index        ?i64
	use_buffer_font  bool
	font_size_rems   ?f32
	color            ?string
	action_slot      ?string
	confirm_action   FieldAction
	clear_action     FieldAction
	set_value_action FieldAction
}

pub struct SettingsInputField implements Owned {
mut:
	id                     string
	initial_text           ?string
	placeholder            ?string
	confirm                ?arc.Arc[ConfirmHandler]
	tab_index_value        ?i64
	use_buffer_font        bool
	show_confirm           bool
	show_clear             bool
	clear_after_confirm    bool
	confirm_on_blur        bool
	action_slot_value      ?string
	color_value            ?string
	aria_label_value       ?string
	aria_description_value ?string
}

pub fn new_field(id string) SettingsInputField { return SettingsInputField{ id: id } }

pub fn (field SettingsInputField) on_confirm(handler ConfirmHandler) SettingsInputField {
	mut next := field
	next.confirm = arc.new(handler)
	return next
}

pub fn (field SettingsInputField) render(mut host FieldHost) RenderedField {
	key := field.id.clone()
	mut index := host.index(&key) or { -1 }
	if index < 0 {
		host.next_id++
		mut focusout := ?arc.Arc[ConfirmHandler](none)
		if field.confirm != none {
			if field.confirm_on_blur || (!field.show_confirm && !field.show_clear && !field.clear_after_confirm) {
				focusout = field.confirm.clone()
			}
		}
		host.states << EditorState{
			key:              key.clone()
			owner:            arc.new(EditorToken{ id: host.next_id })
			text:             if field.initial_text != none {
				field.initial_text.clone()
			} else {
				''
			}
			synced_text:      if field.initial_text != none {
				?string(field.initial_text.clone())
			} else {
				none
			}
			placeholder:      if field.placeholder != none {
				?string(field.placeholder.clone())
			} else {
				none
			}
			focusout_handler: focusout
			buffer_font:      field.use_buffer_font
			color:            if field.color_value != none {
				?string(field.color_value.clone())
			} else {
				none
			}
		}
		index = host.states.len - 1
	}
	focused := host.states[index].focused
	text := host.states[index].text.clone()
	// The cached editor keeps stale text when the setting changes underneath it, so
	// reconcile it here, skipping focused editors with unsaved edits to avoid clobbering.
	if field.initial_text != host.states[index].synced_text {
		synced := if host.states[index].synced_text != none {
			host.states[index].synced_text.clone()
		} else {
			''
		}
		unsaved := text != synced
		if !focused || !unsaved {
			host.states[index].synced_text = if field.initial_text != none {
				?string(field.initial_text.clone())
			} else {
				none
			}
			host.deferred << DeferredText{
				owner: host.states[index].owner.downgrade()
				text:  if field.initial_text != none {
					field.initial_text.clone()
				} else {
					''
				}
			}
		}
	}
	label := if field.aria_label_value != none {
		?string(field.aria_label_value.clone())
	} else if field.placeholder != none {
		?string(field.placeholder.clone())
	} else {
		none
	}

	empty := text.trim_space().len == 0
	a11y := text_field_a11y_state(&key, mut host)
	editor := &host.states[index].owner
	view := RenderedField{
		editor:           editor.clone()
		id:               key
		label:            label
		description:      if field.aria_description_value != none {
			?string(field.aria_description_value.clone())
		} else {
			none
		}
		placeholder:      if field.placeholder != none {
			?string(field.placeholder.clone())
		} else {
			none
		}
		a11y:             a11y
		focused:          focused
		confirm_visible:  field.show_confirm && !empty && focused
		clear_visible:    field.show_clear && !empty && focused
		tab_index:        field.tab_index_value
		use_buffer_font:  host.states[index].buffer_font
		font_size_rems:   if host.states[index].buffer_font { ?f32(0.75) } else { none }
		color:            if host.states[index].color != none {
			?string(host.states[index].color.clone())
		} else {
			none
		}
		action_slot:      if field.action_slot_value != none {
			?string(field.action_slot_value.clone())
		} else {
			none
		}
		confirm_action:   FieldAction{
			editor:           editor.downgrade()
			handler:          if field.confirm != none {
				?arc.Arc[ConfirmHandler](field.confirm.clone())
			} else {
				none
			}
			kind:             .confirm
			clear_on_confirm: field.clear_after_confirm
		}
		clear_action:     FieldAction{ editor: editor.downgrade(), kind: .clear }
		set_value_action: FieldAction{
			editor:  editor.downgrade()
			handler: if field.confirm != none {
				?arc.Arc[ConfirmHandler](field.confirm.clone())
			} else {
				none
			}
			kind:    .set_value
		}
	}
	drop_owned(field)
	return view
}

pub fn (field SettingsInputField) with_initial_text(value string) SettingsInputField {
	mut next := field
	next.initial_text = value
	return next
}

pub fn (field SettingsInputField) with_placeholder(value string) SettingsInputField {
	mut next := field
	next.placeholder = value
	return next
}

pub fn (field SettingsInputField) action_slot(value string) SettingsInputField {
	mut next := field
	next.action_slot_value = value
	return next
}

pub fn (field SettingsInputField) tab_index(value i64) SettingsInputField {
	mut next := field
	next.tab_index_value = value
	return next
}

pub fn (field SettingsInputField) color(value string) SettingsInputField {
	mut next := field
	next.color_value = value
	return next
}

pub fn (field SettingsInputField) aria_label(value string) SettingsInputField {
	mut next := field
	next.aria_label_value = value
	return next
}

pub fn (field SettingsInputField) aria_description(value string) SettingsInputField {
	mut next := field
	next.aria_description_value = value
	return next
}

pub fn (field SettingsInputField) display_confirm_button() SettingsInputField {
	mut next := field
	next.show_confirm = true
	return next
}

pub fn (field SettingsInputField) display_clear_button() SettingsInputField {
	mut next := field
	next.show_clear = true
	return next
}

pub fn (field SettingsInputField) clear_on_confirm() SettingsInputField {
	mut next := field
	next.clear_after_confirm = true
	return next
}

pub fn (field SettingsInputField) confirm_on_focus_out() SettingsInputField {
	mut next := field
	next.confirm_on_blur = true
	return next
}

pub fn (field SettingsInputField) with_buffer_font() SettingsInputField {
	mut next := field
	next.use_buffer_font = true
	return next
}
