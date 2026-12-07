module autoupdatehelper

import os
import time

// Source: crates/auto_update_helper/src/updater.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
// Job owns the two Fn environments from Rust. A tagged environment is sufficient
// because all production closures use only these five operations and static paths.
pub enum JobKind {
	mkdir
	mkdir_if_exists
	move_file
	move_if_exists
	rmdir_nofail
}

pub struct Job implements Owned {
pub:
	kind  JobKind
	name  string
	other string
}

pub fn mkdir(name string) Job {
	return Job{ kind: .mkdir, name: name }
}

pub fn mkdir_if_exists(name string, check string) Job {
	return Job{ kind: .mkdir_if_exists, name: name, other: check }
}

pub fn move_file(filename string, new_filename string) Job {
	return Job{ kind: .move_file, name: filename, other: new_filename }
}

pub fn move_if_exists(filename string, new_filename string) Job {
	return Job{ kind: .move_if_exists, name: filename, other: new_filename }
}

pub fn rmdir_nofail(filename string) Job {
	return Job{ kind: .rmdir_nofail, name: filename }
}

pub fn p(value &string) string {
	return value.replace('\\', os.path_separator)
}

fn joined(base &string, relative &string) string {
	return os.join_path(*base, p(relative))
}

pub fn (job &Job) apply(app_dir &string, mut host UpdateHost) ! {
	path := joined(app_dir, &job.name)
	match job.kind {
		.mkdir {
			host.create_dir_all(&path) or { return error_with_code('Failed to create directory ${path}: ${err.msg()}', err.code()) }
		}
		.mkdir_if_exists {
			check := joined(app_dir, &job.other)
			if host.exists(&check) {
				host.create_dir_all(&path) or { return error_with_code('Failed to create directory ${path}: ${err.msg()}', err.code()) }
			}
		}
		.move_file, .move_if_exists {
			if job.kind == .move_file || host.exists(&path) {
				new_path := joined(app_dir, &job.other)
				host.log('Moving file: ${path}->${new_path}')
				host.rename(&path, &new_path) or { return error_with_code('Failed to move file ${path}: ${err.msg()}', err.code()) }
			}
		}
		.rmdir_nofail {
			host.log('Removing file: ${path}')
			host.remove_dir_all(&path) or { host.log('Failed to remove directory: ${err.msg()}') }
		}
	}
}

pub fn (job &Job) rollback(app_dir &string, mut host UpdateHost) ! {
	path := joined(app_dir, &job.name)
	match job.kind {
		.mkdir, .mkdir_if_exists {
			if job.kind == .mkdir || host.exists(&path) {
				host.remove_dir_all(&path) or { return error('Failed to remove directory ${path}: ${err.msg()}') }
			}
		}
		.move_file, .move_if_exists {
			new_path := joined(app_dir, &job.other)
			if job.kind == .move_file || host.exists(&new_path) {
				host.log('Rolling back file move: ${path}->${new_path}')
				host.rename(&new_path, &path) or { return error('Failed to rollback file move ${new_path}->${path}: ${err.msg()}') }
			}
		}
		.rmdir_nofail {
			return error('Delete operations cannot be rolled back, file: ${path}')
		}
	}
}

pub fn jobs() []Job {
	return [
		// Move old files
		// Not deleting because installing new files can fail
		mkdir('old'),
		move_file('Zed.exe', 'old\\Zed.exe'),
		mkdir('old\\bin'),
		move_file('bin\\Zed.exe', 'old\\bin\\Zed.exe'),
		move_file('bin\\zed', 'old\\bin\\zed'),
		//
		// TODO: remove after a few weeks once everyone is on the new version and this file never exists
		move_if_exists('OpenConsole.exe', 'old\\OpenConsole.exe'),
		mkdir('old\\x64'),
		mkdir('old\\arm64'),
		move_if_exists('x64\\OpenConsole.exe', 'old\\x64\\OpenConsole.exe'),
		move_if_exists('arm64\\OpenConsole.exe', 'old\\arm64\\OpenConsole.exe'),
		//
		move_file('conpty.dll', 'old\\conpty.dll'),
		// Copy new files
		move_file('install\\Zed.exe', 'Zed.exe'),
		move_file('install\\bin\\Zed.exe', 'bin\\Zed.exe'),
		move_file('install\\bin\\zed', 'bin\\zed'),
		//
		mkdir_if_exists('x64', 'install\\x64'),
		mkdir_if_exists('arm64', 'install\\arm64'),
		move_if_exists('install\\x64\\OpenConsole.exe', 'x64\\OpenConsole.exe'),
		move_if_exists('install\\arm64\\OpenConsole.exe', 'arm64\\OpenConsole.exe'),
		//
		move_file('install\\conpty.dll', 'conpty.dll'),
		// Cleanup installer and updates folder
		rmdir_nofail('updates'),
		rmdir_nofail('install'),
		// Cleanup old installation
		rmdir_nofail('old'),
	]
}

