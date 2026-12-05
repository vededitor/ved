// SPDX-License-Identifier: Apache-2.0
// Modified translation of crates/gpui_ios/src/ios/text_input.rs.
module iostextinput

import sync.arc

pub struct TextInputView {
	native arc.Arc[NativeObject]
mut:
	window        ?arc.Weak[NativeObject]
	input_field   ?u64
	session       arc.Arc[SessionToken]
	configuration Configuration
	delegate      ?arc.Weak[NativeObject]
	marked_style  ?arc.Arc[NativeObject]
pub mut:
	keyboard_desired      bool
	keyboard_eligible     bool
	reconciling_responder bool
	update_pending        bool
	configuration_changed bool
	selection_changed     bool
	content_changed       bool
	native_edit           bool
}

pub fn new_view(frame Rect, mut host Host) TextInputView {
	host.assert_main_thread()
	return TextInputView{ native: host.create_view(frame), session: arc.new(SessionToken{}) }
}

pub fn (mut view TextInputView) set_window(window arc.Weak[NativeObject]) { view.window = window }

pub fn (view &TextInputView) validated_offset(position &TextPosition) ?u64 {
	if !position.is_gpui || !arc.ptr_eq(&position.session, &view.session) { return none }
	return position.offset
}

pub fn (view &TextInputView) validated_range(range &TextRange) ?Range {
	if !range.is_gpui || !arc.ptr_eq(&range.session, &view.session) { return none }
	return range.range
}

pub fn (view &TextInputView) new_position(offset u64) TextPosition {
	return new_text_position(offset, view.session.clone())
}

pub fn (view &TextInputView) new_range(range Range) TextRange {
	return new_text_range(range, view.session.clone())
}

pub fn (mut view TextInputView) invalidate_session() {
	// Retaining the token in native objects prevents identity reuse, even
	// after returning to a field or destroying and recreating a responder.
	view.session = arc.new(SessionToken{})
}

pub fn (view &TextInputView) with_handler(mut host Host) ?HandlerLease {
	host.assert_main_thread()
	weak := view.window or { return none }
	mut window := weak.upgrade() or { return none }
	id := host.handler_for_window(window.get().id) or {
		window.drop()
		return none
	}
	return HandlerLease{ window: window, id: id }
}

pub fn (mut view TextInputView) edit(action EditAction, mut host Host) {
	previous := view.native_edit
	view.native_edit = true
	defer { view.native_edit = previous }
	mut lease := view.with_handler(mut host) or { return }
	defer { lease.drop() }
	id := lease.id
	selected := host.selected_text_range(id)
	marked := host.marked_text_range(id)
	mut selection_allowed := false
	if range := selected { selection_allowed = allowed_range(id, range, mut host) }
	mut marked_allowed := true
	if range := marked { marked_allowed = allowed_range(id, range, mut host) }
	if !host.accepts_focused_text_input(id) || !selection_allowed || !marked_allowed { return }
	match action.kind {
		.insert { host.replace_text(id, none, &action.text) }
		.delete_backward { delete_previous_character(id, mut host) }
		.replace {
			if range := action.range {
				if allowed_range(id, Range{ start: range.start, end: range.end }, mut host) {
					host.replace_text(id, range, &action.text)
				}
			}
		}
		.select {
			if range := action.range {
				if allowed_range(id, Range{ start: range.start, end: range.end }, mut host) {
					host.set_selected_text_range(id, range)
				}
			}
		}
		.mark { host.replace_and_mark_text(id, &action.text, action.selection) }
		.unmark { host.unmark_text(id) }
	}
}

fn delete_previous_character(id u64, mut host Host) {
	selection := host.selected_text_range(id) or { return }
	mut range := selection
	if range.is_empty() {
		mut start := u64(0)
		if editable := host.editable_range(id) { start = editable.start }
		if range.start <= start { return }
		text := read_text(id, Range{ start: start, end: range.start }, mut host) or { return }
		length := utf16_length(&text)
		character := composed_character_range(&text, if length > 0 { length - 1 } else { 0 }, mut host) or { return }
		range = Range{ start: start + character.start, end: range.end }
	}
	if allowed_range(id, range, mut host) {
		empty := ''
		host.replace_text(id, range, &empty)
	}
}

pub fn (view &TextInputView) document_range(mut host Host) ?Range {
	mut lease := view.with_handler(mut host) or { return none }
	defer { lease.drop() }
	return handler_document_range(lease.id, mut host)
}

pub fn (view &TextInputView) bounds(range Range, mut host Host) ?Rect {
	mut lease := view.with_handler(mut host) or { return none }
	defer { lease.drop() }
	if !allowed_range(lease.id, range, mut host) { return none }
	bounds := host.bounds_for_range(lease.id, range) or { return none }
	return native_rect(bounds)
}

pub fn (view &TextInputView) character_range(offset u64, mut host Host) ?TextRange {
	document := view.document_text(mut host) or { return none }
	if offset < document.range.start { return none }
	character := composed_character_range(&document.text, offset - document.range.start, mut host) or { return none }
	return view.new_range(Range{ start: document.range.start + character.start, end: document.range.start + character.end })
}

pub fn (view &TextInputView) document_text(mut host Host) ?DocumentText {
	mut lease := view.with_handler(mut host) or { return none }
	defer { lease.drop() }
	range := handler_document_range(lease.id, mut host) or { return none }
	text := read_text(lease.id, range, mut host) or { return none }
	return DocumentText{ range: range, text: text }
}

