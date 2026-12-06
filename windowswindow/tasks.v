// SPDX-License-Identifier: GPL-3.0-or-later
module windowswindow

pub enum JobKind {
	destroy
	toggle_fullscreen
	resize
	activate
	attention
	prompt
}

// The executor consumes this owner. Cancellation drops all captures without
// running them; a detached task remains owned by the executor until completion.
pub struct Job implements Owned {
	kind      JobKind
	api       Api
	hwnd      u64
	owners    []WindowLease
	resources []Resource
	bounds    DeviceBounds
	rect      Rect
	prompt    []PromptConfig
}

pub fn (job &Job) run() {
	match job.kind {
		.destroy {
			owner := &job.owners[0]
			job.api.borrow().wait_dialog_idle(&owner.borrow().dialog_owner)
			effect(&job.api, Call{ kind: .revoke_drag_drop, hwnd: job.hwnd })
			effect(&job.api, Call{ kind: .destroy_window, hwnd: job.hwnd })
		}
		.toggle_fullscreen { job.run_fullscreen() }
		.resize {
			effect(&job.api, Call{ kind: .set_window_pos, hwnd: job.hwnd, point: job.bounds.origin, rect: Rect{ right: job.rect.right - job.rect.left, bottom: job.rect.bottom - job.rect.top }, flags: swp_nomove })
		}
		.activate {
			job.owners[0].set_window_placement() or { log_error(&job.api, err) }
			if native_bool(&job.api, Call{ kind: .is_iconic, hwnd: job.hwnd }) {
				effect(&job.api, Call{ kind: .show_window, hwnd: job.hwnd, show: .restore })
			}
			effect(&job.api, Call{ kind: .set_active_window, hwnd: job.hwnd })
			effect(&job.api, Call{ kind: .set_focus, hwnd: job.hwnd })
			effect(&job.api, Call{ kind: .send_alt_input, bool_value: false })
			effect(&job.api, Call{ kind: .send_alt_input, bool_value: true })
			effect(&job.api, Call{ kind: .set_foreground_window, hwnd: job.hwnd })
		}
		.attention {
			effect(&job.api, Call{ kind: .flash_window, hwnd: job.hwnd, flags: 3, int_value: 1 })
		}
		.prompt {
			outcome := job.api.borrow().run_prompt(&job.resources[0], &job.resources[1], &job.prompt[0]) or {
				log_error(&job.api, err)
				return
			}
			if outcome.cancelled { return }
			if outcome.stopped {
				message := 'native dialog thread stopped'
				job.api.borrow().log_error(&message)
				return
			}
			if clicked := outcome.clicked_id {
				for index in 0 .. job.prompt[0].buttons.len {
					if job.prompt[0].buttons[index].id == clicked {
						job.api.borrow().send_prompt(&job.resources[1], index)
						break
					}
				}
			}
		}
	}
}

fn (job &Job) run_fullscreen() {
	owner := &job.owners[0]
	mut guard := write_recover(&owner.borrow().state)
	mut state := unsafe { guard.get() }
	mut bounds := StyleAndBounds{}
	if previous := state.fullscreen {
		bounds = previous
		state.fullscreen = none
	} else {
		saved, _ := state.calculate_window_bounds(&job.api)
		state.fullscreen_restore_bounds = saved
		style := u32(native_int(&job.api, Call{ kind: .get_window_style, hwnd: job.hwnd }))
		rect := logged(&job.api, Call{ kind: .get_window_rect, hwnd: job.hwnd })
		state.fullscreen = StyleAndBounds{ style: style, x: rect.rect.left, y: rect.rect.top, cx: rect.rect.right - rect.rect.left, cy: rect.rect.bottom - rect.rect.top }
		drop_owned(rect)
		display := state.display.physical_bounds
		bounds = StyleAndBounds{ style: style & ~(ws_thickframe | ws_sysmenu | ws_maximizebox | ws_minimizebox | ws_caption), x: display.left, y: display.top, cx: display.right - display.left, cy: display.bottom - display.top }
	}
	non_rude := !state.is_fullscreen()
	guard.drop()
	set_non_rude_hwnd(&job.api, job.hwnd, non_rude)
	effect(&job.api, Call{ kind: .set_window_style, hwnd: job.hwnd, style: bounds.style })
	effect(&job.api, Call{ kind: .set_window_pos, hwnd: job.hwnd, point: DevicePoint{bounds.x, bounds.y}, rect: Rect{ right: bounds.cx, bottom: bounds.cy }, flags: swp_framechanged | swp_noactivate | swp_nozorder })
}
