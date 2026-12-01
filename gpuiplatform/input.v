// SPDX-License-Identifier: Apache-2.0
module gpuiplatform

import sync.arc
import math

// Typed placeholders for the sibling App/Window update boundary. Native hosts
// keep one InputContextOwner and set its current focus/chord state before input.
// AsyncWindowContext retains only a weak capture, just like the source context.
pub struct InputWindow {
pub:
	id u64
pub mut:
	focus              ?u64
	pending_keystrokes bool
}

pub struct InputApp {
pub:
	id u64
}

struct InputContextData {
mut:
	available bool = true
	window    InputWindow
	app       InputApp
}

struct InputContextCore {
mut:
	state shared InputContextData
}

pub struct InputContextOwner implements Drop {
	core arc.Arc[InputContextCore]
}

pub struct AsyncWindowContext implements Drop {
	core arc.Weak[InputContextCore]
}

pub fn new_input_context(window InputWindow, app InputApp) InputContextOwner {
	return InputContextOwner{ core: arc.new(InputContextCore{ state: &InputContextData{ window: window, app: app } }) }
}

pub fn async_input_context(owner &InputContextOwner) AsyncWindowContext {
	return AsyncWindowContext{ core: owner.core.downgrade() }
}

pub fn set_input_context_state(owner &InputContextOwner, available bool, focus ?u64, pending bool) {
	core := owner.core.get()
	lock core.state {
		core.state.available = available
		core.state.window.focus = focus
		core.state.window.pending_keystrokes = pending
	}
}

@[markused]
pub fn (mut owner InputContextOwner) drop() { owner.core.drop() }

@[markused]
pub fn (mut context AsyncWindowContext) drop() { context.core.drop() }

// A user-module owner makes each successful weak upgrade visibly releasable.
// The pinned compiler does not emit scope cleanup for a bare Arc unwrapped from
// a stdlib Option; a one-element owning slot preserves the source update lifetime.
struct InputContextAccess implements Drop {
	core arc.Arc[InputContextCore]
}

@[markused]
fn (mut access InputContextAccess) drop() { access.core.drop() }

// A weak-derived returned slot is not reliably inferred as a new owner by the
// pinned compiler. Release it explicitly on every update exit, including errors.
fn release_input_context(mut values []InputContextAccess) {
	for mut value in values { value.drop() }
	values.clear()
}

fn upgrade_input_context(context &AsyncWindowContext) []InputContextAccess {
	if core := context.core.upgrade() { return [InputContextAccess{ core: core }] }
	return []InputContextAccess{}
}

pub struct PlatformInputHandler implements Owned {
mut:
	cx      AsyncWindowContext
	handler InputHandler
	focus   ?u64
}

pub fn new_platform_input_handler(cx AsyncWindowContext, handler InputHandler) PlatformInputHandler {
	return PlatformInputHandler{ cx: cx, handler: handler }
}

pub fn platform_input_with_focus(value PlatformInputHandler, focus u64) PlatformInputHandler {
	mut result := value
	result.focus = focus
	return result
}

pub fn (value &PlatformInputHandler) focus_id() ?u64 { return value.focus }

pub interface InputHandler {
mut:
	selected_text_range(ignore_disabled_input bool, mut window InputWindow, mut app InputApp) ?Utf16Selection
	marked_text_range(mut window InputWindow, mut app InputApp) ?Range
	text_for_range(range Range, mut adjusted OptionalRange, mut window InputWindow, mut app InputApp) ?string
	replace_text_in_range(range ?Range, text &string, mut window InputWindow, mut app InputApp)
	replace_and_mark_text_in_range(range ?Range, text &string, new_selection ?Range, mut window InputWindow, mut app InputApp)
	unmark_text(mut window InputWindow, mut app InputApp)
	paste(item ClipboardItem, mut window InputWindow, mut app InputApp)
	bounds_for_range(range Range, mut window InputWindow, mut app InputApp) ?Bounds
	selection_bounds_for_range(range Range, mut window InputWindow, mut app InputApp) []Bounds
	character_index_for_point(point Point, mut window InputWindow, mut app InputApp) ?int
	set_selected_text_range(range Range, mut window InputWindow, mut app InputApp)
	element_bounds(mut window InputWindow, mut app InputApp) ?Bounds
	text_length_utf16(mut window InputWindow, mut app InputApp) ?int
	apple_press_and_hold_enabled() bool
	accepts_text_input(mut window InputWindow, mut app InputApp) bool
	text_input_editable_range(mut window InputWindow, mut app InputApp) ?Range
	prefers_ime_for_printable_keys(mut window InputWindow, mut app InputApp) bool
	text_input_configuration(mut window InputWindow, mut app InputApp) TextInputConfiguration
}

pub struct OptionalRange {
pub mut:
	value ?Range
}

pub fn default_input_paste(mut handler InputHandler, item ClipboardItem, mut window InputWindow, mut app InputApp) {
	if text := clipboard_text(&item) {
		handler.replace_text_in_range(none, &text, mut window, mut app)
	}
}

