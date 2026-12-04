// SPDX-License-Identifier: GPL-3.0-or-later
module shellutil

import os
import encoding.utf8

pub enum Target {
	unix
	windows
}

// Retain one runtime for the lifetime of a process to preserve the source's
// LazyLock discovery cache. The callbacks adapt external platform facilities.
pub struct ShellRuntime implements Owned {
pub:
	target               Target
	get_env              fn (&string) ?string         = native_get_env
	find_program         fn (&string) ?string         = native_find_program
	is_file              fn (&string) bool            = native_is_file
	join_path            fn (&string, &string) string = native_join_path
	parent_path          fn (&string) ?string         = native_parent_path
	file_stem            fn (&string) string          = native_file_stem
	windows_system_shell fn () string                 = missing_windows_system_shell
	found_bash           fn (&string)                 = ignore_found_bash
mut:
	bash_checked bool
	bash_cache   []string
}

pub fn native_runtime() ShellRuntime {
	$if windows {
		return ShellRuntime{ target: .windows }
	}
	return ShellRuntime{}
}

fn native_get_env(name &string) ?string { return os.getenv_opt(*name) }

fn native_find_program(name &string) ?string {
	return os.find_abs_path_of_executable(*name) or { return none }
}

fn native_is_file(path &string) bool { return os.is_file(*path) }

fn native_join_path(root &string, name &string) string { return os.join_path(*root, *name) }

fn native_parent_path(path &string) ?string {
	if path.len == 0 { return none }
	$if windows {
		parent := os.dir(*path)
		if parent == *path { return none }
		return if parent == '.' && !path.contains('/') && !path.contains('\\') {
			''
		} else {
			parent
		}
	}
	mut end := path.len
	for end > 0 {
		if (*path)[end - 1] == `/` {
			end--
			continue
		}
		if end >= 2 && (*path)[end - 2..end] == '/.' {
			end -= 2
			continue
		}
		break
	}
	if end == 0 { return none }
	mut start := end
	for start > 0 && (*path)[start - 1] != `/` { start-- }
	if start == 0 { return '' }
	for start > 1 && (*path)[start - 1] == `/` { start-- }
	if start == 1 && (*path)[0] == `/` { return '/' }
	return (*path)[..start]
}

fn native_file_stem(path &string) string {
	mut normalized := path.clone()
	$if windows {
		normalized = normalized.replace('\\', '/')
	}
	mut end := normalized.len
	for end > 0 {
		if normalized[end - 1] == `/` {
			end--
			continue
		}
		if end >= 2 && normalized[end - 2..end] == '/.' {
			end -= 2
			continue
		}
		break
	}
	mut start := end
	for start > 0 && normalized[start - 1] != `/` { start-- }
	name := normalized[start..end]
	if name in ['', '.', '..'] { return path.clone() }
	if dot := name.last_index('.') {
		if dot > 0 { return name[..dot] }
	}
	return name
}

fn missing_windows_system_shell() string {
	panic('connect gpui_util.get_windows_system_shell through ShellRuntime.windows_system_shell')
}

fn ignore_found_bash(path &string) { _ = path.len }

pub fn get_windows_system_shell(runtime &ShellRuntime) string {
	return if runtime.target == .windows { runtime.windows_system_shell() } else { 'cmd.exe' }
}

pub fn get_system_shell(runtime &ShellRuntime) string {
	if runtime.target == .windows { return get_windows_system_shell(runtime) }
	key := 'SHELL'
	value := runtime.get_env(&key) or { return '/bin/sh' }
	if !utf8.validate_str(value) { return '/bin/sh' }
	return value
}

pub fn get_default_system_shell(runtime &ShellRuntime) string {
	return if runtime.target == .windows { get_windows_system_shell(runtime) } else { '/bin/sh' }
}

pub fn get_default_system_shell_preferring_bash(mut runtime ShellRuntime) string {
	if runtime.target == .windows {
		return get_windows_bash(mut runtime) or { get_windows_system_shell(&runtime) }
	}
	return '/bin/sh'
}

fn find_bash_in_installation(root &string, runtime &ShellRuntime) ?string {
	launcher_name := 'git-bash.exe'
	launcher := runtime.join_path(root, &launcher_name)
	if !runtime.is_file(&launcher) { return none }
	bin_name := 'bin'
	bin := runtime.join_path(root, &bin_name)
	bash_name := 'bash.exe'
	bash := runtime.join_path(&bin, &bash_name)
	if !runtime.is_file(&bash) { return none }
	return bash
}

fn find_bash_in_git(runtime &ShellRuntime) ?string {
	key := 'GIT_INSTALL_ROOT'
	if root := runtime.get_env(&key) {
		if bash := find_bash_in_installation(&root, runtime) { return bash }
	}
	name := 'git'
	git := runtime.find_program(&name) or { return none }
	binary_directory := runtime.parent_path(&git) or { return none }
	parent := runtime.parent_path(&binary_directory) or { return none }
	if bash := find_bash_in_installation(&parent, runtime) { return bash }
	grandparent := runtime.parent_path(&parent) or { return none }
	return find_bash_in_installation(&grandparent, runtime)
}

pub fn get_windows_bash(mut runtime ShellRuntime) ?string {
	if !runtime.bash_checked {
		runtime.bash_checked = true
		if path := find_bash_in_git(&runtime) {
			runtime.bash_cache << path
			runtime.found_bash(&runtime.bash_cache[0])
		}
	}
	if runtime.bash_cache.len > 0 { return runtime.bash_cache[0].clone() }
	return none
}
