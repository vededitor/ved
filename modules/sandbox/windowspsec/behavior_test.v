// vtest vflags: -ownership
module windowspsec

import sync.arc
import modules.project.lsplogstore

enum ResourceKind {
	folder
	environment
	attributes
	process
	thread_handle
}

struct Counts implements IClone {
	created      arc.Atomic[int]
	closed       arc.Atomic[int]
	folders      arc.Atomic[int]
	environments arc.Atomic[int]
	attributes   arc.Atomic[int]
	processes    arc.Atomic[int]
	threads      arc.Atomic[int]
	blocks       arc.Atomic[int]
}

fn counts() Counts {
	return Counts{ created: arc.new_atomic(0), closed: arc.new_atomic(0), folders: arc.new_atomic(0), environments: arc.new_atomic(0), attributes: arc.new_atomic(0), processes: arc.new_atomic(0), threads: arc.new_atomic(0), blocks: arc.new_atomic(0) }
}

fn (mut value Counts) release() {
	value.created.drop()
	value.closed.drop()
	value.folders.drop()
	value.environments.drop()
	value.attributes.drop()
	value.processes.drop()
	value.threads.drop()
	value.blocks.drop()
}

struct NativeAllocation {
mut:
	counts Counts
	kind   ResourceKind
	path   NativePath
}

// This test-only FFI boundary owns real native heap storage and frees it in
// the callback. Weak expiry and counters therefore test more than logical IDs.
fn allocation(kind ResourceKind, path NativePath, counters &Counts) OwnedHandle {
	counters.created.add(1)
	pointer := unsafe { vcalloc(int(sizeof(NativeAllocation))) }
	unsafe { *(&NativeAllocation(pointer)) = NativeAllocation{ counts: counters.clone(), kind: kind, path: path } }
	return owned_handle(u64(pointer), release_allocation)
}

fn release_allocation(id u64) {
	mut data := unsafe { &NativeAllocation(voidptr(id)) }
	data.counts.closed.add(1)
	match data.kind {
		.folder { data.counts.folders.add(1) }
		.environment { data.counts.environments.add(1) }
		.attributes { data.counts.attributes.add(1) }
		.process { data.counts.processes.add(1) }
		.thread_handle { data.counts.threads.add(1) }
	}
	data.path = NativePath{}
	data.counts.release()
	unsafe { free(data) }
}

struct BlockAllocation {
mut:
	counts Counts
	fail   bool
}

fn make_block(counters &Counts, fail bool) EnvironmentBlock {
	pointer := unsafe { vcalloc(int(sizeof(BlockAllocation))) }
	unsafe { *(&BlockAllocation(pointer)) = BlockAllocation{ counts: counters.clone(), fail: fail } }
	return environment_block(u64(pointer), free_block)
}

fn free_block(id u64) ! {
	mut data := unsafe { &BlockAllocation(voidptr(id)) }
	failed := data.fail
	data.counts.blocks.add(1)
	data.counts.release()
	unsafe { free(data) }
	if failed { return error('native free error') }
}

struct MockHost {
mut:
	counts                 Counts
	weak                   []lsplogstore.WeakEntity
	logs                   []string
	args                   []NativePath
	command                []u16
	stderr                 []string
	exits                  []i32
	drives                 u32 = 4
	removable              []string
	missing                []string
	exists_errors          []string
	entries                []DirectoryEntry
	read_error             bool
	canonical_errors       []string
	canonical_values       map[string]NativePath
	cli                    NativePath
	cli_error              bool
	loads                  int
	lookups                []string
	load_error             bool
	missing_exports        []string
	version                VersionSupport = VersionSupport{ available: 1, minor: 0 }
	version_error          bool
	support                u64 = 1
	support_error          bool
	step_error             string
	open_calls             []string
	access_denied          []string
	open_errors            []string
	redirects              map[string]NativePath
	final_length           ?u32
	stds                   [3]u64 = [u64(101), 102, 102]!
	std_errors             []int
	inherited              []u64
	attribute_count        u32
	storage_len            int
	word_size              uint = 8
	attribute_size         uint = 65
	error_mode             u32  = 0x10
	console_invalid        bool
	job_limits             u32
	job_error              bool
	free_error             bool
	created_command        []u16
	created_flags          ProcessFlags
	created_startup        StartupInfo
	created_inherit        bool
	created_block          u64
	exit_code              u32 = 37
	folders_at_environment int
	folders_at_std         int
	waited                 bool
}

