// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

// zed.rs:189. Registrations retain the source platform and stdout conditions.
pub fn init(mut cx AppContext) {
	define_builtin_action_types(mut cx)
	if cx.platform == 'macos' {
		for action in ['zed::Hide', 'zed::HideOthers', 'zed::ShowAll'] {
			register_global_action(action, mut cx)
		}
	}
	register_global_action('zed::Quit', mut cx)
	register_global_action('workspace::RestoreBanner', mut cx)
	cx.workspace_runtime.panic_flag_observer = true
	cx.emit(HostRequest{
		operation: 'feature_flags.observe'
		text:      'PanicFeatureFlag'
		data:      {
			'handler': 'on_panic_feature_flag'
		}
	})
	// Avoid actions for a log file that does not exist when stdout is a pty.
	if !cx.workspace_runtime.stdout_is_a_pty {
		register_global_action('workspace::OpenLog', mut cx)
		register_global_action('workspace::RevealLogInFileManager', mut cx)
	}
	for action in ['zed::OpenLicenses', 'zed::OpenKeymapFile', 'zed::OpenSettingsFile',
		'zed::OpenAccountSettings', 'zed::OpenTasks', 'zed::OpenDebugTasks',
		'zed::ShowDefaultSemanticTokenRules', 'zed::OpenDefaultSettings', 'zed::OpenDefaultKeymap',
		'zed::About'] {
		register_global_action(action, mut cx)
	}
}

fn register_global_action(action string, mut cx AppContext) {
	cx.workspace_runtime.global_actions << action.clone()
	cx.emit(HostRequest{
		operation: 'app.register_action'
		text:      action.clone()
		data:      {
			'handler': 'dispatch_global_action'
		}
	})
}

pub fn on_panic_feature_flag(enabled bool, mut cx AppContext) {
	if !cx.workspace_runtime.panic_flag_observer || cx.workspace_runtime.panic_actions_added || !enabled {
		return
	}
	cx.workspace_runtime.panic_actions_added = true
	register_global_action('zed::TestPanic', mut cx)
	register_global_action('zed::TestCrash', mut cx)
}

// zed.rs:210. The deliberately invalid native puts call is an explicit ABI
// adapter, not an unsafe pointer cast in the ownership-checked V translation.
pub fn request_puts_crash(mut cx AppContext) {
	cx.emit(HostRequest{
		operation: 'native.puts_invalid_pointer'
		data:      {
			'address':       '0xabad1d3a'
			'argument_type': 'const i8*'
		}
	})
}

pub fn dispatch_global_action(action string, mut cx AppContext) Task {
	if action !in cx.workspace_runtime.global_actions {
		return cx.failed_task('Global action is not registered: ${action}')
	}
	match action {
		'zed::Quit' { return quit(mut cx) }
		'zed::About' { return open_about_window(mut cx) }
		'zed::Hide', 'zed::HideOthers', 'zed::ShowAll' {
			operation := match action {
				'zed::Hide' { 'app.hide' }
				'zed::HideOthers' { 'app.hide_other_apps' }
				else { 'app.unhide_other_apps' }
			}
			cx.emit(HostRequest{ operation: operation })
			return cx.ready_task(HostUnit{})
		}
		'workspace::RestoreBanner' {
			cx.emit(HostRequest{ operation: 'title_bar.restore_banner' })
			return cx.ready_task(HostUnit{})
		}
		'zed::TestPanic' {
			// The source debug action is intentionally fatal. Its host request
			// retains the exact message and is never executed by the example.
			cx.emit(HostRequest{ operation: 'native.panic', text: 'Ran the TestPanic action' })
			return cx.ready_task(HostUnit{})
		}
		'zed::TestCrash' {
			request_puts_crash(mut cx)
			return cx.ready_task(HostUnit{})
		}
		'workspace::RevealLogInFileManager' {
			cx.emit(HostRequest{ operation: 'app.reveal_path', path: cx.log_file.clone() })
			return cx.ready_task(HostUnit{})
		}
		else {}
	}
	task := cx.new_task()
	request_id := cx.request(HostRequest{ operation: 'workspace.with_active_or_new' })
	cx.workspace_runtime.global_action_tasks[task.id] = GlobalActionPending{ task: task, request_id: request_id, action: action.clone(), phase: 'workspace' }
	return task
}

