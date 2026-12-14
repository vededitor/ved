module zedcli

import sync.arc

pub const url_prefixes = ['zed://', 'http://', 'https://', 'file://', 'ssh://']
pub const extra_lib_env_name = 'ZED_FLATPAK_LIB_PATH'
pub const no_escape_env_name = 'ZED_FLATPAK_NO_ESCAPE'

pub enum Platform {
	linux
	freebsd
	windows
	macos
	other
}

pub enum OpenBehavior {
	default_behavior
	always_new
	add
	existing_window
	classic
	reuse
}

pub enum CliBehaviorSetting {
	existing_window
	new_window
}

pub enum Shell {
	bash
	fish
	zsh
	powershell
	elvish
}

pub struct OptionalString implements IClone {
pub:
	present bool
	value   string
}

pub fn some_string(value string) OptionalString {
	return OptionalString{ present: true, value: value }
}

pub struct Environment implements IClone {
pub:
	present bool
	values  map[string]string
}

pub struct Args implements IClone {
pub mut:
	wait                bool
	add                 bool
	new_window          bool
	reuse               bool
	existing            bool
	classic             bool
	user_data_dir       OptionalString
	paths_with_position []string
	version             bool
	foreground          bool
	zed                 OptionalString
	dev_server_token    OptionalString
	wsl                 OptionalString
	system_specs        bool
	debug_state         bool
	dev_container       bool
	diff                []string
	completions         ?Shell
	uninstall           bool
	askpass             OptionalString
	help                bool
}

pub struct FilePair implements IClone {
pub:
	left  string
	right string
}

pub struct PositionedPath implements IClone {
pub mut:
	path   string
	line   ?u32
	column ?u32
}

pub struct WalkEntry implements IClone {
pub:
	path         string
	regular_file bool
}

pub enum FileType {
	other
	fifo
	socket
}

pub struct TempSpec implements IClone {
pub:
	id   u64
	path string
}

pub struct CommandOutput implements IClone {
pub:
	success           bool
	code              ?int
	stdout            string
	stdout_valid_utf8 bool = true
	stderr            string
}

pub struct ReleaseChannel implements IClone {
pub:
	name         string
	display_name string
}

pub struct InfoPlist implements IClone {
pub:
	bundle_short_version_string string
}

pub enum StdioKind {
	inherit
	null_device
	file
}

pub struct Stdio implements Copy {
pub:
	kind StdioKind
	file u64
}

pub struct Command implements IClone {
pub:
	program string
	args    []string
	env     map[string]string
	stdin   Stdio
	stdout  Stdio
	stderr  Stdio
}

pub enum SocketAddressKind {
	pathname
	abstract_name
	unnamed
}

pub struct SocketAddress implements IClone {
pub:
	kind  SocketAddressKind
	bytes []u8
}

pub enum ForkKind {
	parent
	child
}

pub struct MutexResult implements Copy {
pub:
	handle         u64
	already_exists bool
}

pub struct ProcessPoll implements Copy {
pub:
	pending bool
	code    ?int
}

pub struct CopyPoll implements Copy {
pub:
	pending bool
	bytes   u64
}

pub struct HandshakePoll implements Copy {
pub:
	pending  bool
	sender   u64
	receiver u64
}

pub enum CliResponseKind {
	ping
	stdout
	stderr
	exit_status
	prompt_open_behavior
	disconnected
	pending
}

pub struct CliResponse implements IClone {
pub:
	kind    CliResponseKind
	message string
	status  int
}

pub enum CliRequestKind {
	open
	debug_state
	set_open_behavior
}

pub struct CliRequest implements IClone {
pub:
	kind          CliRequestKind
	paths         []string
	urls          []string
	diff_paths    []FilePair
	diff_all      bool
	wsl           OptionalString
	wait          bool
	open_behavior OpenBehavior
	environment   Environment
	user_data_dir OptionalString
	dev_container bool
	cwd           OptionalString
	behavior      CliBehaviorSetting
}

