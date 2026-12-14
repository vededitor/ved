module zedcli

import sync.arc

pub fn detect(host &arc.Arc[Runtime], path &OptionalString) !InstalledApplication {
	return match host.get().api.platform() {
		.windows { windows_detect(host, path) }
		.macos { mac_detect(host, path) }
		else { linux_detect(host, path) }
	}
}

pub fn linux_detect(host &arc.Arc[Runtime], path &OptionalString) !InstalledApplication {
	location := detect_executable(host, path, &['../libexec/zed-editor', '../lib/zed/zed-editor',
		'./zed'])!
	return InstalledApplication{ kind: .linux, host: host.clone(), location: location }
}

pub fn windows_detect(host &arc.Arc[Runtime], path &OptionalString) !InstalledApplication {
	location := detect_executable(host, path, &['../Zed.exe', '../lib/zed/zed-editor.exe', './zed.exe'])!
	return InstalledApplication{ kind: .windows, host: host.clone(), location: location }
}

fn detect_executable(host &arc.Arc[Runtime], path &OptionalString, candidates &[]string) !string {
	if path.present { return host.get().api.canonicalize(&path.value) }
	cli := host.get().api.current_exe()!
	directory := host.get().api.parent_path(&cli) or { return error('no parent path for cli') }
	for candidate in candidates {
		joined := host.get().api.join_path(&directory, candidate)
		canonical := host.get().api.canonicalize(&joined) or { continue }
		if canonical != cli { return canonical }
	}
	return error('could not find any of: ${candidates.join(', ')}')
}

pub fn locate_bundle(host &arc.Arc[Runtime]) !string {
	executable := host.get().api.current_exe()!
	cli := host.get().api.canonicalize(&executable)!
	mut path := cli.clone()
	for (host.get().api.extension(&path) or { '' }) != 'app' {
		path = host.get().api.parent_path(&path) or { return error('cannot find app bundle containing ${cli}') }
	}
	return path
}

pub fn mac_detect(host &arc.Arc[Runtime], path &OptionalString) !InstalledApplication {
	location := if path.present {
		host.get().api.canonicalize(&path.value) or { return error('Args bundle path ${path.value} canonicalization: ${err.msg()}') }
	} else {
		locate_bundle(host) or { return error('bundle autodiscovery: ${err.msg()}') }
	}
	if (host.get().api.extension(&location) or { '' }) == 'app' {
		plist_relative_path := 'Contents/Info.plist'
		plist_path := host.get().api.join_path(&location, &plist_relative_path)
		plist := host.get().api.read_plist(&plist_path) or { return error('Reading *.app bundle plist file at ${plist_path}: ${err.msg()}') }
		return InstalledApplication{ kind: .mac_bundle, host: host.clone(), location: location, short_version: plist.bundle_short_version_string.clone() }
	}
	return InstalledApplication{ kind: .mac_local, host: host.clone(), location: location }
}

pub fn (app &InstalledApplication) zed_version_string() string {
	if app.kind in [.mac_bundle, .mac_local] { return mac_zed_version_string(app) }
	return platform_zed_version_string(app)
}

pub fn platform_zed_version_string(app &InstalledApplication) string {
	channel := app.host.get().api.channel()
	prefix := if channel == 'stable' { ''.to_owned() } else { channel + ' ' }
	commit := app.host.get().api.commit_sha()
	suffix := if commit.present { ' ${commit.value} ' } else { ''.to_owned() }
	return 'Zed ${prefix}${app.host.get().api.release_version()}${suffix} – ${app.location}'
}

pub fn mac_zed_version_string(app &InstalledApplication) string {
	return 'Zed ${app.bundle_version()} – ${app.location}'
}

pub fn (app &InstalledApplication) bundle_version() string {
	return if app.kind == .mac_bundle {
		app.short_version.clone()
	} else {
		'<development>'.to_owned()
	}
}

pub fn (app &InstalledApplication) path() string {
	binary := 'Contents/MacOS/zed'
	return if app.kind == .mac_bundle {
		app.host.get().api.join_path(&app.location, &binary)
	} else {
		app.location.clone()
	}
}

pub fn (app &InstalledApplication) launch(url string, user_data_dir &OptionalString) ! {
	match app.kind {
		.linux { linux_launch(app, url, user_data_dir)! }
		.windows { windows_launch(app, url, user_data_dir)! }
		.mac_bundle, .mac_local { mac_launch(app, url, user_data_dir)! }
	}
}

pub fn linux_launch(app &InstalledApplication, url string, user_data_dir &OptionalString) ! {
	directory := if user_data_dir.present {
		user_data_dir.value.clone()
	} else {
		app.host.get().api.data_dir()
	}
	name := 'zed-${app.host.get().api.channel()}.sock'
	path := app.host.get().api.join_path(&directory, &name)
	mut socket := own_resource(&app.host, .unix_datagram, app.host.get().api.unix_datagram()!)
	defer { socket.drop() }
	app.host.get().api.connect_datagram(socket.raw(), &path) or {
		app.boot_background(url, user_data_dir)!
		return
	}
	app.host.get().api.send_datagram(socket.raw(), &url)!
}

