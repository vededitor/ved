// SPDX-License-Identifier: Apache-2.0
module macoswindow

// The host consumes a Task into its foreground executor or 16ms timer. Running
// it consumes all captures; no detached V thread outlives the owning scheduler.
pub fn run_task(task Task) ! { run_task_borrowed(&task)! }

fn run_task_borrowed(task &Task) ! {
	if task.kind == .synthetic_drag {
		synthetic_drag_tick(task)!
		return
	}
	if task.state.len == 0 { return error('window task has no retained shared state') }
	window := &task.state[0]
	guarded := task.kind in [.resize, .prompt, .activate, .zoom, .fullscreen, .simple_fullscreen,
		.titlebar_double_click]
	if guarded && task.closed.len > 0 && !if_window_not_closed(&task.closed[0]) { return }
	match task.kind {
		.resize {
			invoke(window, NativeCall{ target: window_id(window), name: 'setContentSize:', size: task.size })!
		}
		.merge_windows { merge_windows_async(window)! }
		.move_tab { move_tab_async(window)! }
		.prompt {
			if task.targets.len == 0 || task.prompt_senders.len == 0 {
				return error('prompt task lost its alert or completion sender')
			}
			invoke(window, NativeCall{ target: task.targets[0].id, name: 'beginSheetModalForWindow:completionHandler:', objects: native_window_owners(window), prompt_senders: task.prompt_senders.clone() })!
		}
		.activate {
			visible := native_boolean(&task.runtime, window_id(window), 'isVisible')!
			if !visible {
				invoke(window, NativeCall{ target: view_id(window), name: 'setNeedsDisplay:', booleans: [true] })!
			}
			send_native(window, 'makeKeyAndOrderFront:')!
		}
		.attention {
			invoke(window, NativeCall{ name: 'NSApplication.requestUserAttention:', strings: ['InformationalRequest'] })!
		}
		.palette {
			invoke(window, NativeCall{ name: 'NSApplication.orderFrontCharacterPalette:', objects: native_window_owners(window) })!
		}
		.zoom { send_native(window, 'zoom:')! }
		.fullscreen { send_native(window, 'toggleFullScreen:')! }
		.simple_fullscreen {
			core := window.core.get()
			mut plans := []SimpleFullscreenPlan{}
			lock core.state {
				plans = state_toggle_simple_fullscreen(mut core.state, &core.runtime)!
			}
			if plans.len > 0 { apply_simple_fullscreen_plan(window, plans[0])! }
		}
		.update_ime {
			update_ime_contexts(window,
				native_objects(&task.runtime, 0, 'NSTextInputContext.currentInputContext')!)!
		}
		.titlebar_double_click { run_titlebar_double_click(window, task.booleans)! }
		.report_visibility {
			current := visibility(window)!
			core := window.core.get()
			mut changed := false
			lock core.state {
				if previous := core.state.last_visibility {
					changed = previous != current
				} else {
					changed = true
				}
				if changed { core.state.last_visibility = current }
			}
			if changed {
				call_callback(window, CallbackEvent{ kind: .visibility, visibility: current }, true)!
			}
		}
		.report_display_changed {
			call_callback(window, CallbackEvent{ kind: .display_changed }, true)!
		}
		.report_activation {
			active := task.booleans.len > 0 && task.booleans[0]
			if active {
				core := window.core.get()
				lock core.state {
					move_traffic_light(mut core.state, &core.runtime)!
				}
			}
			call_callback(window, CallbackEvent{ kind: .active, boolean: active }, true)!
		}
		.teardown { run_teardown(task, window)! }
		.synthetic_drag {}
	}
}

fn update_ime_contexts(window &WindowRef, contexts []NativeHandle) ! {
	defer { drop_owned(contexts) }
	if contexts.len > 0 {
		invoke(window, NativeCall{ target: contexts[0].id, name: 'invalidateCharacterCoordinates' })!
	}
}

pub fn merge_windows_async(window &WindowRef) ! { send_native(window, 'mergeAllWindows:')! }

pub fn move_tab_async(window &WindowRef) ! {
	send_native(window, 'moveTabToNewWindow:')!
	send_native(window, 'makeKeyAndOrderFront:')!
}