pub fn (mut view TextInputView) set_keyboard_visible(visible bool, mut host Host) {
	view.keyboard_desired = visible
	view.refresh_keyboard(mut host)
}

pub fn (mut view TextInputView) set_input_field(field ?u64, mut host Host) {
	// Taking the handler during draw must not clear this identity: the
	// replacement adapter can still represent the same focused document.
	changed := view.input_field != field
	view.input_field = field
	if changed {
		view.invalidate_session()
		if field != none {
			view.content_changed = true
			view.selection_changed = true
			view.set_keyboard_visible(true, mut host)
		}
	}
}

pub fn (mut view TextInputView) refresh_keyboard(mut host Host) {
	already_pending := view.update_pending
	view.update_pending = true
	if already_pending { return }
	// Draw temporarily takes the handler and owns the GPUI Window borrow.
	// A single deferred reconciliation observes its final state, never a
	// stale queued request to become first responder after focus was lost.
	host.defer_reconcile(view.native.clone())
}

pub fn (mut view TextInputView) set_configuration(configuration Configuration, mut host Host) {
	if view.configuration == configuration { return }
	view.configuration = configuration
	view.configuration_changed = true
	view.refresh_keyboard(mut host)
}

pub fn (mut view TextInputView) state_changed(change StateChange, mut host Host) {
	match change {
		.focus_gained {
			view.content_changed = true
			view.selection_changed = true
			view.set_keyboard_visible(true, mut host)
		}
		.focus_lost {
			view.invalidate_session()
			view.input_field = none
			view.set_keyboard_visible(false, mut host)
		}
		.selection_changed, .content_changed {
			if view.native_edit { return }
			view.selection_changed = true
			if change == .content_changed { view.content_changed = true }
			view.refresh_keyboard(mut host)
		}
	}
}

pub fn (view &TextInputView) can_become_first_responder() bool {
	return view.keyboard_desired && view.keyboard_eligible
}

pub fn (mut view TextInputView) resign_first_responder(mut host Host) bool {
	id := view.native.get().id
	was_first := host.is_first_responder(id)
	resigned := host.resign_first_responder(id)
	if resigned && was_first && !view.reconciling_responder {
		// UIKit can end native editing or transfer it to another view
		// without changing GPUI focus. A repaint must not reclaim it.
		view.keyboard_desired = false
		view.keyboard_eligible = false
	}
	return resigned
}

pub fn (mut view TextInputView) reconcile_text_input(mut host Host) {
	host.assert_main_thread()
	view.update_pending = false
	mut eligible := false
	if view.keyboard_desired {
		if mut lease := view.with_handler(mut host) {
			defer { lease.drop() }
			if host.accepts_focused_text_input(lease.id) {
				if document := handler_document_range(lease.id, mut host) {
					if selected := host.selected_text_range(lease.id) {
						eligible = contains_range(document, selected)
					}
				}
			}
		}
	}
	view.keyboard_eligible = eligible
	id := view.native.get().id
	if view.can_become_first_responder() {
		if !host.is_first_responder(id) { host.become_first_responder(id) }
	} else if host.is_first_responder(id) {
		previous := view.reconciling_responder
		view.reconciling_responder = true
		view.resign_first_responder(mut host)
		view.reconciling_responder = previous
	}
	config_changed := view.configuration_changed
	view.configuration_changed = false
	if config_changed && host.is_first_responder(id) { host.reload_input_views(id) }
	content_changed := view.content_changed
	view.content_changed = false
	selection_changed := view.selection_changed
	view.selection_changed = false
	if content_changed || selection_changed {
		if mut delegate := view.input_delegate() {
			defer { delegate.drop() }
			// GPUI only reports post-edit invalidation. Defer until its
			// Window borrow is released before UIKit queries the handler.
			if content_changed { host.text_will_change(delegate.get().id, id) }
			host.selection_will_change(delegate.get().id, id)
			host.selection_did_change(delegate.get().id, id)
			if content_changed { host.text_did_change(delegate.get().id, id) }
		}
	}
}

pub fn (view &TextInputView) has_text(mut host Host) bool {
	if range := view.document_range(mut host) { return !range.is_empty() }
	return false
}

pub fn (mut view TextInputView) insert_text(text &string, mut host Host) {
	view.edit(EditAction{ kind: .insert, text: text.clone() }, mut host)
}

pub fn (mut view TextInputView) delete_backward(mut host Host) {
	view.edit(EditAction{ kind: .delete_backward }, mut host)
}

pub fn (_ &TextInputView) keyboard_type() string { return 'Default' }

pub fn (view &TextInputView) autocorrection_type() bool { return view.configuration.autocorrect }

pub fn (view &TextInputView) autocapitalization_type() Capitalization {
	return match view.configuration.autocapitalize {
		.none { .none }
		.words { .words }
		.sentences { .sentences }
		.characters { .all_characters }
	}
}

pub fn (view &TextInputView) spell_checking_type() bool { return view.configuration.suggestions }

pub fn (view &TextInputView) inline_prediction_type() bool { return view.configuration.suggestions }

pub fn (view &TextInputView) return_key_type() ReturnKey {
	return match view.configuration.input_action {
		.unspecified, .enter, .previous { .default_key }
		.done { .done }
		.go { .go }
		.next { .next }
		.search { .search }
		.send { .send }
	}
}