/// Attempts to use Windows Restart Manager to release file handles held by other processes
/// (e.g., Explorer.exe) on the files we need to move during the update.
///
/// This is a best-effort operation - if it fails, we'll still try the update and rely on
/// the retry logic.
pub fn release_file_handles(app_dir &string, mut host UpdateHost) ! {
	// Files that commonly get locked by Explorer or other processes
	suffixes := ['Zed.exe', 'bin\\Zed.exe', 'bin\\zed', 'conpty.dll']
	mut files_to_release := []string{}
	for suffix in suffixes { files_to_release << joined(app_dir, &suffix) }
	host.log('Attempting to release file handles using Restart Manager...')
	// Start a Restart Manager session
	session := host.restart_start() or { return error('RmStartSession failed: ${err.msg()}') }
	// Ensure we end the session when done
	defer { host.restart_end(session) }
	// Convert paths to wide strings for Windows API
	mut wide_paths := [][]u16{}
	for path in files_to_release {
		if host.exists(&path) { wide_paths << wide_path(&path) }
	}
	if wide_paths.len == 0 {
		host.log('No files to release handles for')
		return
	}
	// Register the files we want to modify
	host.restart_register(session, &wide_paths) or { return error('RmRegisterResources failed: ${err.msg()}') }
	// Check if any processes are using these files
	needed := host.restart_process_count(session)
	if needed == 0 {
		host.log('No processes are holding handles to the files')
		return
	}
	host.log('${needed} process(es) are holding handles to the files, requesting release...')
	// Request processes to release their handles
	// RmShutdown with flags=0 asks applications to release handles gracefully
	// For Explorer, this typically releases icon cache handles without closing Explorer
	host.restart_shutdown(session) or { return error('RmShutdown failed: ${err.msg()}') }
	host.log('Successfully requested handle release')
}

fn wide_path(path &string) []u16 {
	mut out := []u16{}
	for point in path.runes() {
		if point <= 0xffff {
			out << u16(point)
		} else {
			code := u32(point) - 0x10000
			out << u16(0xd800 + (code >> 10))
			out << u16(0xdc00 + (code & 0x3ff))
		}
	}
	out << u16(0)
	return out
}

pub struct LaunchCommand implements Owned {
pub:
	program   string
	arguments []string
}

pub fn zed_launch_command(app_dir &string, launch_arguments &[]string) LaunchCommand {
	exe := 'Zed.exe'
	return LaunchCommand{ program: joined(app_dir, &exe), arguments: launch_arguments.clone() }
}

pub fn perform_update(app_dir &string, hwnd ?i64, launch bool, launch_arguments &[]string, mut host UpdateHost) ! {
	all_jobs := jobs()
	perform_jobs(&all_jobs, app_dir, hwnd, launch, launch_arguments, mut host)!
}

