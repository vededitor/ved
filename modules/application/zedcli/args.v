module zedcli

pub fn parse_args(argv &[]string, platform Platform, uninstall_enabled bool) !Args {
	mut result := Args{}
	mut seen := map[string]bool{}
	mut trailing := false
	mut i := 0
	for i < argv.len {
		arg := argv[i].clone()
		if trailing {
			result.paths_with_position << arg.clone()
			i++
			continue
		}
		if arg == '--' {
			trailing = true
			i++
			continue
		}
		if !arg.starts_with('-') || arg == '-' {
			trailing = true
			result.paths_with_position << arg.clone()
			i++
			continue
		}
		if arg.starts_with('--') {
			parts := arg[2..].split_nth('=', 2)
			name := parts[0].clone()
			mut values := []string{}
			if parts.len == 2 { values << parts[1].clone() }
			record_option(mut seen, name.clone())!
			count := match name {
				'diff' { 2 }
				'user-data-dir', 'zed', 'dev-server-token', 'wsl', 'completions', 'askpass' { 1 }
				else { 0 }
			}
			if count == 0 && values.len > 0 {
				return error_with_code('unexpected value for --${name}', 2)
			}
			for values.len < count {
				i++
				if i >= argv.len {
					return error_with_code('--${name} requires ${count} value(s)', 2)
				}
				if argv[i].starts_with('-') {
					return error_with_code('--${name} requires a value', 2)
				}
				values << argv[i].clone()
			}
			match name {
				'wait' { result.wait = true }
				'add', 'new', 'reuse', 'existing', 'classic' {
					result.select_behavior(name.clone())
				}
				'version' { result.version = true }
				'foreground' { result.foreground = true }
				'user-data-dir' { result.user_data_dir = some_string(values[0].clone()) }
				'zed' { result.zed = some_string(values[0].clone()) }
				'dev-server-token' { result.dev_server_token = some_string(values[0].clone()) }
				'wsl' {
					if platform != .windows {
						return error_with_code('unexpected argument --wsl', 2)
					}
					result.wsl = some_string(values[0].clone())
				}
				'system-specs' { result.system_specs = true }
				'debug-state' { result.debug_state = true }
				'dev-container' { result.dev_container = true }
				'diff' { result.diff << values.clone() }
				'completions' {
					result.completions = match values[0] {
						'bash' { Shell.bash }
						'fish' { .fish }
						'zsh' { .zsh }
						'powershell' { .powershell }
						'elvish' { .elvish }
						else { return error_with_code('invalid shell ${values[0]}', 2) }
					}
				}
				'uninstall' {
					if !uninstall_enabled || platform !in [.linux, .macos] {
						return error_with_code('unexpected argument --uninstall', 2)
					}
					result.uninstall = true
				}
				'askpass' { result.askpass = some_string(values[0].clone()) }
				'help' {
					result.help = true
					return result
				}
				else { return error_with_code('unexpected argument --${name}', 2) }
			}
		} else {
			for flag in arg[1..].bytes() {
				name := match flag {
					`w` { 'wait' }
					`a` { 'add' }
					`n` { 'new' }
					`r` { 'reuse' }
					`e` { 'existing' }
					`v` { 'version' }
					`h` { 'help' }
					else {
						return error_with_code('unexpected short argument ${flag.ascii_str()}', 2)
					}
				}
				record_option(mut seen, name)!
				match flag {
					`w` { result.wait = true }
					`a` { result.select_behavior('add') }
					`n` { result.select_behavior('new') }
					`r` { result.select_behavior('reuse') }
					`e` { result.select_behavior('existing') }
					`v` { result.version = true }
					`h` {
						result.help = true
						return result
					}
					else {
						return error_with_code('unexpected short argument ${flag.ascii_str()}', 2)
					}
				}
			}
		}
		i++
	}
	return result
}

fn (mut args Args) select_behavior(name string) {
	args.add = name == 'add'
	args.new_window = name == 'new'
	args.reuse = name == 'reuse'
	args.existing = name == 'existing'
	args.classic = name == 'classic'
}

pub fn (args &Args) open_behavior() OpenBehavior {
	if args.new_window { return .always_new }
	if args.add { return .add }
	if args.existing { return .existing_window }
	if args.classic { return .classic }
	if args.reuse { return .reuse }
	return .default_behavior
}

pub fn args_help() string {
	spec := command_spec(.linux, true, 'zed')
	return spec.help_text()
}

fn record_option(mut seen map[string]bool, name string) ! {
	if name == 'diff' { return }
	if name in seen {
		return error_with_code('the argument --${name} cannot be used multiple times', 2)
	}
	if name in ['add', 'new', 'reuse', 'existing', 'classic'] {
		for conflicting in ['add', 'new', 'reuse', 'existing', 'classic'] {
			seen.delete(conflicting)
		}
	}
	seen[name] = true
}
