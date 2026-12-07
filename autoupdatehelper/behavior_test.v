// vtest vflags: -ownership
module autoupdatehelper

import os

struct FakeHost {
mut:
	files         map[string]bool
	trace         []string
	clock         i64
	fail_on       string
	fail_code     int
	post_fails    bool
	session_ended bool
	processes     u32
	registered    int
	shutdown      bool
	launches      int
}

fn (mut h FakeHost) exists(path &string) bool { return h.files[*path] }

fn (mut h FakeHost) create_dir_all(path &string) ! {
	if *path == h.fail_on { return error_with_code('injected failure', h.fail_code) }
	h.files[*path] = true
	h.trace << 'mkdir:${*path}'
}

fn (mut h FakeHost) remove_dir_all(path &string) ! {
	h.files.delete(*path)
	h.trace << 'rmdir:${*path}'
}

fn (mut h FakeHost) rename(from &string, to &string) ! {
	if !h.files[*from] { return error_with_code('not found', 2) }
	h.files.delete(*from)
	h.files[*to] = true
	h.trace << '${*from}->${*to}'
}

fn (mut h FakeHost) restart_start() !u32 { return 42 }

fn (mut h FakeHost) restart_end(session u32) {
	assert session == 42
	h.session_ended = true
}

fn (mut h FakeHost) restart_register(session u32, paths &[][]u16) ! {
	assert session == 42
	for path in *paths {
		assert path[path.len - 1] == 0
	}
	h.registered = paths.len
}

fn (mut h FakeHost) restart_process_count(session u32) u32 { return h.processes }

fn (mut h FakeHost) restart_shutdown(session u32) ! { h.shutdown = true }

fn (mut h FakeHost) post_job_updated(hwnd ?i64) ! {
	if h.post_fails { return error('post failure') }
}

fn (mut h FakeHost) spawn_zed(command &LaunchCommand) ! {
	assert command.program.ends_with('Zed.exe')
	h.launches++
}

fn (mut h FakeHost) now_ms() i64 { return h.clock }

fn (mut h FakeHost) sleep_ms(milliseconds int) { h.clock += milliseconds }

fn (mut h FakeHost) log(message string) {}

fn test_jobs_and_argument_preservation() {
	app_dir := 'app'
	empty_args := []string{}
	all_jobs := jobs()
	assert all_jobs.len == 22
	assert all_jobs[0].kind == .mkdir
	assert all_jobs[21].name == 'old'
	args := ['--user-data-dir'.to_owned(), 'C:\\Zed Data'.to_owned()]
	command := zed_launch_command(&app_dir, &args)
	assert command.arguments == args
	assert command.program == os.join_path('app', 'Zed.exe')
	emoji := '😀'
	assert wide_path(&emoji) == [u16(0xd83d), 0xde00, 0]
}

fn test_success_and_reverse_rollback() {
	app_dir := 'app'
	empty_args := []string{}
	mut host := FakeHost{}
	work := [mkdir('one'), mkdir('two')]
	perform_jobs(&work, &app_dir, none, true, &empty_args, mut host) or { panic(err) }
	assert host.launches == 1
	assert host.session_ended
	assert host.files[os.join_path('app', 'two')]
	mut failing := FakeHost{ fail_on: os.join_path('app', 'bad'), fail_code: 2 }
	rollback_work := [mkdir('one'), mkdir('two'), mkdir('bad')]
	perform_jobs(&rollback_work, &app_dir, none, false, &empty_args, mut failing) or {
		assert err.msg() == 'Autoupdate failed, rollback successful'
		assert failing.trace[2] == 'rmdir:${os.join_path('app', 'two')}'
		assert failing.trace[3] == 'rmdir:${os.join_path('app', 'one')}'
		return
	}
	assert false
}

fn test_retry_timeout_and_nothing_to_rollback() {
	app_dir := 'app'
	empty_args := []string{}
	mut host := FakeHost{ fail_on: os.join_path('app', 'busy'), fail_code: 13 }
	work := [mkdir('busy')]
	perform_jobs(&work, &app_dir, none, false, &empty_args, mut host) or {
		assert err.msg() == 'Autoupdate failed, nothing to rollback'
		assert host.clock == 3000
		return
	}
	assert false
}

fn test_restart_guard_and_optional_moves() {
	app_dir := 'app'
	empty_args := []string{}
	mut host := FakeHost{ processes: 2 }
	host.files[os.join_path('app', 'Zed.exe')] = true
	release_file_handles(&app_dir, mut host) or { panic(err) }
	assert host.session_ended && host.registered == 1 && host.shutdown
	job := move_if_exists('missing', 'new')
	job.apply(&app_dir, mut host) or { panic(err) }
	job.rollback(&app_dir, mut host) or { panic(err) }
	assert host.trace.len == 0
}

fn test_post_failure_does_not_rollback() {
	app_dir := 'app'
	empty_args := []string{}
	mut host := FakeHost{ post_fails: true }
	work := [mkdir('one')]
	perform_jobs(&work, &app_dir, none, false, &empty_args, mut host) or {
		assert err.msg() == 'post failure'
		assert host.trace.len == 1
		assert host.files[os.join_path('app', 'one')]
		return
	}
	assert false
}
