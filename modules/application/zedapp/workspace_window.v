// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

// zed.rs:332. The returned identity owns the native subscription. As in Rust
// assignment, the new binding is evaluated before the previous one is dropped.
pub fn bind_on_window_closed(mut cx AppContext) ?u64 {
	if cx.platform == 'macos' && cx.settings.on_last_window_closed != 'quit_app' {
		return none
	}
	id := cx.alloc_id()
	cx.emit(HostRequest{ operation: 'app.on_window_closed', subject_id: id, text: 'quit_when_no_windows' })
	return id
}

pub fn on_workspace_settings_changed(mut cx AppContext) {
	if cx.workspace_runtime.settings_observer {
		previous_subscription := cx.workspace_runtime.on_close_subscription
		next_subscription := bind_on_window_closed(mut cx)
		if previous := previous_subscription {
			cx.emit(HostRequest{ operation: 'subscription.release', subject_id: previous })
		}
		cx.workspace_runtime.on_close_subscription = next_subscription
	}
	for observer in cx.workspace_runtime.agent_settings_observers.clone() {
		if !workspace_window_alive(observer.workspace_id, observer.window_id, &cx) { continue }
		task := ensure_agent_panel_for_workspace(observer.workspace_id, none, observer.window_id, mut cx)
		cx.detach_task(task, 'refreshing the agent panel')
	}
}

// zed.rs:356. The native image decoder may be asynchronous at the adapter
// boundary, so callers receive a task that resolves to the complete options.
// The shared image result, including a failed decode, is cached once per app.
pub fn build_window_options(display_uuid ?string, mut cx AppContext) Task {
	mut display_id := ?u64(none)
	if desired := display_uuid {
		for display in cx.workspace_runtime.displays {
			if actual := display.uuid {
				if actual.to_lower() == desired.to_lower() {
					display_id = display.id
					break
				}
			}
		}
	}
	mut decorations := cx.settings.window_decorations.clone()
	if value := cx.environment['ZED_WINDOW_DECORATIONS'] {
		if value == 'server' || value == 'client' { decorations = value.clone() }
	}
	options := WindowOptions{
		titlebar:               WindowTitlebarOptions{ appears_transparent: true, traffic_light_x: 9, traffic_light_y: 9 }
		focus:                  false
		show:                   false
		kind:                   'normal'
		is_movable:             true
		// AppKit must not delay our custom titlebar's drag handling.
		app_owns_titlebar_drag: true
		display_id:             display_id
		window_background:      cx.settings.window_background.clone()
		app_id:                 cx.app_id.clone()
		window_decorations:     decorations
		minimum_width:          360
		minimum_height:         240
		tabbing_identifier:     if cx.settings.use_system_window_tabs {
			?string('zed')
		} else {
			none
		}
		use_display_p3:         cx.settings.use_display_p3
	}
	if cx.platform !in ['linux', 'freebsd'] {
		return cx.ready_task(HostWindowOptions{ value: options })
	}
	if cx.workspace_runtime.app_icon_initialized && cx.workspace_runtime.app_icon_request == none {
		mut cached := options.clone()
		cached.icon = cx.workspace_runtime.app_icon
		return cx.ready_task(HostWindowOptions{ value: cached })
	}
	if !cx.workspace_runtime.app_icon_initialized {
		cx.workspace_runtime.app_icon_initialized = true
		cx.workspace_runtime.app_icon_request = cx.request(HostRequest{
			operation: 'assets.decode_app_icon'
			path:      'OUT_DIR/app_icon.png'
			flags:     {
				'guess_format': true
				'rgba':         true
			}
		})
	}
	task := cx.new_task()
	cx.workspace_runtime.window_options_pending[task.id] = WindowOptionsPending{ task: task, options: options }
	return task
}

fn advance_window_options(mut cx AppContext) bool {
	request_id := cx.workspace_runtime.app_icon_request or { return false }
	reply := cx.take_reply(request_id) or { return false }
	cx.workspace_runtime.app_icon_request = none
	if reply.ok {
		if reply.value is HostId {
			cx.workspace_runtime.app_icon = reply.value.value
		} else {
			cx.errors << 'Unable to decode the built-in application icon: incompatible native result'
		}
	} else {
		// Decode is checked by build.rs upstream; retain the log-and-None
		// fallback instead of retrying an already initialized lazy value.
		cx.errors << reply.error.clone()
	}
	for id in cx.workspace_runtime.window_options_pending.keys() {
		mut pending := cx.workspace_runtime.window_options_pending[id].clone()
		pending.options.icon = cx.workspace_runtime.app_icon
		cx.finish_task(pending.task, HostWindowOptions{ value: pending.options.clone() })
		cx.workspace_runtime.window_options_pending.delete(id)
	}
	return true
}

