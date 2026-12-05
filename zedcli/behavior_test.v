module zedcli

import sync.arc

#include <fcntl.h>
#include <unistd.h>

fn C.open(path &char, flags int, mode int) int
fn C.close(fd int) int
fn C.fcntl(fd int, cmd int, value int) int

struct Event implements IClone {
	kind ResourceKind
	id   u64
}

struct Printed implements IClone {
	text   string
	stderr bool
}

struct Copied implements Copy {
	input  u64
	output u64
	stdin  bool
}

struct TestData {
mut:
	platform             Platform = .linux
	argv                 []string
	env                  map[string]string
	executable           string         = '/opt/bin/zed'
	cwd                  OptionalString = OptionalString{ present: true, value: '/work' }
	stdin_terminal       bool
	stdout_terminal      bool = true
	canonical            map[string]string
	directories          []string
	existing             []string
	walk_entries         map[string][]WalkEntry
	positions            map[string]PositionedPath
	parsed               map[string]string
	links                map[string]string
	file_types           map[string]FileType
	outputs              []CommandOutput
	output_index         int
	commands             []Command
	next_id              u64 = 100
	closes               []Event
	kept                 []Event
	copies               []Copied
	copy_pending         bool = true
	copy_error           bool
	process_pending      bool = true
	process_code         ?int = 9
	accept_pending       bool = true
	accept_error         bool
	responses            []CliResponse
	response_index       int
	response_error       bool
	send_error           bool
	requests             []CliRequest
	waits                map[string]arc.Arc[WakeSignal]
	printed              []Printed
	calls                []string
	connect_failures     int
	connections          []string
	sent                 []string
	mutex_exists         bool
	fork_result          ForkKind = .parent
	fork_error           bool
	setsid_error         bool
	close_standard_error bool
	bundle_status        int
	prompt_index         int
	prompt_error         bool
	prompt_text          string
	prompt_items         []string
	read_plist_version   string = '1.2.3'
	channel_name         string = 'stable'
	commit               OptionalString
	uninstall            bool = true
	real_fd              int  = -1
	create_file_error    bool
	keep_file_error      bool
}

struct TestTrace {
mut:
	data shared TestData
}

struct TestRuntime {
	trace arc.Arc[TestTrace]
}

fn make_runtime(trace &arc.Arc[TestTrace]) arc.Arc[Runtime] {
	return arc.new(Runtime{ api: TestRuntime{ trace: trace.clone() } })
}

fn (native &TestRuntime) alloc() u64 {
	trace := native.trace.get()
	lock trace.data {
		trace.data.next_id++
		return trace.data.next_id
	}
}

fn (native &TestRuntime) record(text string) {
	trace := native.trace.get()
	lock trace.data {
		trace.data.calls << text
	}
}

fn key_for(kind ResourceKind, id u64) string { return '${kind}:${id}' }

fn (trace &TestTrace) wake_all() {
	rlock trace.data {
		for _, wake in trace.data.waits { wake.get().notify() }
	}
}

fn (native &TestRuntime) platform() Platform {
	trace := native.trace.get()
	rlock trace.data {
		return trace.data.platform
	}
}

fn (native &TestRuntime) argv() []string {
	trace := native.trace.get()
	rlock trace.data {
		return trace.data.argv.clone()
	}
}

fn (native &TestRuntime) environment() map[string]string {
	trace := native.trace.get()
	rlock trace.data {
		return trace.data.env.clone()
	}
}

fn (native &TestRuntime) set_env(name &string, value &string) {
	trace := native.trace.get()
	lock trace.data {
		trace.data.env[name.clone()] = value.clone()
		trace.data.calls << 'env:${*name}=${*value}'
	}
}

fn (native &TestRuntime) current_exe() !string {
	trace := native.trace.get()
	rlock trace.data {
		return trace.data.executable.clone()
	}
}

fn (native &TestRuntime) current_dir() ?string {
	trace := native.trace.get()
	rlock trace.data {
		if !trace.data.cwd.present { return none }
		return trace.data.cwd.value.clone()
	}
}

fn (native &TestRuntime) is_terminal(stdin bool) bool {
	trace := native.trace.get()
	rlock trace.data {
		return if stdin { trace.data.stdin_terminal } else { trace.data.stdout_terminal }
	}
}

fn (native &TestRuntime) prevent_root_execution() ! {
	native.record('prevent-root')
}

fn (native &TestRuntime) windows_sandbox_launcher() ! {
	native.record('windows-launcher')
}

fn (native &TestRuntime) canonicalize(path &string) !string {
	native.record('canonical:${*path}')
	trace := native.trace.get()
	rlock trace.data {
		if *path !in trace.data.canonical { return error('missing canonical path') }
		return trace.data.canonical[*path].clone()
	}
}

fn (native &TestRuntime) join_path(base &string, name &string) string {
	if name.starts_with('/') { return name.clone() }
	return base.trim_right('/') + '/' + *name
}

fn (native &TestRuntime) parent_path(path &string) ?string {
	if *path == '/' || !path.contains('/') { return none }
	index := path.last_index('/') or { return none }
	return if index == 0 { '/'.to_owned() } else { path[..index].clone() }
}

fn (native &TestRuntime) file_name_utf8(path &string) ?string {
	if path.len == 0 { return none }
	return path.all_after_last('/')
}

fn (native &TestRuntime) extension(path &string) ?string {
	name := path.all_after_last('/')
	if !name.contains('.') { return none }
	return name.all_after_last('.')
}

fn (native &TestRuntime) strip_prefix(path &string, root &string) !string {
	prefix := *root + '/'
	if !path.starts_with(prefix) { return error('outside root') }
	return path[prefix.len..].clone()
}

fn (native &TestRuntime) exists(path &string) bool {
	trace := native.trace.get()
	rlock trace.data {
		return *path in trace.data.existing || *path in trace.data.directories
	}
}

fn (native &TestRuntime) is_dir(path &string) bool {
	trace := native.trace.get()
	rlock trace.data {
		return *path in trace.data.directories
	}
}