pub struct InputHandlerDefaults {}

pub fn (mut d InputHandlerDefaults) selection_bounds_for_range(range Range, mut window InputWindow, mut app InputApp) []Bounds {
	return []Bounds{}
}

pub fn (mut d InputHandlerDefaults) set_selected_text_range(range Range, mut window InputWindow, mut app InputApp) {}

pub fn (mut d InputHandlerDefaults) element_bounds(mut window InputWindow, mut app InputApp) ?Bounds {
	return none
}

pub fn (mut d InputHandlerDefaults) text_length_utf16(mut window InputWindow, mut app InputApp) ?int {
	return none
}

pub fn (mut d InputHandlerDefaults) apple_press_and_hold_enabled() bool { return true }

pub fn (mut d InputHandlerDefaults) accepts_text_input(mut window InputWindow, mut app InputApp) bool {
	return true
}

pub fn (mut d InputHandlerDefaults) text_input_editable_range(mut window InputWindow, mut app InputApp) ?Range {
	return none
}

pub fn (mut d InputHandlerDefaults) prefers_ime_for_printable_keys(mut window InputWindow, mut app InputApp) bool {
	return false
}

pub fn (mut d InputHandlerDefaults) text_input_configuration(mut window InputWindow, mut app InputApp) TextInputConfiguration {
	return TextInputConfiguration{}
}

pub fn (mut value PlatformInputHandler) selected_text_range(ignore_disabled bool) ?Utf16Selection {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return none }
	context := access[0].core.get()
	mut result := ?Utf16Selection(none)
	lock context.state {
		if context.state.available {
			result = value.handler.selected_text_range(ignore_disabled, mut context.state.window, mut context.state.app)
		}
	}
	return result
}

pub fn (mut value PlatformInputHandler) marked_text_range() ?Range {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return none }
	context := access[0].core.get()
	mut result := ?Range(none)
	lock context.state {
		if context.state.available {
			result = value.handler.marked_text_range(mut context.state.window, mut context.state.app)
		}
	}
	return result
}

pub fn (mut value PlatformInputHandler) text_for_range(range Range, mut adjusted OptionalRange) ?string {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return none }
	context := access[0].core.get()
	mut result := ?string(none)
	lock context.state {
		if context.state.available {
			result = value.handler.text_for_range(range, mut adjusted, mut context.state.window, mut context.state.app)
		}
	}
	return result
}

pub fn (mut value PlatformInputHandler) replace_text_in_range(range ?Range, text &string) {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return }
	context := access[0].core.get()
	lock context.state {
		if !context.state.available { return }
		value.handler.replace_text_in_range(range, text, mut context.state.window, mut context.state.app)
	}
}

pub fn (mut value PlatformInputHandler) replace_and_mark_text_in_range(range ?Range, text &string, new_selection ?Range) {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return }
	context := access[0].core.get()
	lock context.state {
		if !context.state.available { return }
		value.handler.replace_and_mark_text_in_range(range, text, new_selection, mut context.state.window, mut context.state.app)
	}
}

pub fn (mut value PlatformInputHandler) unmark_text() {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return }
	context := access[0].core.get()
	lock context.state {
		if !context.state.available { return }
		value.handler.unmark_text(mut context.state.window, mut context.state.app)
	}
}

pub fn (mut value PlatformInputHandler) paste(item ClipboardItem) {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return }
	context := access[0].core.get()
	lock context.state {
		if !context.state.available { return }
		value.handler.paste(item, mut context.state.window, mut context.state.app)
	}
}

pub fn (mut value PlatformInputHandler) bounds_for_range(range Range) ?Bounds {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return none }
	context := access[0].core.get()
	mut result := ?Bounds(none)
	lock context.state {
		if context.state.available {
			result = value.handler.bounds_for_range(range, mut context.state.window, mut context.state.app)
		}
	}
	return result
}

pub fn (mut value PlatformInputHandler) selection_bounds_for_range(range Range) []Bounds {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return []Bounds{} }
	context := access[0].core.get()
	mut result := []Bounds{}
	lock context.state {
		if context.state.available {
			result = value.handler.selection_bounds_for_range(range, mut context.state.window, mut context.state.app)
		}
	}
	return result
}

pub fn (mut value PlatformInputHandler) apple_press_and_hold_enabled() bool {
	return value.handler.apple_press_and_hold_enabled()
}

pub fn (mut value PlatformInputHandler) unmark_text_during_update(mut window InputWindow, mut app InputApp) {
	value.handler.unmark_text(mut window, mut app)
}

pub fn (mut value PlatformInputHandler) dispatch_input(text &string, mut window InputWindow, mut app InputApp) {
	value.handler.replace_text_in_range(none, text, mut window, mut app)
}

