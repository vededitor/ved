module zedcli

import sync.arc

pub fn restart_cli_args(host &arc.Arc[Runtime], flatpak_dir &string, invocation_args &[]string) []string {
	mut args := []string{}
	if '--zed' !in *invocation_args {
		args << '--zed'.to_owned()
		binary := 'libexec/zed-editor'
		args << host.get().api.join_path(flatpak_dir, &binary)
	}
	args << invocation_args.clone()
	return args
}

pub fn ld_extra_libs(host &arc.Arc[Runtime]) {
	environment := host.get().api.environment()
	mut paths := if value := environment['LD_LIBRARY_PATH'] { value.split(':') } else { []string{} }
	if extra := environment[extra_lib_env_name] {
		assert !extra.contains(':'), 'invalid joined library path'
		paths << extra.clone()
	}
	value := paths.join(':')
	key := 'LD_LIBRARY_PATH'
	host.get().api.set_env(&key, &value)
}

pub fn get_flatpak_dir(host &arc.Arc[Runtime]) ?string {
	environment := host.get().api.environment()
	if no_escape_env_name in environment { return none }
	id := environment['FLATPAK_ID'] or { return none }
	if !id.starts_with('dev.zed.Zed') { return none }
	output := host.get().api.command_output(&Command{
		program: '/usr/bin/flatpak-spawn'
		args:    [
			'--host'.to_owned(),
			'flatpak'.to_owned(),
			'info'.to_owned(),
			'--show-location'.to_owned(),
			id.clone(),
		]
	}) or { panic(err.msg()) }
	assert output.stdout_valid_utf8, 'invalid UTF-8 in flatpak install directory'
	directory := output.stdout.trim_space()
	files := 'files'
	return host.get().api.join_path(&directory, &files)
}

pub fn get_xdg_env_args(host &arc.Arc[Runtime]) []string {
	mut args := []string{}
	for key, value in host.get().api.environment() {
		if key in ['XDG_DATA_HOME', 'XDG_CONFIG_HOME', 'XDG_CACHE_HOME', 'XDG_STATE_HOME'] {
			args << '--env=FLATPAK_${key}=${value}'
		}
	}
	return args
}

pub fn try_restart_to_host(host &arc.Arc[Runtime]) ! {
	if directory := get_flatpak_dir(host) {
		mut args := ['/usr/bin/flatpak-spawn'.to_owned(), '--host'.to_owned()]
		args << get_xdg_env_args(host)
		args << '--env=ZED_UPDATE_EXPLANATION=Please use flatpak to update zed'.to_owned()
		library_name := 'lib'
		library := host.get().api.join_path(&directory, &library_name)
		args << '--env=${extra_lib_env_name}=${library}'
		binary_name := 'bin/zed'
		args << host.get().api.join_path(&directory, &binary_name)
		invocation := host.get().api.argv()
		args << restart_cli_args(host, &directory, &invocation)
		host.get().api.exec(&Command{ program: '/usr/bin/flatpak-spawn', args: args }) or {
			message := 'failed restart cli on host: ${err.msg()}'
			host.get().api.print_line(&message, true)
			return error_with_code(message, 1)
		}
		return error_with_code('host exec returned unexpectedly', 1)
	}
}

pub fn set_bin_if_no_escape(host &arc.Arc[Runtime], args Args) Args {
	mut value := args
	environment := host.get().api.environment()
	id := (environment['FLATPAK_ID'] or { ''.to_owned() }).clone()
	if no_escape_env_name in environment && id.starts_with('dev.zed.Zed') && !value.zed.present {
		value.zed = some_string('/app/libexec/zed-editor'.to_owned())
		key := 'ZED_UPDATE_EXPLANATION'
		value_text := 'Please use flatpak to update zed'
		host.get().api.set_env(&key, &value_text)
	}
	return value
}