fn (native &TestRuntime) metadata_type(path &string) !FileType {
	trace := native.trace.get()
	rlock trace.data {
		return trace.data.file_types[*path] or { return error('metadata missing') }
	}
}

fn (native &TestRuntime) read_link(path &string) !string {
	trace := native.trace.get()
	rlock trace.data {
		if *path !in trace.data.links { return error('link missing') }
		return trace.data.links[*path].clone()
	}
}

fn (native &TestRuntime) walk(root &string) ![]WalkEntry {
	trace := native.trace.get()
	rlock trace.data {
		if *root !in trace.data.walk_entries { return error('walk missing') }
		return trace.data.walk_entries[*root].clone()
	}
}

fn (native &TestRuntime) parse_path(path &string) !string {
	trace := native.trace.get()
	rlock trace.data {
		if *path in trace.data.parsed { return trace.data.parsed[*path].clone() }
		return path.clone()
	}
}

fn (native &TestRuntime) positioned_path(path &string) PositionedPath {
	trace := native.trace.get()
	rlock trace.data {
		if *path in trace.data.positions { return trace.data.positions[*path].clone() }
		return PositionedPath{ path: path.clone() }
	}
}

fn (native &TestRuntime) temp_dir() !TempSpec {
	id := native.alloc()
	return TempSpec{ id: id, path: '/temp/dir-${id}' }
}

fn (native &TestRuntime) temp_file() !TempSpec {
	id := native.alloc()
	return TempSpec{ id: id, path: '/temp/file-${id}' }
}

fn (native &TestRuntime) keep_temp_dir(id u64) ! {
	trace := native.trace.get()
	lock trace.data {
		trace.data.kept << Event{ kind: .temp_dir, id: id }
	}
}

fn (native &TestRuntime) keep_temp_file(id u64) !u64 {
	trace := native.trace.get()
	lock trace.data {
		if trace.data.keep_file_error { return error('keep failed') }
		trace.data.kept << Event{ kind: .temp_file, id: id }
	}
	return id
}

fn (native &TestRuntime) create_dir_all(path &string) ! {
	native.record('mkdir:${*path}')
}

fn (native &TestRuntime) write_file(path &string, content &string) ! {
	native.record('write:${*path}:${*content}')
}

fn (native &TestRuntime) set_permissions(path &string, mode u32) ! {
	native.record('chmod:${*path}:${mode}')
}

fn (native &TestRuntime) create_file(path &string) !u64 {
	native.record('create:${*path}')
	trace := native.trace.get()
	rlock trace.data {
		if trace.data.create_file_error { return error('create failed') }
	}
	return native.alloc()
}

fn (native &TestRuntime) clone_file(id u64) !u64 {
	native.record('clone:${id}')
	return native.alloc()
}

fn (native &TestRuntime) adopt_file(fd int) !u64 {
	native.record('adopt:${fd}')
	return u64(fd)
}

fn (native &TestRuntime) close(kind ResourceKind, id u64) {
	trace := native.trace.get()
	lock trace.data {
		trace.data.closes << Event{ kind: kind, id: id }
		if kind == .file && int(id) == trace.data.real_fd {
			assert C.close(int(id)) == 0
			trace.data.real_fd = -1
		}
	}
}

fn (native &TestRuntime) close_checked(kind ResourceKind, id u64) ! {
	native.close(kind, id)
}

fn (native &TestRuntime) cancel_wait(kind ResourceKind, id u64) {
	key := key_for(kind, id)
	trace := native.trace.get()
	lock trace.data {
		trace.data.waits.delete(key)
	}
}

fn (native &TestRuntime) register_wait(kind ResourceKind, id u64, wake &arc.Arc[WakeSignal]) {
	key := key_for(kind, id)
	trace := native.trace.get()
	lock trace.data {
		if key !in trace.data.waits { trace.data.waits[key] = wake.clone() }
	}
}

fn (native &TestRuntime) command_output(command &Command) !CommandOutput {
	trace := native.trace.get()
	lock trace.data {
		trace.data.commands << command.clone()
		if trace.data.output_index >= trace.data.outputs.len { return error('command failed') }
		result := trace.data.outputs[trace.data.output_index].clone()
		trace.data.output_index++
		return result
	}
}

fn (native &TestRuntime) command_status(command &Command) !ProcessPoll {
	trace := native.trace.get()
	lock trace.data {
		trace.data.commands << command.clone()
		return ProcessPoll{ code: trace.data.process_code }
	}
}

fn (native &TestRuntime) spawn(command &Command) !u64 {
	trace := native.trace.get()
	lock trace.data {
		trace.data.commands << command.clone()
	}
	return native.alloc()
}

fn (native &TestRuntime) process_poll(id u64) !ProcessPoll {
	trace := native.trace.get()
	rlock trace.data {
		return ProcessPoll{ pending: trace.data.process_pending, code: trace.data.process_code }
	}
}

fn (native &TestRuntime) exec(command &Command) ! {
	trace := native.trace.get()
	lock trace.data {
		trace.data.commands << command.clone()
	}
	return error('exec failed')
}

fn (native &TestRuntime) fork() !ForkKind {
	trace := native.trace.get()
	lock trace.data {
		trace.data.calls << 'fork'
		if trace.data.fork_error { return error('fork failed') }
		return trace.data.fork_result
	}
}

fn (native &TestRuntime) setsid() ! {
	trace := native.trace.get()
	lock trace.data {
		trace.data.calls << 'setsid'
		if trace.data.setsid_error { return error('setsid failed') }
	}
}

fn (native &TestRuntime) close_standard_fds() ! {
	trace := native.trace.get()
	lock trace.data {
		trace.data.calls << 'close-standard'
		if trace.data.close_standard_error { return error('close failed') }
	}
}

fn (native &TestRuntime) sleep_ms(milliseconds int) {
	native.record('sleep:${milliseconds}')
}

fn (native &TestRuntime) data_dir() string {
	return '/data'.to_owned()
}

fn (native &TestRuntime) set_custom_data_dir(path &string) {
	native.record('custom-data:${*path}')
}

