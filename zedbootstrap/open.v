// SPDX-License-Identifier: GPL-3.0-or-later
module zedbootstrap

fn active_workspace(mut r Runner) !Window {
	reply := r.checked(Call{ op: .active_or_new_workspace })!
	window := reply.window.clone()
	drop_owned(reply)
	return window
}

fn dispatch_action(mut r Runner, window &Window, name string, text Text) ! {
	r.perform(Call{ op: .dispatch_action, window: window.clone(), text: name, other: text.value.clone(), present: text.present })!
}

fn open_local_paths(mut r Runner, request &OpenRequest) !Reply {
	options := r.checked(Call{ op: .open_options, request: request.clone() })!
	paths := r.checked(Call{ op: .derive_paths, strings: request.open_paths.clone() })!
	opened := r.effect(Call{ op: .open_paths, request: request.clone(), strings: paths.strings.clone(), resources: options.resources.clone(), flag: request.dev_container })!
	if opened.failure.len == 0 {
		for failure in opened.strings {
			r.ignore(Call{ op: .log_error, text: 'Error opening path: ${failure}' })!
		}
	}
	return opened
}

pub fn handle_open_request(mut r Runner, request &OpenRequest, env &Environment, settings &Settings) ! {
	match request.kind {
		.cli_connection {
			r.perform(Call{ op: .schedule_native, target: .handle_cli_connection, resources: request.connection.clone() })!
			return
		}
		.focus_app {
			activated := r.checked(Call{ op: .activate_window, flag: true })!
			if !activated.present { restore_or_create_workspace(mut r, env, settings)! }
			return
		}
		.extension {
			window := active_workspace(mut r)!
			dispatch_action(mut r, &window, 'Extensions'.to_owned(), Text{ present: true, value: request.text.clone() })!
			return
		}
		.agent_panel {
			window := active_workspace(mut r)!
			r.log_and_discard(Call{ op: .panels_task, window: window.clone() }, '')!
			panel := r.checked(Call{ op: .focus_agent_panel, window: window.clone() })!
			if panel.present {
				r.perform(Call{ op: .new_agent_thread, window: window.clone(), text: request.text.clone(), resources: panel.resources.clone() })!
			} else {
				r.ignore(Call{ op: .log_warning, text: 'zed://agent received but the AgentPanel is not registered (is `disable_ai` enabled?)'.to_owned() })!
			}
			return
		}
		.install_skill {
			window := active_workspace(mut r)!
			r.perform(Call{ op: .skill_creator, window: window.clone(), text: request.text.clone(), flag: true })!
			return
		}
		.dock_menu_action {
			r.perform(Call{ op: .dock_action, number: request.index })!
			return
		}
		.builtin_json_schema {
			window := active_workspace(mut r)!
			language := r.effect(Call{ op: .language_for_name, text: 'JSONC'.to_owned() })!
			lsp := r.checked(Call{ op: .lsp_store, window: window.clone() })!
			schema := r.checked(Call{ op: .schema_request, text: 'zed://schemas/${request.text}', resources: lsp.resources.clone() })!
			pretty := r.checked(Call{ op: .pretty_json, text: schema.text.clone(), other: 'Failed to parse JSON Schema'.to_owned(), third: 'Failed to serialize JSON Schema as JSON'.to_owned() })!
			buffer := r.checked(Call{ op: .create_buffer, window: window.clone(), resources: language.resources.clone(), flag: false })!
			r.perform(Call{ op: .buffer_insert, resources: buffer.resources.clone(), text: pretty.text.clone(), number: 0 })!
			r.perform(Call{ op: .buffer_insert, resources: buffer.resources.clone(), text: '// ${request.text} JSON Schema\n', number: 0 })!
			r.perform(Call{ op: .add_readonly_editor, window: window.clone(), resources: buffer.resources.clone(), flag: true, flag2: true })!
			return
		}
		.setting {
			window := active_workspace(mut r)!
			if request.optional_text.present {
				dispatch_action(mut r, &window, 'OpenSettingsAt'.to_owned(), request.optional_text.clone())!
			} else {
				dispatch_action(mut r, &window, 'OpenSettings'.to_owned(), Text{})!
			}
			return
		}
		.git_clone {
			window := active_workspace(mut r)!
			if !window.active {
				observer := r.checked(Call{ op: .observe_workspace, window: window.clone() })!
				for {
					r.perform(Call{ op: .next_watch, resources: observer.resources.clone() })!
					if r.flag(Call{ op: .window_active, window: window.clone() })! {
						r.perform(Call{ op: .unsubscribe, resources: observer.resources.clone() })!
						break
					}
				}
			}
			r.perform(Call{ op: .clone_and_open, window: window.clone(), text: request.text.clone(), other: 'ProjectPanel'.to_owned() })!
			return
		}
		.git_commit {
			opened := open_local_paths(mut r, request)!
			if opened.failure.len > 0 { return error(opened.failure.clone()) }
			repository := r.checked(Call{ op: .active_repository, window: opened.window.clone() })!
			if !repository.present {
				r.ignore(Call{ op: .log_error, text: 'no active repository found for commit view'.to_owned() })!
				return error('no active repository found')
			}
			r.perform(Call{ op: .commit_view, window: opened.window.clone(), resources: repository.resources.clone(), text: request.text.clone() })!
			return
		}
		.paths {}
	}
	if request.remote.kind != .local {
		options := r.checked(Call{ op: .open_options, request: request.clone() })!
		r.perform(Call{ op: .open_remote, request: request.clone(), strings: request.open_paths.clone(), resources: options.resources.clone() })!
		return
	}
	if request.open_paths.len > 0 || request.diff_paths.len > 0 {
		opened := open_local_paths(mut r, request)!
		if opened.failure.len > 0 {
			fail_to_open_window_async(mut r, env, opened.failure.clone())!
			return
		}
	}
	if request.channel_notes.len > 0 || request.join_channel.present {
		r.log_and_discard(Call{ op: .connect, flag: true }, '')!
		if request.join_channel.present {
			joined := r.effect(Call{ op: .join_channel, number: request.join_channel.value })!
			if joined.failure.len > 0 {
				fail_to_open_window_async(mut r, env, joined.failure.clone())!
				return
			}
		}
		workspace := r.effect(Call{ op: .active_or_new_workspace })!
		if workspace.failure.len > 0 {
			fail_to_open_window_async(mut r, env, workspace.failure.clone())!
			return
		}
		mut tickets := []int{}
		for note in request.channel_notes {
			tickets << r.begin(Call{ op: .channel_open, number: note.channel_id, text: note.heading.value.clone(), present: note.heading.present, window: workspace.window.clone() })!
		}
		for ticket in tickets {
			result := r.await_step(ticket, Number{})!
			if result.failure.len > 0 {
				r.ignore(Call{ op: .notify_workspace_error, resources: workspace.resources.clone(), text: result.failure.clone() })!
			}
		}
	}
}

pub fn authenticate(mut r Runner, env &Environment) ! {
	if stdout_is_a_pty(env) && env.impersonate_login {
		r.perform(Call{ op: .sign_in, flag: false })!
	} else if r.flag(Call{ op: .credentials })! {
		r.perform(Call{ op: .sign_in, flag: true })!
	}
}
