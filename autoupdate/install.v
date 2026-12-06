// SPDX-License-Identifier: GPL-3.0-or-later
module autoupdate

import encoding.utf8

fn join_path(base string, child string) string {
	if child.starts_with('/') || child.starts_with('\\') { return child.clone() }
	if base.len == 0 { return child.clone() }
	separator := if base.contains('\\') && !base.contains('/') { '\\' } else { '/' }
	if base.ends_with('/') || base.ends_with('\\') { return '${base}${child}' }
	return '${base}${separator}${child}'
}

fn path_filename(path string) ?string {
	trimmed := path.trim_right('/\\')
	if trimmed.len == 0 { return none }
	mut start := 0
	for i, b in trimmed.bytes() { if b == `/` || b == `\\` { start = i + 1 } }
	name := trimmed[start..].clone()
	if name == '.' || name == '..' || name.ends_with(':') { return none }
	return name
}

fn path_parent(path string) ?string {
	trimmed := path.trim_right('/\\')
	if trimmed.len == 0 || (trimmed.len == 2 && trimmed[1] == `:`) { return none }
	mut position := -1
	for i, b in trimmed.bytes() { if b == `/` || b == `\\` { position = i } }
	if position < 0 { return '' }
	if position == 0 { return trimmed[..1].clone() }
	if position == 2 && trimmed[1] == `:` { return trimmed[..3].clone() }
	return trimmed[..position].clone()
}

fn path_extension(path string) string {
	name := path_filename(path) or { return '' }
	index := name.last_index('.') or { return '' }
	if index == 0 { return '' }
	return name[index + 1..].clone()
}

fn executable_parent(config &Config) !string {
	if config.current_exe_error.len > 0 { return error(config.current_exe_error) }
	return path_parent(config.current_exe) or { return error('No parent dir for Zed.exe') }
}

pub fn linux_rsync_install_hint(mut host Host) string {
	os_release := host.read_text('/etc/os-release') or { return 'Please install rsync using your package manager' }
	mut ids := []string{}
	for line in os_release.split_into_lines() {
		trimmed := line.trim_space()
		if trimmed.starts_with('ID=') {
			ids << trimmed[3..].trim('"').to_lower()
		} else if trimmed.starts_with('ID_LIKE=') {
			for id in trimmed[8..].trim('"').fields() { ids << id.to_lower() }
		}
	}
	if 'arch' in ids { return 'Install it with: sudo pacman -S rsync' }
	if 'debian' in ids || 'ubuntu' in ids { return 'Install it with: sudo apt install rsync' }
	if 'fedora' in ids || 'rhel' in ids || 'centos' in ids || 'rocky' in ids || 'almalinux' in ids {
		return 'Install it with: sudo dnf install rsync'
	}
	if 'nixos' in ids { return 'Install pkgs.rsync from nixpkgs' }
	return 'Please install rsync using your package manager'
}

pub fn check_dependencies(mut host Host) ! {
	config := host.config()
	if config.os == 'linux' && !host.which('rsync') {
		hint := linux_rsync_install_hint(mut host)
		return MissingDependencyError{ details: 'rsync is required for auto-updates but is not installed. ${hint}' }
	}
	if config.os == 'macos' && !host.which('rsync') {
		return error('Could not auto-update because the required rsync utility was not found.')
	}
}

pub struct InstallerDir implements Drop {
mut:
	path_value string
	temporary  []TempDirectory
}

pub fn new_installer_dir(mut host Host) !InstallerDir {
	config := host.config()
	if config.os == 'windows' { return new_installer_dir_windows(mut host) }
	return new_installer_dir_posix(mut host)
}

pub fn new_installer_dir_posix(mut host Host) !InstallerDir {
	temporary := host.temporary_dir(installer_dir_prefix)!
	path := temporary.path_value.clone()
	return InstallerDir{ path_value: path, temporary: [temporary] }
}

pub fn new_installer_dir_windows(mut host Host) !InstallerDir {
	config := host.config()
	parent := executable_parent(&config)!
	directory := join_path(parent, 'updates')
	if _ := host.metadata(directory.clone()) { host.remove(directory.clone(), .directory_tree)! }
	host.create_dir(directory.clone(), false)!
	return InstallerDir{ path_value: directory }
}

