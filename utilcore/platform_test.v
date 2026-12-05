// vtest vflags: -ownership -gc none
module utilcore

__global (
	platform_native_created  int
	platform_native_released int
)

fn release_platform_native(_ u64) { platform_native_released++ }

fn platform_native(id u64) Handle {
	platform_native_created++
	return handle(id, release_platform_native)
}

struct FixtureEnvironment implements Drop {
mut:
	pending int
	failed  bool
	entries []EnvironmentEntry
	lease   Handle @[required]
}

fn (mut future FixtureEnvironment) poll() !EnvironmentPoll {
	if future.pending > 0 {
		future.pending--
		return EnvironmentPoll{ pending: true }
	}
	if future.failed { return error('capture failed') }
	return EnvironmentPoll{ entries: future.entries.clone() }
}

fn (mut future FixtureEnvironment) drop() {
	future.lease.drop()
	unsafe { future.entries.free() }
}

struct FixturePlatform {
mut:
	os               Platform = .linux
	root             bool
	variables        map[string]string
	exists           map[string]bool
	files            map[string]bool
	canonical        map[string]string
	exe              string         = '/checkout/target/zed'
	cwd              string         = '/checkout'
	limits           OpenFileLimits = OpenFileLimits{ soft: 100, hard: 100000 }
	get_limits_fails bool
	limit_ceiling    u64 = 100000
	limit_error_code int = 22
	limit_attempts   []u64
	passwd_found     bool = true
	passwd_status    int
	passwd_uid       u64 = 5
	uid              u64 = 5
	buffer_size      i64 = -1
	observed_buffer  u64
	shell            string = '/bin/bash'
	captured         []EnvironmentEntry
	capture_pending  int
	capture_failed   bool
	events           []string
	logs             []string
	stderr           string
	exit_code        ?int
	pre_exec         []PreExecAction
	setsid_calls     int
}

fn (mut host FixturePlatform) platform() Platform { return host.os }

fn (mut host FixturePlatform) effective_uid_is_root() bool { return host.root }

fn (mut host FixturePlatform) env(name &string) ?string {
	if value := host.variables[*name] { return value.clone() }
	return none
}

fn (mut host FixturePlatform) set_env(name &string, value &string) {
	host.events << 'env:${*name}=${*value}'
	host.variables[*name] = value.clone()
}

fn (mut host FixturePlatform) write_stderr(message &string) { host.stderr = message.clone() }

fn (mut host FixturePlatform) exit_process(code int) { host.exit_code = code }

fn (mut host FixturePlatform) open_file_limits() !OpenFileLimits {
	if host.get_limits_fails { return error('denied') }
	return host.limits
}

fn (mut host FixturePlatform) set_open_file_limits(soft u64, hard u64) ! {
	assert hard == host.limits.hard
	host.limit_attempts << soft
	if soft > host.limit_ceiling { return error_with_code('limit denied', host.limit_error_code) }
}

fn (mut host FixturePlatform) invalid_argument_code() int { return 22 }

fn (mut host FixturePlatform) passwd_buffer_size() i64 { return host.buffer_size }

fn (mut host FixturePlatform) current_uid() u64 { return host.uid }

fn (mut host FixturePlatform) passwd_entry(_ u64, buffer_size u64) PasswdEntry {
	host.events << 'passwd'
	host.observed_buffer = buffer_size
	return PasswdEntry{ found: host.passwd_found, status: host.passwd_status, uid: host.passwd_uid, shell: host.shell.clone() }
}

fn (mut host FixturePlatform) current_exe() !Path { return Path{ display: host.exe.clone() } }

fn (mut host FixturePlatform) current_directory() !Path { return Path{ display: host.cwd.clone() } }

fn (mut host FixturePlatform) parent(path &Path) ?Path {
	if i := path.display.last_index('/') {
		if i == 0 { return Path{ display: '/' } }
		return Path{ display: path.display[..i] }
	}
	return none
}

fn (mut host FixturePlatform) join(path &Path, suffix &string) Path {
	return Path{ display: path.display + '/' + *suffix }
}

fn (mut host FixturePlatform) file_name_utf8(path &Path) ?string {
	return path.display.all_after_last('/')
}

