// SPDX-License-Identifier: Apache-2.0
module macosplatform

import sync.arc

struct FixtureCall implements IClone {
	op        NativeOp
	texts     []string
	number    i64
	flag      bool
	modifiers Modifiers
	style     CursorStyle
}

struct FixtureCapture implements Owned {
	id      u64
	request arc.Arc[macosplatform.NativeCall]
}

__global (
	mf_next              u64
	mf_ids               []u64
	mf_drops             map[u64]int
	mf_calls             []FixtureCall
	mf_jobs              []Job
	mf_job_ids           []u64
	mf_executors         []ExecutorKind
	mf_detached          []Task
	mf_captures          []FixtureCapture
	mf_handlers          []CompletionHandler
	mf_platforms         []PlatformObject
	mf_app               []arc.Arc[macosplatform.Resource]
	mf_delegate          []arc.Arc[macosplatform.Resource]
	mf_cursors           []arc.Arc[macosplatform.Resource]
	mf_cursor_index      int
	mf_version           Version
	mf_nil_panel         bool
	mf_bundle            bool
	mf_installed         bool
	mf_bundle_path       string
	mf_run_callbacks     bool
	mf_user_default      bool
	mf_spawn_error       bool
	mf_open_error        bool
	mf_credential_error  bool
	mf_panel_urls        []NativeUrl
	mf_pasteboards       bool
	mf_calls_callback    []u64
	mf_callback_urls     []string
	mf_callback_actions  []string
	mf_replace_reopen    bool
	mf_replacement_id    u64
	mf_binding_case      int
	mf_predicate_calls   int
	mf_logs              []string
	mf_notices           []NotificationCommandKind
	mf_notification_tags []string
)

fn mf_release(id u64) {
	mf_drops[id] = (mf_drops[id] or { 0 }) + 1
	mut keep := []Job{}
	mut ids := []u64{}
	mut executors := []ExecutorKind{}
	for mf_jobs.len > 0 {
		job := mf_jobs.pop()
		job_id := mf_job_ids.pop()
		executor := mf_executors.pop()
		if job_id == id {
			drop_owned(job)
		} else {
			keep << job
			ids << job_id
			executors << executor
		}
	}
	for keep.len > 0 {
		mf_jobs << keep.pop()
		mf_job_ids << ids.pop()
		mf_executors << executors.pop()
	}
	mut captures := []FixtureCapture{}
	for mf_captures.len > 0 {
		capture := mf_captures.pop()
		if capture.id == id { drop_owned(capture) } else { captures << capture }
	}
	for captures.len > 0 { mf_captures << captures.pop() }
}

fn mf_resource() Resource {
	mf_next++
	mf_ids << mf_next
	return Resource{ id: mf_next, release: mf_release }
}

fn mf_arc() arc.Arc[macosplatform.Resource] { return arc.new(mf_resource()) }

fn mf_clone_action(_ &Resource) Resource { return mf_resource() }

fn mf_action(name string) Action {
	return Action{ name: name, native: mf_resource(), clone_native: mf_clone_action }
}

fn mf_callback() Callback {
	return Callback{ native: mf_resource(), invoke: mf_invoke, invoke_owned: mf_invoke_owned }
}

fn mf_invoke_owned(native &Resource, owner &Platform, args CallbackArgs) bool {
	result := mf_invoke(native, owner, &args)
	drop_owned(args)
	return result
}

fn mf_invoke(native &Resource, owner &Platform, args &CallbackArgs) bool {
	mf_calls_callback << native.id
	for i := 0; i < args.urls.len; i++ { mf_callback_urls << args.urls[i].clone() }
	for i := 0; i < args.actions.len; i++ { mf_callback_actions << args.actions[i].name.clone() }
	if mf_replace_reopen {
		mf_replace_reopen = false
		replacement := mf_callback()
		mf_replacement_id = replacement.native.id
		on_reopen(owner, replacement)
	}
	return true
}

fn mf_enqueue(job Job, executor ExecutorKind) !Resource {
	lease := mf_resource()
	mf_jobs << job
	mf_job_ids << lease.id
	mf_executors << executor
	return lease
}

fn mf_detach(task Task) { mf_detached << task }

fn mf_wait() ! { return error('fixture has no pending I/O') }

fn mf_log(message &string) { mf_logs << message.clone() }

fn mf_predicate(native &Resource, contexts &[]KeyContext) bool {
	mf_predicate_calls++
	assert contexts.len == 1
	assert contexts[0].os == 'macos'
	assert contexts[0].tags == ['Workspace', 'Pane', 'Editor']
	return native.id % 2 == 0
}

fn mf_bindings(_ &Resource, _ &Action) []Binding {
	if mf_binding_case == 0 { return []Binding{} }
	if mf_binding_case == 1 {
		return [Binding{ strokes: [Keystroke{ key: 'x', modifiers: Modifiers{ platform: true, shift: true } }] }]
	}
	if mf_binding_case == 2 {
		return [Binding{ strokes: [Keystroke{ key: 'a' }, Keystroke{ key: 'b' }] }]
	}
	return [
		Binding{ strokes: [Keystroke{ key: 'first' }], predicates: [Predicate{ native: mf_resource(), evaluate: mf_predicate }] },
		Binding{ strokes: [Keystroke{ key: 'second' }], predicates: [Predicate{ native: mf_resource(), evaluate: mf_predicate }] },
	]
}