pub enum ResourceKind {
	file
	temp_file
	temp_dir
	server
	sender
	receiver
	copy_task
	process
	unix_datagram
	mutex
	named_pipe
	cf_url
	cf_array
}

struct WakeState {
mut:
	generation u64
	closed     bool
}

pub struct WakeSignal {
mut:
	state shared WakeState
}

pub fn (signal &WakeSignal) notify() {
	lock signal.state {
		if !signal.state.closed { signal.state.generation++ }
	}
}

pub fn (signal &WakeSignal) generation() u64 {
	rlock signal.state {
		return signal.state.generation
	}
}

pub fn (signal &WakeSignal) close() {
	lock signal.state {
		signal.state.closed = true
	}
}

// Required services from std/fs, util/paths, IPC, completions and platform
// modules. Methods that acquire ids transfer one resource; poll operations
// preserve it while pending and register a retained WakeSignal when requested.
// argv excludes argv[0]. Native path methods use std::path component rules;
// read_plist reads CFBundleShortVersionString. command_output owns decoded
// lossy UTF-8 stdout and also reports whether strict decoding was valid.
// spawn inherits or duplicates borrowed stdio handles before it returns.
// close_checked consumes the handle even on error; register_wait retains its
// WakeSignal until cancel_wait, completion, or disconnection. adopt_file takes
// the existing descriptor without duplication. A successful exec never returns.
pub interface RuntimeApi {
	platform() Platform
	argv() []string
	environment() map[string]string
	set_env(name &string, value &string)
	current_exe() !string
	current_dir() ?string
	is_terminal(stdin bool) bool
	prevent_root_execution() !
	windows_sandbox_launcher() !
	canonicalize(path &string) !string
	join_path(base &string, name &string) string
	parent_path(path &string) ?string
	file_name_utf8(path &string) ?string
	extension(path &string) ?string
	strip_prefix(path &string, root &string) !string
	exists(path &string) bool
	is_dir(path &string) bool
	metadata_type(path &string) !FileType
	read_link(path &string) !string
	path_starts_with(path &string, base &string) bool
	compare_paths(left &string, right &string) int
	walk(root &string) ![]WalkEntry
	parse_path(path &string) !string
	positioned_path(path &string) PositionedPath
	temp_dir() !TempSpec
	temp_file() !TempSpec
	keep_temp_dir(id u64) !
	keep_temp_file(id u64) !u64
	create_dir_all(path &string) !
	write_file(path &string, content &string) !
	set_permissions(path &string, mode u32) !
	create_file(path &string) !u64
	clone_file(id u64) !u64
	adopt_file(fd int) !u64
	close(kind ResourceKind, id u64)
	close_checked(kind ResourceKind, id u64) !
	cancel_wait(kind ResourceKind, id u64)
	register_wait(kind ResourceKind, id u64, wake &arc.Arc[WakeSignal])
	command_output(command &Command) !CommandOutput
	command_status(command &Command) !ProcessPoll
	spawn(command &Command) !u64
	process_poll(id u64) !ProcessPoll
	exec(command &Command) !
	fork() !ForkKind
	setsid() !
	close_standard_fds() !
	sleep_ms(milliseconds int)
	data_dir() string
	set_custom_data_dir(path &string)
	channel() string
	release_version() string
	commit_sha() OptionalString
	app_identifier() string
	force_cli_mode_env_name() string
	parse_channel(name &string) ?ReleaseChannel
	uninstall_enabled() bool
	uninstall_script() string
	completions(command &CommandSpec, shell Shell)
	askpass(socket &string, args &[]string, from_environment bool)
	print_line(message &string, stderr bool)
	style_blue(text &string) string
	prompt_selection(prompt &string, items &[]string, default_index int) !int
	configure_worker_pool(threads int, stack_size int, name_prefix &string) !
	new_server() !TempSpec
	poll_accept(server u64) !HandshakePoll
	send_request(sender u64, request &CliRequest) !
	poll_response(receiver u64) !CliResponse
	start_copy(input u64, output u64, stdin bool) !u64
	poll_copy(task u64) !CopyPoll
	unix_datagram() !u64
	connect_datagram(socket u64, path &string) !
	connect_address(socket u64, address &SocketAddress) !
	send_datagram(socket u64, message &string) !
	create_mutex(name &string) !MutexResult
	open_named_pipe(name &string) !u64
	write_pipe(pipe u64, message &string) !
	read_plist(path &string) !InfoPlist
	create_cf_url(value &string, is_directory bool) !u64
	create_cf_array(url u64) !u64
	open_bundle(app_url u64, urls u64, dont_switch bool) int
}

