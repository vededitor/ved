// SPDX-License-Identifier: GPL-3.0-or-later
module zedbootstrap

import sync.arc

pub struct Task implements Owned, Drop {
mut:
	run      Runner
	spec     JobSpec
	complete bool
	closed   bool
}

pub struct TaskPoll implements Owned {
pub:
	ready   bool
	outcome Outcome
}

pub fn new_task(spec JobSpec, backend arc.Arc[Backend]) Task {
	deadline := if spec.deadline.present {
		spec.deadline
	} else if spec.kind == .startup_request {
		Number{ present: true, value: backend.get().now_ms(backend.get().resource.get()) + 5000 }
	} else {
		Number{}
	}
	return Task{ spec: spec, run: runner(backend, deadline) }
}

@[markused]
pub fn (mut t Task) drop() {
	if t.closed { return }
	t.closed = true
	t.run.drop()
	t.spec = JobSpec{}
}

pub fn (t &'a Task) backend_name['a]() &'a string { return t.run.backend_name() }

pub fn (mut t Task) poll() !TaskPoll {
	if t.complete { return error('task already completed') }
	t.run.cursor = 0
	t.run.budget = Number{}
	outcome := execute(mut t.run, &t.spec) or {
		if is_pending(err) { return TaskPoll{} }
		return err
	}
	if t.spec.kind in [.watch_themes, .watch_languages, .open_loop] && !outcome.exited {
		t.run.finish_cycle()
		return TaskPoll{}
	}
	t.complete = true
	return TaskPoll{ ready: true, outcome: outcome }
}

fn execute(mut r Runner, spec &JobSpec) !Outcome {
	match spec.kind {
		.system_id { return Outcome{ id: system_id(mut r)! } }
		.installation_id { return Outcome{ id: installation_id(mut r)! } }
		.shell_environment {
			if spec.environment.platform != .windows {
				r.log_and_discard(Call{ op: .shell_environment }, '')!
			}
			r.ignore(Call{ op: .signal_shell_ready, flag: true })!
		}
		.open_loop { return Outcome{ exited: !open_loop(mut r, spec)! } }
		.requested_project {
			return Outcome{ project: new_requested_project(mut r, &spec.requested)! }
		}
		.select_restorable {
			return Outcome{ workspaces: select_restorable_windows(mut r, &spec.project, &spec.settings)! }
		}
		.restore_one { return restore_one(mut r, &spec.saved) }
		.main { return main_entry(mut r, &spec.environment, &spec.args) }
		.startup_request {
			open_startup_request(mut r, &spec.request, &spec.environment, &spec.settings)!
		}
		.open_request {
			handle_open_request(mut r, &spec.request, &spec.environment, &spec.settings)!
		}
		.restore_workspace {
			restore_or_create_workspace(mut r, &spec.environment, &spec.settings) or {
				if is_pending(err) { return err }
				fail_to_open_window_async(mut r, &spec.environment, err.msg().clone())!
			}
		}
		.reopen {
			state := r.checked(Call{ op: .has_app_state })!
			if state.flag {
				settings := r.checked(Call{ op: .current_settings })!
				restore_or_create_workspace(mut r, &spec.environment, &settings.settings) or {
					if is_pending(err) { return err }
					fail_to_open_window_async(mut r, &spec.environment, err.msg().clone())!
				}
			}
		}
		.authenticate { authenticate(mut r, &spec.environment)! }
		.load_themes { load_user_themes_in_background(mut r, &spec.environment)! }
		.watch_themes { return Outcome{ exited: !watch_themes(mut r, &spec.environment)! } }
		.watch_languages { return Outcome{ exited: !watch_languages(mut r)! } }
		.garbage_collect {
			r.perform(Call{ op: .await_future, resources: spec.resource.clone() })!
			r.perform(Call{ op: .garbage_collect, text: spec.settings.current_session_id.clone(), other: spec.settings.last_session_id.value.clone(), present: spec.settings.last_session_id.present })!
		}
		.settings_changed { settings_changed(mut r, &spec.settings)! }
		.node_settings_changed { node_settings_changed(mut r, &spec.settings)! }
		.theme_changed {
			r.perform(Call{ op: .set_language_theme, text: spec.settings.theme_name.clone() })!
		}
		.private_user_info_changed {
			crash := r.checked(Call{ op: .get_crash_handler })!
			if crash.present {
				identity := r.checked(Call{ op: .telemetry_identity })!
				r.perform(Call{ op: .set_crash_user_info, resources: crash.resources.clone(), text: identity.text.clone(), present: identity.present, flag: identity.flag })!
			}
		}
		.open_urls { r.checked(Call{ op: .listener_send, raw: spec.raw.clone() })! }
	}
	return Outcome{}
}

fn schedule(mut r Runner, kind JobKind, env &Environment, settings &Settings, request OpenRequest) ! {
	r.perform(Call{ op: .schedule_local, job: JobSpec{ kind: kind, environment: env.clone(), settings: settings.clone(), request: request } })!
}