fn mf_capture(input &arc.Arc[macosplatform.NativeCall]) NativeReply {
	resource := mf_arc()
	mf_captures << FixtureCapture{ id: resource.get().id, request: input.clone() }
	return NativeReply{ objects: [resource] }
}

fn mf_native(request NativeCall) !NativeReply {
	input := arc.new(request)
	defer { drop_owned(input) }
	call := input.get()
	mf_calls << FixtureCall{ op: call.op, texts: call.texts.clone(), number: call.number, flag: call.flag, modifiers: call.modifiers, style: call.style }
	match call.op {
		.main_thread_marker { return NativeReply{ flag: true } }
		.new_background_executor, .new_foreground_executor, .observe_power, .observe_thermal,
		.open_window {
			return mf_capture(&input)
		}
		.register_class, .new_dispatcher, .new_text_system, .new_noop_text_system,
		.new_keyboard_layout, .new_keyboard_mapper, .new_renderer_context, .new_notifications,
		.new_menu, .new_menu_item, .separator_item, .new_action_menu_item, .primary_display,
		.begin_activity, .new_delegate, .directory_url, .carbon_constant, .tis_copy_layout,
		.tis_copy_source {
			return NativeReply{ objects: [mf_arc()] }
		}
		.general_pasteboard, .find_pasteboard {
			if mf_pasteboards { return NativeReply{ objects: [mf_arc()] } }
			return NativeReply{}
		}
		.keyboard_layout_id { return NativeReply{ texts: ['com.apple.keylayout.US'] } }
		.key_to_menu_equivalent { return NativeReply{ texts: [call.texts[0].clone()] } }
		.os_version { return NativeReply{ version: mf_version } }
		.shared_application {
			if mf_app.len == 0 { mf_app << mf_arc() }
			return NativeReply{ objects: [mf_app[0].clone()] }
		}
		.set_delegate {
			for mf_delegate.len > 0 {
				old := mf_delegate.pop()
				drop_owned(old)
			}
			mf_delegate << call.objects[1].clone()
		}
		.delegate { return NativeReply{ objects: clone_objects(&mf_delegate) } }
		.set_platform_ivar {
			mf_platforms << PlatformObject{ ivar: call.platforms[0].ivar.clone(), platform: call.platforms[0].platform.clone() }
		}
		.clear_platform_ivar {
			if mf_platforms.len > 0 {
				old := mf_platforms.pop()
				drop_owned(old)
			}
		}
		.run_application {
			if mf_run_callbacks {
				object := PlatformObject{ ivar: mf_platforms[0].ivar.clone(), platform: mf_platforms[0].platform.clone() }
				owner := get_mac_platform(&object)
				will_finish_launching(&owner)
				did_finish_launching(&owner)
				drop_owned(owner)
				drop_owned(object)
			}
		}
		.user_default_exists { return NativeReply{ flag: mf_user_default } }
		.user_default_set_false { mf_user_default = true }
		.open_panel, .save_panel {
			if !mf_nil_panel { return NativeReply{ objects: [mf_arc()] } }
			return NativeReply{}
		}
		.panel_begin, .register_url_scheme { mf_handlers << call.handlers[0].clone() }
		.panel_urls, .panel_url { return NativeReply{ urls: mf_panel_urls.clone() } }
		.bundle_identifier {
			if mf_bundle { return NativeReply{ texts: ['dev.zed.Zed'] } }
			return NativeReply{}
		}
		.main_bundle {
			if mf_bundle { return NativeReply{ objects: [mf_arc()] } }
			return NativeReply{}
		}
		.bundle_path { return NativeReply{ texts: [mf_bundle_path.clone()] } }
		.current_exe { return NativeReply{ texts: ['/usr/local/bin/zed'] } }
		.process_id { return NativeReply{ number: 4321 } }
		.application_for_bundle {
			if mf_installed { return NativeReply{ objects: [mf_arc()] } }
			return NativeReply{}
		}
		.spawn_process {
			if mf_spawn_error { return error('spawn failed') }
		}
		.run_open_command {
			if mf_open_error { return error('open failed') }
		}
		.url_with_string {
			if call.texts[0] != 'invalid' { return NativeReply{ objects: [mf_arc()] } }
			return NativeReply{}
		}
		.auxiliary_executable { return NativeReply{ urls: mf_panel_urls.clone() } }
		.write_credentials, .write_credentials_if_not_exists, .delete_credentials {
			if mf_credential_error { return error('keychain denied') }
			return NativeReply{ flag: true }
		}
		.read_credentials {
			if mf_credential_error { return error('keychain denied') }
			return NativeReply{ texts: ['alice'], bytes: [u8(1), 0, 255] }
		}
		.detect_graphical_environment { return NativeReply{ texts: ['macOS'] } }
		.all_displays { return NativeReply{ objects: [mf_arc(), mf_arc()] } }
		.active_window { return NativeReply{ window_handles: [u64(17)] } }
		.ordered_windows { return NativeReply{ window_handles: [u64(17), 18] } }
		.effective_appearance, .appearance_named { return NativeReply{ objects: [mf_arc()] } }
		.native_appearance { return NativeReply{ appearance: .dark } }
		.key_window { return NativeReply{ objects: [mf_arc()] } }
		.main_window { return NativeReply{} }
		.window_number { return NativeReply{ number: 77 } }
		.current_cursor { return NativeReply{ objects: [mf_cursors[mf_cursor_index].clone()] } }
		.native_cursor { return NativeReply{ objects: [mf_cursors[int(call.style)].clone()] } }
		.app_active, .app_occlusion_visible, .low_power_mode, .overlay_scrollbars {
			return NativeReply{ flag: true }
		}
		.thermal_state { return NativeReply{ thermal: .serious } }
		.power_mode { return NativeReply{ power: .low_power } }
		.pasteboard_read {
			return NativeReply{ clipboard: [ClipboardItem{ bytes: [u8(7), 8], metadata: [u8(9)] }] }
		}
		.uc_key_translate {
			return NativeReply{
				translation: TranslationReply{
					code:                 1
					dead_key_state:       call.translation.dead_key_state + 1
					actual_string_length: 2
					unicode:              [
						u16(65),
						66,
					]
				}
			}
		}
		.keyboard_type { return NativeReply{ number: 42 } }
		.tis_input_property { return NativeReply{ objects: [mf_arc()] } }
		else {}
	}
	return NativeReply{}
}

