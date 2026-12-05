module zedcli

import strconv
import sync.arc

pub fn main_entry(host &arc.Arc[Runtime]) RunTask {
	if host.get().api.platform() == .windows {
		host.get().api.windows_sandbox_launcher() or {
			message := 'error: ${err.msg()}'
			host.get().api.print_line(&message, true)
			return completed_task(host, 1, true)
		}
	}
	return run(host) or {
		message := 'error: ${err.msg()}'
		host.get().api.print_line(&message, true)
		completed_task(host, if err.code() == 2 { 2 } else { 1 }, true)
	}
}

pub fn run(host &arc.Arc[Runtime]) !RunTask {
	mut task := new_run_task(host)
	task.prepare() or {
		task.drop()
		return err
	}
	return task
}

fn (mut task RunTask) prepare() ! {
	host := &task.host
	api := task.host.get()
	platform := api.api.platform()
	if platform != .windows { api.api.prevent_root_execution()! }
	if platform == .linux {
		try_restart_to_host(host)!
		ld_extra_libs(host)
	}
	argv := api.api.argv()
	if platform == .macos && argv.len > 0 && argv[0].starts_with('--') {
		name := argv[0][2..]
		if channel := api.api.parse_channel(&name) {
			spawn_channel_cli(host, channel, argv[1..].clone())!
			task.complete = true
			return
		}
	}
	environment := api.api.environment()
	if socket := environment['ZED_ASKPASS_SOCKET'] {
		api.api.askpass(&socket, &argv, true)
		task.complete = true
		return
	}
	mut args := parse_args(&argv, platform, api.api.uninstall_enabled())!
	if args.help {
		spec := command_spec(platform, api.api.uninstall_enabled(), 'zed')
		message := spec.help_text()
		api.api.print_line(&message, false)
		task.complete = true
		return
	}
	if args.askpass.present {
		api.api.askpass(&args.askpass.value, &[]string{}, false)
		task.complete = true
		return
	}
	user_data_dir := args.user_data_dir.clone()
	if user_data_dir.present { api.api.set_custom_data_dir(&user_data_dir.value) }
	if platform == .linux { args = set_bin_if_no_escape(host, args) }
	mut app := detect(host, &args.zed) or { return error('Bundle detection: ${err.msg()}') }
	defer { app.drop() }
	if shell := args.completions {
		executable := api.api.current_exe()!
		file_name := api.api.file_name_utf8(&executable) or { return error('--completions expects a UTF-8 name for cli bin') }
		spec := command_spec(platform, api.api.uninstall_enabled(), file_name)
		api.api.completions(&spec, shell)
		task.complete = true
		return
	}
	if args.version {
		message := app.zed_version_string()
		api.api.print_line(&message, false)
		task.complete = true
		return
	}
	if args.system_specs {
		return error('The `--system-specs` argument is not supported in the Zed CLI, only on Zed binary.\nTo retrieve the system specs on the command line, run the following command:\n${app.path()} --system-specs')
	}
	if args.uninstall {
		mut directory := new_temp(host, .temp_dir, api.api.temp_dir()!)
		defer { directory.drop() }
		script_name := 'uninstall.sh'
		script := api.api.join_path(&directory.path, &script_name)
		contents := api.api.uninstall_script()
		api.api.write_file(&script, &contents)!
		api.api.set_permissions(&script, 0o755)!
		output := api.api.command_status(&Command{
			program: 'sh'
			args:    [script]
			env:     {
				'ZED_CHANNEL': api.api.channel()
			}
		}) or { return error('Failed to execute uninstall script: ${err.msg()}') }
		task.complete = true
		task.outcome = RunOutcome{ exit_code: output.code or { 1 }, explicit_exit: true }
		return
	}
	server := api.api.new_server() or { return error('Handshake before Zed spawn: ${err.msg()}') }
	url := 'zed-cli://${server.path}'
	task.senders = [new_sender(host, &task.exit_status, own_resource(host, .server, server.id))]
	open_behavior := args.open_behavior()
	pass_environment := platform != .windows && (platform !in [.linux, .freebsd] || api.api.is_terminal(false))
	env := if pass_environment {
		Environment{ present: true, values: api.api.environment() }
	} else {
		Environment{}
	}
	mut pairs := []FilePair{}
	mut diff_all := false
	for i := 0; i < args.diff.len; i += 2 {
		if api.api.is_dir(&args.diff[i]) || api.api.is_dir(&args.diff[i + 1]) { diff_all = true }
		left := api.api.parse_path(&args.diff[i])!
		right := api.api.parse_path(&args.diff[i + 1])!
		if !diff_path_exists(host, &left) { return error('--diff path does not exist: ${left}') }
		if !diff_path_exists(host, &right) { return error('--diff path does not exist: ${right}') }
		pairs << FilePair{left, right}
	}
	mut expanded := expand_directory_diff_pairs(host, pairs)!
	defer { expanded.drop() }
	for i in 0 .. expanded.temps.len { expanded.temps[i].keep_dir()! }
	mut paths := []string{}
	mut urls := []string{}
	for path in args.paths_with_position {
		if url_prefixes.any(path.starts_with(it)) {
			urls << path.clone()
		} else if path == '-' && args.paths_with_position.len == 1 {
			mut file := new_temp(host, .temp_file, api.api.temp_file()!)
			defer { file.drop() }
			paths << file.path.clone()
			task.copies << CopyTask{ host: host.clone(), files: [file.keep_file()!], stdin: true }
		} else {
			mut inputs := anonymous_fd(host, &path)
			defer { inputs = []OwnedResource{} }
			if inputs.len > 0 {
				mut file := new_temp(host, .temp_file, api.api.temp_file()!)
				defer { file.drop() }
				paths << file.path.clone()
				output := file.keep_file()!
				task.copies << CopyTask{ host: host.clone(), files: [inputs.pop(), output] }
			} else if platform == .windows && args.wsl.present {
				urls << 'file://' + parse_path_in_wsl(host, &path, &args.wsl.value)!
			} else {
				paths << api.api.parse_path(&path)!
			}
		}
	}
	if args.dev_server_token.present {
		return error('Dev servers were removed in v0.157.x please upgrade to SSH remoting: https://zed.dev/docs/remote-development')
	}
	worker_name := 'RayonWorker'
	api.api.configure_worker_pool(4, 10 * 1024 * 1024, &worker_name) or { panic(err.msg()) }
	cwd := if value := api.api.current_dir() { some_string(value) } else { OptionalString{} }
	request := CliRequest{
		kind:          .open
		paths:         paths
		urls:          urls
		diff_paths:    expanded.pairs.clone()
		diff_all:      diff_all
		wsl:           if platform == .windows {
			args.wsl.clone()
		} else {
			OptionalString{}
		}
		wait:          args.wait
		open_behavior: open_behavior
		environment:   env
		user_data_dir: user_data_dir.clone()
		dev_container: args.dev_container
		cwd:           cwd
	}
	if args.debug_state {
		task.senders[0].request = CliRequest{ kind: .debug_state }
	} else {
		task.senders[0].request = request
	}
	for i in 0 .. task.copies.len { task.copies[i].start() or { panic(err.msg()) } }
	if args.foreground {
		task.foreground = [app.run_foreground(url, &user_data_dir)!]
	} else {
		app.launch(url, &user_data_dir)!
	}
}

