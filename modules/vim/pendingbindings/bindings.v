// SPDX-License-Identifier: GPL-3.0-or-later
module pendingbindings

import sync.arc
import math

pub struct Modifiers implements Copy {
pub:
	control  bool
	alt      bool
	shift    bool
	platform bool
	function bool
}

pub struct DisplayKey implements IClone {
pub:
	modifiers Modifiers
	key       string
}

pub struct Keystroke implements IClone {
pub:
	modifiers Modifiers
	key       string
	key_char  ?string
	display   ?DisplayKey
}

pub struct PendingBinding implements IClone {
pub:
	remaining_keystrokes []Keystroke
	action_name          string
}

pub struct PendingBindingRow implements IClone {
pub:
	keystrokes  arc.Arc[[]Keystroke]
	action_name arc.Arc[string]
	is_group    bool
}

pub fn binding_row(binding PendingBinding) PendingBindingRow {
	return PendingBindingRow{arc.new(binding.remaining_keystrokes), arc.new(binding.action_name), false}
}

fn same_first(a &[]Keystroke, b &[]Keystroke) bool {
	if a.len == 0 || b.len == 0 { return a.len == b.len }
	return a[0] == b[0]
}

struct BindingBatch implements Drop {
mut:
	values []PendingBinding
}

fn (mut batch BindingBatch) drop() {
	unsafe { batch.values.free() }
}

struct RowBatch implements Drop {
mut:
	values []PendingBindingRow
}

fn (mut batch RowBatch) drop() {
	unsafe { batch.values.free() }
}

pub fn group_bindings(bindings []PendingBinding) []PendingBindingRow {
	mut batch := BindingBatch{ values: bindings }
	defer { batch.drop() }
	mut groups := [][]int{}
	for i in 0 .. batch.values.len {
		binding := unsafe { &batch.values[i] }
		mut found := -1
		for j in 0 .. groups.len {
			existing := unsafe { &batch.values[groups[j][0]] }
			if same_first(&existing.remaining_keystrokes, &binding.remaining_keystrokes) {
				found = j
				break
			}
		}
		if found < 0 {
			groups << [i]
			continue
		}
		mut duplicate := false
		for old in groups[found] {
			if batch.values[old].remaining_keystrokes == binding.remaining_keystrokes {
				duplicate = true
				break
			}
		}
		if !duplicate { groups[found] << i }
	}
	mut rows := []PendingBindingRow{}
	for group in groups {
		mut longer := 0
		for index in group { if batch.values[index].remaining_keystrokes.len > 1 { longer++ } }
		first := unsafe { &batch.values[group[0]] }
		if longer > 1 && first.remaining_keystrokes.len > 0 {
			for index in group {
				if batch.values[index].remaining_keystrokes.len <= 1 {
					rows << binding_row(batch.values[index].clone())
				}
			}
			rows << PendingBindingRow{arc.new([first.remaining_keystrokes[0].clone()]), arc.new('+${longer} keybinds'), true}
		} else {
			for index in group { rows << binding_row(batch.values[index].clone()) }
		}
	}
	return rows
}

struct SortRow {
	index int
	text  string
}

fn compare_rows(a &SortRow, b &SortRow, rows &[]PendingBindingRow) int {
	ar := unsafe { &rows[a.index] }
	br := unsafe { &rows[b.index] }
	if ar.is_group != br.is_group { return if ar.is_group { 1 } else { -1 } }
	alen := ar.keystrokes.get().len
	blen := br.keystrokes.get().len
	if alen != blen { return if alen < blen { -1 } else { 1 } }
	if a.text.len != b.text.len { return if a.text.len < b.text.len { -1 } else { 1 } }
	if a.text == b.text { return 0 }
	return if a.text < b.text { -1 } else { 1 }
}

pub fn prepare_pending_bindings(bindings []PendingBinding, mut runtime UiRuntime) ![]PendingBindingRow {
	mut batch := RowBatch{ values: group_bindings(bindings) }
	defer { batch.drop() }
	mut decorated := []SortRow{}
	mut order := []int{}
	for i in 0 .. batch.values.len {
		row := unsafe { &batch.values[i] }
		label := runtime.text_for_keys(row.keystrokes.get())!
		decorated << SortRow{i, label}
		order << i
	}
	// Stable insertion sorting preserves precedence for equal display labels.
	for i in 1 .. order.len {
		mut j := i
		for j > 0 && compare_rows(unsafe { &decorated[order[j]] }, unsafe { &decorated[order[j - 1]] }, &batch.values) < 0 {
			previous := order[j - 1]
			order[j - 1] = order[j]
			order[j] = previous
			j--
		}
	}
	mut result := []PendingBindingRow{}
	for index in order { result << batch.values[index].clone() }
	return result
}

pub const max_key_column_width = f32(12.5)
pub const min_key_column_width = f32(3)
pub const header_label = 'is waiting for more keys…'

pub enum Color {
	accent
	success
	default_color
	muted
	elevated_surface
}

pub struct KeyBinding {
pub:
	keystrokes arc.Arc[[]Keystroke]
	vim_mode   bool
	color      Color = .accent
}

pub struct Label {
pub:
	text        string
	small       bool = true
	single_line bool = true
	truncate    bool = true
	color       Color
}

pub struct KeyCell {
pub:
	binding         KeyBinding
	width           f32
	faded           bool
	background      Color    = .elevated_surface
	gradient_stops  [3]Color = [.elevated_surface, .elevated_surface, .elevated_surface]!
	relative        bool
	overflow_hidden bool
}

pub struct ScrollLease implements Drop {
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease ScrollLease) drop() { lease.release(lease.id) }