pub fn (directory &'a InstallerDir) path_posix['a]() &'a string { return &directory.path_value }

pub fn (directory &'a InstallerDir) path_windows['a]() &'a string { return &directory.path_value }

pub fn (directory &'a InstallerDir) path['a]() &'a string { return &directory.path_value }

@[markused]
pub fn (mut directory InstallerDir) drop() {
	directory.temporary = []TempDirectory{}
	directory.path_value = ''
}

pub fn target_path(directory &InstallerDir, os string) !string {
	filename := match os {
		'macos' { 'Zed.dmg' }
		'linux' { 'zed.tar.gz' }
		'windows' { 'Zed.exe' }
		else { return error('not supported: ${os}') }
	}
	return join_path(directory.path(), filename)
}

pub struct UnmountTask implements Drop {
mut:
	mount_path string
}

pub fn (task UnmountTask) run(mut host Host) {
	defer { drop_owned(task) }
	unmount_disk_image(task.mount_path.clone(), mut host)
}

@[markused]
pub fn (mut task UnmountTask) drop() { task.mount_path = '' }

pub struct MacOsUnmounter['a] implements Drop {
	background_executor &'a Executor @[required]
mut:
	mount_path string
}

pub fn new_unmounter['a](mount_path string, executor &'a Executor) MacOsUnmounter['a] {
	return MacOsUnmounter['a]{executor, mount_path}
}

pub fn (unmounter MacOsUnmounter) unmount(mut host Host) {
	mut owned := unmounter
	path := owned.mount_path.clone()
	owned.mount_path = ''
	unmount_disk_image(path, mut host)
	drop_owned(owned)
}

@[markused]
pub fn (mut unmounter MacOsUnmounter) drop() {
	if unmounter.mount_path.len == 0 { return }
	path := unmounter.mount_path.clone()
	unmounter.mount_path = ''
	unmounter.background_executor.detach(UnmountTask{path})
}

pub fn unmount_disk_image(mount_path string, mut host Host) {
	command := Command{'hdiutil', ['detach', '-force', mount_path.clone()]}
	if output := host.command(&command) {
		if output.success {
			host.log(.info, 'Successfully unmounted the disk image')
		} else {
			host.log(.error, 'Failed to unmount disk image: ${output.stderr}')
		}
	} else {
		host.log(.error, 'Error while trying to unmount disk image: ${err.msg()}')
	}
}

pub fn install_release(directory InstallerDir, target string, running_app string, channel string, executor Executor, mut host Host) !OptionalString {
	defer {
		drop_owned(directory)
		drop_owned(executor)
	}
	config := host.config()
	return match config.os {
		'macos' { install_release_macos(&directory, target, running_app, &executor, mut host)! }
		'linux' { install_release_linux(&directory, target, channel, running_app, mut host)! }
		'windows' { install_release_windows(target, mut host)! }
		else { return error('not supported: ${config.os}') }
	}
}

pub fn install_release_linux(directory &InstallerDir, downloaded string, channel string, running_app string, mut host Host) !OptionalString {
	config := host.config()
	home := clone_string_option(config.home) or { return error('no HOME env var set') }
	extracted := join_path(directory.path(), 'zed')
	host.create_dir(extracted.clone(), true) or { return contextual(err, 'failed to create directory into which to extract update') }
	extract := Command{'tar', ['-xzf', downloaded.clone(), '-C', extracted.clone()]}
	output := host.command(&extract) or { return contextual(err, 'failed to extract: {cmd}') }
	if !output.success {
		return error('failed to extract ${downloaded} to ${extracted}: ${output.stderr}')
	}
	suffix := if channel != 'stable' { '-${channel}' } else { '' }
	app_folder := 'zed${suffix}.app'
	from := join_path(extracted, app_folder)
	mut to := join_path(home, '.local')
	expected_suffix := '${app_folder}/libexec/zed-editor'
	if utf8.validate_str(running_app) && running_app.ends_with(expected_suffix) {
		to = running_app[..running_app.len - expected_suffix.len].clone()
	}
	copy_command := Command{'rsync', ['-av', '--delete', from.clone(), to.clone()]}
	copied := host.command(&copy_command) or { return contextual(err, 'failed to rsync: {cmd}') }
	if !copied.success {
		return error('failed to copy Zed update from ${from} to ${to}: ${copied.stderr}')
	}
	return OptionalString{ value: join_path(to, expected_suffix) }
}

pub fn install_release_macos(directory &InstallerDir, downloaded string, running_app string, executor &Executor, mut host Host) !OptionalString {
	filename := path_filename(running_app) or { return error('invalid running app path ${running_app}') }
	mount_path := join_path(directory.path(), 'Zed')
	mounted_app := join_path(mount_path.clone(), filename) + '/'
	mount := Command{'hdiutil', ['attach', '-nobrowse', downloaded.clone(), '-mountroot',
		directory.path().clone()]}
	output := host.command(&mount) or { return contextual(err, 'failed to mount: {cmd}') }
	if !output.success { return error('failed to mount: ${output.stderr}') }
	unmounter := new_unmounter(mount_path.clone(), executor)
	copy_command := Command{'rsync', ['-av', '--delete', '--exclude', 'Icon?', mounted_app.clone(),
		running_app.clone()]}
	mut rsync_errors := []SharedError{}
	mut copied := CommandOutput{}
	if result := host.command(&copy_command) {
		copied = result
	} else {
		rsync_errors << shared_error(err)
	}
	// Await the unmount (even if rsync failed) so that the installer temp dir
	// can be deleted once this function returns.
	unmounter.unmount(mut host)
	if rsync_errors.len > 0 {
		return context_from_shared(rsync_errors.pop(), 'failed to rsync: {cmd}')
	}
	if !copied.success { return error('failed to copy app: ${copied.stderr}') }
	return OptionalString{}
}

pub fn cleanup_stale_installer_dirs(mut host Host) {
	config := host.config()
	entries := host.read_dir(config.temp_dir) or {
		host.log(.warning, 'failed to read temp dir ${config.temp_dir} while cleaning up installer dirs')
		return
	}
	for entry in entries {
		if entry.error.len > 0 { continue }
		name := path_filename(entry.path) or { continue }
		if !name.starts_with(installer_dir_prefix) { continue }
		metadata := host.metadata(entry.path) or { continue }
		modified := metadata.modified or { continue }
		now := host.now()
		cutoff := Timestamp{ seconds: now.seconds - 86400, nanos: now.nanos }
		if !metadata.is_dir || modified.compare(cutoff) >= 0 { continue }
		host.remove(entry.path, .directory_tree) or {
			host.log(.warning, 'failed to remove stale installer dir ${entry.path}: ${err.msg()}')
			continue
		}
		host.log(.info, 'removed stale installer dir ${entry.path}')
	}
}

pub fn cleanup_windows(mut host Host) ! {
	config := host.config()
	parent := executable_parent(&config)!
	// keep in sync with crates/auto_update_helper/src/updater.rs
	for name in ['updates', 'install', 'old'] {
		path := join_path(parent, name)
		host.remove(path, .directory) or {}
	}
}

pub fn install_release_windows(downloaded string, mut host Host) !OptionalString {
	command := Command{downloaded.clone(), ['/verysilent', '/update=true', '/MERGETASKS=!desktopicon']}
	output := host.command(&command)!
	if !output.success { return error('failed to start installer: ${output.stderr}') }
	config := host.config()
	parent := executable_parent(&config)!
	return OptionalString{ value: join_path(join_path(parent, 'tools'), 'auto_update_helper.exe') }
}

pub fn finalize_auto_update_on_quit(mut host Host) {
	config := host.config()
	parent := executable_parent(&config) or { return }
	installer := join_path(parent.clone(), 'updates')
	flag := join_path(installer, 'versions.txt')
	if _ := host.metadata(flag) {
		helper := join_path(join_path(parent, 'tools'), 'auto_update_helper.exe')
		// The installer will create a flag file after it finishes updating
		host.command(&Command{helper, ['--launch', 'false']}) or {}
	}
}