// The injected job slice supplies the same test seam as Rust's cfg(test) JOBS.
// Jobs and paths stay borrowed throughout; only command construction owns copies.
pub fn perform_jobs(all_jobs &[]Job, app_dir &string, hwnd ?i64, launch bool, launch_arguments &[]string, mut host UpdateHost) ! {
	// Try to release file handles before starting the update
	release_file_handles(app_dir, mut host) or { host.log('Restart Manager failed (will continue anyway): ${err.msg()}') }
	mut last_successful_job := -1
	mut abort := false
	for i in 0 .. all_jobs.len {
		start := host.now_ms()
		for {
			// Rust Duration::as_secs truncates: elapsed must reach 3 seconds.
			if (host.now_ms() - start) / 1000 > 2 {
				host.log('Timed out, rolling back')
				abort = true
				break
			}
			all_jobs[i].apply(app_dir, mut host) or {
				if err.code() == 2 {
					host.log('Operation failed with file not found, aborting: ${err.msg()}')
					abort = true
					break
				}
				if err.code() != 0 {
					host.log('Operation failed (retrying): ${err.msg()}')
					host.sleep_ms(50)
					continue
				}
				host.log('Operation failed with unexpected error, aborting: ${err.msg()}')
				abort = true
				break
			}
			last_successful_job = i
			// Native PostMessage errors propagate immediately, as in Rust.
			host.post_job_updated(hwnd)!
			break
		}
		if abort { break }
	}
	if last_successful_job < 0 || last_successful_job != all_jobs.len - 1 {
		if last_successful_job < 0 { return error('Autoupdate failed, nothing to rollback') }
		for i := last_successful_job; i >= 0; i-- {
			all_jobs[i].rollback(app_dir, mut host) or {
				return error('Job rollback failed, the app might be left in an inconsistent state: (${err.msg()})')
			}
		}
		return error('Autoupdate failed, rollback successful')
	}
	if launch {
		command := zed_launch_command(app_dir, launch_arguments)
		host.spawn_zed(&command) or { return error('Failed to launch Zed after update: ${err.msg()}') }
	}
	host.log('Update completed successfully')
}

// Typed platform boundary for std::fs, Windows Restart Manager, WM_JOB_UPDATED,
// and process spawning. Native Windows functions are supplied by windows_impl.
pub interface UpdateHost {
mut:
	exists(path &string) bool
	create_dir_all(path &string) !
	remove_dir_all(path &string) !
	rename(from &string, to &string) !
	restart_start() !u32
	restart_end(session u32)
	restart_register(session u32, wide_paths &[][]u16) !
	restart_process_count(session u32) u32
	restart_shutdown(session u32) !
	post_job_updated(hwnd ?i64) !
	spawn_zed(command &LaunchCommand) !
	now_ms() i64
	sleep_ms(milliseconds int)
	log(message string)
}

pub struct SystemHost {}

pub fn (mut host SystemHost) exists(path &string) bool { return os.exists(*path) }

pub fn (mut host SystemHost) create_dir_all(path &string) ! { os.mkdir_all(*path)! }

pub fn (mut host SystemHost) remove_dir_all(path &string) ! { os.rmdir_all(*path)! }

pub fn (mut host SystemHost) rename(from &string, to &string) ! { os.rename(*from, *to)! }

pub fn (mut host SystemHost) now_ms() i64 { return time.sys_mono_now() / 1000000 }

pub fn (mut host SystemHost) sleep_ms(milliseconds int) {
	time.sleep(time.Duration(milliseconds) * time.millisecond)
}

pub fn (mut host SystemHost) log(message string) { eprintln(message) }

pub fn (mut host SystemHost) restart_start() !u32 {
	return error('placeholder: Windows RmStartSession is not linked')
}

pub fn (mut host SystemHost) restart_end(session u32) {}

pub fn (mut host SystemHost) restart_register(session u32, wide_paths &[][]u16) ! {
	return error('placeholder: Windows RmRegisterResources is not linked')
}

pub fn (mut host SystemHost) restart_process_count(session u32) u32 { return 0 }

pub fn (mut host SystemHost) restart_shutdown(session u32) ! {
	return error('placeholder: Windows RmShutdown is not linked')
}

pub fn (mut host SystemHost) post_job_updated(hwnd ?i64) ! {
	return error('placeholder: windows_impl.WM_JOB_UPDATED is not linked')
}

pub fn (mut host SystemHost) spawn_zed(command &LaunchCommand) ! {
	return error('placeholder: native detached process launcher is not linked')
}