fn mf_notification(request NotificationRequest) Task {
	mf_notices << request.command.kind
	mf_notification_tags << request.command.tag.clone()
	drop_owned(request)
	return ready_task(TaskResult{ done: true })
}

fn mf_sources() Receiver {
	signal := new_signal()
	signal.get().finish(TaskResult{ done: true, objects: [mf_arc()] })
	return Receiver{ signal: signal }
}

fn mf_host() Host {
	return Host{ font_kit: true, screen_capture: true, call: mf_native, bindings: mf_bindings, enqueue: mf_enqueue, detach: mf_detach, wait_io: mf_wait, log: mf_log, notification_send: mf_notification, capture_sources: mf_sources }
}

fn mf_platform(headless bool) Platform {
	host := mf_host()
	return new_platform(headless, build_classes(host), host)
}

fn mf_run_one() {
	job := mf_jobs.pop()
	mf_job_ids.pop()
	mf_executors.pop()
	run_job(job)
}

fn mf_cleanup() {
	for mf_detached.len > 0 {
		task := mf_detached.pop()
		drop_owned(task)
	}
	for mf_jobs.len > 0 {
		job := mf_jobs.pop()
		mf_job_ids.pop()
		mf_executors.pop()
		drop_owned(job)
	}
	for mf_handlers.len > 0 {
		handler := mf_handlers.pop()
		drop_owned(handler)
	}
	for mf_platforms.len > 0 {
		platform := mf_platforms.pop()
		drop_owned(platform)
	}
	for mf_delegate.len > 0 {
		value := mf_delegate.pop()
		drop_owned(value)
	}
	for mf_app.len > 0 {
		value := mf_app.pop()
		drop_owned(value)
	}
	for mf_cursors.len > 0 {
		value := mf_cursors.pop()
		drop_owned(value)
	}
}

fn mf_reset() {
	mf_cleanup()
	mf_next = 1000
	mf_ids = []u64{}
	mf_drops = map[u64]int{}
	mf_calls = []FixtureCall{}
	mf_logs = []string{}
	mf_calls_callback = []u64{}
	mf_callback_urls = []string{}
	mf_callback_actions = []string{}
	mf_panel_urls = []NativeUrl{}
	assert mf_captures.len == 0
	mf_version = Version{ major: 15 }
	mf_nil_panel = false
	mf_bundle = true
	mf_installed = true
	mf_pasteboards = true
	mf_bundle_path = '/Applications/Zed.app'
	mf_run_callbacks = true
	mf_user_default = false
	mf_spawn_error = false
	mf_open_error = false
	mf_credential_error = false
	mf_replace_reopen = false
	mf_replacement_id = 0
	mf_binding_case = 0
	mf_predicate_calls = 0
	mf_cursor_index = 0
	mf_notices = []NotificationCommandKind{}
	mf_notification_tags = []string{}
	for _ in 0 .. 21 { mf_cursors << mf_arc() }
}

fn mf_assert_released() {
	mf_cleanup()
	assert mf_captures.len == 0
	for id in mf_ids {
		assert (mf_drops[id] or { 0 }) == 1, 'native ${id} release count ${(mf_drops[id] or { 0 })}'
	}
}

fn mf_count(op NativeOp) int {
	mut count := 0
	for i := 0; i < mf_calls.len; i++ { if mf_calls[i].op == op { count++ } }
	return count
}

fn mf_last(op NativeOp) FixtureCall {
	for i := mf_calls.len - 1; i >= 0; i-- {
		if mf_calls[i].op == op { return mf_calls[i].clone() }
	}
	panic('missing native call ${op}')
}

fn mf_complete_last(completion NativeCompletion) {
	handler := mf_handlers.pop()
	handler.complete(&completion)
	drop_owned(handler)
	drop_owned(completion)
}