// zed.rs:664/695. The platform-specific failure messages and prompt answer
// branches remain local; starting the native watcher is an external operation.
pub fn initialize_file_watcher(fs_id u64, workspace_id u64, window_id u64, mut cx AppContext) {
	if cx.platform !in ['linux', 'freebsd', 'windows'] { return }
	request_id := cx.request(HostRequest{ operation: 'fs.start_native_watcher', fs_id: fs_id, workspace_id: workspace_id, window_id: window_id })
	cx.workspace_runtime.file_watchers[request_id] = FileWatcherPending{ request_id: request_id, workspace_id: workspace_id, window_id: window_id, platform: cx.platform.clone() }
}

fn advance_file_watchers(mut cx AppContext) bool {
	mut progressed := false
	for id in cx.workspace_runtime.file_watchers.keys() {
		reply := cx.take_reply(id) or { continue }
		pending := cx.workspace_runtime.file_watchers[id].clone()
		cx.workspace_runtime.file_watchers.delete(id)
		progressed = true
		if reply.ok { continue }
		if !workspace_window_alive(pending.workspace_id, pending.window_id, &cx) { continue }
		windows := pending.platform == 'windows'
		message := if windows {
			'ReadDirectoryChangesW initialization failed: ${reply.error}\n\nThis may occur on network filesystems and WSL paths. For troubleshooting see: https://zed.dev/docs/windows\n'
		} else {
			'inotify_init returned ${reply.error}\n\nThis may be due to system-wide limits on inotify instances. For troubleshooting see: https://zed.dev/docs/linux\n'
		}
		prompt := cx.request(HostRequest{
			operation:    'window.prompt'
			workspace_id: pending.workspace_id
			window_id:    pending.window_id
			title:        if windows {
				'Could not start ReadDirectoryChangesW'
			} else {
				'Could not start inotify'
			}
			text:         message
			arguments:    ['Troubleshoot and Quit']
			data:         {
				'level': 'critical'
			}
		})
		cx.workspace_runtime.prompts[prompt] = PromptPending{
			request_id: prompt
			window_id:  pending.window_id
			answer:     0
			open_url:   if windows {
				'https://zed.dev/docs/windows'
			} else {
				'https://zed.dev/docs/linux#could-not-start-inotify'
			}
		}
	}
	return progressed
}

// zed.rs:724. Presence of the environment override is sufficient; its value is
// deliberately not parsed as a boolean.
pub fn show_software_emulation_warning_if_needed(specs GpuSpecs, workspace_id u64, window_id u64, mut cx AppContext) {
	if !specs.is_software_emulated || 'ZED_ALLOW_EMULATED_GPU' in cx.environment { return }
	windows := cx.platform == 'windows'
	graphics_api := if windows { 'DirectX' } else { 'Vulkan' }
	platform_docs_url := if windows {
		'https://zed.dev/docs/windows'
	} else {
		'https://zed.dev/docs/linux'
	}
	open_url := if windows {
		'https://zed.dev/docs/windows'
	} else {
		'https://zed.dev/docs/linux#zed-fails-to-open-windows'
	}
	message := 'Zed uses ${graphics_api} for rendering and requires a compatible GPU.\n\nCurrently you are using a software emulated GPU (${specs.device_name}) which\nwill result in awful performance.\n\nFor troubleshooting see: ${platform_docs_url}\nSet ZED_ALLOW_EMULATED_GPU=1 env var to permanently override.\n'
	request_id := cx.request(HostRequest{
		operation:    'window.prompt'
		workspace_id: workspace_id
		window_id:    window_id
		title:        'Unsupported GPU'
		text:         message
		arguments:    [
			'Skip',
			'Troubleshoot and Quit',
		]
		data:         {
			'level': 'critical'
		}
	})
	cx.workspace_runtime.prompts[request_id] = PromptPending{ request_id: request_id, window_id: window_id, answer: 1, open_url: open_url }
}

fn advance_workspace_prompts(mut cx AppContext) bool {
	mut progressed := false
	for id in cx.workspace_runtime.prompts.keys() {
		reply := cx.take_reply(id) or { continue }
		pending := cx.workspace_runtime.prompts[id].clone()
		cx.workspace_runtime.prompts.delete(id)
		progressed = true
		if !reply.ok { continue }
		if reply.value is HostId {
			if reply.value.value != u64(pending.answer) { continue }
			cx.emit(HostRequest{ operation: 'app.open_url', text: pending.open_url.clone() })
			cx.emit(HostRequest{ operation: 'app.quit' })
		}
	}
	return progressed
}

fn workspace_window_alive(workspace_id u64, window_id u64, cx &AppContext) bool {
	workspace := cx.workspaces[workspace_id] or { return false }
	window := cx.windows[window_id] or { return false }
	return workspace.alive && window.alive
}