pub fn (app &InstalledApplication) boot_background(url string, user_data_dir &OptionalString) ! {
	outcome := app.host.get().api.fork()!
	if outcome == .parent { return }
	name := app.host.get().api.force_cli_mode_env_name()
	empty := ''
	app.host.get().api.set_env(&name, &empty)
	app.host.get().api.setsid() or {
		message := 'failed to setsid: ${err.msg()}'
		app.host.get().api.print_line(&message, true)
		return error_with_code(message, 1)
	}
	app.host.get().api.close_standard_fds() or {
		message := 'failed to close_fd: ${err.msg()}'
		app.host.get().api.print_line(&message, true)
	}
	mut args := [app.location.clone(), url]
	if user_data_dir.present { args << ['--user-data-dir'.to_owned(), user_data_dir.value.clone()] }
	app.host.get().api.exec(&Command{ program: app.location.clone(), args: args }) or {
		message := 'failed to exec ${app.location}: ${err.msg()}'
		app.host.get().api.print_line(&message, true)
		return error_with_code(message, 1)
	}
	return error_with_code('exec returned unexpectedly', 1)
}

pub fn (app &InstalledApplication) wait_for_socket(address &SocketAddress, socket &OwnedResource) ! {
	for _ in 0 .. 100 {
		app.host.get().api.sleep_ms(10)
		app.host.get().api.connect_address(socket.raw(), address) or { continue }
		return
	}
	app.host.get().api.connect_address(socket.raw(), address)!
}

pub fn check_single_instance(host &arc.Arc[Runtime]) !bool {
	name := host.get().api.app_identifier() + '-Instance-Mutex'
	result := host.get().api.create_mutex(&name) or { panic('Unable to create instance sync event: ${err.msg()}') }
	mut mutex := own_resource(host, .mutex, result.handle)
	mutex.drop()
	return !result.already_exists
}

pub fn windows_launch(app &InstalledApplication, url string, user_data_dir &OptionalString) ! {
	if check_single_instance(&app.host)! {
		mut args := [url]
		if user_data_dir.present {
			args << ['--user-data-dir'.to_owned(), user_data_dir.value.clone()]
		}
		mut child := own_resource(&app.host, .process, app.host.get().api.spawn(&Command{ program: app.location.clone(), args: args, stdin: Stdio{ kind: .null_device }, stdout: Stdio{ kind: .null_device }, stderr: Stdio{ kind: .null_device } })!)
		child.drop()
	} else {
		name := '\\\\.\\pipe\\${app.host.get().api.app_identifier()}-Named-Pipe'
		mut pipe := own_resource(&app.host, .named_pipe, app.host.get().api.open_named_pipe(&name)!)
		defer { pipe.drop() }
		app.host.get().api.write_pipe(pipe.raw(), &url)!
		pipe.close_checked()!
	}
}

pub fn mac_launch(app &InstalledApplication, url string, user_data_dir &OptionalString) ! {
	if app.kind == .mac_bundle {
		mut app_url := own_resource(&app.host, .cf_url, app.host.get().api.create_cf_url(&app.location, true) or { return error('invalid app path ${app.location}: ${err.msg()}') })
		defer { app_url.drop() }
		mut url_to_open := own_resource(&app.host, .cf_url, app.host.get().api.create_cf_url(&url, false)!)
		defer { url_to_open.drop() }
		mut urls := own_resource(&app.host, .cf_array, app.host.get().api.create_cf_array(url_to_open.raw())!)
		defer { urls.drop() }
		if app.host.get().api.open_bundle(app_url.raw(), urls.raw(), true) != 0 {
			return error('cannot start app bundle ${app.zed_version_string()}')
		}
		return
	}
	parent := app.host.get().api.parent_path(&app.location) or { return error('Executable ${app.location} path has no parent') }
	log_name := 'zed_dev.log'
	log_path := app.host.get().api.join_path(&parent, &log_name)
	mut stderr_file := own_resource(&app.host, .file, app.host.get().api.create_file(&log_path) or { return error('Log file creation in ${parent}: ${err.msg()}') })
	defer { stderr_file.drop() }
	mut stdout_file := own_resource(&app.host, .file, app.host.get().api.clone_file(stderr_file.raw()) or { return error('Cloning descriptor for file ${stderr_file.raw()}: ${err.msg()}') })
	defer { stdout_file.drop() }
	mut args := []string{}
	if user_data_dir.present { args << ['--user-data-dir'.to_owned(), user_data_dir.value.clone()] }
	args << url
	key := app.host.get().api.force_cli_mode_env_name()
	mut child := own_resource(&app.host, .process, app.host.get().api.spawn(&Command{
		program: app.location.clone()
		args:    args
		env:     {
			key: ''
		}
		stderr:  Stdio{ kind: .file, file: stderr_file.raw() }
		stdout:  Stdio{ kind: .file, file: stdout_file.raw() }
	}) or { return error('Spawning ${app.location}: ${err.msg()}') })
	child.drop()
}

pub fn (app &InstalledApplication) run_foreground(url string, user_data_dir &OptionalString) !OwnedResource {
	mut args := [url]
	if app.kind == .windows { args << '--foreground'.to_owned() }
	if user_data_dir.present { args << ['--user-data-dir'.to_owned(), user_data_dir.value.clone()] }
	return own_resource(&app.host, .process, app.host.get().api.spawn(&Command{ program: app.path(), args: args })!)
}

pub fn spawn_channel_cli(host &arc.Arc[Runtime], channel ReleaseChannel, args []string) ! {
	prompt := 'POSIX path of (path to application "${channel.display_name}")'
	output := host.get().api.command_output(&Command{
		program: 'osascript'
		args:    [
			'-e'.to_owned(),
			prompt,
		]
	})!
	if !output.success { return error('Could not determine app path for ${channel.display_name}') }
	if !output.stdout_valid_utf8 { return error('invalid UTF-8 in application path') }
	path := output.stdout.trim_space() + '/Contents/MacOS/cli'
	mut child := own_resource(host, .process, host.get().api.spawn(&Command{ program: path, args: args })!)
	child.drop()
}
