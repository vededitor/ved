// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/encoding_selector/src/encoding_selector.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module encodingselector

import sync.arc

pub struct BufferHandle implements Copy { pub: id u64 }
pub struct SelectorLife implements Copy { pub: id u64 }
pub struct Candidate implements IClone { pub: id int text string }
pub struct StringMatch implements IClone { pub: candidate_id int text string positions []int score f64 }
pub struct Ui2ListItem {
pub:
	id int
	inset bool = true
	spacing string = 'sparse'
	selected bool
	label string
	highlight_positions []int
}
pub struct Ui2SelectorView {
pub:
	key_context string = 'EncodingSelector'
	picker_id u64
}

pub interface WorkspaceHost {
	// None covers missing active item, a non-editor item, or no active buffer.
	active_buffer() ?arc.Arc[BufferHandle]
	buffer_is_dirty(buffer &BufferHandle) bool
	project_is_shared() bool
	project_is_via_remote_server() bool
mut:
	show_toast(message string)
	toggle_modal(buffer arc.Arc[BufferHandle])
}
pub type ToggleAction = fn (mut WorkspaceHost) bool
pub type WorkspaceObserver = fn (mut RegistrationHost)
pub interface RegistrationHost {
mut:
	observe_new_workspace(callback WorkspaceObserver)
	register_toggle_action(action ToggleAction)
}
pub interface PickerHost {
	current_encoding(buffer &BufferHandle) string
mut:
	reload_with_encoding(buffer &BufferHandle, encoding &string)
	emit_dismiss(selector_id u64)
	notify()
}
pub interface FuzzyHost {
	match_strings(candidates &[]Candidate, query &string, smart_case bool, penalize_length bool, limit int) []StringMatch
}
pub struct MissingFuzzyHost {}
pub fn (_ &MissingFuzzyHost) match_strings(_ &[]Candidate, _ &string, _ bool, _ bool, _ int) []StringMatch {
	panic('fuzzy.match_strings adapter is not connected')
}
pub interface Ui2Renderer {
mut:
	render_selector(view Ui2SelectorView) !
	render_item(item Ui2ListItem) !
}
pub struct MissingUi2Renderer {}
pub fn (mut _ MissingUi2Renderer) render_selector(_ Ui2SelectorView) ! { return error('UI2 selector renderer is not connected') }
pub fn (mut _ MissingUi2Renderer) render_item(_ Ui2ListItem) ! { return error('UI2 highlighted list renderer is not connected') }

// Toggle the encoding selector modal for newly created workspaces.
pub fn init(mut host RegistrationHost) { host.observe_new_workspace(register) }
pub fn register(mut host RegistrationHost) { host.register_toggle_action(toggle) }
pub fn toggle(mut host WorkspaceHost) bool {
	buffer := host.active_buffer() or { return false }
	if host.buffer_is_dirty(buffer.get()) {
		host.show_toast('Save file to change encoding')
		return true
	}
	if host.project_is_shared() {
		host.show_toast('Cannot change encoding during collaboration')
		return true
	}
	if host.project_is_via_remote_server() {
		host.show_toast('Cannot change encoding of remote server file')
		return true
	}
	host.toggle_modal(buffer)
	return true
}

pub struct EncodingSelector {
	life arc.Arc[SelectorLife]
	picker_id u64
	focus_id u64
pub mut:
	delegate EncodingSelectorDelegate
}
pub struct EncodingSelectorDelegate {
	encoding_selector arc.Weak[SelectorLife]
	buffer arc.Arc[BufferHandle]
	encodings []string
	match_candidates arc.Arc[[]Candidate]
mut:
	matches []StringMatch
	selected int
}
pub fn new(buffer arc.Arc[BufferHandle], selector_id u64, picker_id u64, focus_id u64) EncodingSelector {
	life := arc.new(SelectorLife{id: selector_id})
	delegate := new_delegate(life.downgrade(), buffer)
	return EncodingSelector{life: life, picker_id: picker_id, focus_id: focus_id, delegate: delegate}
}
pub fn (selector &EncodingSelector) render() Ui2SelectorView { return Ui2SelectorView{picker_id: selector.picker_id} }
pub fn (selector &EncodingSelector) focus_handle() u64 { return selector.focus_id }
pub fn new_delegate(selector arc.Weak[SelectorLife], buffer arc.Arc[BufferHandle]) EncodingSelectorDelegate {
	encodings := available_encodings()
	mut candidates := []Candidate{cap: encodings.len}
	for ix, encoding in encodings { candidates << Candidate{id: ix, text: encoding.clone()} }
	return EncodingSelectorDelegate{encoding_selector: selector, buffer: buffer, encodings: encodings, match_candidates: arc.new(candidates)}
}