fn mock_host() MockHost {
	path := 'C:\\zed.exe'
	return MockHost{ counts: counts(), cli: native_path(&path) }
}

fn (mut host MockHost) new_handle(kind ResourceKind, path NativePath) OwnedHandle {
	value := allocation(kind, path, &host.counts)
	host.weak << value.downgrade()
	return value
}

fn (host &MockHost) all_closed() bool {
	if host.counts.created.load() != host.counts.closed.load() { return false }
	for observer in &host.weak {
		if mut value := observer.upgrade() {
			value.release()
			return false
		}
	}
	return true
}

fn (mut host MockHost) path_starts_with(path &NativePath, ancestor &NativePath) bool {
	// A deterministic native Path adapter for ordinary fixture paths; tests also
	// verify the production code passes full UTF-16 data without normalizing it.
	left := path.display()
	right := ancestor.display()
	return left == right || left.starts_with(right.trim_right('\\') + '\\')
}

fn (mut host MockHost) path_equal(left &NativePath, right &NativePath) bool {
	return left.units == right.units
}

fn (mut host MockHost) simplified(path &NativePath) NativePath {
	text := path.display()
	if text.starts_with('\\\\?\\') {
		simple := text[4..]
		return native_path(&simple)
	}
	return path.clone()
}

fn (mut host MockHost) try_exists(path &NativePath) !bool {
	name := path.display()
	if name in host.exists_errors { return error('denied metadata') }
	return name !in host.missing
}

fn (mut host MockHost) logical_drives() u32 { return host.drives }

fn (mut host MockHost) drive_type(root &[]u16) u32 {
	text := decode_utf16(root, false) or { panic(err) }
	return if text.trim_right('\0') in host.removable { u32(2) } else { drive_fixed }
}

fn (mut host MockHost) read_directory(_ &NativePath) ![]DirectoryEntry {
	if host.read_error { return error('cannot enumerate') }
	return host.entries.clone()
}

fn (mut host MockHost) entry_file_type(entry &DirectoryEntry) !FileType {
	if entry.file_type == .error { return error('file type unavailable') }
	return entry.file_type
}

fn (mut host MockHost) canonicalize(path &NativePath) !NativePath {
	name := path.display()
	if name in host.canonical_errors { return error('cannot resolve') }
	if value := host.canonical_values[name] { return value.clone() }
	return path.clone()
}

fn (mut host MockHost) log_debug(message string) { host.logs << message }

fn (mut host MockHost) log_warn(message string) { host.logs << message }

fn (mut host MockHost) zed_cli_path() !NativePath {
	if host.cli_error { return error('missing CLI') }
	return host.cli.clone()
}

fn (mut host MockHost) load_library(name &[]u16, flags u32) !u64 {
	assert flags == load_library_search_system32
	text := 'processmodel.dll'
	assert *name == wide(&text)
	host.loads++
	if host.load_error { return error('DLL missing') }
	return 200
}

fn (mut host MockHost) get_proc_address(module_id u64, name &string) ?u64 {
	assert module_id == 200
	host.lookups << name.clone()
	if *name in host.missing_exports { return none }
	return match *name {
		'CreateProcessSecurityEnvironment' { u64(1) }
		'CloseProcessSecurityEnvironment' { u64(2) }
		'IsProcessSecurityEnvironmentVersionSupported' { u64(3) }
		'QueryProcessSecurityEnvironmentSupport' { u64(4) }
		else { return none }
	}
}

fn (mut host MockHost) query_version(function u64, _ u32) !VersionSupport {
	assert function == 3
	if host.version_error { return error('native version failure') }
	return host.version
}

fn (mut host MockHost) query_support_flags(function u64) !u64 {
	assert function == 4
	if host.support_error { return error('native query failure') }
	return host.support
}

fn (mut host MockHost) create_security_environment(create_function u64, close_function u64, spec &[]u8, size u32, flags u32) !OwnedHandle {
	assert create_function == 1 && close_function == 2 && size == u32(spec.len) && flags == 1
	host.folders_at_environment = host.counts.folders.load()
	if host.step_error == 'environment' { return error('native environment failure') }
	return host.new_handle(.environment, NativePath{})
}

fn (mut host MockHost) args_os() []NativePath { return host.args.clone() }

