module windowsplatform

pub fn has_package_identity(environment &Environment) bool {
	reply := environment.call(NativeCall{ op: .get_current_package_full_name }) or {
		environment.log(.warn, 'failed to determine whether the process has package identity: ${err.msg()}')
		return false
	}
	if reply.status == .insufficient_buffer { return true }
	if reply.status == .no_package { return false }
	environment.log(.warn, 'failed to determine whether the process has package identity: ${reply.number}')
	return false
}

pub fn open_target(environment &Environment, target &NativeString) ! {
	reply := environment.call(NativeCall{ op: .shell_execute, paths: [target.clone()], strings: ['open'], values: [u64(10)] })!
	if reply.integer <= 32 { return error('Unable to open target: ${reply.text}') }
}

pub fn open_target_in_explorer(environment &Environment, target &NativeString) ! {
	parent := environment.call(NativeCall{ op: .path_parent, paths: [target.clone()] })!
	if parent.native_strings.len == 0 { return error('No parent folder found') }
	desktop := environment.object(NativeCall{ op: .desktop_folder })!
	defer { drop_owned(desktop) }
	directory := environment.object(NativeCall{ op: .parse_display_name, objects: [desktop.clone()], paths: [parent.native_strings[0].clone()] })!
	defer { drop_owned(directory) }
	file := environment.object(NativeCall{ op: .parse_display_name, objects: [desktop.clone()], paths: [target.clone()] })!
	defer { drop_owned(file) }
	_ := environment.call(NativeCall{
		op:      .open_folder_and_select_items
		objects: [
			directory.clone(),
			file.clone(),
		]
		values:  [u64(0)]
	}) or {
		if failure_is(err, .file_not_found_raw) {
			open_target(environment, &parent.native_strings[0]) or { return error('Opening target parent folder: ${err.msg()}') }
			return
		}
		return error('Can not open target path: ${err.msg()}')
	}
}

pub fn file_open_dialog(environment &Environment, options PathPromptOptions, window ?u64) !TaskResult {
	dialog := environment.object(NativeCall{ op: .file_open_dialog_new })!
	defer { drop_owned(dialog) }
	mut flags := u64(0x1000)
	if options.multiple { flags |= 0x200 }
	if options.directories { flags |= 0x20 }
	_ := environment.call(NativeCall{ op: .dialog_set_options, objects: [dialog.clone()], values: [flags] })!
	if prompt := options.prompt {
		_ := environment.call(NativeCall{ op: .dialog_set_ok_button_label, objects: [dialog.clone()], strings: [prompt] })!
	}
	_ := environment.call(NativeCall{ op: .dialog_show, objects: [dialog.clone()], hwnd: window or { 0 } }) or {
		if failure_is(err, .cancelled_hresult) { return TaskResult{} }
		return err
	}
	results := environment.object(NativeCall{ op: .dialog_get_results, objects: [dialog.clone()] })!
	defer { drop_owned(results) }
	count := environment.call(NativeCall{ op: .array_count, objects: [results.clone()] })!.number
	if count == 0 { return TaskResult{} }
	mut paths := []NativeString{cap: int(count)}
	for index in 0 .. count {
		item := environment.object(NativeCall{ op: .array_item, objects: [results.clone()], values: [index] })!
		defer { drop_owned(item) }
		wide := environment.call(NativeCall{ op: .shell_item_display_name, objects: [item.clone()] })!
		defer { drop_owned(wide) }
		if wide.native_strings.len == 0 { return error('GetDisplayName returned no wide string') }
		decoded := decode_utf16(&wide.native_strings[0].units, false, true)!
		paths << native_string(&decoded)
	}
	return TaskResult{ present: true, paths: paths }
}

