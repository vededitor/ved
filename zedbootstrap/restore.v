// SPDX-License-Identifier: GPL-3.0-or-later
module zedbootstrap

pub struct SavedList implements Owned {
pub:
	present bool
	values  []SavedWorkspace
}

pub struct WindowSelection implements Owned {
pub:
	present bool
	window  Window
}

pub fn restorable_workspace_locations(mut r Runner, settings &Settings) !SavedList {
	mut behavior := settings.restore
	if !settings.last_session_id.present && behavior == .last_session { behavior = .last_workspace }
	match behavior {
		.last_workspace {
			last := r.effect(Call{ op: .last_workspace })!
			if last.failure.len > 0 || !last.present { return SavedList{} }
			mut saved := last.saved.clone()
			for i in 0 .. saved.len { saved[i].window_id = Number{} }
			return SavedList{ present: true, values: saved }
		}
		.last_session {
			if !settings.last_session_id.present { return SavedList{} }
			locations := r.effect(Call{ op: .workspace_locations, text: settings.last_session_id.value.clone(), numbers: settings.last_window_stack.clone(), present: settings.window_stack_present })!
			if locations.failure.len > 0 || !locations.present || locations.saved.len == 0 {
				return SavedList{}
			}
			mut saved := locations.saved.clone()
			if settings.window_stack_present { saved.reverse_in_place() }
			return SavedList{ present: true, values: saved }
		}
		else { return SavedList{} }
	}
}

pub fn restorable_workspaces(mut r Runner, settings &Settings) !SavedList {
	locations := restorable_workspace_locations(mut r, settings)!
	if !locations.present { return SavedList{} }
	result := r.checked(Call{ op: .serialized_workspaces, saved_list: locations.values.clone() })!
	return SavedList{ present: true, values: result.saved.clone() }
}

pub fn select_restorable_windows(mut r Runner, requested &RequestedProject, settings &Settings) ![]SavedWorkspace {
	workspaces := restorable_workspaces(mut r, settings)!
	if !workspaces.present { return []SavedWorkspace{} }
	mut first := []SavedWorkspace{}
	mut last := []SavedWorkspace{}
	for saved in workspaces.values {
		mut matches := false
		if requested.joins_restored_windows {
			for path in requested.paths {
				for root in saved.paths {
					if r.flag(Call{ op: .path_contains, text: path.clone(), other: root.clone() })! {
						matches = true
						break
					}
				}
				if matches { break }
			}
		}
		if matches { last << saved.clone() } else { first << saved.clone() }
	}
	first << last
	mut result := []SavedWorkspace{}
	for saved in first {
		selection := requested.window_to_restore(mut r, &saved)!
		if selection.present { result << selection.value.clone() }
	}
	return result
}

pub fn restore_one(mut r Runner, saved &SavedWorkspace) !Outcome {
	opened := r.checked(Call{ op: .open_saved, saved: saved.clone(), flag: true })!
	r.perform(Call{ op: .restore_native_state, window: opened.window.clone(), number: saved.workspace_id })!
	r.ignore(Call{ op: .apply_restored_state, window: opened.window.clone(), saved: saved.clone() })!
	return Outcome{ window: opened.window.clone() }
}