fn (mut host MockHost) command_line_utf16() []u16 { return host.command.clone() }

fn (mut host MockHost) write_stderr(message string) { host.stderr << message }

fn (mut host MockHost) exit_process(code i32) { host.exits << code }

fn (mut host MockHost) set_console_control_handler(handler ConsoleHandler, add bool) ! {
	assert add && handler(0) && handler(5)
	if host.step_error == 'console' { return error('native console failure') }
}

fn (mut host MockHost) get_error_mode() u32 { return host.error_mode }

fn (mut host MockHost) set_error_mode(flags u32) { host.error_mode = flags }

fn (mut host MockHost) open_folder(path &[]u16, options OpenFolderOptions) !OwnedHandle {
	assert options.list_directory && options.share_read && options.share_write && !options.share_delete
	assert options.open_existing && options.backup_semantics && path.last() == 0
	units := path[..path.len - 1].clone()
	native := NativePath{ units: units }
	name := native.display()
	host.open_calls << name.clone()
	if name in host.access_denied { return error_with_code('access denied', error_access_denied) }
	if name in host.open_errors { return error_with_code('bad path', 3) }
	return host.new_handle(.folder, native)
}

fn (mut host MockHost) final_path_name(handle &OwnedHandle, mut buffer []u16) u32 {
	assert buffer.len == 32768
	if length := host.final_length { return length }
	data := unsafe { &NativeAllocation(voidptr(handle.id())) }
	assert data.kind == .folder
	name := data.path.display()
	final_path := if value := host.redirects[name] { value.clone() } else { data.path.clone() }
	for i, unit in final_path.units { buffer[i] = unit }
	return u32(final_path.units.len)
}

fn (mut host MockHost) std_handle(kind int) !u64 {
	host.folders_at_std = host.counts.folders.load()
	if kind in host.std_errors { return error('invalid standard handle') }
	return host.stds[kind]
}

fn (mut host MockHost) set_handle_inheritable(handle u64) ! {
	if host.step_error == 'inherit' { return error('inherit failure') }
	host.inherited << handle
}

fn (mut host MockHost) attribute_list_size(count u32) uint {
	host.attribute_count = count
	return host.attribute_size
}

fn (mut host MockHost) native_word_size() uint { return host.word_size }

fn (mut host MockHost) initialize_attributes(mut storage []uint, count u32) !OwnedHandle {
	assert count == host.attribute_count
	host.storage_len = storage.len
	for value in storage {
		assert value == 0
	}
	if host.step_error == 'attributes' { return error('attributes failure') }
	return host.new_handle(.attributes, NativePath{})
}

fn (mut host MockHost) attach_security_environment(_ &OwnedHandle, environment &SecurityEnvironment) ! {
	assert environment.handle.id() != 0 && host.counts.environments.load() == 0
	if host.step_error == 'attach' { return error('attach failure') }
}

fn (mut host MockHost) set_inherited_handles(_ &OwnedHandle, handles &[]u64) ! {
	assert *handles == host.inherited
	if host.step_error == 'handle_list' { return error('handle list failure') }
}

fn (mut host MockHost) console_window_is_invalid() bool { return host.console_invalid }

fn (mut host MockHost) query_job_limits() !u32 {
	if host.job_error { return error('not in a job') }
	return host.job_limits
}

fn (mut host MockHost) environment_strings() EnvironmentBlock {
	return make_block(&host.counts, host.free_error)
}

fn (mut host MockHost) create_process(mut command []u16, inherit bool, flags ProcessFlags, block &EnvironmentBlock, startup StartupInfo, attributes &OwnedHandle) CreationResult {
	assert host.counts.environments.load() == 0 && host.counts.attributes.load() == 0 && attributes.id() != 0
	host.created_command = command.clone()
	host.created_flags = flags
	host.created_startup = startup
	host.created_inherit = inherit
	host.created_block = block.id
	if host.step_error == 'create' { return creation_failed('native process failure') }
	return creation_succeeded(ProcessInformation{ process: host.new_handle(.process, NativePath{}), thread_handle: host.new_handle(.thread_handle, NativePath{}) })
}

fn (mut host MockHost) wait_for_process(process &OwnedHandle) {
	assert process.id() != 0 && host.counts.attributes.load() == 1 && host.counts.blocks.load() == 1
	assert host.counts.environments.load() == 0 && host.counts.processes.load() == 0
	host.waited = true
}