fn (native &TestRuntime) channel() string {
	trace := native.trace.get()
	rlock trace.data {
		return trace.data.channel_name.clone()
	}
}

fn (native &TestRuntime) release_version() string {
	return '0.999'.to_owned()
}

fn (native &TestRuntime) commit_sha() OptionalString {
	trace := native.trace.get()
	rlock trace.data {
		return trace.data.commit.clone()
	}
}

fn (native &TestRuntime) app_identifier() string {
	return 'zed-test'.to_owned()
}

fn (native &TestRuntime) force_cli_mode_env_name() string {
	return 'FORCE_CLI_TEST'.to_owned()
}

fn (native &TestRuntime) parse_channel(name &string) ?ReleaseChannel {
	if *name == 'preview' { return ReleaseChannel{ name: 'preview', display_name: 'Zed Preview' } }
	return none
}

fn (native &TestRuntime) uninstall_enabled() bool {
	trace := native.trace.get()
	rlock trace.data {
		return trace.data.uninstall
	}
}

fn (native &TestRuntime) uninstall_script() string {
	return 'uninstall-script'.to_owned()
}

fn (native &TestRuntime) completions(command &CommandSpec, shell Shell) {
	assert command.disable_version_flag && command.arguments.any(it.name == 'diff' && it.append && it.values.len == 2)
	native.record('completions:${command.bin_name}:${shell}')
}

fn (native &TestRuntime) askpass(socket &string, args &[]string, from_environment bool) {
	native.record('askpass:${*socket}:${from_environment}:${args.join('|')}')
}

fn (native &TestRuntime) print_line(message &string, stderr bool) {
	trace := native.trace.get()
	lock trace.data {
		trace.data.printed << Printed{ text: message.clone(), stderr: stderr }
	}
}

fn (native &TestRuntime) style_blue(text &string) string {
	return '<blue>${*text}</blue>'
}

fn (native &TestRuntime) prompt_selection(prompt &string, items &[]string, default_index int) !int {
	trace := native.trace.get()
	lock trace.data {
		trace.data.prompt_text = prompt.clone()
		trace.data.prompt_items = items.clone()
		assert default_index == 0
		if trace.data.prompt_error { return error('cancelled') }
		return trace.data.prompt_index
	}
}

fn (native &TestRuntime) configure_worker_pool(threads int, stack_size int, name_prefix &string) ! {
	native.record('pool:${threads}:${stack_size}:${*name_prefix}')
}

fn (native &TestRuntime) new_server() !TempSpec {
	return TempSpec{ id: native.alloc(), path: 'ipc-test' }
}

fn (native &TestRuntime) poll_accept(server u64) !HandshakePoll {
	trace := native.trace.get()
	rlock trace.data {
		if trace.data.accept_error { return error('accept failed') }
		return HandshakePoll{ pending: trace.data.accept_pending, sender: 201, receiver: 202 }
	}
}

fn (native &TestRuntime) send_request(sender u64, request &CliRequest) ! {
	trace := native.trace.get()
	lock trace.data {
		if trace.data.send_error { return error('send failed') }
		trace.data.requests << request.clone()
	}
}

fn (native &TestRuntime) poll_response(receiver u64) !CliResponse {
	trace := native.trace.get()
	lock trace.data {
		if trace.data.response_error { return error('disconnected') }
		if trace.data.response_index >= trace.data.responses.len {
			return CliResponse{ kind: .pending }
		}
		value := trace.data.responses[trace.data.response_index].clone()
		trace.data.response_index++
		return value
	}
}

fn (native &TestRuntime) start_copy(input u64, output u64, stdin bool) !u64 {
	trace := native.trace.get()
	lock trace.data {
		trace.data.copies << Copied{ input: input, output: output, stdin: stdin }
	}
	return native.alloc()
}

fn (native &TestRuntime) poll_copy(task u64) !CopyPoll {
	trace := native.trace.get()
	rlock trace.data {
		if trace.data.copy_error { return error('copy failed') }
		return CopyPoll{ pending: trace.data.copy_pending, bytes: 12 }
	}
}

fn (native &TestRuntime) unix_datagram() !u64 {
	return native.alloc()
}

fn (native &TestRuntime) connect_datagram(socket u64, path &string) ! {
	trace := native.trace.get()
	lock trace.data {
		trace.data.connections << path.clone()
		if trace.data.connect_failures > 0 {
			trace.data.connect_failures--
			return error('not connected')
		}
	}
}

fn (native &TestRuntime) send_datagram(socket u64, message &string) ! {
	trace := native.trace.get()
	lock trace.data {
		trace.data.sent << message.clone()
	}
}

fn (native &TestRuntime) create_mutex(name &string) !MutexResult {
	native.record('mutex:${*name}')
	trace := native.trace.get()
	rlock trace.data {
		return MutexResult{ handle: 91, already_exists: trace.data.mutex_exists }
	}
}

fn (native &TestRuntime) open_named_pipe(name &string) !u64 {
	native.record('pipe:${*name}')
	return native.alloc()
}

fn (native &TestRuntime) write_pipe(pipe u64, message &string) ! {
	native.record('write-pipe:${pipe}:${*message}')
}

fn (native &TestRuntime) read_plist(path &string) !InfoPlist {
	native.record('plist:${*path}')
	trace := native.trace.get()
	rlock trace.data {
		return InfoPlist{ bundle_short_version_string: trace.data.read_plist_version.clone() }
	}
}

fn (native &TestRuntime) create_cf_url(value &string, is_directory bool) !u64 {
	native.record('cf-url:${*value}:${is_directory}')
	return native.alloc()
}

fn (native &TestRuntime) create_cf_array(url u64) !u64 {
	native.record('cf-array:${url}')
	return native.alloc()
}

fn (native &TestRuntime) open_bundle(app_url u64, urls u64, dont_switch bool) int {
	native.record('open-bundle:${app_url}:${urls}:${dont_switch}')
	trace := native.trace.get()
	rlock trace.data {
		return trace.data.bundle_status
	}
}