fn test_activation_launch_windowing_and_exact_native_lifetimes() {
	println(@FN)
	mf_reset()
	owner := mf_platform(false)
	weak := owner.downgrade()
	assert platform_info().mac && platform_info().native
	assert native_activation_policy(.regular) == 0
	assert native_activation_policy(.accessory) == 1
	assert graphical_environment(&owner) or { '' } == 'macOS'
	set_initial_windowing(&owner, .headless)
	assert mf_count(.set_activation_policy) == 0
	assert graphical_environment(&owner) == none
	run(&owner, mf_callback())
	assert mf_calls_callback.len == 1
	assert mf_count(.set_activation_policy) == 2
	assert mf_platforms.len == 0
	v := view(&owner)
	assert !v.application_created()
	drop_owned(v)
	task := request_windowing(&owner, .windowed)
	result := task.poll()
	assert result.done && result.errors.len == 0
	drop_owned(result)
	drop_owned(task)
	same := request_windowing(&owner, .windowed)
	same_result := same.poll()
	assert same_result.errors[0].get().message == 'already windowed'
	drop_owned(same_result)
	drop_owned(same)
	activate(&owner, true)
	hide(&owner)
	hide_other_apps(&owner)
	unhide_other_apps(&owner)
	will_finish_launching(&owner)
	assert mf_count(.user_default_set_false) == 1
	drop_owned(owner)
	assert weak.upgrade() == none
	drop_owned(weak)
	mf_assert_released()
}

fn test_headless_noop_text_and_delayed_quit() {
	println(@FN)
	mf_reset()
	base := mf_host()
	host := Host{ ...base, font_kit: false }
	owner := new_platform(true, build_classes(host), host)
	assert mf_count(.new_noop_text_system) == 1 && mf_logs.len == 0
	task := request_windowing(&owner, .windowed)
	result := task.poll()
	assert result.errors[0].get().message.contains('created headless')
	drop_owned(result)
	drop_owned(task)
	run(&owner, mf_callback())
	assert mf_count(.run_loop) == 1 && mf_calls_callback.len == 1
	quit(&owner)
	assert mf_count(.terminate) == 0 && mf_executors[0] == .main_queue
	mf_run_one()
	assert mf_count(.terminate) == 1
	drop_owned(owner)
	mf_assert_released()
}

fn test_callback_reentry_replacement_deferred_power_and_url_conversion() {
	println(@FN)
	mf_reset()
	owner := mf_platform(false)
	first := mf_callback()
	first_id := first.native.id
	on_reopen(&owner, first)
	mf_replace_reopen = true
	assert should_handle_reopen(&owner, true)
	assert mf_calls_callback.len == 0
	assert should_handle_reopen(&owner, false)
	assert (mf_drops[first_id] or { 0 }) == 1
	assert should_handle_reopen(&owner, false)
	assert mf_calls_callback == [first_id, mf_replacement_id]
	on_system_sleep(&owner, mf_callback())
	on_system_wake(&owner, mf_callback())
	assert mf_count(.register_workspace_notification) == 0
	run(&owner, mf_callback())
	assert mf_count(.register_workspace_notification) == 2
	on_system_sleep(&owner, mf_callback())
	assert mf_count(.register_workspace_notification) == 2
	before := mf_calls_callback.len
	system_sleep(&owner)
	system_wake(&owner)
	assert mf_calls_callback.len == before
	mf_run_one()
	mf_run_one()
	assert mf_calls_callback.len == before + 2
	on_displays_changed(&owner, mf_callback())
	on_screen_parameters_change(&owner)
	mf_run_one()
	on_open_urls(&owner, mf_callback())
	urls := [NativeUrl{ absolute: ['zed://open'] }, NativeUrl{},
		NativeUrl{ absolute: [u8(255).ascii_str()] }]
	open_urls(&owner, &urls)
	drop_owned(urls)
	assert mf_callback_urls == ['zed://open'] && mf_logs.len == 1
	on_keyboard_layout_change(&owner, mf_callback())
	keyboard_layout_changed(&owner)
	assert mf_count(.new_keyboard_mapper) == 2
	on_thermal_state_change(&owner, mf_callback())
	on_thermal_state_change(&owner, mf_callback())
	on_power_mode_change(&owner, mf_callback())
	drop_owned(owner)
	mf_assert_released()
}