fn (mut host MockHost) process_exit_code(_ &OwnedHandle) !u32 {
	assert host.waited
	if host.step_error == 'exit' { return error('exit query failure') }
	return host.exit_code
}

fn fixture_path(text string) NativePath { return native_path(&text) }

fn fixture_location(text string) HostFilesystemLocation {
	return HostFilesystemLocation{ windows_canonical_path: fixture_path(text) }
}

fn displayed(paths &[]NativePath) []string {
	mut result := []string{}
	for value in paths { result << value.display() }
	return result
}

fn launcher_command(paths &PolicyPaths) string {
	spec := encode_spec(paths, NetworkAccess{}) or { panic(err) }
	return 'zed.exe ${launcher_flag} ${encode_base64(&spec)} "C:\\program with spaces.exe"  alpha "β"'
}

fn test_policy_grants_denials_and_allowing_specificity() {
	mut host := mock_host()
	host.drives = 4 | 8 | 32
	host.removable = ['D:\\']
	host.missing = ['C:\\missing']
	host.exists_errors = ['C:\\locked']
	setup := FsSetup{
		writable_paths:          [fixture_location('C:\\work'), fixture_location('C:\\hidden\\nested')]
		protected_paths:         [fixture_location('C:\\work\\safe'), fixture_location('C:\\missing'),
			fixture_location('C:\\locked')]
		paths_disallowing_reads: [fixture_location('C:\\hidden'), fixture_location('C:\\work\\hidden')]
		paths_allowing_reads:    [fixture_location('C:\\hidden\\allowed'),
			fixture_location('C:\\work\\hidden\\allowed'), fixture_location('C:\\work\\safe\\read'),
			fixture_location('C:\\workshop')]
	}
	result := policy_paths(&setup, mut host)
	assert displayed(&result.read_write) == ['C:\\work', 'C:\\work\\hidden\\allowed']
	assert displayed(&result.read_only) == ['C:\\', 'F:\\', 'C:\\work\\safe', 'C:\\locked',
		'C:\\hidden\\allowed', 'C:\\work\\safe\\read', 'C:\\workshop']
	assert displayed(&result.denied) == ['C:\\hidden', 'C:\\work\\hidden']
}

fn test_all_write_enumeration_skips_junctions_errors_and_roots() {
	mut host := mock_host()
	host.entries = [DirectoryEntry{ valid: false },
		DirectoryEntry{ valid: true, path: fixture_path('C:\\file'), file_type: .regular },
		DirectoryEntry{ valid: true, path: fixture_path('C:\\junction'), file_type: .symlink },
		DirectoryEntry{ valid: true, path: fixture_path('C:\\metadata'), file_type: .error },
		DirectoryEntry{ valid: true, path: fixture_path('C:\\bad'), file_type: .directory },
		DirectoryEntry{ valid: true, path: fixture_path('C:\\good'), file_type: .directory }]
	host.canonical_errors = ['C:\\bad']
	host.canonical_values = {
		'C:\\good': fixture_path('C:\\canonical')
	}
	setup := FsSetup{ allow_fs_write: true }
	result := policy_paths(&setup, mut host)
	assert displayed(&result.read_write) == ['C:\\canonical']
	assert displayed(&result.read_only) == ['C:\\']
	assert host.logs.len == 1 && host.logs[0].contains('failed to resolve')
	host.read_error = true
	root := fixture_path('C:\\')
	assert top_level_directories(&root, mut host).len == 0
	assert host.logs.last().contains('failed to list')
}

fn test_utf16_roundtrip_strict_lossy_and_null_termination() {
	text := 'C:\\🦀\\日本\0x'
	value := native_path(&text)
	assert value.to_utf8()! == text
	assert wide(&text).last() == 0
	broken := NativePath{ units: [u16(`a`), 0xd800, `b`, 0xdc00] }
	if _ := broken.to_utf8() {
		assert false
	}
	assert broken.display() == 'a�b�'
}