fn test_argument_overrides_trailing_paths_and_platform_options() {
	args := parse_args(&['-wan', '--classic', '--reuse', '--existing', '--diff', 'a', 'b', '--diff=c',
		'd', '--', '-file', '--version'], .linux, true) or { panic(err) }
	assert args.wait && args.existing && !args.add && !args.new_window && !args.reuse && !args.classic
	assert args.open_behavior() == .existing_window
	assert args.diff == ['a', 'b', 'c', 'd']
	assert args.paths_with_position == ['-file', '--version'] && !args.version
	trailing := parse_args(&['project', '--zed', 'binary'], .linux, true) or { panic(err) }
	assert trailing.paths_with_position == ['project', '--zed', 'binary'] && !trailing.zed.present
	windows := parse_args(&['--wsl', 'me@Ubuntu', '--foreground', '--completions=zsh'], .windows, true) or { panic(err) }
	assert windows.wsl.value == 'me@Ubuntu' && windows.foreground && (windows.completions or { panic('missing shell') }) == .zsh
	if _ := parse_args(&['--wsl', 'Ubuntu'], .linux, true) {
		assert false
	}
	if _ := parse_args(&['--uninstall'], .linux, false) {
		assert false
	}
	if _ := parse_args(&['--diff', 'a'], .linux, true) {
		assert false
	}
	if _ := parse_args(&['--wait=yes'], .linux, true) {
		assert false
	}
	if _ := parse_args(&['--completions=nope'], .linux, true) {
		assert false
	}
	assert args_help().contains("To read from stdin, append '-'")
	if _ := parse_args(&['--wait', '--wait'], .linux, true) {
		assert false
	} else {
		assert err.code() == 2
	}
	restored := parse_args(&['--new', '--add', '--new'], .linux, true) or { panic(err) }
	assert restored.open_behavior() == .always_new
	help := parse_args(&['--help', '--bad'], .linux, true) or { panic(err) }
	assert help.help
	schema := command_spec(.windows, true, 'zed-test')
	assert schema.arguments.any(it.name == 'wsl' && it.values == ['USER@DISTRO'])
	assert !schema.arguments.any(it.name == 'uninstall')
	assert schema.arguments.any(it.name == 'reuse' && it.hidden && it.overrides.len == 4)
	assert schema.help_text().contains('Usage: zed-test') && !schema.help_text().contains('--classic')
}

fn test_directory_diff_union_sorting_stubs_and_owned_temp_cleanup() {
	trace := arc.new(TestTrace{
		data: TestData{
			directories:  ['/left', '/right']
			existing:     ['/left/a']
			positions:    {
				'/left/a:2:4': PositionedPath{ path: '/left/a', line: 2, column: 4 }
			}
			walk_entries: {
				'/left':  [WalkEntry{ path: '/left/z', regular_file: true },
					WalkEntry{ path: '/left/a', regular_file: true },
					WalkEntry{ path: '/left/sub', regular_file: false }]
				'/right': [WalkEntry{ path: '/right/b', regular_file: true },
					WalkEntry{ path: '/right/a', regular_file: true }]
			}
		}
	})
	mut host := make_runtime(&trace)
	left := '/left'
	right := '/right'
	suffix := '/left/a:2:4'
	assert diff_path_exists(&host, &suffix)
	mut result := expand_directory_pair(&host, &left, &right) or { panic(err) }
	assert result.pairs.len == 3 && result.temps.len == 1
	assert result.pairs[0] == FilePair{ left: '/left/a', right: '/right/a' }
	assert result.pairs[1].left.ends_with('/b') && result.pairs[1].right == '/right/b'
	assert result.pairs[2].left == '/left/z' && result.pairs[2].right.ends_with('/z')
	temp_id := result.temps[0].owner().raw()
	state := trace.get()
	rlock state.data {
		assert state.data.closes.len == 2
		assert state.data.closes[0].kind == .file
	}
	result.temps[0].keep_dir() or { panic(err) }
	result.drop()
	rlock state.data {
		assert state.data.kept == [Event{ kind: .temp_dir, id: temp_id }]
		assert !state.data.closes.any(it.kind == .temp_dir)
	}
	lock state.data {
		state.data.walk_entries['/right'] = state.data.walk_entries['/left'].map(WalkEntry{ path: it.path.replace('/left', '/right'), regular_file: it.regular_file })
	}
	mut matched := expand_directory_pair(&host, &left, &right) or { panic(err) }
	assert matched.temps.len == 0 && matched.pairs.len == 2
	matched.drop()
	rlock state.data {
		assert state.data.closes.filter(it.kind == .temp_dir).len == 1
	}
	lock state.data {
		state.data.walk_entries['/right'] = []WalkEntry{}
		state.data.create_file_error = true
	}
	if _ := expand_directory_pair(&host, &left, &right) {
		assert false
	}
	rlock state.data {
		assert state.data.closes.filter(it.kind == .temp_dir).len == 2
	}
	host.drop()
	assert trace.strong_count() == 1
}

fn test_wsl_fallback_preserves_user_distribution_and_positions() {
	trace := arc.new(TestTrace{
		data: TestData{
			positions: {
				'relative:7:9': PositionedPath{ path: 'relative', line: 7, column: 9 }
			}
			outputs:   [CommandOutput{ success: false, stdout: 'ignored' },
				CommandOutput{ success: false, stdout: ' /home/me/relative\n' }]
		}
	})
	host := make_runtime(&trace)
	source := 'relative:7:9'
	wsl := 'me@Ubuntu'
	parsed := parse_path_in_wsl(&host, &source, &wsl) or { panic(err) }
	assert parsed == '/home/me/relative:7:9'
	state := trace.get()
	rlock state.data {
		assert state.data.commands.len == 2
		assert state.data.commands[0].args == ['--distribution', 'Ubuntu', '--user', 'me', '--exec',
			'realpath', '-s', 'relative']
		assert state.data.commands[1].args == ['--distribution', 'Ubuntu', '--user', 'me', '--',
			'realpath', '-s', 'relative']
	}
	bad := '@Ubuntu'
	if _ := parse_path_in_wsl(&host, &source, &bad) {
		assert false
	}
}