fn run_titlebar_double_click(window &WindowRef, capabilities &[]bool) ! {
	if capabilities.len != 2 { return error('titlebar task requires resizable/minimizable flags') }
	reply := invoke(window, NativeCall{
		name:    'NSUserDefaults.persistentDomainForName:objectForKey:'
		strings: [
			'NSGlobalDomain',
			'AppleActionOnDoubleClick',
		]
	})!
	match reply.text {
		'None' {}
		'Minimize' {
			if capabilities[1] { send_native(window, 'miniaturize:')! }
		}
		'Maximize' {
			if capabilities[0] { send_native(window, 'zoom:')! }
		}
		'Fill' {
			if capabilities[0] {
				supported := invoke(window, NativeCall{ target: window_id(window), name: 'respondsToSelector:', strings: ['_zoomFill:'] })!
				send_native(window, if supported.boolean { '_zoomFill:' } else { 'zoom:' })!
			}
		}
		else {
			if capabilities[0] { send_native(window, 'zoom:')! }
		}
	}
}

pub fn report_visibility(window &WindowRef) ! {
	core := window.core.get()
	rlock core.state {
		if core.state.last_visibility == none { return }
	}
	schedule(window, .report_visibility, Size{}, []i64{}, []bool{})!
}

pub fn report_display_change(window &WindowRef) ! {
	schedule(window, .report_display_changed, Size{}, []i64{}, []bool{})!
}

pub fn synthetic_drag(window &WindowRef, drag_id u64, event InputEvent) ! {
	core := window.core.get()
	task := Task{ kind: .synthetic_drag, runtime: clone_runtime(&core.runtime), weak: [downgrade_window_state(window)], integers: [i64(drag_id)], input: event, delay_ms: 16 }
	core.runtime.core.get().host.schedule(task)!
}

fn synthetic_drag_tick(task &Task) ! {
	if task.weak.len == 0 || task.integers.len == 0 {
		return error('synthetic drag task lacks its weak state or generation')
	}
	synthetic_drag_upgraded(upgrade_window_state(&task.weak[0]), task)!
}

fn synthetic_drag_upgraded(states []WindowRef, task &Task) ! {
	defer { drop_owned(states) }
	if states.len == 0 { return }
	synthetic_drag_tick_active(&states[0], task)!
}

fn synthetic_drag_tick_active(window &WindowRef, task &Task) ! {
	core := window.core.get()
	drag_id := u64(task.integers[0])
	rlock core.state {
		if core.state.synthetic_drag_counter != drag_id { return }
	}
	pressed := host_call(&task.runtime, NativeCall{ name: 'NSEvent.pressedMouseButtons' })!
	if !synthetic_drag_button_is_pressed(task.input.pressed_button, u64(pressed.integer)) {
		lock core.state {
			core.state.synthetic_drag_counter++
		}
		return
	}
	call_callback(window, CallbackEvent{ kind: .input, input: task.input.clone() }, true)!
	synthetic_drag(window, drag_id, task.input.clone())!
}

pub fn synthetic_drag_button_is_pressed(button ?MouseButton, pressed u64) bool {
	selected := button or { return false }
	bit := match selected {
		.left { 0 }
		.right { 1 }
		.middle { 2 }
		.navigate_back { 3 }
		.navigate_forward { 4 }
	}
	return pressed & (u64(1) << bit) != 0
}

fn run_teardown(task &Task, window &WindowRef) ! {
	mut errors := []string{}
	if task.targets.len > 1 {
		cleanup_invoke(window, NativeCall{ target: task.targets[1].id, name: 'endSheet:', objects: [task.targets[0].clone()] }, mut errors)
	}
	if task.targets.len > 0 {
		// Dispatch close_window before Cocoa super.close, then clear state-held
		// leases. This task owns the native window until the autorelease is sent.
		cleanup_invoke(window, NativeCall{ target: task.targets[0].id, name: 'close' }, mut errors)
		core := window.core.get()
		core.closed.store(true)
		lock core.state {
			core.state.native_view.clear()
			core.state.native_window.clear()
		}
		cleanup_invoke(window, NativeCall{ target: task.targets[0].id, name: 'autorelease' }, mut errors)
	}
	report_cleanup_errors(&errors)!
}