fn test_base64_matches_canonical_url_safe_no_pad() {
	for raw, expected in {
		'':       ''
		'f':      'Zg'
		'fo':     'Zm8'
		'foo':    'Zm9v'
		'foobar': 'Zm9vYmFy'
	} {
		bytes := raw.bytes()
		assert encode_base64(&bytes) == expected
		assert decode_base64(&expected)! == bytes
	}
	bytes := [u8(0xff), 0xef, 0xfe]
	assert encode_base64(&bytes) == '_-_-'
	for bad in ['A', 'Zg=', 'Zg==', 'Zh', 'Zm9', '+-_-', ' Zg', 'Zg\n'] {
		if _ := decode_base64(&bad) {
			assert false, bad
		}
	}
}

fn test_launcher_once_path_encoding_and_cli_error_contexts() {
	mut state := ProcessState{}
	defer { state.drop() }
	mut host := mock_host()
	set_launcher_path(fixture_path('\\\\?\\C:\\custom.exe'), mut state)
	set_launcher_path(fixture_path('C:\\ignored.exe'), mut state)
	assert launcher_path(mut state, mut host)!.display() == 'C:\\custom.exe'
	bytes := [u8(0), 0xff, 5]
	wrapped := wrap_invocation(&bytes, 'prog'.clone(), ['one'.clone(), 'β'.clone()], mut state, mut host)!
	assert wrapped.program == 'C:\\custom.exe'
	assert wrapped.args == [launcher_flag, 'AP8F', 'prog', 'one', 'β']
	mut other := ProcessState{}
	defer { other.drop() }
	host.cli_error = true
	launcher_path(mut other, mut host) or { assert err.msg().contains('cargo build -p cli') && err.msg().contains('missing CLI') }
	set_launcher_path(NativePath{ units: [u16(0xd800)] }, mut other)
	if _ := wrap_invocation(&bytes, 'p', []string{}, mut other, mut host) {
		assert false
	} else {
		assert err.msg().contains('not valid UTF-8')
	}
}

fn test_exports_cache_failures_optionals_and_version_checks() {
	mut state := ProcessState{}
	defer { state.drop() }
	mut host := mock_host()
	host.missing_exports = ['IsProcessSecurityEnvironmentVersionSupported',
		'QueryProcessSecurityEnvironmentSupport']
	api := exports(mut state, mut host)!
	assert api.supports_version(1, 0, mut host)!
	assert !api.supports_version(1, 1, mut host)!
	assert !api.supports_version(2, 0, mut host)!
	assert api.support_flags(mut host)! == 0
	assert !supports_fs_deny(mut state, mut host)
	assert host.loads == 1
	mut failed := ProcessState{}
	defer { failed.drop() }
	host.missing_exports = ['CloseProcessSecurityEnvironment']
	if _ := exports(mut failed, mut host) {
		assert false
	}
	host.missing_exports = []string{}
	if _ := exports(mut failed, mut host) {
		assert false
	}
	assert host.loads == 2
}

fn test_version_query_support_flags_and_unavailable_build_errors() {
	mut host := mock_host()
	mut state := ProcessState{}
	defer { state.drop() }
	api := exports(mut state, mut host)!
	host.version = VersionSupport{ available: 1, minor: 2 }
	assert api.supports_version(1, 2, mut host)!
	assert !api.supports_version(1, 3, mut host)!
	assert supports_fs_deny(mut state, mut host)
	host.support_error = true
	assert !supports_fs_deny(mut state, mut host)
	host.version = VersionSupport{ available: 0, minor: 100 }
	check_version_supported(mut state, mut host) or { assert err.msg().contains('does not support') }
	host.version_error = true
	check_version_supported(mut state, mut host) or { assert err.msg().contains('VersionSupported failed') }
}

fn test_pin_grants_skips_access_denied_and_releases_each_native_handle() {
	mut host := mock_host()
	host.access_denied = ['C:\\denied']
	paths := PolicyPaths{
		read_write: [fixture_path('C:\\one'), fixture_path('C:\\denied'), fixture_path('C:\\two')]
	}
	spec := encode_spec(&paths, NetworkAccess{})!
	mut pinned := pin_read_write_folders(&spec, mut host)!
	assert pinned.values.len == 2 && host.counts.closed.load() == 0
	assert host.open_calls == ['C:\\one', 'C:\\denied', 'C:\\two']
	pinned.drop()
	assert host.all_closed()
}