pub struct ScrollHandle implements IClone {
	native arc.Arc[ScrollLease]
}

pub fn scroll_handle(id u64, release fn (u64)) ScrollHandle {
	return ScrollHandle{arc.new(ScrollLease{id, release})}
}

pub fn (scroll &ScrollHandle) id() u64 { return scroll.native.get().id }

pub struct PendingBindings implements Drop {
	id                 string
	pending_keystrokes arc.Arc[[]Keystroke]
	bindings           arc.Arc[[]PendingBindingRow]
	scroll_handle      ScrollHandle
	max_width          f32
	max_content_height f32
}

pub fn (mut panel PendingBindings) drop() {
	unsafe { panel.id.free() }
	panel.pending_keystrokes.drop()
	panel.bindings.drop()
	panel.scroll_handle.native.drop()
}

pub fn new(id string, pending arc.Arc[[]Keystroke], bindings arc.Arc[[]PendingBindingRow], scroll ScrollHandle, max_width f32, max_content_height f32) PendingBindings {
	return PendingBindings{id, pending, bindings, scroll, max_width, max_content_height}
}

pub interface UiRuntime {
mut:
	text_for_keys(keys &[]Keystroke) !string
	is_vim_mode() bool
	rem_size() f32
	measure_keybinding(binding &KeyBinding) !f32
	measure_label(label &Label) !f32
}

pub fn keybinding(keys arc.Arc[[]Keystroke], mut runtime UiRuntime) KeyBinding {
	return KeyBinding{keys, runtime.is_vim_mode(), .accent}
}

pub fn keybinding_width(keys arc.Arc[[]Keystroke], mut runtime UiRuntime) !f32 {
	binding := keybinding(keys, mut runtime)
	return runtime.measure_keybinding(&binding)
}

pub fn label_width(text string, mut runtime UiRuntime) !f32 {
	label := Label{ text: text }
	return runtime.measure_label(&label)
}

pub fn key_cell(keys arc.Arc[[]Keystroke], key_width f32, column_width f32, mut runtime UiRuntime) KeyCell {
	binding := keybinding(keys, mut runtime)
	overflow := key_width > column_width
	return KeyCell{ binding: binding, width: if overflow { column_width } else { key_width }, faded: overflow, relative: overflow, overflow_hidden: overflow }
}

pub struct RowElement {
pub:
	key        KeyCell
	label      Label
	height_rem f32  = 1.5
	gap_rem    f32  = 0.25
	flex_none  bool = true
}

pub struct Panel {
pub:
	id                     string
	scroll_handle          ScrollHandle
	key_column_width       f32
	header_key             KeyCell
	header                 Label
	rows                   []RowElement
	divider                bool
	divider_faded          bool
	scrolling              bool
	vertical_scrollbar     bool
	max_content_height     f32
	horizontal_padding_rem f32  = 0.5
	vertical_padding_rem   f32  = 0.25
	columns_gap_rem        f32  = 0.5
	keys_align_end         bool = true
	labels_flex            bool = true
	min_label_width_zero   bool = true
}

pub fn (panel PendingBindings) render(mut runtime UiRuntime) !Panel {
	mut owner := panel
	defer { owner.drop() }
	rows := owner.bindings.get()
	rem_size := runtime.rem_size()
	pending_width := keybinding_width(owner.pending_keystrokes.clone(), mut runtime)!
	mut widths := []f32{}
	for i in 0 .. rows.len {
		widths << keybinding_width(unsafe { rows[i].keystrokes.clone() }, mut runtime)!
	}
	mut widest_label := f32(0)
	for i in 0 .. rows.len {
		w := label_width(unsafe { rows[i].action_name.get().clone() }, mut runtime)!
		widest_label = math.max(widest_label, w)
	}
	header_width := label_width(header_label, mut runtime)!
	widest_label = math.max(widest_label, header_width)
	chrome := rem_size * f32(1.5) + 2
	limit := math.min(math.max(owner.max_width - chrome - widest_label, min_key_column_width * rem_size), max_key_column_width * rem_size)
	mut column := pending_width
	for width in widths { column = math.max(column, width) }
	column = math.min(column, limit)
	mut rendered := []RowElement{}
	for i in 0 .. rows.len {
		cell := key_cell(unsafe { rows[i].keystrokes.clone() }, widths[i], column, mut runtime)
		label := Label{
			text:  unsafe { rows[i].action_name.get().clone() }
			color: if unsafe { rows[i].is_group } {
				.success
			} else {
				.default_color
			}
		}
		rendered << RowElement{ key: cell, label: label }
	}
	header_key := key_cell(owner.pending_keystrokes.clone(), pending_width, column, mut runtime)
	return Panel{ id: owner.id.clone(), scroll_handle: owner.scroll_handle.clone(), key_column_width: column, header_key: header_key, header: Label{ text: header_label, color: .muted }, rows: rendered, divider: rows.len > 0, divider_faded: rows.len > 0, scrolling: rows.len > 0, vertical_scrollbar: rows.len > 0, max_content_height: owner.max_content_height }
}

pub struct UnavailableRuntime {}

pub fn (mut _ UnavailableRuntime) text_for_keys(_ &[]Keystroke) !string {
	return error('GPUI key formatting adapter unavailable')
}

pub fn (mut _ UnavailableRuntime) is_vim_mode() bool { return false }

pub fn (mut _ UnavailableRuntime) rem_size() f32 { return 16 }

pub fn (mut _ UnavailableRuntime) measure_keybinding(_ &KeyBinding) !f32 {
	return error('GPUI key layout adapter unavailable')
}

pub fn (mut _ UnavailableRuntime) measure_label(_ &Label) !f32 {
	return error('GPUI label layout adapter unavailable')
}