pub fn available_encodings() []string {
	mut encodings := [
		// Unicode
		'UTF-8', 'UTF-16LE', 'UTF-16BE',
		// Japanese
		'Shift_JIS', 'EUC-JP', 'ISO-2022-JP',
		// Chinese
		'GBK', 'gb18030', 'Big5',
		// Korean
		'EUC-KR',
		// Windows / single-byte series: Western, Central European, Cyrillic,
		// Greek, Turkish, Hebrew, Arabic, Baltic, Vietnamese and Thai.
		'windows-1252', 'windows-1250', 'windows-1251', 'windows-1253',
		'windows-1254', 'windows-1255', 'windows-1256', 'windows-1257',
		'windows-1258', 'windows-874',
		// Other ISO-8859 series, including logical Hebrew (ISO-8859-8-I).
		'ISO-8859-2', 'ISO-8859-3', 'ISO-8859-4', 'ISO-8859-5', 'ISO-8859-6',
		'ISO-8859-7', 'ISO-8859-8', 'ISO-8859-8-I', 'ISO-8859-10', 'ISO-8859-13',
		'ISO-8859-14', 'ISO-8859-15', 'ISO-8859-16',
		// Cyrillic and legacy miscellany.
		'KOI8-R', 'KOI8-U', 'IBM866', 'macintosh', 'x-mac-cyrillic',
		// REPLACEMENT is internal error recovery, unsuitable for selection.
		// X_USER_DEFINED emulates legacy binary web data, not general text.
	]
	encodings.sort()
	return encodings
}

pub fn name() string { return 'encoding selector' }
pub fn (delegate &EncodingSelectorDelegate) placeholder_text() string { return 'Reopen with encoding...'.to_owned() }
pub fn (delegate &EncodingSelectorDelegate) match_count() int { return delegate.matches.len }
pub fn (delegate &EncodingSelectorDelegate) selected_index() int { return delegate.selected }
pub fn (mut delegate EncodingSelectorDelegate) set_selected_index(ix int) { delegate.selected = ix }

// A task owns its query and shares immutable candidate storage, as the Rust
// async move closure does. UI2's executor may run it off-thread, then pass its
// owned results to apply_matches on the picker thread.
pub struct MatchTask {
	query string
	candidates arc.Arc[[]Candidate]
}
pub fn (delegate &EncodingSelectorDelegate) update_matches(query string) MatchTask {
	return MatchTask{query: query, candidates: delegate.match_candidates.clone()}
}
pub fn (task MatchTask) run(host &FuzzyHost) []StringMatch {
	candidates := task.candidates.get()
	if task.query.len == 0 {
		mut result := []StringMatch{cap: candidates.len}
		for ix, candidate in *candidates { result << StringMatch{candidate_id: ix, text: candidate.text.clone()} }
		return result
	}
	return host.match_strings(candidates, &task.query, false, true, 100)
}
pub fn (mut delegate EncodingSelectorDelegate) apply_matches(matches []StringMatch, mut host PickerHost) {
	delegate.matches = matches
	maximum := if delegate.matches.len == 0 { 0 } else { delegate.matches.len - 1 }
	if delegate.selected > maximum { delegate.selected = maximum }
	host.notify()
}

pub fn (delegate &EncodingSelectorDelegate) render_data_for_match(mat &StringMatch, host &PickerHost) string {
	encoding := delegate.encodings[mat.candidate_id]
	current := host.current_encoding(delegate.buffer.get())
	if encoding == current { return '${encoding} (current)' }
	return encoding.clone()
}
pub fn (mut delegate EncodingSelectorDelegate) confirm(mut host PickerHost) {
	if delegate.selected >= 0 && delegate.selected < delegate.matches.len {
		mat := &delegate.matches[delegate.selected]
		encoding := delegate.encodings[mat.candidate_id]
		host.reload_with_encoding(delegate.buffer.get(), &encoding)
	}
	delegate.dismissed(mut host)
}
pub fn (delegate &EncodingSelectorDelegate) dismissed(mut host PickerHost) {
	if selector := delegate.encoding_selector.upgrade() { host.emit_dismiss(selector.get().id) }
}
pub fn (delegate &EncodingSelectorDelegate) render_match(ix int, selected bool, host &PickerHost) ?Ui2ListItem {
	if ix < 0 || ix >= delegate.matches.len { return none }
	mat := &delegate.matches[ix]
	label := delegate.render_data_for_match(mat, host)
	return Ui2ListItem{id: ix, selected: selected, label: label, highlight_positions: mat.positions.clone()}
}
