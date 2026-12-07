// SPDX-License-Identifier: Apache-2.0
module visualtestcontext

pub fn (context &VisualTestAppContext) simulate_keystrokes(window WindowHandle, keystrokes &string) {
	context.app.enter_read()
	core := context.app.core.get()
	mut os := ''
	rlock core.state {
		os = core.state.api.platform_os(&core.state)
	}
	context.app.leave_read()
	for text in split_keystroke_sequence(keystrokes) {
		keystroke := context.api.app.parse_keystroke(&text, &os) or { panic('Invalid keystroke: ${text}') }
		context.dispatch_keystroke(window, keystroke)
	}
	context.run_until_parked()
}

fn split_keystroke_sequence(text &string) []string {
	mut parts := []string{}
	mut current := ''
	for r in text.runes() {
		whitespace := (r >= 0x09 && r <= 0x0d) || r == 0x20 || r == 0x85 || r == 0xa0 || r == 0x1680 || (r >= 0x2000 && r <= 0x200a) || r == 0x2028 || r == 0x2029 || r == 0x202f || r == 0x205f || r == 0x3000
		if whitespace {
			if current.len > 0 {
				parts << current.clone()
				current = ''
			}
		} else {
			current += r.str()
		}
	}
	if current.len > 0 { parts << current.clone() }
	return parts
}

pub fn (context &VisualTestAppContext) dispatch_keystroke(handle WindowHandle, keystroke Keystroke) {
	context.app.enter_write()
	defer { context.app.leave_write() }
	core := context.app.core.get()
	lock core.state {
		api := core.state.api
		mut window := api.begin_window(mut core.state, handle) or { return }
		api.dispatch_keystroke(mut window, keystroke, mut core.state)
		api.end_window(mut core.state, window)
	}
}

pub fn (context &VisualTestAppContext) simulate_input(window WindowHandle, input &string) {
	for character in input.runes() {
		key := character.str()
		context.dispatch_keystroke(window, Keystroke{ key: key.clone(), key_char: key })
	}
	context.run_until_parked()
}

pub fn (context &VisualTestAppContext) simulate_mouse_move(window WindowHandle, position Point, button ?MouseButton, modifiers Modifiers) {
	context.simulate_event(window, MouseEvent{ kind: .move, position: position, button: button, modifiers: modifiers })
}

pub fn (context &VisualTestAppContext) simulate_mouse_down(window WindowHandle, position Point, button MouseButton, modifiers Modifiers) {
	context.simulate_event(window, MouseEvent{ kind: .down, position: position, button: button, modifiers: modifiers, click_count: 1, first_mouse: false })
}

pub fn (context &VisualTestAppContext) simulate_mouse_up(window WindowHandle, position Point, button MouseButton, modifiers Modifiers) {
	context.simulate_event(window, MouseEvent{ kind: .up, position: position, button: button, modifiers: modifiers, click_count: 1 })
}

pub fn (context &VisualTestAppContext) simulate_click(window WindowHandle, position Point, modifiers Modifiers) {
	context.simulate_mouse_down(window, position, .left, modifiers)
	context.simulate_mouse_up(window, position, .left, modifiers)
}

pub fn (context &VisualTestAppContext) simulate_event(handle WindowHandle, event MouseEvent) {
	context.app.enter_write()
	core := context.app.core.get()
	lock core.state {
		api := core.state.api
		if mut window := api.begin_window(mut core.state, handle) {
			api.dispatch_event(mut window, event, mut core.state)
			api.end_window(mut core.state, window)
		}
	}
	context.app.leave_write()
	context.run_until_parked()
}

pub fn (context &VisualTestAppContext) dispatch_action(handle WindowHandle, action Action) {
	context.app.enter_write()
	core := context.app.core.get()
	lock core.state {
		api := core.state.api
		if mut window := api.begin_window(mut core.state, handle) {
			api.dispatch_action(mut window, action.clone(), mut core.state)
			api.end_window(mut core.state, window)
		}
	}
	context.app.leave_write()
	context.run_until_parked()
}
