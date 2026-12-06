// SPDX-License-Identifier: GPL-3.0-or-later
module webevents

pub fn (window &Window) listen(name string) EventListenerHandle {
	return add(window, window.snapshot.canvas_target, name)
}

pub fn (window &Window) listen_input(name string) EventListenerHandle {
	return add(window, window.snapshot.input_target, name)
}

pub fn (window &Window) listen_non_passive(name string) EventListenerHandle {
	return add_non_passive(window, window.snapshot.canvas_target, name)
}

pub fn (window &Window) register_viewport_changes() []EventListenerHandle {
	mut handles := []EventListenerHandle{}
	targets := if window.snapshot.has_viewport {
		[window.snapshot.window_target, window.snapshot.viewport_target]
	} else {
		[window.snapshot.window_target]
	}
	for target in targets {
		for name in ['resize', 'scroll'] { handles << add(window, target, name.clone()) }
	}
	return handles
}

pub fn (window &Window) register_selection_change() ?EventListenerHandle {
	if !window.snapshot.has_document { return none }
	return add(window, window.snapshot.document_target, 'selectionchange')
}

pub fn (window &Window) register_focus() EventListenerHandle {
	return add(window, window.snapshot.window_target, 'focus')
}

pub fn (window &Window) register_blur() EventListenerHandle {
	return add(window, window.snapshot.window_target, 'blur')
}

pub fn (window &Window) register_event_listeners() WebEventListeners {
	mut handles := [window.register_pointer_down(), window.register_pointer_up(),
		window.register_pointer_cancel(), window.register_touch_end(), window.register_pointer_move(),
		window.register_pointer_leave(), window.register_wheel(), window.register_context_menu(),
		window.register_dragover(), window.register_drop(), window.register_key_down(),
		window.register_key_up(), window.register_before_input(), window.register_input(),
		window.register_paste(), window.register_composition_start(),
		window.register_composition_update(), window.register_composition_end(),
		window.register_focus(), window.register_blur(), window.register_pointer_enter()]
	if handle := window.register_selection_change() { handles << handle }
	// Sibling window module registration remains at this explicit adapter boundary.
	if window.snapshot.has_document {
		for name in ['visibilitychange', 'fullscreenchange'] {
			handles << add(window, window.snapshot.document_target, name.clone())
		}
	}
	handles << add(window, window.snapshot.window_target, 'appearancechange')
	handles << window.register_viewport_changes()
	return WebEventListeners{handles}
}

pub fn dispatch_input(input Input, mut services Services) ?DispatchResult {
	return services.dispatch(input)
}

pub fn (mut state WindowState) update_modifiers(modifiers Modifiers, capslock bool) bool {
	changed := state.modifiers != modifiers || state.capslock != capslock
	state.modifiers = modifiers
	state.capslock = capslock
	return changed
}

pub fn visual_viewport_height(snapshot &Snapshot) f64 {
	return if snapshot.has_visual_viewport {
		snapshot.visual_height * snapshot.visual_scale
	} else {
		0
	}
}

pub fn (window &Window) keyboard_likely_dismissed(snapshot &Snapshot) bool {
	if !window.touch_input { return false }
	for directive in snapshot.viewport_meta.split(',') {
		pair := directive.split('=')
		if pair.len == 2 && pair[0].trim_space().to_lower() == 'interactive-widget' && pair[1].trim_space().to_lower() == 'overlays-content' {
			return false
		}
	}
	if height := snapshot.keyboard_height { return height < 1 }
	return false
}

pub fn set_virtual_keyboard_enabled(enabled bool, mut services Services) {
	services.perform(Action{ kind: .set_keyboard, enabled: enabled })
	services.perform(Action{ kind: if enabled {
		ActionKind.hold_canvas
	} else {
		ActionKind.release_canvas
	} })
}

pub fn schedule_ime_mirror_sync(mut services Services) {
	services.perform(Action{ kind: .schedule_sync })
}

pub fn (window &Window) show_virtual_keyboard(mut state WindowState, mut services Services) {
	if !window.touch_input { return }
	before := services.query()
	set_virtual_keyboard_enabled(true, mut services)
	if !before.mirror_enabled || !before.mirror_focused || window.keyboard_likely_dismissed(&before) {
		window.focus_ime_mirror(mut state, mut services)
	}
}

pub fn (window &Window) focus_ime_mirror(mut state WindowState, mut services Services) {
	state.suppress_focus = true
	snapshot := services.query()
	if snapshot.mirror_focused && platform_info(&snapshot).os != .ios {
		services.perform(Action{ kind: .mirror_blur })
	}
	services.perform(Action{ kind: .mirror_focus })
	state.suppress_focus = false
	services.perform(Action{ kind: .defer_refresh })
}

pub fn pointer_targets_text_input(position Point, snapshot &Snapshot) bool {
	if !snapshot.input_handler || !snapshot.accepts_text { return false }
	if bounds := snapshot.bounds { return bounds.contains(position) }
	return false
}