fn global_file_action(workspace_id u64, window_id u64, action string, mut cx AppContext) ! {
	match action {
		'workspace::OpenLog' { cx.ignore_task(open_log_file(workspace_id, window_id, mut cx)) }
		'zed::OpenLicenses' {
			text := cx.asset('licenses.md')!
			cx.detach_task(open_bundled_file(workspace_id, text, 'Open Source License Attribution', 'Markdown', window_id, mut cx), 'opening bundled licenses')
		}
		'zed::ShowDefaultSemanticTokenRules', 'zed::OpenDefaultSettings', 'zed::OpenDefaultKeymap' {
			asset := match action {
				'zed::ShowDefaultSemanticTokenRules' { 'default_semantic_token_rules' }
				'zed::OpenDefaultSettings' { 'default_settings' }
				else { 'default_keymap' }
			}
			title := match action {
				'zed::ShowDefaultSemanticTokenRules' { 'Default Semantic Token Rules' }
				'zed::OpenDefaultSettings' { 'Default Settings' }
				else { 'Default Key Bindings' }
			}
			language := if action == 'zed::ShowDefaultSemanticTokenRules' {
				'JSONC'
			} else {
				'JSON'
			}
			text := cx.asset(asset)!
			cx.detach_task(open_bundled_file(workspace_id, text, title, language, window_id, mut cx), 'opening bundled configuration')
		}
		'zed::OpenKeymapFile', 'zed::OpenSettingsFile', 'zed::OpenTasks', 'zed::OpenDebugTasks' {
			path_key := match action {
				'zed::OpenKeymapFile' { 'keymap_file' }
				'zed::OpenSettingsFile' { 'settings_file' }
				'zed::OpenTasks' { 'tasks_file' }
				else { 'debug_scenarios_file' }
			}
			content_key := match action {
				'zed::OpenKeymapFile' { 'initial_keymap_content' }
				'zed::OpenSettingsFile' { 'initial_user_settings_content' }
				'zed::OpenTasks' { 'initial_tasks_content' }
				else { 'initial_debug_tasks_content' }
			}
			path := (cx.paths[path_key] or { return error('Native path is not supplied: ${path_key}') }).clone()
			contents := cx.asset(content_key)!
			cx.detach_task(open_settings_file(path, contents, window_id, mut cx), 'opening settings file')
		}
		else { return error('No file action callback for ${action}') }
	}
}

fn advance_global_actions(mut cx AppContext) bool {
	mut progressed := false
	for id in cx.workspace_runtime.global_action_tasks.keys() {
		mut pending := cx.workspace_runtime.global_action_tasks[id].clone()
		reply := cx.take_reply(pending.request_id) or { continue }
		progressed = true
		if !reply.ok {
			cx.fail_task(pending.task, reply.error.clone())
			cx.workspace_runtime.global_action_tasks.delete(id)
			continue
		}
		if pending.phase == 'account_url' {
			if reply.value is HostText {
				cx.emit(HostRequest{ operation: 'app.open_url', text: reply.value.value.clone() })
				cx.finish_task(pending.task, HostUnit{})
			} else {
				cx.fail_task(pending.task, 'Account URL adapter returned an incompatible result')
			}
			cx.workspace_runtime.global_action_tasks.delete(id)
			continue
		}
		if reply.value is HostId {
			workspace := cx.workspace(reply.value.value) or {
				cx.fail_task(pending.task, err.msg())
				cx.workspace_runtime.global_action_tasks.delete(id)
				continue
			}
			if pending.action == 'zed::OpenAccountSettings' {
				pending.phase = 'account_url'
				pending.request_id = cx.request(HostRequest{ operation: 'zed_urls.account_url', workspace_id: workspace.id, window_id: workspace.window_id })
				cx.workspace_runtime.global_action_tasks[id] = pending.clone()
				continue
			}
			global_file_action(workspace.id, workspace.window_id, pending.action.clone(), mut cx) or {
				cx.fail_task(pending.task, err.msg())
				cx.workspace_runtime.global_action_tasks.delete(id)
				continue
			}
			cx.finish_task(pending.task, HostUnit{})
		} else {
			cx.fail_task(pending.task, 'Workspace adapter returned an incompatible result')
		}
		cx.workspace_runtime.global_action_tasks.delete(id)
	}
	return progressed
}