fn (mut host FixturePlatform) with_file_name(path &Path, name &string) Path {
	return Path{ display: path.display.all_before_last('/') + '/' + *name }
}

fn (mut host FixturePlatform) path_from_string(value &string) Path {
	return Path{ display: value.clone() }
}

fn (mut host FixturePlatform) path_exists(path &Path) bool { return host.exists[path.display] }

fn (mut host FixturePlatform) is_file(path &Path) bool { return host.files[path.display] }

fn (mut host FixturePlatform) canonicalize(path &Path) !Path {
	host.events << 'canonicalize:${path.display}'
	if value := host.canonical[path.display] { return Path{ display: value.clone() } }
	return error('missing')
}

fn (mut host FixturePlatform) paths_equal(a &Path, b &Path) bool { return a.display == b.display }

fn (mut host FixturePlatform) shell_safe(path &Path, kind ShellKind) !string {
	return '${kind}:${path.display}'
}

fn (mut host FixturePlatform) system_shell() string { return host.shell.clone() }

fn (mut host FixturePlatform) home_directory() Path { return Path{ display: '/home/test' } }

fn (mut host FixturePlatform) capture_environment(shell string, arguments []string, directory Path) EnvironmentFuture {
	mut owned_directory := directory
	defer { owned_directory.drop() }
	assert shell == host.shell && arguments.len == 0 && owned_directory.display == '/home/test'
	host.events << 'capture'
	return FixtureEnvironment{ pending: host.capture_pending, failed: host.capture_failed, entries: host.captured.clone(), lease: platform_native(1) }
}

fn (mut host FixturePlatform) register_pre_exec(_ &Command, action PreExecAction) {
	host.pre_exec << action
}

fn (mut host FixturePlatform) setsid() int {
	host.setsid_calls++
	return -1
}

fn (mut host FixturePlatform) log_info(message string) { host.logs << message }

fn (mut host FixturePlatform) log_error(message string) { host.logs << 'error:${message}' }

fn test_root_guard_requires_exact_lowercase_opt_in_and_is_unix_only() {
	mut denied := FixturePlatform{
		root:      true
		variables: {
			'ZED_ALLOW_ROOT': 'TRUE'
		}
	}
	prevent_root_execution(mut denied)
	assert denied.exit_code or { -1 } == 1
	assert denied.stderr.contains('Running Zed as root or via sudo is unsupported.')
	mut allowed := FixturePlatform{
		root:      true
		variables: {
			'ZED_ALLOW_ROOT': 'true'
		}
	}
	prevent_root_execution(mut allowed)
	assert allowed.exit_code == none
	mut windows := FixturePlatform{ root: true, os: .windows }
	prevent_root_execution(mut windows)
	assert windows.exit_code == none
}

fn test_open_file_limit_backoff_and_preservation_of_higher_inherited_limits() {
	mut host := FixturePlatform{ limit_ceiling: 20000 }
	increase_open_file_limit(mut host)!
	assert host.limit_attempts == [u64(65536), 32818, 16459]
	assert host.logs == ['raised open file soft limit from 100 to 16459']
	mut high := FixturePlatform{ limits: OpenFileLimits{ soft: 70000, hard: 90000 } }
	increase_open_file_limit(mut high)!
	assert high.limit_attempts.len == 0
	mut mac := FixturePlatform{ os: .macos }
	increase_open_file_limit(mut mac)!
	assert mac.limit_attempts == [u64(10240)]
	mut denied := FixturePlatform{ limit_ceiling: 0, limit_error_code: 1 }
	increase_open_file_limit(mut denied) or { assert err.msg().starts_with('setrlimit(RLIMIT_NOFILE)') }
	assert denied.limit_attempts.len == 1
	mut minimum := FixturePlatform{ limits: OpenFileLimits{ soft: 100, hard: 101 }, limit_ceiling: 0 }
	increase_open_file_limit(mut minimum) or { assert err.msg().starts_with('setrlimit(RLIMIT_NOFILE)') }
	assert minimum.limit_attempts == [u64(101)]
}