pub fn dispatch_synthetic_keystroke(key &string, modifiers Modifiers, mut services Services) {
	services.dispatch(Input{ kind: 'key_down', key: key.clone(), modifiers: modifiers })
	services.dispatch(Input{ kind: 'key_up', key: key.clone(), modifiers: modifiers })
}

fn prevent(mut services Services) { services.perform(Action{ kind: .prevent_default }) }

// Native routing calls this synchronously from the corresponding DOM callback.
// Returned PasteWork is consumed by the native local executor after the callback.
pub fn (window &Window) handle(name &string, event &DomEvent, mut state WindowState, mut services Services) ?PasteWork {
	match *name {
		'pointerdown' { window.pointer_down(event, mut state, mut services) }
		'pointerup' { window.pointer_up(event, mut state, mut services) }
		'pointercancel' { pointer_cancel(event, mut state, mut services) }
		'touchend' {
			if event.cancelable { prevent(mut services) }
		}
		'pointermove' { window.pointer_move(event, mut state, mut services) }
		'pointerleave' { window.pointer_leave(event, mut state, mut services) }
		'wheel' { window.wheel(event, mut state, mut services) }
		'contextmenu', 'dragover', 'drop' { prevent(mut services) }
		'keydown' { window.key_down(event, mut state, mut services) }
		'keyup' { window.key_up(event, mut state, mut services) }
		'input' { import_input(event, &state, mut services) }
		'beforeinput' {
			if !state.composing && !event.composing && event.input_type in [
				'insertLineBreak',
				'insertParagraph',
			] {
				prevent(mut services)
				enter := 'enter'
				dispatch_synthetic_keystroke(&enter, Modifiers{}, mut services)
				schedule_ime_mirror_sync(mut services)
			}
		}
		'selectionchange' { import_selection(&state, mut services) }
		'paste' { return window.paste(event, mut services) }
		'compositionstart' { state.composing = true }
		'compositionupdate' {
			state.composing = true
			services.perform(Action{ kind: .replace_marked, text: event.data.clone() })
		}
		'compositionend' {
			state.composing = false
			snapshot := services.query()
			if snapshot.marked_range != none {
				services.perform(Action{ kind: .replace_text, text: event.data.clone() })
			}
			services.perform(Action{ kind: .unmark })
			services.perform(Action{ kind: .adopt_mirror })
			schedule_ime_mirror_sync(mut services)
		}
		'focus', 'blur' {
			if !state.suppress_focus { services.perform(Action{ kind: .refresh_active }) }
		}
		'pointerenter' {
			state.hovered = true
			services.perform(Action{ kind: .hover_changed, enabled: true })
		}
		'resize', 'scroll' { services.perform(Action{ kind: .viewport_changed }) }
		else {}
	}
	return none
}

pub fn (window &Window) register_pointer_down() EventListenerHandle {
	return window.listen('pointerdown')
}

pub fn (window &Window) register_pointer_up() EventListenerHandle {
	return window.listen('pointerup')
}

pub fn (window &Window) register_pointer_cancel() EventListenerHandle {
	return window.listen('pointercancel')
}

pub fn (window &Window) register_touch_end() EventListenerHandle {
	return window.listen_non_passive('touchend')
}

pub fn (window &Window) register_pointer_move() EventListenerHandle {
	return window.listen('pointermove')
}

pub fn (window &Window) register_pointer_leave() EventListenerHandle {
	return window.listen('pointerleave')
}

pub fn (window &Window) register_wheel() EventListenerHandle {
	return window.listen_non_passive('wheel')
}

pub fn (window &Window) register_context_menu() EventListenerHandle {
	return window.listen('contextmenu')
}

pub fn (window &Window) register_dragover() EventListenerHandle { return window.listen('dragover') }

pub fn (window &Window) register_drop() EventListenerHandle { return window.listen('drop') }

pub fn (window &Window) register_key_down() EventListenerHandle {
	return window.listen_input('keydown')
}

pub fn (window &Window) register_key_up() EventListenerHandle {
	return window.listen_input('keyup')
}

pub fn (window &Window) register_before_input() EventListenerHandle {
	return window.listen_input('beforeinput')
}

pub fn (window &Window) register_input() EventListenerHandle { return window.listen_input('input') }

pub fn (window &Window) register_paste() EventListenerHandle { return window.listen_input('paste') }

pub fn (window &Window) register_composition_start() EventListenerHandle {
	return window.listen_input('compositionstart')
}

pub fn (window &Window) register_composition_update() EventListenerHandle {
	return window.listen_input('compositionupdate')
}

pub fn (window &Window) register_composition_end() EventListenerHandle {
	return window.listen_input('compositionend')
}

pub fn (window &Window) register_pointer_enter() EventListenerHandle {
	return window.listen('pointerenter')
}