fn test_menu_binding_selection_tags_submenus_and_command_reentry() {
	println(@FN)
	mf_reset()
	owner := mf_platform(false)
	mf_delegate << mf_arc()
	delegate := mf_delegate[0].clone()
	keymap := mf_arc()
	mut actions := []Action{}
	mf_binding_case = 1
	config := MenuItem{ kind: .action, name: 'Undo', actions: [mf_action('undo')], os_action: .undo, checked: true, disabled: true }
	item := create_menu_item(&owner, &config, &delegate, mut actions, &keymap)
	created := mf_last(.new_action_menu_item)
	assert created.texts == ['Undo', 'handleGPUIMenuItem:', 'x']
	drop_owned(created)
	assert mf_count(.disable_key_localization) == 1
	mask := mf_last(.set_modifier_mask)
	assert mask.modifiers.platform && mask.modifiers.shift && !mask.modifiers.control
	drop_owned(mask)
	tag := mf_last(.set_item_tag)
	assert tag.number == 0
	drop_owned(tag)
	drop_owned(item)
	drop_owned(config)
	mf_binding_case = 2
	chord := MenuItem{ kind: .action, name: 'Chord', actions: [mf_action('chord')], os_action: .copy }
	chord_item := create_menu_item(&owner, &chord, &delegate, mut actions, &keymap)
	chord_call := mf_last(.new_action_menu_item)
	assert chord_call.texts == ['Chord', 'copy:', '']
	drop_owned(chord_call)
	assert mf_count(.set_modifier_mask) == 1
	drop_owned(chord_item)
	drop_owned(chord)
	mf_binding_case = 3
	binding_action := mf_action('binding')
	bindings := mf_bindings(keymap.get(), &binding_action)
	selected := preferred_binding(&bindings) or { panic('binding missing') }
	assert selected == if bindings[0].predicates[0].native.id % 2 == 0 { 0 } else { 1 }
	drop_owned(bindings)
	drop_owned(binding_action)
	no_predicates := [Binding{ strokes: [Keystroke{ key: 'fallback' }] }]
	fallback := preferred_binding(&no_predicates) or { panic('missing fallback') }
	assert fallback == 0
	drop_owned(no_predicates)
	menus := [
		Menu{
			name:  'Window'
			items: [
				MenuItem{ kind: .action, name: 'Command', actions: [mf_action('command')] },
				MenuItem{ kind: .separator },
				MenuItem{ kind: .submenu, name: 'Sub', disabled: true },
				MenuItem{ kind: .system_menu, name: 'Services' },
			]
		},
		Menu{ name: 'File' },
	]
	set_menus(&owner, menus, &keymap)
	assert mf_count(.set_windows_menu) == 1 && mf_count(.set_services_menu) == 1
	stored := get_menus(&owner) or { panic('no menus') }
	assert stored[0].name == 'Window' && stored[1].name == 'File'
	drop_owned(stored)
	on_app_menu_action(&owner, mf_callback())
	on_validate_app_menu_command(&owner, mf_callback())
	on_will_open_app_menu(&owner, mf_callback())
	handle_menu_item(&owner, none)
	assert validate_menu_item(&owner, i64(0))
	assert !validate_menu_item(&owner, i64(-1))
	assert !validate_menu_item(&owner, i64(1000))
	menu_will_open(&owner)
	assert mf_callback_actions == ['command', 'command']
	set_dock_menu(&owner, [MenuItem{ kind: .action, name: 'Dock', actions: [mf_action('dock')] }], &keymap)
	v := view(&owner)
	assert v.menu_actions().len == 2
	assert handle_dock_menu(&v) != none
	drop_owned(v)
	drop_owned(actions)
	drop_owned(delegate)
	drop_owned(keymap)
	drop_owned(owner)
	mf_assert_released()
}

fn test_open_dialog_once_only_sender_filtering_cancel_nil_and_receiver_drop() {
	println(@FN)
	mf_reset()
	owner := mf_platform(false)
	assert can_select_mixed_files_and_dirs()
	receiver := prompt_for_paths(&owner, PathPromptOptions{ directories: true, files: true, multiple: true, prompt: ['Pick'] })
	assert mf_count(.open_panel) == 0 && mf_executors[0] == .foreground
	mf_run_one()
	assert mf_count(.panel_can_choose_directories) == 1 && mf_count(.panel_prompt) == 1
	alias := mf_last(.panel_resolves_aliases)
	assert !alias.flag
	drop_owned(alias)
	mf_panel_urls = [NativeUrl{ is_file: true, file_path: ['/a'] },
		NativeUrl{ is_file: false, file_path: ['/ignored'] }, NativeUrl{ is_file: true },
		NativeUrl{ is_file: true, file_path: ['/b'] }]
	handler := mf_handlers.pop()
	copy := handler.clone()
	handler.complete(&NativeCompletion{ modal_ok: true })
	handler.complete(&NativeCompletion{ modal_ok: false })
	result := receiver.poll()
	assert result.done && result.paths_present && result.paths == ['/a', '/b']
	drop_owned(result)
	drop_owned(handler)
	drop_owned(copy)
	drop_owned(receiver)
	cancelled := prompt_for_paths(&owner, PathPromptOptions{})
	mf_run_one()
	mf_complete_last(NativeCompletion{})
	cancel_result := cancelled.poll()
	assert cancel_result.done && !cancel_result.paths_present
	drop_owned(cancel_result)
	drop_owned(cancelled)
	mf_nil_panel = true
	missing := prompt_for_paths(&owner, PathPromptOptions{})
	mf_run_one()
	missing_result := missing.poll()
	assert missing_result.errors[0].get().message == 'macOS could not create the open dialog'
	drop_owned(missing_result)
	drop_owned(missing)
	mf_nil_panel = false
	dropped := prompt_for_paths(&owner, PathPromptOptions{})
	drop_owned(dropped)
	mf_run_one()
	mf_complete_last(NativeCompletion{ modal_ok: true })
	drop_owned(owner)
	mf_assert_released()
}