fn test_linux_detection_datagram_launch_and_bounded_socket_retry() {
	trace := arc.new(TestTrace{
		data: TestData{
			canonical:    {
				'/opt/bin/../lib/zed/zed-editor': '/opt/bin/zed'
				'/opt/bin/./zed':                 '/dev/zed'
			}
			channel_name: 'preview'
			commit:       some_string('abc')
		}
	})
	host := make_runtime(&trace)
	mut app := linux_detect(&host, &OptionalString{}) or { panic(err) }
	assert app.path() == '/dev/zed'
	assert app.zed_version_string() == 'Zed preview 0.999 abc  – /dev/zed'
	app.launch('zed-cli://one', &OptionalString{ present: true, value: '/custom' }) or { panic(err) }
	state := trace.get()
	rlock state.data {
		assert state.data.connections == ['/custom/zed-preview.sock']
		assert state.data.sent == ['zed-cli://one']
		assert state.data.closes.len == 1
	}
	lock state.data {
		state.data.connect_failures = 1
	}
	app.launch('zed-cli://two', &OptionalString{}) or { panic(err) }
	rlock state.data {
		assert 'fork' in state.data.calls
		assert state.data.closes.len == 2
	}
	lock state.data {
		state.data.connect_failures = 101
	}
	mut socket := own_resource(&host, .unix_datagram, 900)
	address := SocketAddress{ kind: .pathname, bytes: '/wait.sock'.bytes() }
	if _ := app.wait_for_socket(&address, &socket) {
		assert false
	}
	rlock state.data {
		assert state.data.connections.len == 103
		assert state.data.calls.filter(it == 'sleep:10').len == 100
	}
	socket.drop()
	app.drop()
}

fn test_linux_background_child_error_paths_preserve_exec_arguments() {
	trace := arc.new(TestTrace{ data: TestData{ fork_result: .child, close_standard_error: true } })
	host := make_runtime(&trace)
	mut app := InstalledApplication{ kind: .linux, host: host.clone(), location: '/zed' }
	if _ := app.boot_background('zed-cli://ipc', &OptionalString{ present: true, value: '/custom' }) {
		assert false
	}
	state := trace.get()
	rlock state.data {
		assert state.data.commands[0].program == '/zed'
		assert state.data.commands[0].args == ['/zed', 'zed-cli://ipc', '--user-data-dir', '/custom']
		assert state.data.env['FORCE_CLI_TEST'] == ''
		assert state.data.printed.len == 2 && state.data.printed[0].text.starts_with('failed to close_fd:')
	}
	lock state.data {
		state.data.setsid_error = true
	}
	if _ := app.boot_background('unused', &OptionalString{}) {
		assert false
	}
	rlock state.data {
		assert state.data.commands.len == 1
		assert state.data.printed.last().text.starts_with('failed to setsid:')
	}
	app.drop()
}

fn test_windows_mutex_pipe_and_foreground_resource_ownership() {
	trace := arc.new(TestTrace{
		data: TestData{
			platform:  .windows
			canonical: {
				'/custom': 'C:/Zed.exe'
			}
		}
	})
	host := make_runtime(&trace)
	mut app := windows_detect(&host, &OptionalString{ present: true, value: '/custom' }) or { panic(err) }
	app.launch('zed-cli://first', &OptionalString{ present: true, value: '/data' }) or { panic(err) }
	state := trace.get()
	rlock state.data {
		assert state.data.commands[0].args == ['zed-cli://first', '--user-data-dir', '/data']
		assert state.data.commands[0].stdin.kind == .null_device && state.data.commands[0].stdout.kind == .null_device && state.data.commands[0].stderr.kind == .null_device
		assert state.data.closes.filter(it.kind == .mutex).len == 1 && state.data.closes.filter(it.kind == .process).len == 1
	}
	lock state.data {
		state.data.mutex_exists = true
	}
	app.launch('zed-cli://existing', &OptionalString{}) or { panic(err) }
	rlock state.data {
		assert 'pipe:\\\\.\\pipe\\zed-test-Named-Pipe' in state.data.calls
		assert state.data.calls.any(it.contains('write-pipe:') && it.ends_with('zed-cli://existing'))
		assert state.data.closes.filter(it.kind == .named_pipe).len == 1 && state.data.closes.filter(it.kind == .mutex).len == 2
	}
	mut process := app.run_foreground('zed-cli://fg', &OptionalString{ present: true, value: '/data' }) or { panic(err) }
	rlock state.data {
		assert state.data.commands.last().args == ['zed-cli://fg', '--foreground', '--user-data-dir',
			'/data']
	}
	process.drop()
	app.drop()
}

fn test_macos_bundle_and_local_launch_keep_native_owners_until_spawn() {
	trace := arc.new(TestTrace{
		data: TestData{
			platform:   .macos
			executable: '/Applications/Zed.app/Contents/MacOS/cli'
			canonical:  {
				'/Applications/Zed.app/Contents/MacOS/cli': '/Applications/Zed.app/Contents/MacOS/cli'
				'/local':                                   '/dev/zed'
			}
		}
	})
	host := make_runtime(&trace)
	mut bundle := mac_detect(&host, &OptionalString{}) or { panic(err) }
	assert *bundle.bundle_path() == '/Applications/Zed.app'
	assert bundle.path() == '/Applications/Zed.app/Contents/MacOS/zed'
	assert bundle.zed_version_string() == 'Zed 1.2.3 – /Applications/Zed.app'
	bundle.launch('zed-cli://bundle', &OptionalString{ present: true, value: '/ignored' }) or { panic(err) }
	state := trace.get()
	rlock state.data {
		assert state.data.closes.filter(it.kind == .cf_url).len == 2
		assert state.data.closes.filter(it.kind == .cf_array).len == 1
		assert state.data.calls.any(it.starts_with('open-bundle:') && it.ends_with(':true'))
	}
	lock state.data {
		state.data.bundle_status = 5
	}
	if _ := bundle.launch('zed-cli://fail', &OptionalString{}) {
		assert false
	}
	rlock state.data {
		assert state.data.closes.filter(it.kind == .cf_url).len == 4
		assert state.data.closes.filter(it.kind == .cf_array).len == 2
	}
	mut local := mac_detect(&host, &OptionalString{ present: true, value: '/local' }) or { panic(err) }
	assert local.bundle_version() == '<development>'
	local.launch('zed-cli://local', &OptionalString{ present: true, value: '/custom' }) or { panic(err) }
	rlock state.data {
		command := state.data.commands.last()
		assert command.program == '/dev/zed' && command.args == ['--user-data-dir', '/custom',
			'zed-cli://local']
		assert command.stdout.kind == .file && command.stderr.kind == .file && command.stdout.file != command.stderr.file
		assert command.env['FORCE_CLI_TEST'] == ''
		assert state.data.closes.filter(it.kind == .file).len == 2
	}
	local.drop()
	bundle.drop()
}