// Generic borrowed query avoids moving the input handler into the closure.
pub fn compute_ime_candidate_bounds[Q](marked ?Range, selection &Utf16Selection, mut query Q) ?Bounds {
	if range := marked {
		mut line_start := range.start
		caret := selection.range.end
		if caret_bounds := query.bounds_for_range(Range{ start: caret, end: caret }) {
			for i := caret - 1; i >= range.start; i-- {
				if bounds := query.bounds_for_range(Range{ start: i, end: i }) {
					if math.abs(bounds.origin.y - caret_bounds.origin.y) > 0.1 {
						line_start = i + 1
						break
					}
				}
			}
		}
		return query.bounds_for_range(Range{ start: line_start, end: line_start })
	}
	offset := if selection.reversed { selection.range.start } else { selection.range.end }
	return query.bounds_for_range(Range{ start: offset, end: offset })
}

pub fn (mut value PlatformInputHandler) selected_bounds(mut window InputWindow, mut app InputApp) ?Bounds {
	marked := value.handler.marked_text_range(mut window, mut app)
	selection := value.handler.selected_text_range(true, mut window, mut app) or { return none }
	if range := marked {
		mut line_start := range.start
		caret := selection.range.end
		if caret_bounds := value.handler.bounds_for_range(Range{ start: caret, end: caret }, mut window, mut app) {
			for i := caret - 1; i >= range.start; i-- {
				if bounds := value.handler.bounds_for_range(Range{ start: i, end: i }, mut window, mut app) {
					if math.abs(bounds.origin.y - caret_bounds.origin.y) > 0.1 {
						line_start = i + 1
						break
					}
				}
			}
		}
		return value.handler.bounds_for_range(Range{ start: line_start, end: line_start }, mut window, mut app)
	}
	offset := if selection.reversed { selection.range.start } else { selection.range.end }
	return value.handler.bounds_for_range(Range{ start: offset, end: offset }, mut window, mut app)
}

pub fn (mut value PlatformInputHandler) ime_candidate_bounds() ?Bounds {
	marked := value.marked_text_range()
	selection := value.selected_text_range(true) or { return none }
	return compute_ime_candidate_bounds(marked, &selection, mut value)
}

pub fn (mut value PlatformInputHandler) character_index_for_point(point Point) ?int {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return none }
	context := access[0].core.get()
	mut result := ?int(none)
	lock context.state {
		if context.state.available {
			result = value.handler.character_index_for_point(point, mut context.state.window, mut context.state.app)
		}
	}
	return result
}

pub fn (mut value PlatformInputHandler) set_selected_text_range(range Range) {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return }
	context := access[0].core.get()
	lock context.state {
		if !context.state.available { return }
		value.handler.set_selected_text_range(range, mut context.state.window, mut context.state.app)
	}
}

pub fn (mut value PlatformInputHandler) element_bounds() ?Bounds {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return none }
	context := access[0].core.get()
	mut result := ?Bounds(none)
	lock context.state {
		if context.state.available {
			result = value.handler.element_bounds(mut context.state.window, mut context.state.app)
		}
	}
	return result
}

pub fn (mut value PlatformInputHandler) text_length_utf16() ?int {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return none }
	context := access[0].core.get()
	mut result := ?int(none)
	lock context.state {
		if context.state.available {
			result = value.handler.text_length_utf16(mut context.state.window, mut context.state.app)
		}
	}
	return result
}

pub fn (mut value PlatformInputHandler) accepts_text_input(mut window InputWindow, mut app InputApp) bool {
	return value.handler.accepts_text_input(mut window, mut app)
}

pub fn (mut value PlatformInputHandler) query_accepts_text_input() bool {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return true }
	context := access[0].core.get()
	lock context.state {
		if !context.state.available { return true }
		return value.handler.accepts_text_input(mut context.state.window, mut context.state.app)
	}
}

pub fn (mut value PlatformInputHandler) query_accepts_focused_text_input() bool {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return false }
	context := access[0].core.get()
	lock context.state {
		if !context.state.available || value.focus == none || value.focus != context.state.window.focus {
			return false
		}
		return value.handler.accepts_text_input(mut context.state.window, mut context.state.app)
	}
}

pub fn (mut value PlatformInputHandler) query_prefers_ime_for_printable_keys() bool {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return false }
	context := access[0].core.get()
	lock context.state {
		// The next printable key may complete a chord whose prefix bypassed the IME.
		if !context.state.available || context.state.window.pending_keystrokes { return false }
		return value.handler.prefers_ime_for_printable_keys(mut context.state.window, mut context.state.app)
	}
}

pub fn (mut value PlatformInputHandler) text_input_configuration(mut window InputWindow, mut app InputApp) TextInputConfiguration {
	return value.handler.text_input_configuration(mut window, mut app)
}

pub fn (mut value PlatformInputHandler) text_input_editable_range() ?Range {
	mut access := upgrade_input_context(&value.cx)
	defer { release_input_context(mut access) }
	if access.len == 0 { return none }
	context := access[0].core.get()
	mut result := ?Range(none)
	lock context.state {
		if context.state.available {
			result = value.handler.text_input_editable_range(mut context.state.window, mut context.state.app)
		}
	}
	return result
}