pub fn restore_local_windows(mut r Runner, requested &RequestedProject, env &Environment, settings &Settings) !bool {
	selected := r.race(Call{ op: .local_task, job: JobSpec{ kind: .select_restorable, project: requested.clone(), settings: settings.clone(), environment: env.clone() } }, r.deadline)!
	if selected.timed_out {
		r.cancel_pending(selected.pending_index)
		return false
	}
	mut errors := 0
	mut in_time := true
	for saved in selected.saved {
		observer := r.checked(Call{ op: .observe_project })!
		ticket := r.begin(Call{ op: .local_task, job: JobSpec{ kind: .restore_one, saved: saved.clone(), environment: env.clone(), settings: settings.clone() } })!
		created := r.checked(Call{ op: .created_project, resources: observer.resources.clone() })!
		r.perform(Call{ op: .unsubscribe, resources: observer.resources.clone() })!
		restored := r.await_step(ticket, r.deadline)!
		if restored.timed_out {
			if created.present {
				found := window_of_project(mut r, created.number)!
				if found.present {
					r.log_and_discard(Call{ op: .activate_window, window: found.window.clone() }, '')!
					r.detach_pending(restored.pending_index)!
				} else {
					r.cancel_pending(restored.pending_index)
				}
			} else {
				r.cancel_pending(restored.pending_index)
			}
			in_time = false
			break
		} else if restored.failure.len > 0 {
			r.log_failure(&restored, 'Failed to restore workspace: ')!
			errors++
		} else {
			r.log_and_discard(Call{ op: .activate_window, window: restored.window.clone() }, '')!
		}
	}
	if errors > 0 { show_toast_in_active_workspace(mut r, restore_errors_message(errors))! }
	return in_time
}

pub fn window_of_project(mut r Runner, project u64) !WindowSelection {
	windows := r.checked(Call{ op: .all_windows })!
	for window in windows.windows {
		if window.multi_workspace && project in window.project_ids {
			return WindowSelection{ present: true, window: window.clone() }
		}
	}
	return WindowSelection{}
}

pub fn restore_errors_message(count int) string {
	return if count == 1 {
		'Failed to restore 1 workspace. Check logs for details.'.to_owned()
	} else {
		'Failed to restore ${count} workspaces. Check logs for details.'
	}
}

pub fn show_toast_in_active_workspace(mut r Runner, message string) !bool {
	active := r.checked(Call{ op: .active_window })!
	if active.present && active.window.multi_workspace {
		r.ignore(Call{ op: .show_toast, window: active.window.clone(), text: message })!
		return true
	}
	return false
}

fn open_fallback(mut r Runner, settings &Settings, message Text) ! {
	opened := r.checked(Call{ op: .open_new, flag: !message.present && settings.restore != .launchpad, flag2: message.present, text: message.value.clone() })!
	if opened.failure.len > 0 { return error(opened.failure.clone()) }
}

pub fn restore_or_create_workspace(mut r Runner, env &Environment, settings &Settings) ! {
	saved := restorable_workspaces(mut r, settings)!
	if saved.present {
		mut errors := 0
		for workspace in saved.values {
			mut reply := Reply{}
			if workspace.location.kind == .local {
				reply = r.effect(Call{ op: .restore_multiworkspace, saved: workspace.clone() })!
			} else {
				mut remote := workspace.clone()
				if remote.location.kind == .ssh {
					filled := r.effect(Call{ op: .fill_remote_options, saved: remote.clone() })!
					if filled.failure.len > 0 {
						reply = filled.clone()
					} else if filled.saved.len > 0 {
						remote = filled.saved[0].clone()
					}
				}
				if reply.failure.len == 0 {
					reply = r.effect(Call{ op: .open_remote, saved: remote.clone(), flag: true })!
					if reply.failure.len == 0 {
						r.ignore(Call{ op: .apply_restored_state, window: reply.window.clone(), saved: remote.clone() })!
					}
				}
			}
			if reply.failure.len > 0 {
				r.log_failure(&reply, 'Failed to restore workspace: ')!
				errors++
			}
		}
		if errors > 0 {
			message := restore_errors_message(errors)
			if !show_toast_in_active_workspace(mut r, message.clone())! {
				r.ignore(Call{ op: .log_error, text: 'All workspace restorations failed. Opening fallback empty workspace.'.to_owned() })!
				open_fallback(mut r, settings, Text{ present: true, value: message })!
			}
		}
		windows := r.checked(Call{ op: .all_windows })!
		if windows.windows.len == 0 { open_fallback(mut r, settings, Text{})! }
	} else {
		first := r.effect(Call{ op: .read_kvp, text: 'first_open'.to_owned() })!
		if first.failure.len == 0 && !first.present {
			r.perform(Call{ op: .onboarding })!
		} else {
			open_fallback(mut r, settings, Text{})!
		}
	}
	_ = env
}