fn test_flatpak_restart_no_escape_library_and_xdg_paths() {
	trace := arc.new(TestTrace{
		data: TestData{
			env:     {
				'FLATPAK_ID':       'dev.zed.Zed-Preview'
				'LD_LIBRARY_PATH':  '/one:/two'
				extra_lib_env_name: '/extra'
				'XDG_CONFIG_HOME':  '/config'
				'UNRELATED':        'skip'
			}
			argv:    ['project', '--wait']
			outputs: [
				CommandOutput{ success: false, stdout: ' /install \n' },
				CommandOutput{ success: true, stdout: '/install' },
			]
		}
	})
	host := make_runtime(&trace)
	ld_extra_libs(&host)
	directory := get_flatpak_dir(&host) or { panic('no directory') }
	assert directory == '/install/files'
	assert get_xdg_env_args(&host) == ['--env=FLATPAK_XDG_CONFIG_HOME=/config']
	assert restart_cli_args(&host, &directory, &['project', '--wait']) == ['--zed',
		'/install/files/libexec/zed-editor', 'project', '--wait']
	assert restart_cli_args(&host, &directory, &['--zed', '/custom', 'project']) == [
		'--zed',
		'/custom',
		'project',
	]
	if _ := try_restart_to_host(&host) {
		assert false
	}
	state := trace.get()
	rlock state.data {
		assert state.data.env['LD_LIBRARY_PATH'] == '/one:/two:/extra'
		args := state.data.commands.last().args
		assert args == ['/usr/bin/flatpak-spawn', '--host', '--env=FLATPAK_XDG_CONFIG_HOME=/config',
			'--env=ZED_UPDATE_EXPLANATION=Please use flatpak to update zed',
			'--env=ZED_FLATPAK_LIB_PATH=/install/files/lib', '/install/files/bin/zed', '--zed',
			'/install/files/libexec/zed-editor', 'project', '--wait']
	}
	lock state.data {
		state.data.env[no_escape_env_name] = '1'
	}
	if _ := get_flatpak_dir(&host) {
		assert false
	}
	args := set_bin_if_no_escape(&host, Args{})
	assert args.zed.value == '/app/libexec/zed-editor'
	custom := set_bin_if_no_escape(&host, Args{ zed: some_string('/custom') })
	assert custom.zed.value == '/custom'
}

fn test_askpass_interception_and_early_cli_outcomes() {
	trace := arc.new(TestTrace{
		data: TestData{
			platform: .windows
			argv:     ['--invalid', 'password prompt']
			env:      {
				'ZED_ASKPASS_SOCKET': 'sock'
			}
		}
	})
	host := make_runtime(&trace)
	mut askpass := main_entry(&host)
	assert !(askpass.poll() or { panic(err) }).pending
	askpass.drop()
	state := trace.get()
	rlock state.data {
		assert state.data.calls[0] == 'windows-launcher'
		assert 'askpass:sock:true:--invalid|password prompt' in state.data.calls
		assert !state.data.calls.any(it.starts_with('canonical:'))
	}
	lock state.data {
		state.data.platform = .linux
		state.data.env = map[string]string{}
		state.data.argv = ['--zed', '/custom', '--user-data-dir', '/data', '--version']
		state.data.canonical['/custom'] = '/app/zed'
	}
	mut version := run(&host) or { panic(err) }
	assert !(version.poll() or { panic(err) }).explicit_exit
	version.drop()
	rlock state.data {
		assert state.data.calls.index('custom-data:/data') < state.data.calls.index('canonical:/custom')
		assert state.data.printed.last().text == 'Zed 0.999 – /app/zed'
	}
	lock state.data {
		state.data.argv = ['--zed', '/custom', '--completions=fish']
	}
	mut completions := run(&host) or { panic(err) }
	completions.drop()
	rlock state.data {
		assert 'completions:zed:fish' in state.data.calls
	}
	lock state.data {
		state.data.argv = ['--zed', '/custom', '--system-specs']
	}
	if _ := run(&host) {
		assert false
	} else {
		assert err.msg().ends_with('/app/zed --system-specs')
	}
	lock state.data {
		state.data.argv = ['--zed', '/custom', '--uninstall']
		state.data.process_code = 7
	}
	mut uninstall := run(&host) or { panic(err) }
	assert (uninstall.poll() or { panic(err) }) == RunOutcome{ exit_code: 7, explicit_exit: true }
	uninstall.drop()
	rlock state.data {
		assert state.data.commands.last().program == 'sh'
		assert state.data.commands.last().env['ZED_CHANNEL'] == 'stable'
		assert state.data.calls.any(it.starts_with('chmod:') && it.ends_with(':493'))
	}
}

