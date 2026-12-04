// SPDX-License-Identifier: GPL-3.0-or-later
module zedbootstrap

pub fn stdout_is_a_pty(env &Environment) bool {
	return !env.force_cli_present && env.stdout_terminal
}

pub fn build_application(mut r Runner, env &Environment) !Reply {
	return r.checked(Call{ op: .build_application, flag: env.experimental_a11y })
}

pub fn init_paths(mut r Runner, paths &Paths) ![]DirectoryError {
	mut failures := []DirectoryError{}
	for path in [paths.config.clone(), paths.extensions.clone(), paths.languages.clone(),
		paths.debug_adapters.clone(), paths.database.clone(), paths.logs.clone(),
		paths.temporary.clone(), paths.hang_traces.clone()] {
		created := r.effect(Call{ op: .create_directory, text: path.clone(), flag: true })!
		if created.failure.len > 0 {
			mut found := -1
			for i in 0 .. failures.len {
				if failures[i].kind == created.text {
					found = i
					break
				}
			}
			if found >= 0 {
				failures[found].paths << path.clone()
			} else {
				failures << DirectoryError{ kind: created.text.clone(), paths: [path.clone()] }
			}
		}
	}
	return failures
}

pub fn files_not_created_on_launch(mut r Runner, env &Environment, errors &[]DirectoryError) ! {
	mut details := []string{}
	for failure in *errors {
		if failure.paths.len == 0 { continue }
		mut message := if failure.paths.len == 1 {
			'${failure.kind} when creating directory ${failure.paths[0]}'
		} else {
			'${failure.kind} when creating directories ${failure.paths}'
		}
		if env.platform != .windows && failure.kind == 'PermissionDenied' {
			message += '\n\nConsider using chown and chmod tools for altering the directories permissions if your user has corresponding rights.\nFor example, `sudo chown $(whoami):staff ~/.config` and `chmod +uwrx ~/.config`'
		}
		details << message
	}
	text := details.join('\n\n')
	r.ignore(Call{ op: .print_stderr, text: 'Zed failed to launch: ${text}' })!
	discard_reply(build_application(mut r, env)!)
	opened := r.effect(Call{ op: .critical_window_prompt, text: 'Zed failed to launch'.to_owned(), other: text.clone(), strings: ['Exit'.to_owned()], flag: true })!
	if opened.failure.len > 0 {
		fail_to_open_window(mut r, env, 'Zed failed to launch: ${text}')!
	} else {
		r.perform(Call{ op: .quit })!
	}
}

pub fn fail_to_open_window_async(mut r Runner, env &Environment, message string) ! {
	fail_to_open_window(mut r, env, message)!
}

pub fn fail_to_open_window(mut r Runner, env &Environment, message string) ! {
	details := '${message}. See https://zed.dev/docs/linux for troubleshooting steps.'
	r.ignore(Call{ op: .print_stderr, text: 'Zed failed to open a window: ${details}' })!
	if env.platform in [.linux, .freebsd] {
		proxy := r.effect(Call{ op: .notification_proxy })!
		if proxy.failure.len == 0 {
			r.ignore(Call{ op: .desktop_notification, text: 'dev.zed.Oops'.to_owned(), other: 'Zed failed to launch'.to_owned(), third: details, strings: ['dialog-question-symbolic'.to_owned()], flag: true, resources: proxy.resources.clone() })!
		}
	}
	r.perform(Call{ op: .quit, number: 1 })!
}

pub fn system_id(mut r Runner) !IdType {
	stored := r.effect(Call{ op: .read_kvp, text: 'system_id'.to_owned(), flag: true })!
	if stored.failure.len == 0 && stored.present { return IdType{ value: stored.text.clone() } }
	id := r.checked(Call{ op: .uuid })!
	r.perform(Call{ op: .write_kvp, text: 'system_id'.to_owned(), other: id.text.clone(), flag: true })!
	return IdType{ is_new: true, value: id.text.clone() }
}

pub fn installation_id(mut r Runner) !IdType {
	legacy := r.effect(Call{ op: .read_kvp, text: 'device_id'.to_owned() })!
	if legacy.failure.len == 0 && legacy.present {
		r.perform(Call{ op: .write_kvp, text: 'installation_id'.to_owned(), other: legacy.text.clone() })!
		r.perform(Call{ op: .delete_kvp, text: 'device_id'.to_owned() })!
		return IdType{ value: legacy.text.clone() }
	}
	stored := r.effect(Call{ op: .read_kvp, text: 'installation_id'.to_owned() })!
	if stored.failure.len == 0 && stored.present { return IdType{ value: stored.text.clone() } }
	id := r.checked(Call{ op: .uuid })!
	r.perform(Call{ op: .write_kvp, text: 'installation_id'.to_owned(), other: id.text.clone() })!
	return IdType{ is_new: true, value: id.text.clone() }
}

pub fn parse_url_arg(mut r Runner, arg string) !string {
	canonical := r.effect(Call{ op: .canonicalize, text: arg.clone() })!
	if canonical.failure.len == 0 { return 'file://${canonical.text}' }
	if arg.starts_with('file://') || arg.starts_with('zed://') || arg.starts_with('zed-cli://') || arg.starts_with('ssh://') {
		return arg
	}
	if r.present(Call{ op: .parse_zed_link, text: arg.clone() })! { return arg }
	return 'file://${arg}'
}

pub fn check_for_conpty_dll(mut r Runner) ! {
	loaded := r.effect(Call{ op: .load_library, text: 'conpty.dll'.to_owned() })!
	if loaded.failure.len == 0 {
		r.log_and_discard(Call{ op: .free_library, resources: loaded.resources.clone() }, 'Failed to free conpty.dll: ')!
	} else {
		r.ignore(Call{ op: .log_warning, text: 'Failed to load conpty.dll. Terminal will work with reduced functionality.'.to_owned() })!
	}
}