fn test_pinning_rejects_redirect_errors_and_releases_previous_grants() {
	for scenario in ['redirect', 'open', 'zero_length', 'too_long'] {
		mut host := mock_host()
		paths := PolicyPaths{ read_write: [fixture_path('C:\\one'), fixture_path('C:\\two')] }
		if scenario == 'redirect' {
			host.redirects = {
				'C:\\two': fixture_path('C:\\elsewhere')
			}
		}
		if scenario == 'open' { host.open_errors = ['C:\\two'] }
		if scenario == 'zero_length' { host.final_length = u32(0) }
		if scenario == 'too_long' { host.final_length = u32(32768) }
		expected := match scenario {
			'redirect' { 'the write grant `C:\\two` was redirected to `C:\\elsewhere`' }
			'open' { 'failed to open the write grant `C:\\two`: bad path; code: 3' }
			else { 'failed to resolve the write grant `C:\\one`' }
		}
		spec := encode_spec(&paths, NetworkAccess{})!
		if _ := pin_read_write_folders(&spec, mut host) {
			assert false, scenario
		} else {
			assert err.msg() == expected, scenario
		}
		assert host.all_closed(), scenario
	}
}

fn test_launcher_success_keeps_pins_and_environment_until_required_phase() {
	mut state := ProcessState{}
	defer { state.drop() }
	mut host := mock_host()
	host.console_invalid = true
	host.job_limits = job_limit_breakaway_ok
	paths := PolicyPaths{ read_write: [fixture_path('C:\\work')] }
	command := launcher_command(&paths)
	assert run_launcher(&command, mut state, mut host)! == 37
	assert host.folders_at_environment == 0 && host.folders_at_std == 1
	assert host.inherited == [u64(101), 102]
	assert host.attribute_count == 2 && host.storage_len == 9
	assert host.error_mode == 0x12
	assert host.created_flags.extended_startup_info && host.created_flags.unicode_environment
	assert host.created_flags.no_window && host.created_flags.breakaway_from_job
	assert host.created_startup.std_handles == host.stds && host.created_startup.use_std_handles
	assert host.created_inherit && host.created_block != 0
	actual := decode_utf16(&host.created_command, false)!
	assert actual == '"C:\\program with spaces.exe"  alpha "β"\0'
	assert host.waited && host.counts.blocks.load() == 1
	assert host.all_closed()
}

fn test_launcher_no_valid_std_handles_and_missing_job() {
	mut state := ProcessState{}
	defer { state.drop() }
	mut host := mock_host()
	host.stds = [u64(0), ~u64(0), 777]!
	host.std_errors = [2]
	host.job_error = true
	host.word_size = 4
	paths := PolicyPaths{}
	command := launcher_command(&paths)
	assert run_launcher(&command, mut state, mut host)! == 37
	assert host.attribute_count == 1 && host.storage_len == 17
	assert !host.created_inherit && host.inherited.len == 0
	assert !host.created_flags.no_window && !host.created_flags.breakaway_from_job
	assert host.created_startup.std_handles == [u64(0), ~u64(0), 0]!
	assert host.all_closed()
}

fn test_all_launcher_failure_exits_release_native_resources() {
	for step in ['console', 'environment', 'inherit', 'attributes', 'attach', 'handle_list', 'create',
		'exit'] {
		mut state := ProcessState{}
		mut host := mock_host()
		host.step_error = step.clone()
		paths := PolicyPaths{ read_write: [fixture_path('C:\\work')] }
		command := launcher_command(&paths)
		expected := match step {
			'console' { 'failed to install the console control handler: native console failure' }
			'environment' { 'CreateProcessSecurityEnvironment failed: native environment failure' }
			'inherit' { 'failed to make a std handle inheritable: inherit failure' }
			'attributes' { 'failed to initialize the process attribute list: attributes failure' }
			'attach' { 'failed to attach the process security environment: attach failure' }
			'handle_list' { 'failed to set the inherited handle list: handle list failure' }
			'create' {
				'failed to start `"C:\\program with spaces.exe"  alpha "β"` in the sandbox: native process failure'
			}
			else { "failed to read the sandboxed command's exit code: exit query failure" }
		}
		if _ := run_launcher(&command, mut state, mut host) {
			assert false, step
		} else {
			assert err.msg() == expected, step
		}
		assert host.all_closed(), step
		state.drop()
	}
}

