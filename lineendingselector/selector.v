// Zed crates/line_ending_selector/src/line_ending_selector.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module lineendingselector

import ui

pub enum LineEnding { unix windows }
pub fn (e LineEnding) label() string {
	return match e { .unix { 'LF' } .windows { 'CRLF' } }
}

// Toggles the line ending selector modal.
pub struct Toggle {}
pub struct EditorTarget {
pub:
	workspace u64
	buffer u64
	project u64
}

// Missing sibling services: IDs are weak editor/modal references, while the
// host retains the real buffer and project for the deferred save.
pub interface SelectorHost {
mut:
	observe_new_editors()
	register_toggle(editor u64)
	editor_target(editor u64) ?EditorTarget
	line_ending(buffer u64) LineEnding
	toggle_modal(workspace u64, selector LineEndingSelector)
	set_line_ending(buffer u64, ending LineEnding)
	defer_save_buffer(project u64, buffer u64)
	dismiss_modal(modal u64)
}

pub fn init(mut host SelectorHost) { host.observe_new_editors() }
pub fn register(editor u64, mut host SelectorHost) { host.register_toggle(editor) }
pub fn toggle(editor u64, modal u64, mut host SelectorHost) {
	target := host.editor_target(editor) or { return }
	ending := host.line_ending(target.buffer)
	host.toggle_modal(target.workspace, new_selector(modal, target.buffer, target.project, ending))
}

pub struct LineEndingSelector {
pub mut:
	delegate LineEndingSelectorDelegate
}
pub fn new_selector(modal u64, buffer u64, project u64, ending LineEnding) LineEndingSelector {
	return LineEndingSelector{delegate: new_delegate(modal, buffer, project, ending)}
}

pub struct LineEndingSelectorDelegate {
pub:
	modal u64
	buffer u64
	project u64
	line_ending LineEnding
mut:
	matches []LineEnding
	selected int
}

pub fn new_delegate(modal u64, buffer u64, project u64, ending LineEnding) LineEndingSelectorDelegate {
	return LineEndingSelectorDelegate{modal: modal, buffer: buffer, project: project, line_ending: ending, matches: [.unix, .windows]}
}

pub fn name() string { return 'line ending selector' }
pub fn placeholder_text() string { return 'Select a line ending…' }
pub fn (d &LineEndingSelectorDelegate) match_count() int { return d.matches.len }
pub fn (d &LineEndingSelectorDelegate) selected_index() int { return d.selected }
pub fn (mut d LineEndingSelectorDelegate) set_selected_index(ix int) { d.selected = ix }
pub fn (mut d LineEndingSelectorDelegate) update_matches(_ string) {}
pub fn (d &LineEndingSelectorDelegate) dismissed(mut host SelectorHost) { host.dismiss_modal(d.modal) }
pub fn (mut d LineEndingSelectorDelegate) confirm(mut host SelectorHost) {
	if d.selected >= 0 && d.selected < d.matches.len {
		host.set_line_ending(d.buffer, d.matches[d.selected])
		host.defer_save_buffer(d.project, d.buffer)
	}
	d.dismissed(mut host)
}

pub fn (d &LineEndingSelectorDelegate) render_match(ix int, selected bool, frame ui.Rect) ?ui.Element {
	if ix < 0 || ix >= d.matches.len { return none }
	ending := d.matches[ix]
	mut children := []ui.Element{}
	children << ui.label('', ending.label(), ui.rect(8, 0, frame.width - 32, frame.height), ui.TextStyle{})
	if d.line_ending == ending {
		children << ui.label('', '✓', ui.rect(frame.width - 24, 0, 24, frame.height), ui.TextStyle{color: 0x999999})
	}
	return ui.view('line-ending-${ix}', frame, ui.BoxStyle{bg: 0x383838, transparent: !selected}, children)
}
pub fn (s &LineEndingSelector) render(frame ui.Rect) ui.Element {
	mut children := []ui.Element{}
	for i in 0 .. s.delegate.match_count() {
		if row := s.delegate.render_match(i, i == s.delegate.selected_index(), ui.rect(0, f64(i) * 28, frame.width, 28)) {
			children << row
		}
	}
	return ui.view('line-ending-selector', frame, ui.BoxStyle{transparent: true}, children)
}

// V UI host supplies focus and event dispatch for the modal.
pub fn (s &LineEndingSelector) focus_handle() u64 { return s.delegate.modal }
