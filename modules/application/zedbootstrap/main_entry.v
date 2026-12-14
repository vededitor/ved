// SPDX-License-Identifier: GPL-3.0-or-later
module zedbootstrap

fn initialize(mut r Runner, name string) ! { r.perform(Call{ op: .initialize, text: name })! }

fn initialize_sequence(mut r Runner, names []string) ! {
	for name in names { initialize(mut r, name.clone())! }
}

pub fn main_entry(mut r Runner, env &Environment, input_args &Args) !Outcome {
	assert env.app_name.to_lower() == env.binary_name.to_lower()
	startup := r.checked(Call{ op: .process_start })!
	helper := r.checked(Call{ op: .sandbox_launcher })!
	if helper.flag { return Outcome{ exited: true } }
	if env.platform == .linux {
		hidden := r.checked(Call{ op: .sandbox_linux })!
		if hidden.flag { return Outcome{ exited: true } }
	}
	if env.platform != .windows { r.checked(Call{ op: .prevent_root })! }
	parsed := r.checked(Call{ op: .parse_args, job: JobSpec{ args: input_args.clone() }, text: 'zed'.to_owned(), number: 100, flag: true })!
	args := parsed.args.clone()
	if env.platform != .windows && args.askpass.present {
		r.perform(Call{ op: .askpass, text: args.askpass.value.clone() })!
		return Outcome{ exited: true }
	}
	if args.crash_handler.present {
		r.perform(Call{ op: .crash_server, text: args.crash_handler.value.clone(), other: env.paths.logs.clone() })!
		return Outcome{ exited: true }
	}
	if env.platform == .windows && args.record_etw_trace {
		if !args.etw_socket.present {
			r.ignore(Call{ op: .print_stderr, text: '--etw-socket is required for --record-etw-trace'.to_owned() })!
			return Outcome{ exited: true, exit_code: 1 }
		}
		recorded := r.effect(Call{ op: .record_etw, text: args.etw_socket.value.clone(), number: args.etw_zed_pid.value, present: args.etw_zed_pid.present })!
		if recorded.failure.len > 0 {
			r.ignore(Call{ op: .print_stderr, text: 'ETW trace recording failed: ${recorded.failure}' })!
			return Outcome{ exited: true, exit_code: 1 }
		}
		return Outcome{ exited: true }
	}
	if env.platform == .windows && !env.debug && args.foreground {
		r.ignore(Call{ op: .attach_console })!
	}
	if args.printenv {
		r.perform(Call{ op: .print_environment })!
		return Outcome{ exited: true }
	}
	if args.dump_all_actions { return Outcome{ exited: true, text: dump_all_gpui_actions(mut r)! } }
	mut restart := []string{}
	if args.user_data_dir.present {
		directory := r.checked(Call{ op: .custom_data_dir, text: args.user_data_dir.value.clone() })!
		restart = ['--user-data-dir'.to_owned(), directory.text.clone()]
	}
	if env.platform == .windows {
		cli := r.effect(Call{ op: .zed_cli_path })!
		if cli.failure.len == 0 {
			r.perform(Call{ op: .set_askpass_program, text: cli.text.clone() })!
		} else {
			r.ignore(Call{ op: .print_stderr, text: 'Error: ${cli.failure}' })!
			if env.bundled { return Outcome{ exited: true, exit_code: 1 } }
		}
	}
	errors := init_paths(mut r, &env.paths)!
	if errors.len > 0 {
		files_not_created_on_launch(mut r, env, &errors)!
		return Outcome{ exited: true }
	}
	r.perform(Call{ op: .init_log })!
	r.perform(Call{ op: .force_cli_environment, flag: env.force_cli_present })!
	if stdout_is_a_pty(env) {
		r.perform(Call{ op: .log_stdout })!
	} else {
		logged := r.effect(Call{ op: .log_file, text: env.paths.log_file.clone(), other: env.paths.old_log_file.clone() })!
		if logged.failure.len > 0 {
			r.ignore(Call{ op: .print_stderr, text: 'Could not open log file: ${logged.failure}... Defaulting to stdout' })!
			r.perform(Call{ op: .log_stdout })!
		}
	}
	r.perform(Call{ op: .trace_init })!
	if env.platform != .windows { r.logged(Call{ op: .increase_open_limit }, '')! }
	version := r.checked(Call{ op: .app_version, text: env.version.clone(), other: env.build_id.value.clone(), third: env.commit_sha.value.clone(), present: env.build_id.present, flag: env.commit_sha.present })!
	if args.system_specs {
		specs := r.checked(Call{ op: .system_specs, job: JobSpec{ environment: env.clone() }, text: version.version.display.clone() })!
		r.perform(Call{ op: .print_stdout, text: 'Zed System Specs (from CLI):\n${specs.text}' })!
		return Outcome{ exited: true }
	}
	threads := if env.available_parallelism == 0 {
		u32(1)
	} else {
		(env.available_parallelism + 1) / 2
	}
	r.perform(Call{ op: .thread_pool, number: u64(threads), numbers: [u64(10 * 1024 * 1024)], text: 'RayonWorker'.to_owned() })!
	sha := short_sha(&env.commit_sha)
	r.ignore(Call{ op: .log_info, text: '========== starting zed version ${version.version.display}, sha ${sha} ==========' })!
	if env.platform == .windows { check_for_conpty_dll(mut r)! }
	discard_reply(build_application(mut r, env)!)
	r.perform(Call{ op: .application_assets })!
	r.perform(Call{ op: .restart_arguments, strings: restart })!
	r.perform(Call{ op: .database_new })!
	system_ticket := r.begin(Call{ op: .local_task, job: JobSpec{ kind: .system_id }, flag: true })!
	installation_ticket := r.begin(Call{ op: .local_task, job: JobSpec{ kind: .installation_id }, flag: true })!
	listener := r.checked(Call{ op: .listener_new })!
	if !env.stateless && env.release_channel != .dev {
		single := r.checked(Call{ op: .single_instance, text: env.platform.str(), job: JobSpec{ args: args.clone() }, resources: listener.resources.clone() })!
		if !single.flag {
			r.perform(Call{ op: .print_stdout, text: 'zed is already running'.to_owned() })!
			return Outcome{ exited: true }
		}
	}
	session_id := r.checked(Call{ op: .uuid })!
	session_ticket := r.begin(Call{ op: .session_new, text: session_id.text.clone() })!
	crash_policy := r.checked(Call{ op: .crash_policy, number: u64(env.release_channel) })!
	mut crash_ticket := -1
	if crash_policy.flag {
		crash_ticket = r.begin(Call{
			op:      .crash_init
			text:    session_id.text.clone()
			other:   '${version.version.major}.${version.version.minor}.${version.version.patch}'
			third:   'zed'.to_owned()
			strings: [
				env.channel_name.clone(),
				if env.commit_sha.present {
					env.commit_sha.value.clone()
				} else {
					'no sha'.to_owned()
				},
				env.paths.temporary.clone(),
			]
			flag:    true
		})!
	} else {
		r.perform(Call{ op: .force_backtrace })!
	}
	initialize(mut r, 'GitHostingProviderRegistry::new'.to_owned())!
	mut git_path := Text{}
	if env.platform == .macos && env.bundled {
		git := r.logged(Call{ op: .auxiliary_git }, 'could not find git binary path: ')!
		if git.failure.len == 0 {
			git_path = Text{ present: true, value: git.text.clone() }
			r.ignore(Call{ op: .log_info, text: 'Using git binary path: ${git.text}' })!
		}
	}
	r.perform(Call{ op: .filesystem_new, text: git_path.value.clone(), present: git_path.present })!
	keymap := r.checked(Call{ op: .watch_config, text: env.paths.keymap.clone() })!
	initialize(mut r, 'shell_environment_channel'.to_owned())!
	if !stdout_is_a_pty(env) {
		schedule(mut r, .shell_environment, env, &Settings{}, OpenRequest{})!
	} else {
		r.ignore(Call{ op: .signal_shell_ready, flag: false })!
	}
	r.perform(Call{ op: .register_handler, handler: .open_urls, resources: listener.resources.clone() })!
	r.perform(Call{ op: .register_handler, handler: .reopen })!
	r.perform(Call{ op: .enter_application })!
	initialize(mut r, 'AppDatabase::set_global'.to_owned())!
	trusted := r.logged(Call{ op: .trusted_worktrees }, 'Failed to do initial trusted worktrees fetch: ')!
	r.perform(Call{ op: .initialize_trusted, resources: trusted.resources.clone(), flag: trusted.failure.len == 0 })!
	initialize_sequence(mut r, ['menu::init'.to_owned(), 'zed_actions::init'.to_owned(),
		'release_channel::init'.to_owned(), 'gpui_tokio::init'.to_owned()])!
	if env.commit_sha.present { initialize(mut r, 'AppCommitSha::set_global'.to_owned())! }
	initialize_sequence(mut r, ['settings::init'.to_owned(), 'zlog_settings::init'.to_owned(),
		'zed::watch_settings_files'.to_owned()])!
	r.perform(Call{ op: .initialize, text: 'handle_keymap_file_changes'.to_owned(), resources: keymap.resources.clone() })!
	network_reply := r.checked(Call{ op: .current_settings })!
	network_settings := network_reply.settings.clone()
	agent := 'Zed/${version.version.display} (${env.os_name}; ${env.arch})'
	http := r.checked(Call{ op: .http_client, text: agent, other: network_settings.proxy_url.value.clone(), present: network_settings.proxy_url.present })!
	r.perform(Call{ op: .set_http_client, resources: http.resources.clone() })!
	initialize_sequence(mut r, ['Fs::set_global'.to_owned(),
		'GitHostingProviderRegistry::set_global'.to_owned(), 'git_hosting_providers::init'.to_owned(),
		'OpenListener::set_global'.to_owned(), 'extension::init'.to_owned(),
		'Client::production'.to_owned(), 'Client::set_http_client'.to_owned()])!
	r.perform(Call{ op: .languages_new })!
	r.perform(Call{ op: .language_download_dir, text: env.paths.languages.clone() })!
	r.perform(Call{ op: .register_handler, handler: .node_settings })!
	r.perform(Call{ op: .register_handler, handler: .scrollbars })!
	r.perform(Call{ op: .node_runtime })!
	initialize_sequence(mut r, ['debug_adapter_extension::init'.to_owned(),
		'languages::init'.to_owned()])!
	r.perform(Call{ op: .user_store })!
	r.perform(Call{ op: .workspace_store })!
	r.perform(Call{ op: .register_lsp_access, flag: true })!
	initialize_sequence(mut r, ['language_extension::init'.to_owned(), 'Client::set_global'.to_owned(),
		'zed::init'.to_owned()])!
	if env.platform == .macos { initialize(mut r, 'zed::move_to_applications::init'.to_owned())! }
	initialize_sequence(mut r, ['Project::init'.to_owned(), 'debugger_ui::init'.to_owned(),
		'debugger_tools::init'.to_owned(), 'client::init'.to_owned(),
		'FeatureFlagStore::init'.to_owned()])!
	system := r.await_step(system_ticket, Number{})!
	installation := r.await_step(installation_ticket, Number{})!
	session := r.await_step(session_ticket, Number{})!
	if session.failure.len > 0 { return error(session.failure.clone()) }
	r.perform(Call{ op: .start_telemetry, text: system.id.value.clone(), other: installation.id.value.clone(), third: session_id.text.clone(), present: system.failure.len == 0, flag: installation.failure.len == 0 })!
	r.perform(Call{ op: .register_handler, handler: .private_user_info })!
	new_install := installation.failure.len == 0 && installation.id.is_new
	if system.failure.len == 0 && installation.failure.len == 0 {
		if system.id.is_new && installation.id.is_new {
			r.perform(Call{ op: .telemetry_event, text: 'App First Opened'.to_owned() })!
			r.perform(Call{ op: .telemetry_event, text: 'App First Opened For Release Channel'.to_owned() })!
		} else if installation.id.is_new {
			r.perform(Call{ op: .telemetry_event, text: 'App First Opened For Release Channel'.to_owned() })!
		} else {
			r.perform(Call{ op: .telemetry_event, text: 'App Opened'.to_owned() })!
		}
	}
	initialize_sequence(mut r, ['AppSession::new'.to_owned(), 'AppState::set_global'.to_owned(),
		'watcher_debug::init'.to_owned(), 'auto_update::init'.to_owned(),
		'dap_adapters::init'.to_owned(), 'auto_update_ui::init'.to_owned(),
		'reliability::init'.to_owned(), 'extension_host::init'.to_owned(),
		'theme_settings::init'.to_owned(), 'eager_load_active_theme_and_icon_theme'.to_owned(),
		'theme_extension::init'.to_owned(), 'command_palette::init'.to_owned()])!
	settings_reply := r.checked(Call{ op: .current_settings })!
	settings := settings_reply.settings.clone()
	r.perform(Call{ op: .initialize, text: 'copilot_chat::init'.to_owned(), other: settings.enterprise_uri.value.clone(), present: settings.enterprise_uri.present })!
	initialize_sequence(mut r, ['copilot_ui::init'.to_owned(), 'language_model::init'.to_owned(),
		'RefreshLlmTokenListener::register'.to_owned(), 'language_models::init'.to_owned(),
		'acp_tools::init'.to_owned(), 'zed::telemetry_log::init'.to_owned(),
		'zed::remote_debug::init'.to_owned(), 'edit_prediction_ui::init'.to_owned(),
		'web_search::init'.to_owned(), 'web_search_providers::init'.to_owned(),
		'snippet_provider::init'.to_owned(), 'edit_prediction_registry::init'.to_owned()])!
	r.perform(Call{ op: .initialize, text: 'PromptBuilder::load'.to_owned(), flag: stdout_is_a_pty(env) })!
	initialize(mut r, 'AgentRegistryStore::init_global'.to_owned())!
	r.perform(Call{ op: .initialize, text: 'agent_ui::init'.to_owned(), flag: new_install, flag2: false })!
	initialize_sequence(mut r, ['zed::watch_user_agents_md'.to_owned(), 'repl::init'.to_owned(),
		'recent_projects::init'.to_owned(), 'dev_container::init'.to_owned()])!
	load_embedded_fonts(mut r)!
	if env.platform == .linux { prewarm_fonts(mut r, &settings)! }
	initialize_editor_components(mut r, env, startup.number)!
	r.perform(Call{ op: .register_handler, handler: .settings })!
	r.perform(Call{ op: .set_language_theme, text: settings.theme_name.clone() })!
	r.perform(Call{ op: .register_handler, handler: .theme })!
	r.perform(Call{ op: .telemetry_event, text: 'Settings Changed'.to_owned(), other: 'theme'.to_owned(), third: settings.theme_name.clone() })!
	r.perform(Call{ op: .telemetry_event, text: 'Settings Changed'.to_owned(), other: 'keymap'.to_owned(), third: settings.keymap_name.clone() })!
	r.perform(Call{ op: .schedule_native, target: .flush_telemetry })!
	schedule(mut r, .load_themes, env, &settings, OpenRequest{})!
	schedule(mut r, .watch_themes, env, &settings, OpenRequest{})!
	if env.debug { schedule(mut r, .watch_languages, env, &settings, OpenRequest{})! }
	r.perform(Call{ op: .menus })!
	if crash_ticket >= 0 {
		crash := r.poll_once(crash_ticket)!
		if crash.ready {
			r.perform(Call{ op: .set_crash_handler, resources: crash.resources.clone() })!
		} else {
			r.perform(Call{ op: .schedule_native, target: .set_crash_handler, resources: r.pending_resources(crash_ticket) })!
			r.detach_pending(crash_ticket)!
		}
	}
	initialize(mut r, 'initialize_workspace'.to_owned())!
	r.perform(Call{ op: .activate, flag: true })!
	schedule(mut r, .authenticate, env, &settings, OpenRequest{})!
	latest := r.checked(Call{ op: .current_settings })!
	initialize_open_stream(mut r, env, &args, &latest.settings, &listener)!
	return Outcome{ application_started: true }
}

fn short_sha(sha &Text) string {
	if !sha.present { return 'unknown'.to_owned() }
	runes := sha.value.runes()
	count := if runes.len < 7 { runes.len } else { 7 }
	return runes[..count].string()
}