fn test_passwd_error_order_and_existing_shell_override_policy() {
	mut missing := FixturePlatform{ passwd_found: false, passwd_status: 1 }
	load_shell_from_passwd(mut missing) or { assert err.msg() == 'passwd entry for uid 5 not found' }
	assert missing.observed_buffer == 1024
	mut status := FixturePlatform{ passwd_status: 13 }
	load_shell_from_passwd(mut status) or { assert err.msg() == 'call to getpwuid_r failed. uid: 5, status: 13' }
	mut uid := FixturePlatform{ passwd_uid: 9 }
	load_shell_from_passwd(mut uid) or { assert err.msg() == 'passwd entry has different uid (9) than getuid (5) returned' }
	mut preserved := FixturePlatform{
		variables:   {
			'SHELL': '/custom/shell'
		}
		exists:      {
			'/custom/shell': true
		}
		buffer_size: 4096
	}
	load_shell_from_passwd(mut preserved)!
	assert preserved.variables['SHELL'] == '/custom/shell' && preserved.observed_buffer == 4096
	mut replaced := FixturePlatform{
		variables: {
			'SHELL': '/missing'
		}
	}
	load_shell_from_passwd(mut replaced)!
	assert replaced.variables['SHELL'] == '/bin/bash'
}

fn test_cli_search_order_skips_current_executable_and_deleted_linux_suffix() {
	mut host := FixturePlatform{
		exe:       '/checkout/target/zed'
		canonical: {
			'/checkout/target/../bin/zed': '/checkout/target/zed'
			'/checkout/target/./cli':      '/checkout/target/cli'
		}
	}
	cli := get_zed_cli_path(mut host)!
	assert cli.display == '/checkout/target/cli'
	assert host.events == ['canonicalize:/checkout/target/../bin/zed',
		'canonicalize:/checkout/target/./cli']
	mut deleted := FixturePlatform{ exe: '/usr/bin/zed (deleted)' }
	assert get_shell_safe_zed_path(.posix, mut deleted)! == 'posix:/usr/bin/zed'
	mut existing := FixturePlatform{
		exe:   '/usr/bin/zed (deleted)'
		files: {
			'/usr/bin/zed (deleted)': true
		}
	}
	assert get_shell_safe_zed_path(.fish, mut existing)! == 'fish:/usr/bin/zed (deleted)'
	mut unsupported := FixturePlatform{ os: .other }
	get_zed_cli_path(mut unsupported) or { assert err.msg() == 'unsupported platform for determining zed-cli path' }
}

fn test_login_environment_lazy_pending_skip_shlvl_and_release_native_future() {
	created := platform_native_created
	released := platform_native_released
	mut host := FixturePlatform{
		capture_pending: 1
		passwd_found:    false
		captured:        [
			EnvironmentEntry{ name: 'PATH', value: '/native/bin' },
			EnvironmentEntry{ name: 'SHLVL', value: '2' },
			EnvironmentEntry{ name: 'EDITOR', value: 'zed' },
		]
		variables:       {
			'SHLVL': '0'
		}
	}
	mut task := load_login_shell_environment()
	defer { task.drop() }
	assert host.events.len == 0
	assert !task.poll(mut host)!
	assert host.events == ['passwd', 'capture']
	assert task.poll(mut host)!
	assert host.variables['SHLVL'] == '0' && host.variables['PATH'] == '/native/bin'
	assert host.variables['EDITOR'] == 'zed'
	assert host.logs[0] == 'error:passwd entry for uid 5 not found'
	assert platform_native_created - created == 1 && platform_native_released - released == 1
	assert task.poll(mut host)!
}

fn test_login_error_context_and_pre_exec_ignores_setsid_return() {
	mut host := FixturePlatform{ capture_failed: true }
	mut task := load_login_shell_environment()
	defer { task.drop() }
	task.poll(mut host) or {
		assert err.msg() == 'capturing environment with "/bin/bash"'
		if err is ContextError {
			assert err.cause == 'capture failed'
		} else {
			assert false
		}
	}
	command := Command{ native: platform_native(8) }
	assert set_pre_exec_to_start_new_session(&command, mut host).native.identity() == 8
	assert host.pre_exec == [PreExecAction.start_new_session]
	host.pre_exec[0].run(mut host)!
	assert host.setsid_calls == 1
}