fn test_save_dialog_owned_captures_and_sequoia_filename_workaround() {
	println(@FN)
	mf_reset()
	owner := mf_platform(false)
	directory := '/tmp'.to_owned()
	suggestion := 'a.sql'.to_owned()
	receiver := prompt_for_new_path(&owner, &directory, &suggestion)
	drop_owned(directory)
	drop_owned(suggestion)
	mf_run_one()
	name := mf_last(.panel_name)
	assert name.texts == ['a.sql']
	drop_owned(name)
	mf_panel_urls = [NativeUrl{ is_file: true, file_path: ['/tmp/a.sql.s'] }]
	mf_complete_last(NativeCompletion{ modal_ok: true })
	result := receiver.poll()
	assert result.paths_present && result.paths == ['/tmp/a.sql']
	drop_owned(result)
	drop_owned(receiver)
	input_text_0 := '/tmp/a.sql.s'
	assert repair_sequoia_extension(&input_text_0, Version{ major: 14 }) == '/tmp/a.sql.s'
	input_text_1 := '/tmp/a.txtx.txt'
	assert repair_sequoia_extension(&input_text_1, Version{ major: 15 }) == '/tmp/a.txtx'
	input_text_2 := '/tmp/a.sql.x'
	assert repair_sequoia_extension(&input_text_2, Version{ major: 15 }) == '/tmp/a.sql.x'
	input_text_3 := '/tmp/a.b.c.d'
	assert repair_sequoia_extension(&input_text_3, Version{ major: 15 }) == '/tmp/a.b.c.d'
	input_text_4 := '/'
	assert repair_sequoia_extension(&input_text_4, Version{ major: 15 }) == '/'
	input_text_5 := '/tmp/a.sql.s/'
	assert repair_sequoia_extension(&input_text_5, Version{ major: 15 }) == '/tmp/a.sql'
	input_text_6 := '/tmp'
	nofile := prompt_for_new_path(&owner, &input_text_6, none)
	mf_run_one()
	mf_panel_urls = [NativeUrl{ is_file: false }]
	mf_complete_last(NativeCompletion{ modal_ok: true })
	no_result := nofile.poll()
	assert no_result.done && !no_result.paths_present
	drop_owned(no_result)
	drop_owned(nofile)
	mf_nil_panel = true
	input_text_7 := '/tmp'
	missing := prompt_for_new_path(&owner, &input_text_7, none)
	mf_run_one()
	missing_result := missing.poll()
	assert missing_result.errors[0].get().message == 'macOS could not create the save dialog'
	drop_owned(missing_result)
	drop_owned(missing)
	drop_owned(owner)
	mf_assert_released()
}

fn test_url_registration_early_errors_completion_failure_and_cancelled_waiter() {
	println(@FN)
	mf_reset()
	owner := mf_platform(false)
	mf_version = Version{ major: 11 }
	input_text_8 := 'zed'
	old := register_url_scheme(&owner, &input_text_8)
	old_result := old.poll()
	assert old_result.errors[0].get().message.contains('12.0')
	drop_owned(old_result)
	drop_owned(old)
	mf_version = Version{ major: 12 }
	mf_bundle = false
	input_text_9 := 'zed'
	unbundled := register_url_scheme(&owner, &input_text_9)
	unbundled_result := unbundled.poll()
	assert unbundled_result.errors[0].get().message.contains('bundled')
	drop_owned(unbundled_result)
	drop_owned(unbundled)
	mf_bundle = true
	mf_installed = false
	input_text_10 := 'zed'
	not_installed := register_url_scheme(&owner, &input_text_10)
	not_installed_result := not_installed.poll()
	assert not_installed_result.errors[0].get().message.contains('installed')
	drop_owned(not_installed_result)
	drop_owned(not_installed)
	mf_installed = true
	input_text_11 := 'zed'
	task := register_url_scheme(&owner, &input_text_11)
	assert mf_handlers.len == 1 && mf_executors[0] == .background
	mf_complete_last(NativeCompletion{})
	mf_run_one()
	result := task.poll()
	assert result.done && result.errors.len == 0
	drop_owned(result)
	drop_owned(task)
	input_text_12 := 'zed'
	failed := register_url_scheme(&owner, &input_text_12)
	mf_complete_last(NativeCompletion{ error_description: ['denied'] })
	mf_run_one()
	failed_result := failed.poll()
	assert failed_result.errors[0].get().message == 'Failed to register: denied'
	drop_owned(failed_result)
	drop_owned(failed)
	input_text_13 := 'zed'
	cancelled := register_url_scheme(&owner, &input_text_13)
	drop_owned(cancelled)
	assert mf_jobs.len == 0 && mf_handlers.len == 1
	mf_complete_last(NativeCompletion{})
	input_text_14 := 'zed'
	dropped := register_url_scheme(&owner, &input_text_14)
	handler := mf_handlers.pop()
	drop_owned(handler)
	mf_run_one()
	dropped_result := dropped.poll()
	assert dropped_result.errors[0].get().message == 'oneshot sender was dropped'
	drop_owned(dropped_result)
	drop_owned(dropped)
	drop_owned(owner)
	mf_assert_released()
}

fn test_credentials_own_inputs_and_cancelled_jobs_release_their_captures() {
	println(@FN)
	mf_reset()
	owner := mf_platform(false)
	url := 'https://host'.to_owned()
	user := 'user'.to_owned()
	password := [u8(1), 0, 2]
	write := write_credentials(&owner, &url, &user, &password)
	drop_owned(url)
	drop_owned(user)
	drop_owned(password)
	mf_run_one()
	written := write.poll()
	assert written.done && written.errors.len == 0
	drop_owned(written)
	drop_owned(write)
	call := mf_last(.write_credentials)
	assert call.texts == ['https://host', 'user']
	drop_owned(call)
	input_text_15 := 'host'
	input_text_16 := 'name'
	create := write_credentials_if_not_exists(&owner, &input_text_15, &input_text_16, &[u8(3)])
	mf_run_one()
	created := create.poll()
	assert created.done && created.boolean
	drop_owned(created)
	drop_owned(create)
	input_text_17 := 'host'
	read := read_credentials(&owner, &input_text_17)
	mf_run_one()
	credentials := read.poll()
	assert credentials.credentials_present && credentials.username == 'alice' && credentials.password == [
		u8(1),
		0,
		255,
	]
	drop_owned(credentials)
	drop_owned(read)
	mf_credential_error = true
	input_text_18 := 'host'
	failed := delete_credentials(&owner, &input_text_18)
	mf_run_one()
	failed_result := failed.poll()
	assert failed_result.errors[0].get().message == 'keychain denied'
	drop_owned(failed_result)
	drop_owned(failed)
	before := mf_count(.read_credentials)
	input_text_19 := 'host'
	cancel := read_credentials(&owner, &input_text_19)
	drop_owned(cancel)
	assert mf_jobs.len == 0 && mf_count(.read_credentials) == before
	drop_owned(owner)
	mf_assert_released()
}