pub fn file_save_dialog(environment &Environment, directory NativeString, suggested_name ?string, window ?u64) !TaskResult {
	dialog := environment.object(NativeCall{ op: .file_save_dialog_new })!
	defer { drop_owned(dialog) }
	if directory.units.len > 0 {
		canonical := environment.call(NativeCall{ op: .canonicalize_path, paths: [directory.clone()] }) or {
			environment.log(.error, 'failed to canonicalize directory: ${err.msg()}')
			NativeReply{}
		}
		if canonical.native_strings.len > 0 {
			simplified := environment.call(NativeCall{ op: .simplify_path, paths: [canonical.native_strings[0].clone()] })!
			if simplified.native_strings.len == 0 {
				return error('dunce.simplified returned no path')
			}
			path_text := simplified.native_strings[0].lossy()
			path_item := environment.object(NativeCall{ op: .create_shell_item, strings: [path_text] })!
			defer { drop_owned(path_item) }
			_ := environment.call(NativeCall{
				op:      .dialog_set_folder
				objects: [
					dialog.clone(),
					path_item.clone(),
				]
			}) or {
				environment.log(.error, 'failed to set dialog folder: ${err.msg()}')
				NativeReply{}
			}
		}
	}
	if name := suggested_name {
		_ := environment.call(NativeCall{ op: .dialog_set_file_name, objects: [dialog.clone()], strings: [name] }) or {
			environment.log(.error, 'failed to set file name: ${err.msg()}')
			NativeReply{}
		}
	}
	_ := environment.call(NativeCall{
		op:      .dialog_set_file_types
		objects: [dialog.clone()]
		strings: [
			'All files',
			'*.*',
		]
	})!
	_ := environment.call(NativeCall{ op: .dialog_show, objects: [dialog.clone()], hwnd: window or { 0 } }) or {
		if failure_is(err, .cancelled_hresult) { return TaskResult{} }
		return err
	}
	item := environment.object(NativeCall{ op: .dialog_get_result, objects: [dialog.clone()] })!
	defer { drop_owned(item) }
	wide := environment.call(NativeCall{ op: .shell_item_display_name, objects: [item.clone()] })!
	defer { drop_owned(wide) }
	if wide.native_strings.len == 0 { return error('GetDisplayName returned no wide string') }
	text := decode_utf16(&wide.native_strings[0].units, false, true)!
	// NativeReply owns the PWSTR allocation lease; releasing it invokes CoTaskMemFree.
	return TaskResult{ present: true, paths: [native_string(&text)] }
}

pub fn (request &DialogRequest) run(environment &Environment, owner ?u64) !TaskResult {
	if request.save {
		return file_save_dialog(environment, request.directory.clone(), request.suggested_name, owner)
	}
	return file_open_dialog(environment, request.options.clone(), owner)
}

pub fn load_icon(environment &Environment) !u64 {
	module_handle := environment.call(NativeCall{ op: .get_module_handle }) or { return error('unable to get module handle: ${err.msg()}') }
	result := environment.call(NativeCall{
		op:     .load_icon
		hwnd:   module_handle.number
		values: [
			u64(1),
			u64(1),
			u64(0),
			u64(0),
			u64(0x8040),
		]
	}) or {
		return error('unable to load icon file: ${err.msg()}')
	}
	return result.number
}

pub fn should_auto_hide_scrollbars(environment &Environment) !bool {
	settings := environment.object(NativeCall{ op: .ui_settings_new })!
	defer { drop_owned(settings) }
	return environment.call(NativeCall{ op: .auto_hide_scrollbars, objects: [settings.clone()] })!.boolean
}

pub fn check_device_lost(environment &Environment, devices &Object) bool {
	_ := environment.call(NativeCall{ op: .device_removed_reason, objects: [devices.clone()] }) or {
		environment.log(.error, 'DirectX device lost detected: ${err.msg()}')
		return true
	}
	return false
}

pub fn check_can_show_windows(environment &Environment, requested &GraphicalEnvironment) ! {
	current := environment.call(NativeCall{ op: .graphical_environment })!.environment
	if requested_id := requested.session_id {
		if current_id := current.session_id {
			if requested_id != current_id {
				return error("windows can only be shown in this process's session (${current_id}), not session ${requested_id}")
			}
		}
	}
	if !is_window_station_visible(environment) {
		return error("this process's window station is not interactive, so it can't show windows")
	}
}

pub fn is_window_station_visible(environment &Environment) bool {
	station := environment.call(NativeCall{ op: .get_window_station }) or { return false }
	flags := environment.call(NativeCall{ op: .get_user_object_flags, hwnd: station.number }) or { return false }
	return flags.number & 1 != 0
}

pub fn register_platform_window_class(environment &Environment) {
	// The adapter installs windowsplatform.window_procedure as lpfnWndProc.
	environment.log_call(NativeCall{ op: .register_class, strings: [platform_window_class_name] })
}