fn test_environment_free_error_precedes_saved_create_error_and_closes_success() {
	for failed_create in [false, true] {
		mut state := ProcessState{}
		mut host := mock_host()
		host.free_error = true
		if failed_create { host.step_error = 'create' }
		paths := PolicyPaths{}
		command := launcher_command(&paths)
		if _ := run_launcher(&command, mut state, mut host) {
			assert false
		} else {
			assert err.msg().contains('failed to free the environment block')
		}
		assert host.counts.blocks.load() == 1 && host.all_closed()
		state.drop()
	}
}

fn test_launcher_argument_detection_invalid_utf16_and_exit_code_cast() {
	mut state := ProcessState{}
	defer { state.drop() }
	mut host := mock_host()
	host.args = [fixture_path('zed'), fixture_path('other')]
	assert run_launcher_if_invoked(mut state, mut host) == none && host.exits.len == 0
	host.args = [fixture_path('zed'), fixture_path(launcher_flag)]
	host.command = [u16(0xd800)]
	assert run_launcher_if_invoked(mut state, mut host)? == 126
	assert host.stderr.last().contains('not valid UTF-16')
	paths := PolicyPaths{}
	command := launcher_command(&paths)
	host.command = native_path(&command).units
	host.exit_code = 0xffffffff
	assert run_launcher_if_invoked(mut state, mut host)? == -1
	assert host.all_closed()
}

fn test_launcher_parse_errors_precede_native_side_effects() {
	for command in ['no flag', '${launcher_flag}', '${launcher_flag} Zg', '${launcher_flag} Zg= cmd',
		'${launcher_flag} AA cmd'] {
		mut state := ProcessState{}
		mut host := mock_host()
		if _ := run_launcher(&command, mut state, mut host) {
			assert false, command
		}
		assert host.loads == 0 && host.all_closed()
		state.drop()
	}
}

// Independent small reader for the wire assertions below. It deliberately
// doesn't use production table_field/read_number/read_string helpers.
fn wire_u16(data &[]u8, position int) int {
	return int(data[position]) | (int(data[position + 1]) << 8)
}

fn wire_u32(data &[]u8, position int) u32 {
	return u32(data[position]) | (u32(data[position + 1]) << 8) | (u32(data[position + 2]) << 16) | (u32(data[position + 3]) << 24)
}

fn wire_field(data &[]u8, table int, field int) int {
	vtable := table - int(i32(wire_u32(data, table)))
	slot := 4 + field * 2
	if slot >= wire_u16(data, vtable) { return 0 }
	offset := wire_u16(data, vtable + slot)
	return if offset == 0 { 0 } else { table + offset }
}

fn wire_target(data &[]u8, offset int) int { return offset + int(wire_u32(data, offset)) }

fn wire_text(data &[]u8, offset int) string {
	start := wire_target(data, offset)
	length := int(wire_u32(data, start))
	assert data[start + 4 + length] == 0
	return data[start + 4..start + 4 + length].bytestr().clone()
}

fn test_real_flatbuffer_schema_all_network_modes_and_paths() {
	paths := PolicyPaths{ read_write: [fixture_path('C:\\a'), fixture_path('D:\\🦀')], read_only: [fixture_path('C:\\')], denied: [fixture_path('C:\\private')] }
	for kind in [NetworkKind.none, .localhost_port, .all] {
		spec := encode_spec(&paths, NetworkAccess{ kind: kind, port: 4567 })!
		assert spec[4..8].bytestr() == 'PSEC'
		root := int(wire_u32(&spec, 0))
		assert wire_u16(&spec, wire_field(&spec, root, 0)) == 1
		assert wire_u16(&spec, wire_field(&spec, root, 0) + 2) == 0
		ui := wire_field(&spec, root, 3)
		assert ui % 8 == 0 && wire_u32(&spec, ui) == 6 && wire_u32(&spec, ui + 4) == 0
		read_write := wire_target(&spec, wire_field(&spec, root, 4))
		assert wire_u32(&spec, read_write) == 2
		assert wire_text(&spec, read_write + 4) == 'C:\\a'
		assert wire_text(&spec, read_write + 8) == 'D:\\🦀'
		read_only := wire_target(&spec, wire_field(&spec, root, 5))
		assert wire_text(&spec, read_only + 4) == 'C:\\'
		deny := wire_target(&spec, wire_field(&spec, root, 6))
		assert wire_text(&spec, deny + 4) == 'C:\\private'
		capabilities := wire_field(&spec, root, 1)
		if kind == .none {
			assert capabilities == 0
		} else {
			assert wire_text(&spec, capabilities) == if kind == .all {
				'internetClient,privateNetworkClientServer,networkLoopback'
			} else {
				'privateNetworkClientServer,networkLoopback'
			}
		}
		network := wire_target(&spec, wire_field(&spec, root, 7))
		if kind == .localhost_port {
			assert wire_field(&spec, network, 1) == 0
			proxy := wire_target(&spec, wire_field(&spec, network, 0))
			assert wire_text(&spec, wire_field(&spec, proxy, 0)) == 'http://127.0.0.1:4567'
			assert wire_text(&spec, wire_field(&spec, network, 2)) == 'Zed'
		} else {
			assert wire_field(&spec, network, 0) == 0
			egress := wire_target(&spec, wire_field(&spec, network, 1))
			action := wire_field(&spec, egress, 0)
			if kind == .none {
				assert action == 0
			} else {
				assert spec[action] == 1
			}
		}
		view := verified_root(&spec)!
		assert view.read_write_paths()! == ['C:\\a', 'D:\\🦀']
	}
}