fn test_restart_process_arguments_reveal_and_open_failures() {
	println(@FN)
	mf_reset()
	owner := mf_platform(false)
	restart(&owner, none, ['--wait', 'a path'])
	spawn_call := mf_last(.spawn_process)
	assert spawn_call.number == 0 && spawn_call.texts[0] == '/bin/bash' && spawn_call.texts[1] == '-c'
	assert spawn_call.texts[2].contains('while kill -0 $0') && spawn_call.texts[3..] == [
		'4321',
		'/Applications/Zed.app',
		'--wait',
		'a path',
	]
	drop_owned(spawn_call)
	mf_run_one()
	mf_bundle_path = '/usr/local/bin'
	restart(&owner, none, []string{})
	unbundled := mf_last(.spawn_process)
	assert unbundled.texts[4] == '/usr/local/bin/zed'
	drop_owned(unbundled)
	mf_run_one()
	mf_spawn_error = true
	restart(&owner, '/tmp/custom', []string{})
	assert mf_jobs.len == 0 && mf_logs.last().contains('spawn failed')
	input_text_20 := '/a'
	reveal_path(&owner, &input_text_20)
	mf_run_one()
	reveal := mf_last(.reveal_path)
	assert reveal.texts == ['/a', '']
	drop_owned(reveal)
	invalid := u8(255).ascii_str()
	reveal_path(&owner, &invalid)
	drop_owned(invalid)
	mf_run_one()
	lossy := mf_last(.reveal_path)
	assert lossy.texts == ['', '']
	drop_owned(lossy)
	mf_open_error = true
	input_text_21 := 'a path'
	open_with_system(&owner, &input_text_21)
	mf_run_one()
	opened := mf_last(.run_open_command)
	assert opened.texts == ['open', '--', 'a path']
	drop_owned(opened)
	assert mf_logs.last().contains('invoking open command')
	input_text_22 := '/Applications/Zed.app'
	assert path_has_app_extension(&input_text_22)
	input_text_23 := '/bin/.app'
	assert !path_has_app_extension(&input_text_23)
	drop_owned(owner)
	mf_assert_released()
}

fn mf_reject_popup(owner &Platform) {
	window := open_window(owner, 9, WindowParams{ kind: .anchored_popup }) or {
		assert err.msg() == 'PopupNotSupportedError'
		return
	}
	drop_owned(window)
	assert false
}

fn test_window_capture_cursor_atomic_clipboard_and_notifications() {
	println(@FN)
	mf_reset()
	owner := mf_platform(false)
	mf_reject_popup(&owner)
	assert mf_count(.open_window) == 0
	window := open_window(&owner, 17, WindowParams{ kind: .normal }) or { panic(err) }
	hide_cursor_until_mouse_moves(&owner)
	hide_cursor_until_mouse_moves(&owner)
	assert !is_cursor_visible(&owner) && mf_count(.hide_cursor) == 1
	for i := 0; i < mf_captures.len; i++ {
		if mf_captures[i].id == window.get().id {
			mf_captures[i].request.get().cursor[0].store(true)
		}
	}
	assert is_cursor_visible(&owner)
	hide_cursor_until_mouse_moves(&owner)
	assert mf_count(.hide_cursor) == 2
	set_cursor_style(&owner, .resize_row)
	assert should_auto_hide_scrollbars(&owner)
	item := read_from_clipboard(&owner) or { panic('clipboard missing') }
	assert item.bytes == [u8(7), 8]
	drop_owned(item)
	find := read_from_find_pasteboard(&owner) or { panic('find pasteboard missing') }
	drop_owned(find)
	write_to_clipboard(&owner, ClipboardItem{ bytes: [u8(1)] })
	write_to_find_pasteboard(&owner, ClipboardItem{})
	show_system_notification(&owner, Notification{ title: 'Hello' })
	input_text_24 := 'tag'
	dismiss := dismiss_system_notification(&owner, &input_text_24)
	dismiss_result := dismiss.poll()
	assert dismiss_result.done
	drop_owned(dismiss_result)
	drop_owned(dismiss)
	assert mf_notices == [NotificationCommandKind.show, .dismiss] && mf_notification_tags == ['',
		'tag']
	on_system_notification_response(&owner, mf_callback())
	drop_owned(owner)
	// The native window still owns executors, renderer, and the cursor atomic.
	assert mf_captures.len > 0
	drop_owned(window)
	mf_assert_released()
}

fn mf_reject_nonfile_url(url &NativeUrl) {
	path := ns_url_to_path(url) or {
		assert err.msg() == 'url is not a file path: https://host'
		return
	}
	drop_owned(path)
	assert false
}

