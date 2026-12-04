// vtest vflags: -ownership
module shellutil

fn env_missing(name &string) ?string {
	_ = name
	return none
}

fn env_shell(name &string) ?string {
	if *name == 'SHELL' { return '/custom/fish' }
	return none
}

fn env_invalid(name &string) ?string {
	_ = name
	return '\xff'
}

fn env_git(name &string) ?string {
	if *name == 'GIT_INSTALL_ROOT' { return '/git' }
	return none
}

fn locate_git(name &string) ?string {
	if *name == 'git' { return '/git/mingw64/bin/git.exe' }
	return none
}

fn no_program(name &string) ?string {
	_ = name
	return none
}

fn installation_files(path &string) bool {
	return *path in ['/git/git-bash.exe', '/git/bin/bash.exe']
}

fn launcher_only(path &string) bool { return *path == '/git/git-bash.exe' }

fn windows_shell() string { return 'powershell.exe' }

fn test_unix_system_environment_defaults_and_invalid_utf8() {
	missing := ShellRuntime{ get_env: env_missing }
	custom := ShellRuntime{ get_env: env_shell }
	invalid := ShellRuntime{ get_env: env_invalid }
	assert get_system_shell(&missing) == '/bin/sh'
	assert get_system_shell(&custom) == '/custom/fish'
	assert get_default_system_shell(&custom) == '/bin/sh'
	assert get_system_shell(&invalid) == '/bin/sh'
	assert get_windows_system_shell(&custom) == 'cmd.exe'
	assert Shell{}.shell_kind(true, &custom) == .fish
}

fn test_windows_discovery_environment_path_ancestors_and_cache() {
	mut from_env := ShellRuntime{ target: .windows, get_env: env_git, find_program: no_program, is_file: installation_files, windows_system_shell: windows_shell }
	assert get_default_system_shell_preferring_bash(mut from_env) == '/git/bin/bash.exe'
	assert from_env.bash_checked && from_env.bash_cache[0] == '/git/bin/bash.exe'
	assert get_windows_bash(mut from_env) or { '' } == '/git/bin/bash.exe'
	mut from_path := ShellRuntime{ target: .windows, get_env: env_missing, find_program: locate_git, is_file: installation_files, windows_system_shell: windows_shell }
	assert get_windows_bash(mut from_path) or { '' } == '/git/bin/bash.exe'
	mut no_bash := ShellRuntime{ target: .windows, get_env: env_git, find_program: no_program, is_file: launcher_only, windows_system_shell: windows_shell }
	assert get_windows_bash(mut no_bash) == none
	assert get_default_system_shell_preferring_bash(mut no_bash) == 'powershell.exe'
	assert get_system_shell(&no_bash) == 'powershell.exe'
	assert get_default_system_shell(&no_bash) == 'powershell.exe'
}

fn test_native_path_component_rules_preserve_host_separator_semantics() {
	$if !windows {
		for path, parent in {
			'/a/b':        '/a'
			'foo/.':       ''
			'foo/..':      'foo'
			'foo':         ''
			r'C:\git.exe': ''
		} {
			assert native_parent_path(&path) or { panic('parent missing') } == parent
		}
		root := '/'
		assert native_parent_path(&root) == none
		for path, stem in {
			'/bin/pwsh/./': 'pwsh'
			'.pwsh':        '.pwsh'
			'pwsh.exe':     'pwsh'
			'/bin/..':      '/bin/..'
			r'C:\pwsh.exe': r'C:\pwsh'
		} {
			assert native_file_stem(&path) == stem
		}
	}
}