fn test_run_open_payload_is_owned_across_pending_handshake() {
	trace := arc.new(TestTrace{
		data: TestData{
			argv:      ['--zed', '/custom', '--wait', '--existing', '--dev-container', '--user-data-dir',
				'/data', 'a:2', 'https://example.test', 'ssh://host/work']
			canonical: {
				'/custom': '/app/zed'
			}
			parsed:    {
				'a:2': '/work/a:2'
			}
			env:       {
				'PROJECT': 'value'
			}
		}
	})
	mut host := make_runtime(&trace)
	mut task := run(&host) or { panic(err) }
	runtime_weak := host.downgrade()
	host.drop()
	assert (task.poll() or { panic(err) }).pending
	assert task.wake.strong_count() == 2
	trace.get().wake_all()
	assert task.wake_generation() == 1
	state := trace.get()
	lock state.data {
		state.data.accept_pending = false
		state.data.responses = [CliResponse{ kind: .exit_status, status: 23 }]
	}
	outcome := task.poll() or { panic(err) }
	assert outcome == RunOutcome{ exit_code: 23, explicit_exit: true }
	rlock state.data {
		request := state.data.requests[0]
		assert request.kind == .open && request.paths == ['/work/a:2'] && request.urls == [
			'https://example.test',
			'ssh://host/work',
		]
		assert request.wait && request.open_behavior == .existing_window && request.dev_container
		assert request.user_data_dir.value == '/data' && request.cwd.value == '/work' && request.environment.present && request.environment.values['PROJECT'] == 'value'
		assert state.data.waits.len == 0 && state.data.closes.filter(it.kind == .server).len == 1 && state.data.closes.filter(it.kind == .receiver).len == 1 && state.data.closes.filter(it.kind == .sender).len == 1
	}
	task.drop()
	if _ := runtime_weak.upgrade() {
		assert false
	}
	assert trace.strong_count() == 1
}

fn test_sender_response_loop_prompt_wakes_disconnect_and_error_paths() {
	trace := arc.new(TestTrace{ data: TestData{ stdin_terminal: true, prompt_index: 1 } })
	host := make_runtime(&trace)
	exit := arc.new(ExitState{})
	wake := arc.new(WakeSignal{})
	mut sender := new_sender(&host, &exit, own_resource(&host, .server, 10))
	sender.request = CliRequest{ kind: .debug_state }
	assert !sender.poll(&wake)
	state := trace.get()
	lock state.data {
		state.data.accept_pending = false
		state.data.responses = [CliResponse{ kind: .ping },
			CliResponse{ kind: .stdout, message: 'out' }, CliResponse{ kind: .stderr, message: 'err' },
			CliResponse{ kind: .prompt_open_behavior }]
	}
	assert !sender.poll(&wake)
	rlock state.data {
		assert state.data.requests.len == 2 && state.data.requests[0].kind == .debug_state && state.data.requests[1].behavior == .new_window
		assert state.data.printed == [Printed{ text: 'out', stderr: false },
			Printed{ text: 'err', stderr: true }]
		assert state.data.prompt_items[0].contains('<blue>zed --existing</blue>') && state.data.prompt_text.contains('<blue>zed <path></blue>')
		assert state.data.waits.len == 1 && 'receiver:202' in state.data.waits
	}
	lock state.data {
		state.data.response_error = true
	}
	assert sender.poll(&wake) && sender.failure == ''
	sender.drop()
	lock state.data {
		state.data.accept_error = true
	}
	mut failed := new_sender(&host, &exit, own_resource(&host, .server, 11))
	assert failed.poll(&wake) && failed.failure.starts_with('Handshake after Zed spawn:')
	failed.drop()
	lock state.data {
		state.data.accept_error = false
		state.data.send_error = true
	}
	mut send_failed := new_sender(&host, &exit, own_resource(&host, .server, 12))
	assert send_failed.poll(&wake) && send_failed.failure == 'send failed'
	send_failed.drop()
}

fn test_copy_cancellation_closes_real_fd_and_releases_retained_wake() {
	fd := C.open(c'/dev/null', 0, 0)
	assert fd >= 0
	trace := arc.new(TestTrace{ data: TestData{ real_fd: fd } })
	mut host := make_runtime(&trace)
	weak := host.downgrade()
	mut task := new_run_task(&host)
	task.copies << CopyTask{
		host:  host.clone()
		files: [
			own_resource(&host, .file, u64(fd)),
			own_resource(&host, .file, 500),
		]
	}
	task.copies[0].start() or { panic(err) }
	wake_weak := task.wake.downgrade()
	host.drop()
	assert (task.poll() or { panic(err) }).pending
	assert C.fcntl(fd, 1, 0) >= 0
	state := trace.get()
	rlock state.data {
		assert state.data.waits.len == 1 && state.data.copies == [Copied{ input: u64(fd), output: 500, stdin: false }]
	}
	task.drop()
	assert C.fcntl(fd, 1, 0) == -1
	rlock state.data {
		assert state.data.waits.len == 0
		assert state.data.closes.len == 3
		assert state.data.closes[0].kind == .copy_task
	}
	if _ := wake_weak.upgrade() {
		assert false
	}
	if _ := weak.upgrade() {
		assert false
	}
	assert trace.strong_count() == 1
}

fn test_foreground_waits_for_process_and_does_not_join_copy_or_sender() {
	trace := arc.new(TestTrace{
		data: TestData{
			argv:      ['--zed', '/custom', '--foreground', '-']
			canonical: {
				'/custom': '/app/zed'
			}
		}
	})
	host := make_runtime(&trace)
	mut task := run(&host) or { panic(err) }
	assert (task.poll() or { panic(err) }).pending
	state := trace.get()
	rlock state.data {
		assert state.data.waits.len == 3 && state.data.copies.len == 1
		assert state.data.commands.last().args == ['zed-cli://ipc-test']
	}
	lock state.data {
		state.data.process_pending = false
		state.data.process_code = 99
	}
	outcome := task.poll() or { panic(err) }
	assert outcome == RunOutcome{}
	rlock state.data {
		assert state.data.waits.len == 2
		assert state.data.closes.filter(it.kind == .process).len == 1
	}
	task.drop()
	rlock state.data {
		assert state.data.waits.len == 0
		assert state.data.closes.filter(it.kind == .file).len == 1
		assert state.data.closes.filter(it.kind == .copy_task).len == 1
		assert state.data.kept.filter(it.kind == .temp_file).len == 1
	}
}