fn test_display_appearance_debug_paths_and_carbon_boundaries() {
	println(@FN)
	mf_reset()
	owner := mf_platform(false)
	primary := primary_display(&owner) or { panic('primary missing') }
	drop_owned(primary)
	screens := displays(&owner)
	assert screens.len == 2
	drop_owned(screens)
	assert is_screen_capture_supported(&owner)
	mf_version = Version{ major: 12, minor: 2 }
	assert !is_screen_capture_supported(&owner)
	sources := screen_capture_sources(&owner)
	source_result := sources.poll()
	assert source_result.objects.len == 1
	drop_owned(source_result)
	drop_owned(sources)
	active := active_window(&owner) or { panic('no active window') }
	assert active == 17
	stack := window_stack(&owner) or { panic('stack missing') }
	assert stack == [u64(17), 18]
	drop_owned(stack)
	assert window_appearance(&owner) == .dark
	set_window_appearance(&owner, .vibrant_light)
	set_window_appearance(&owner, none)
	appearance := mf_last(.appearance_named)
	assert appearance.texts == ['NSAppearanceNameVibrantLight']
	drop_owned(appearance)
	mf_cursor_index = int(CursorStyle.resize_up_left_down_right)
	debug := debug_state(&owner)
	debug_json := debug.json()
	assert debug_json == '{"current_cursor_style":"ResizeUpLeftDownRight","app_is_active":true,"app_is_hidden":false,"app_occlusion_state_visible":true,"key_window_number":77,"main_window_number":null,"low_power_mode":true}'
	drop_owned(debug_json)
	cursor_style := debug.current_cursor_style or { panic('missing cursor') }
	key_number := debug.key_window_number or { panic('missing key window') }
	assert cursor_style == .resize_up_left_down_right && key_number == 77 && debug.main_window_number == none
	assert debug.app_is_active && !debug.app_is_hidden && debug.app_occlusion_state_visible && debug.low_power_mode
	assert thermal_state(&owner) == .serious && power_mode(&owner) == .low_power
	input_text_25 := 'work'
	activity := prevent_idle_sleep(&owner, &input_text_25)
	activity_result := activity.poll()
	assert activity_result.objects.len == 1
	drop_owned(activity_result)
	drop_owned(activity)
	path := app_path(&owner) or { panic(err) }
	assert path == '/Applications/Zed.app'
	drop_owned(path)
	input_text_26 := '/tmp/a'
	add_recent_document(&owner, &input_text_26)
	invalid := u8(255).ascii_str()
	add_recent_document(&owner, &invalid)
	assert mf_count(.recent_document) == 1
	url := NativeUrl{ file_system_representation: [invalid.clone()] }
	bytes_path := ns_url_to_path(&url) or { panic(err) }
	assert bytes_path == invalid
	drop_owned(bytes_path)
	drop_owned(url)
	drop_owned(invalid)
	mf_panel_urls = [NativeUrl{ file_system_representation: ['/aux'] }]
	input_text_27 := 'aux'
	aux := path_for_auxiliary_executable(&owner, &input_text_27) or { panic(err) }
	assert aux == '/aux'
	drop_owned(aux)
	mf_reject_nonfile_url(&NativeUrl{ absolute: ['https://host'] })
	input_text_28 := 'invalid'
	input_text_29 := 'https://host'
	open_url(&owner, &input_text_28)
	open_url(&owner, &input_text_29)
	assert mf_count(.open_url) == 1
	host := mf_host()
	source := tis_copy_current_keyboard_layout_input_source(&host)
	current := tis_copy_current_keyboard_input_source(&host)
	property := carbon_constant(&host, .unicode_key_layout_data)
	values := tis_get_input_source_property(&host, &source, &property)
	assert values.len == 1
	drop_owned(values)
	translation := uc_key_translate(&host, &TranslationRequest{ dead_key_state: 7, max_string_length: 4 })
	assert translation.code == 1 && translation.dead_key_state == 8 && translation.actual_string_length == 2 && translation.unicode == [
		u16(65),
		66,
	]
	assert lm_get_kbd_type(&host) == 42
	drop_owned(translation)
	drop_owned(source)
	drop_owned(current)
	drop_owned(property)
	drop_owned(owner)
	mf_assert_released()
}

fn test_real_arc_weak_error_and_panel_capture_lifetimes() {
	println(@FN)
	mf_reset()
	owner := mf_platform(false)
	second := owner.clone()
	weak := owner.downgrade()
	assert owner.inner.strong_count() == 2
	on_displays_changed(&owner, mf_callback())
	on_screen_parameters_change(&owner)
	drop_owned(owner)
	assert second.inner.strong_count() == 1
	drop_owned(second)
	assert weak.upgrade() == none
	mf_run_one()
	assert mf_calls_callback.len == 0
	drop_owned(weak)
	task := failed_task('owned failure'.to_owned())
	result := task.poll()
	error_weak := result.errors[0].inner.downgrade()
	drop_owned(task)
	assert result.errors[0].inner.strong_count() == 1
	drop_owned(result)
	assert error_weak.upgrade() == none
	drop_owned(error_weak)
	panel_owner := mf_platform(false)
	receiver := prompt_for_paths(&panel_owner, PathPromptOptions{})
	signal_weak := receiver.signal.downgrade()
	mf_run_one()
	handler := mf_handlers.pop()
	second_handler := handler.clone()
	panel_id := handler.cell.get().panels[0].get().id
	handler.complete(&NativeCompletion{})
	assert (mf_drops[panel_id] or { 0 }) == 0
	drop_owned(handler)
	assert (mf_drops[panel_id] or { 0 }) == 0
	drop_owned(second_handler)
	assert (mf_drops[panel_id] or { 0 }) == 1
	drop_owned(receiver)
	assert signal_weak.upgrade() == none
	drop_owned(signal_weak)
	drop_owned(panel_owner)
	mf_assert_released()
}