pub struct Runtime {
pub:
	api RuntimeApi
}

pub struct OwnedResource implements Owned, Drop {
pub:
	kind ResourceKind
mut:
	host   arc.Arc[Runtime]
	id     u64
	active bool
}

pub fn own_resource(host &arc.Arc[Runtime], kind ResourceKind, id u64) OwnedResource {
	return OwnedResource{ host: host.clone(), kind: kind, id: id, active: true }
}

pub fn (owner &OwnedResource) raw() u64 {
	assert owner.active
	return owner.id
}

pub fn (owner &'a OwnedResource) borrowed['a]() &'a OwnedResource { return owner }

fn (mut owner OwnedResource) disarm() {
	if !owner.active { return }
	owner.active = false
	owner.host.drop()
}

pub fn (mut owner OwnedResource) close_checked() ! {
	if !owner.active { return }
	owner.host.get().api.cancel_wait(owner.kind, owner.id)
	owner.host.get().api.close_checked(owner.kind, owner.id) or {
		owner.disarm()
		return err
	}
	owner.disarm()
}

@[markused]
pub fn (mut owner OwnedResource) drop() {
	if !owner.active { return }
	owner.active = false
	owner.host.get().api.cancel_wait(owner.kind, owner.id)
	owner.host.get().api.close(owner.kind, owner.id)
	owner.host.drop()
}

pub struct TempResource implements Drop {
pub mut:
	path string
mut:
	owners []OwnedResource
}

fn new_temp(host &arc.Arc[Runtime], kind ResourceKind, spec TempSpec) TempResource {
	return TempResource{ path: spec.path, owners: [own_resource(host, kind, spec.id)] }
}

pub fn (resource &'a TempResource) owner['a]() &'a OwnedResource { return &resource.owners[0] }

pub fn (mut resource TempResource) keep_dir() ! {
	resource.owners[0].host.get().api.keep_temp_dir(resource.owners[0].raw())!
	resource.owners[0].disarm()
	resource.owners = []OwnedResource{}
}

pub fn (mut resource TempResource) keep_file() !OwnedResource {
	id := resource.owners[0].host.get().api.keep_temp_file(resource.owners[0].raw())!
	owner := own_resource(&resource.owners[0].host, .file, id)
	resource.owners[0].disarm()
	resource.owners = []OwnedResource{}
	return owner
}

@[markused]
pub fn (mut resource TempResource) drop() {
	resource.owners = []OwnedResource{}
	resource.path = ''.to_owned()
}

pub struct DiffExpansion implements Drop {
pub mut:
	pairs []FilePair
	temps []TempResource
}

@[markused]
pub fn (mut expansion DiffExpansion) drop() {
	expansion.pairs = []FilePair{}
	expansion.temps = []TempResource{}
}

pub enum AppKind {
	linux
	windows
	mac_bundle
	mac_local
}

pub struct InstalledApplication implements Owned, Drop {
pub:
	kind AppKind
mut:
	host          arc.Arc[Runtime]
	location      string
	short_version string
}

pub interface InstalledApp {
	zed_version_string() string
	launch(url string, user_data_dir &OptionalString) !
	run_foreground(url string, user_data_dir &OptionalString) !OwnedResource
	path() string
}

@[markused]
pub fn (mut app InstalledApplication) drop() {
	app.host.drop()
	app.location = ''.to_owned()
	app.short_version = ''.to_owned()
}

pub fn (app &'a InstalledApplication) bundle_path['a]() &'a string { return &app.location }