fn test_flatbuffer_absent_vectors_and_lossy_native_path() {
	paths := PolicyPaths{}
	spec := encode_spec(&paths, NetworkAccess{})!
	root := int(wire_u32(&spec, 0))
	assert wire_field(&spec, root, 4) == 0 && wire_field(&spec, root, 5) == 0 && wire_field(&spec, root, 6) == 0
	assert verified_root(&spec)!.read_write_paths()!.len == 0
	invalid := PolicyPaths{ read_write: [NativePath{ units: [u16(`C`), `:`, `\\`, 0xd800] }] }
	lossy := encode_spec(&invalid, NetworkAccess{})!
	assert verified_root(&lossy)!.read_write_paths()! == ['C:\\�']
}

fn mutate_u32(mut data []u8, position int, value u32) {
	for i in 0 .. 4 { data[position + i] = u8(value >> (8 * i)) }
}

fn test_flatbuffer_verifier_rejects_truncation_bad_offsets_utf8_and_terminators() {
	paths := PolicyPaths{ read_write: [fixture_path('C:\\grant')] }
	spec := encode_spec(&paths, NetworkAccess{})!
	for end in 0 .. 8 {
		truncated := spec[..end].clone()
		if _ := verified_root(&truncated) {
			assert false
		}
	}
	for scenario in ['root', 'vtable', 'vector', 'count', 'string', 'length', 'terminator', 'utf8'] {
		mut broken := spec.clone()
		root := int(wire_u32(&broken, 0))
		field := wire_field(&broken, root, 4)
		vector := wire_target(&broken, field)
		string_start := wire_target(&broken, vector + 4)
		length := int(wire_u32(&broken, string_start))
		match scenario {
			'root' { mutate_u32(mut broken, 0, 0xffffffff) }
			'vtable' { mutate_u32(mut broken, root, 0x7fffffff) }
			'vector' { mutate_u32(mut broken, field, 0xfffffffc) }
			'count' { mutate_u32(mut broken, vector, 0xffffffff) }
			'string' { mutate_u32(mut broken, vector + 4, 0) }
			'length' { mutate_u32(mut broken, string_start, 0xffffffff) }
			'terminator' { broken[string_start + 4 + length] = 1 }
			'utf8' { broken[string_start + 4] = 0xff }
			else {}
		}
		if _ := verified_root(&broken) {
			assert false, scenario
		}
	}
}

fn test_flatbuffer_reader_accepts_independent_table_layout_and_ignores_identifier() {
	// A handcrafted external buffer: root table at 24, vtable at 8, field at 28,
	// vector at 32, string at 40. Flatbuffers::root does not check an identifier.
	mut bytes := []u8{len: 48}
	mutate_u32(mut bytes, 0, 24)
	bytes[4] = `X`
	bytes[8] = 14
	bytes[10] = 8
	bytes[20] = 4
	mutate_u32(mut bytes, 24, 16)
	mutate_u32(mut bytes, 28, 4)
	mutate_u32(mut bytes, 32, 1)
	mutate_u32(mut bytes, 36, 4)
	mutate_u32(mut bytes, 40, 3)
	bytes[44] = `C`
	bytes[45] = `:`
	bytes[46] = `\\`
	view := verified_root(&bytes)!
	assert view.read_write_paths()! == ['C:\\']
}