fn test_background_join_order_and_tty_stdin_copy() {
	trace := arc.new(TestTrace{
		data: TestData{
			argv:      ['--zed', '/custom', '-']
			canonical: {
				'/custom': '/app/zed'
			}
		}
	})
	host := make_runtime(&trace)
	mut task := run(&host) or { panic(err) }
	state := trace.get()
	lock state.data {
		state.data.copy_error = true
	}
	assert (task.poll() or { panic(err) }).pending
	lock state.data {
		state.data.accept_error = true
	}
	result := main_poll(mut task)
	assert result.exit_code == 1 && result.explicit_exit
	rlock state.data {
		assert state.data.printed.last().text.starts_with('error: Handshake after Zed spawn:')
	}
	task.drop()
	lock state.data {
		state.data.copy_error = false
		state.data.accept_error = false
		state.data.stdin_terminal = true
		state.data.accept_pending = false
		state.data.responses = [CliResponse{ kind: .disconnected }]
	}
	mut tty := run(&host) or { panic(err) }
	assert !(tty.poll() or { panic(err) }).pending
	tty.drop()
	rlock state.data {
		assert state.data.copies.len == 1
	}
}

fn test_anonymous_descriptor_platform_checks_and_keep_failure_cleanup() {
	trace := arc.new(TestTrace{
		data: TestData{
			links:      {
				'/proc/self/fd/42': 'memfd:/test'
				'/proc/self/fd/43': '/regular'
			}
			file_types: {
				'/dev/fd/44': .fifo
				'/dev/fd/45': .socket
				'/dev/fd/46': .other
			}
		}
	})
	host := make_runtime(&trace)
	p42 := '/proc/self/fd/42'
	p43 := '/proc/self/fd/43'
	mut owned := anonymous_fd(&host, &p42)
	assert owned.len == 1 && owned[0].raw() == 42
	assert anonymous_fd(&host, &p43).len == 0
	owned = []OwnedResource{}
	state := trace.get()
	lock state.data {
		state.data.platform = .macos
	}
	for path in ['/dev/fd/44', '/dev/fd/45'] {
		mut file := anonymous_fd(&host, &path)
		assert file.len == 1
		file = []OwnedResource{}
	}
	other := '/dev/fd/46'
	assert anonymous_fd(&host, &other).len == 0
	lock state.data {
		state.data.platform = .linux
		state.data.argv = ['--zed', '/custom', '/proc/self/fd/42']
		state.data.canonical['/custom'] = '/app/zed'
		state.data.keep_file_error = true
	}
	if _ := run(&host) {
		assert false
	} else {
		assert err.msg() == 'keep failed'
	}
	rlock state.data {
		assert state.data.closes.filter(it.kind == .temp_file).len == 1
		assert state.data.closes.filter(it.kind == .server).len == 1
		assert state.data.closes.filter(it.kind == .file && it.id == 42).len == 2
	}
}

fn test_debug_state_environment_suppression_and_channel_forwarding() {
	trace := arc.new(TestTrace{
		data: TestData{
			argv:            ['--zed', '/custom', '--debug-state']
			canonical:       {
				'/custom': '/app/zed'
			}
			stdout_terminal: false
			accept_pending:  false
			responses:       [CliResponse{ kind: .disconnected }]
		}
	})
	host := make_runtime(&trace)
	mut task := run(&host) or { panic(err) }
	assert !(task.poll() or { panic(err) }).pending
	state := trace.get()
	rlock state.data {
		assert state.data.requests[0] == CliRequest{ kind: .debug_state }
	}
	task.drop()
	lock state.data {
		state.data.argv = ['--zed', '/custom']
		state.data.response_index = 0
	}
	mut normal := run(&host) or { panic(err) }
	assert !(normal.poll() or { panic(err) }).pending
	normal.drop()
	rlock state.data {
		assert !state.data.requests.last().environment.present
	}
	lock state.data {
		state.data.platform = .macos
		state.data.argv = ['--preview', 'project', '--wait']
		state.data.outputs = [CommandOutput{ success: true, stdout: '/Applications/Zed Preview.app\n' }]
	}
	mut channel := run(&host) or { panic(err) }
	assert !(channel.poll() or { panic(err) }).pending
	channel.drop()
	rlock state.data {
		assert state.data.commands.last().program == '/Applications/Zed Preview.app/Contents/MacOS/cli'
		assert state.data.commands.last().args == ['project', '--wait']
		assert state.data.commands[state.data.commands.len - 2].args == ['-e',
			'POSIX path of (path to application "Zed Preview")']
	}
}

fn (native &TestRuntime) path_starts_with(path &string, base &string) bool {
	return *path == *base || path.starts_with(*base + '/')
}

fn (native &TestRuntime) connect_address(socket u64, address &SocketAddress) ! {
	assert address.kind == .pathname
	path := address.bytes.bytestr()
	native.connect_datagram(socket, &path)!
}

fn (native &TestRuntime) compare_paths(left &string, right &string) int {
	a := left.split('/').filter(it.len > 0 && it != '.')
	b := right.split('/').filter(it.len > 0 && it != '.')
	limit := if a.len < b.len { a.len } else { b.len }
	for i in 0 .. limit {
		if a[i] < b[i] { return -1 }
		if a[i] > b[i] { return 1 }
	}
	return if a.len < b.len {
		-1
	} else if a.len > b.len {
		1
	} else {
		0
	}
}

fn test_directory_diff_order_uses_native_path_components() {
	trace := arc.new(TestTrace{
		data: TestData{
			walk_entries: {
				'/left':  [WalkEntry{ path: '/left/a.txt', regular_file: true },
					WalkEntry{ path: '/left/a/z', regular_file: true },
					WalkEntry{ path: '/left/b', regular_file: true }]
				'/right': [WalkEntry{ path: '/right/a/z', regular_file: true },
					WalkEntry{ path: '/right/b', regular_file: true },
					WalkEntry{ path: '/right/a.txt', regular_file: true }]
			}
		}
	})
	host := make_runtime(&trace)
	left := '/left'
	right := '/right'
	mut expanded := expand_directory_pair(&host, &left, &right) or { panic(err) }
	assert expanded.pairs.map(it.left) == ['/left/a/z', '/left/a.txt', '/left/b']
	assert expanded.temps.len == 0
	expanded.drop()
}