pub fn anonymous_fd(host &arc.Arc[Runtime], path &string) []OwnedResource {
	platform := host.get().api.platform()
	mut text := ''.to_owned()
	if platform == .linux {
		if !path.starts_with('/proc/self/fd/') { return []OwnedResource{} }
		link := host.get().api.read_link(path) or { return []OwnedResource{} }
		prefix := 'memfd:'
		if !host.get().api.path_starts_with(&link, &prefix) { return []OwnedResource{} }
		text = path[14..].clone()
	} else if platform in [.macos, .freebsd] {
		if !path.starts_with('/dev/fd/') { return []OwnedResource{} }
		type_ := host.get().api.metadata_type(path) or { return []OwnedResource{} }
		if type_ !in [.fifo, .socket] { return []OwnedResource{} }
		text = path[8..].clone()
	} else {
		return []OwnedResource{}
	}
	fd := strconv.parse_int(text, 10, 32) or { return []OwnedResource{} }
	id := host.get().api.adopt_file(int(fd)) or { return []OwnedResource{} }
	return [own_resource(host, .file, id)]
}

pub fn prompt_open_behavior(host &arc.Arc[Runtime]) ?CliBehaviorSetting {
	if !host.get().api.is_terminal(true) { return none }
	existing_text := 'zed --existing'
	existing := host.get().api.style_blue(&existing_text)
	classic_text := 'zed --classic'
	classic := host.get().api.style_blue(&classic_text)
	command_text := 'zed <path>'
	command := host.get().api.style_blue(&command_text)
	items := ['Add to existing Zed window (${existing})', 'Open a new window (${classic})']
	prompt := 'Configure default behavior for ${command}\nYou can change this later in Zed settings'
	selection := host.get().api.prompt_selection(&prompt, &items, 0) or { return none }
	return if selection == 0 {
		CliBehaviorSetting.existing_window
	} else {
		CliBehaviorSetting.new_window
	}
}
