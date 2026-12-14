// Zed crates/vim/src/mode_indicator.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1119.
module vimmodeindicator

import ui
import sync.arc

pub enum Mode { normal insert replace visual visual_line visual_block helix_normal helix_select }
pub struct VimSnapshot {
pub:
	mode Mode
	temp_mode bool
	status_label ?string
	selected_register ?rune
	operator_statuses []string
}
pub struct Globals {
pub:
	recording_register ?rune
	pre_count ?u64
	post_count ?u64
}
pub struct ModeColor { pub: foreground u32; background u32; transparent_foreground bool; transparent_background bool }
pub struct Subscription implements Drop {
	token u64
	release fn (u64) = noop_release
}
fn noop_release(_ u64) {}
pub fn (mut subscription Subscription) drop() { subscription.release(subscription.token) }

// V UI/application host owns detached observations and dispatches the callbacks
// below; missing Vim entity and workspace services are explicit typed boundaries.
pub interface IndicatorHost {
	pending_input_text(window u64) ?string
	globals() Globals
	color(mode Mode) ModeColor
mut:
	observe_pending_input(window u64)
	observe_new_vim(window u64)
	subscribe_focused(vim_id u64)
	observe_vim(vim_id u64) Subscription
	notify()
}

// The ModeIndicator displays the current mode in the status bar.
pub struct ModeIndicator {
pub:
	window u64
mut:
	vim ?arc.Weak[VimSnapshot]
	pending_keys ?string
	vim_subscription ?Subscription
}
// Construct a new mode indicator in this window.
pub fn new(window u64, mut host IndicatorHost) ModeIndicator {
	host.observe_pending_input(window)
	host.observe_new_vim(window)
	return ModeIndicator{window: window}
}
pub fn (mut indicator ModeIndicator) on_pending_input(mut host IndicatorHost) {
	indicator.update_pending_keys(host)
	host.notify()
}
pub fn (mut indicator ModeIndicator) on_new_vim(window ?u64, vim_id u64, mut host IndicatorHost) {
	id := window or { return }
	if id != indicator.window { return }
	host.subscribe_focused(vim_id)
}
pub fn (mut indicator ModeIndicator) on_focused(vim_id u64, vim &arc.Arc[VimSnapshot], mut host IndicatorHost) {
	indicator.vim_subscription = host.observe_vim(vim_id)
	indicator.vim = vim.downgrade()
}
pub fn (mut indicator ModeIndicator) update_pending_keys(host &IndicatorHost) {
	indicator.pending_keys = host.pending_input_text(indicator.window)
}
pub fn (indicator &ModeIndicator) vim() ?arc.Arc[VimSnapshot] {
	if weak := indicator.vim { return weak.upgrade() }
	return none
}
pub fn current_operators_description(vim &VimSnapshot, globals &Globals) string {
	mut text := ''.to_owned()
	if reg := globals.recording_register { text += 'recording @${reg} ' }
	if count := globals.pre_count { text += count.str() }
	if reg := vim.selected_register { text += '"${reg}' }
	for status in vim.operator_statuses { text += status }
	if count := globals.post_count { text += count.str() }
	return text
}
fn mode_name(mode Mode) string {
	return match mode {
		.normal { 'NORMAL' }
		.insert { 'INSERT' }
		.replace { 'REPLACE' }
		.visual { 'VISUAL' }
		.visual_line { 'VISUAL LINE' }
		.visual_block { 'VISUAL BLOCK' }
		.helix_normal { 'NORMAL' }
		.helix_select { 'SELECT' }
	}
}
pub fn (indicator &ModeIndicator) render(frame ui.Rect, host &IndicatorHost) ui.Element {
	owner := indicator.vim() or { return ui.view('', ui.rect(frame.x, frame.y, 0, 0), ui.BoxStyle{}, []) }
	vim := owner.get()
	color := host.color(vim.mode)
	mut children := []ui.Element{}
	mut label := ''.to_owned()
	mut mode := ''.to_owned()
	if status := vim.status_label { label = status.clone() }
	else {
		name := mode_name(vim.mode)
		mode = if vim.temp_mode { '(insert) ${name}' } else { name.clone() }
		if pending := indicator.pending_keys { label = pending.clone() }
		else {
			globals := host.globals()
			label = current_operators_description(vim, &globals)
		}
		if color.transparent_background { mode = '-- ${mode} --' }
	}
	mut x := f32(0)
	if label.len > 0 {
		width := f32(label.len * 7)
		children << ui.label('', label, ui.rect(x, 0, width, frame.height), ui.TextStyle{size: 12})
		x += width + 4
	}
	if mode.len > 0 {
		padding := if color.transparent_background { f32(0) } else { f32(8) }
		width := f32(mode.len * 7) + padding * 2
		// Match with other icons at the bottom that use default buttons.
		foreground := if !color.transparent_background && !color.transparent_foreground { color.foreground } else { u32(0xffffff) }
		children << ui.view('', ui.rect(x, 0, width, frame.height), ui.BoxStyle{bg: color.background, radius: 4}, [
			ui.label('', mode, ui.rect(padding, 0, width - padding * 2, frame.height), ui.TextStyle{size: 12, color: foreground})
		])
	}
	return ui.view('vim-mode-indicator', frame, ui.BoxStyle{}, children)
}
pub fn (mut indicator ModeIndicator) set_active_pane_item() {}
pub fn (_ &ModeIndicator) hide_setting() ?string {
	// The Vim mode indicator is only visible while Vim mode is on.
	return none
}
