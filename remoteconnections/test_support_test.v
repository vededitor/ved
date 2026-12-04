// vtest vflags: -ownership
module remoteconnections

import sync.arc

struct Marker implements Copy { id int }
struct EmptyOwner implements Drop {}
fn (mut owner EmptyOwner) drop() {}
fn fixture_entity(id u64) arc.Arc[Entity] { return entity(id, EmptyOwner{}) }

struct Gates implements Drop {
mut:
	database arc.Atomic[bool]
	connect arc.Atomic[bool]
	opening arc.Atomic[bool]
	prompt arc.Atomic[bool]
	command arc.Atomic[bool]
	drops arc.Atomic[int]
}
fn gates() arc.Arc[Gates] { return arc.new(Gates{ database: arc.new_atomic(true), connect: arc.new_atomic(true), opening: arc.new_atomic(true), prompt: arc.new_atomic(true), command: arc.new_atomic(true), drops: arc.new_atomic(0) }) }
@[markused]
fn (mut value Gates) drop() { value.database.drop(); value.connect.drop(); value.opening.drop(); value.prompt.drop(); value.command.drop(); value.drops.drop() }

struct MockFuture[T] implements Drop {
mut:
	gate arc.Atomic[bool]
	drops arc.Atomic[int]
	marker arc.Arc[Marker]
	values []T
	message string
	owners []NativeOwner
}
fn (mut future MockFuture[T]) poll[T]() Poll[T] {
	if !future.gate.load() { return pending[T]() }
	if future.message.len > 0 { return failed[T](future.message.clone()) }
	assert future.values.len == 1
	return ready[T](future.values.pop())
}
@[markused]
fn (mut future MockFuture[T]) drop[T]() {
	future.drops.add(1)
	for future.values.len > 0 { drop_owned(future.values.pop()) }
	for future.owners.len > 0 { drop_owned(future.owners.pop()) }
	unsafe { future.values.free(); future.owners.free(); future.message.free() }
	future.gate.drop(); future.drops.drop(); future.marker.drop()
}

struct KeepAlive implements Drop {
mut:
	entities []arc.Arc[Entity]
	connections []arc.Arc[RemoteConnectionState]
	receivers []CancellationReceiver
}
@[markused]
fn (mut value KeepAlive) drop() {
	for value.entities.len > 0 { drop_owned(value.entities.pop()) }
	for value.connections.len > 0 { drop_owned(value.connections.pop()) }
	for value.receivers.len > 0 { drop_owned(value.receivers.pop()) }
	unsafe { value.entities.free(); value.connections.free(); value.receivers.free() }
}

struct MockRemote implements Drop {
	style PathStyle
	fail_build bool
mut:
	marker arc.Arc[Marker]
}
fn (remote &MockRemote) path_style() PathStyle { return remote.style }
fn (remote &MockRemote) build_command(program ?string, args []string, env map[string]string, cwd ?Path, timeout ?u64, interactive Interactive) !Command {
	assert program == ?string('test') && args.len == 2 && args[0] == '-e'
	assert env.len == 0 && cwd == none && timeout == none && interactive == .no
	if remote.fail_build { return error('build failed') }
	return Command{ program: program or { panic('missing command') }, args: args, env: env }
}
@[markused]
fn (mut remote MockRemote) drop() { remote.marker.drop() }

struct Observation implements Drop {
mut:
	observers []ReconnectObserver
	client arc.Arc[Entity]
}
@[markused]
fn (mut observation Observation) drop() {
	for observation.observers.len > 0 { drop_owned(observation.observers.pop()) }
	unsafe { observation.observers.free() }
	observation.client.drop()
}
struct Subscription implements Drop { mut: state arc.Arc[Observation] }
@[markused]
fn (mut subscription Subscription) drop() { subscription.state.drop() }

struct MockHost implements Drop {
mut:
	gates arc.Arc[Gates]
	marker arc.Arc[Marker]
	workspace arc.Arc[Entity]
	client arc.Arc[Entity]
	prompt arc.Arc[Entity]
	buffer arc.Arc[Entity]
	connection arc.Arc[RemoteConnectionState]
	existing bool
	has_client bool = true
	has_connection bool = true
	client_state ConnectionState = .connected
	modal_missing bool
	connect_failures int
	open_failures int
	db_failure bool
	spawn_failure bool
	status_failure bool
	current_failure bool
	activate_failure bool
	remove_failure bool
	no_singleton bool
	cancel_first bool = true
	prompt_answers []int = [1]
	existing_outcomes []OpenItemStatus
	existing_paths map[string]bool
	events []string
	commands []string
	points []Point
	opened_paths []string
	senders []CancellationSender
	observations []arc.Weak[Observation]
	apps []arc.Arc[Entity]
}

fn mock_host(style PathStyle) MockHost {
	marker := arc.new(Marker{ id: 1 })
	return MockHost{ gates: gates(), marker: marker.clone(), workspace: fixture_entity(2), client: fixture_entity(3), prompt: fixture_entity(4), buffer: fixture_entity(5), connection: remote_connection(MockRemote{ style: style, marker: marker }) }
}
fn (_ &MockHost) parse_host(text string) HostName { return HostName{ value: text } }
fn (_ &MockHost) host_to_string(value &HostName) string { return value.value.clone() }
fn (_ &MockHost) ssh_options(value SshConnection) SshConnectionOptions {
	return SshConnectionOptions{ host: HostName{ value: value.host }, username: value.username, port: value.port, nickname: value.nickname, upload_binary_over_ssh: value.upload_binary_over_ssh or { false }, args: value.args, port_forwards: value.port_forwards }
}
fn (_ &MockHost) wsl_options(value WslConnection) WslConnectionOptions { return WslConnectionOptions{ distro_name: value.distro_name, user: value.user } }
fn (_ &MockHost) path_to_utf8(path &Path) ?string {
	if u8(255) in path.bytes { return none }
	return path.bytes.bytestr()
}
fn (_ &MockHost) path_to_lossy(path &Path) string {
	if u8(255) in path.bytes { return '�'.to_owned() }
	return path.bytes.bytestr()
}
fn (_ &MockHost) path_from_text(text string) Path { return Path{ bytes: text.bytes() } }
fn (_ &MockHost) parse_path_position(text &string) PathWithPosition {
	if text.ends_with(':3:2') { return PathWithPosition{ path: Path{ bytes: (*text)[..text.len-4].bytes() }, row: 3, column: 2 } }
	if text.ends_with(':0:0') { return PathWithPosition{ path: Path{ bytes: (*text)[..text.len-4].bytes() }, row: 0, column: 0 } }
	return PathWithPosition{ path: Path{ bytes: text.bytes() } }
}
fn (_ &MockHost) url_path_to_path(text &string, style PathStyle) string {
	if style == .windows && *text == '/C:/work/file:3:2' { return 'C:\\work\\file:3:2'.to_owned() }
	return text.clone()
}
fn (host &MockHost) find_existing_workspace(_ &[]Path, _ &OpenOptions, _ &RemoteConnectionOptions) ?ExistingWorkspace {
	if !host.existing { return none }
	return ExistingWorkspace{ window: Window{ id: 9 }, workspace: host.workspace.clone(), visible: true }
}
fn (host &MockHost) remote_client(_ &Entity) ?arc.Arc[Entity] { if host.has_client { return host.client.clone() }; return none }
fn (host &MockHost) connection_state(_ &Entity) ConnectionState { return host.client_state }
fn (host &MockHost) remote_connection(_ &Entity) ?arc.Arc[RemoteConnectionState] { if host.has_connection { return host.connection.clone() }; return none }
fn (_ &MockHost) try_encrypted_password(text &string) ?EncryptedPassword {
	if *text == 'valid' { return EncryptedPassword{ encrypted: [u8(1), 2] } }
	return none
}
fn (host &MockHost) singleton_buffer(_ &Item) ?arc.Arc[Entity] { if host.no_singleton { return none }; return host.buffer.clone() }
fn (_ &MockHost) point_from_external_input(_ &Entity, row u32, column u32) Point { return Point{ row: if row > 10 { u32(10) } else { row }, column: column } }
fn (host &MockHost) select_cancel_first() bool { return host.cancel_first }
fn (mut host MockHost) activate_workspace(window Window, _ &Entity) ! { host.events << 'activate:${window.id}'; if host.activate_failure { return error('window closed') } }
fn (mut host MockHost) current_workspace(window Window) !arc.Arc[Entity] { host.events << 'current:${window.id}'; if host.current_failure { return error('window closed') }; return host.workspace.clone() }
fn (mut host MockHost) open_paths(_ Window, _ &Entity, paths []Path, options OpenOptions) !Job[OpenItems] {
	assert options.visible == ?bool(true) && options.requesting_window == none
	host.events << 'open_existing'
	mut results := []OpenItemResult{}
	for index in 0 .. paths.len {
		host.opened_paths << host.path_to_lossy(&paths[index])
		status := if index < host.existing_outcomes.len { host.existing_outcomes[index] } else { OpenItemStatus.opened }
		results << OpenItemResult{ status: status, message: if status == .failed { 'file failed'.to_owned() } else { ''.to_owned() }, items: if status == .opened { [Item{ native: fixture_entity(u64(index+10)), is_editor: true }] } else { []Item{} } }
	}
	return job[OpenItems](MockFuture[OpenItems]{ gate: host.gates.get().opening.clone(), drops: host.gates.get().drops.clone(), marker: host.marker.clone(), values: [OpenItems{ values: results }] })
}
fn (mut host MockHost) show_error(_ &Entity, message &string) { host.events << 'show:${*message}' }
fn (mut host MockHost) remote_workspace_position(_ RemoteConnectionOptions, _ &[]Path) Job[WorkspacePosition] {
	host.events << 'position'
	return job[WorkspacePosition](MockFuture[WorkspacePosition]{ gate: host.gates.get().database.clone(), drops: host.gates.get().drops.clone(), marker: host.marker.clone(), message: if host.db_failure { 'database failed'.to_owned() } else { ''.to_owned() }, values: [WorkspacePosition{ display: 3, window_bounds: Bounds{ width: 500 }, centered_layout: true }] })
}
fn (mut host MockHost) build_window_options(_ &Entity, display ?u64) WindowOptions { assert display == ?u64(3); host.events << 'build_window'; return WindowOptions{} }
fn (mut host MockHost) open_window(options WindowOptions, app arc.Arc[Entity], initialization WorkspaceInitialization) !Window {
	assert (options.bounds or { panic('bounds missing') }).width == 500
	assert initialization.centered_layout && !initialization.init_worktree_trust
	host.apps << app
	host.events << 'new_window'
	return Window{ id: 8 }
}
fn (mut host MockHost) show_connection_modal(window Window, _ &Entity, _ RemoteConnectionOptions, _ []Path) !ModalResult {
	host.events << 'modal:${window.id}'
	if host.modal_missing { return ModalResult{} }
	return ModalResult{ prompts: [host.prompt.clone()] }
}
fn (mut host MockHost) modal_set_cancellation(_ &Entity, sender CancellationSender) { host.senders << sender }
fn (mut host MockHost) new_delegate(_ Window, prompt arc.Weak[Entity], password ?EncryptedPassword) arc.Arc[Entity] {
	guard := prompt.upgrade() or { panic('prompt died') }
	assert guard.get().id == 4
	host.events << if password != none { 'password' } else { 'no_password' }
	return entity(30, KeepAlive{ entities: [guard] })
}
fn (mut host MockHost) connect(_ RemoteConnectionOptions, delegate arc.Arc[Entity]) Job[Connected] {
	host.events << 'connect'
	fail := host.connect_failures > 0
	if fail { host.connect_failures-- }
	return job[Connected](MockFuture[Connected]{ gate: host.gates.get().connect.clone(), drops: host.gates.get().drops.clone(), marker: host.marker.clone(), message: if fail { 'connection failed'.to_owned() } else { ''.to_owned() }, values: [Connected{ connections: [host.connection.clone()] }], owners: [NativeOwner(KeepAlive{ entities: [delegate] })] })
}
fn (host &MockHost) active_connection_modal(_ &Entity) ?arc.Arc[Entity] { return host.prompt.clone() }
fn (mut host MockHost) finish_modal(_ &Entity) {
	host.events << 'finish_modal'
	for host.senders.len > 0 { drop_owned(host.senders.pop()) }
}
fn (mut host MockHost) critical_prompt(_ Window, title string, _ string, buttons []string) !Job[int] {
	assert buttons == ['Retry', 'Cancel']
	host.events << title
	answer := if host.prompt_answers.len > 0 { host.prompt_answers.pop_left() } else { -1 }
	return job[int](MockFuture[int]{ gate: host.gates.get().prompt.clone(), drops: host.gates.get().drops.clone(), marker: host.marker.clone(), message: if answer < 0 { 'prompt closed'.to_owned() } else { ''.to_owned() }, values: [answer] })
}
fn (mut host MockHost) remove_window(_ Window) ! { host.events << 'remove'; if host.remove_failure { return error('closed') } }
fn (mut host MockHost) open_remote_project_with_new_connection(_ Window, connection arc.Arc[RemoteConnectionState], cancel CancellationReceiver, delegate arc.Arc[Entity], app arc.Arc[Entity], paths []Path) Job[OpenedProject] {
	host.events << 'open_new'
	fail := host.open_failures > 0
	if fail { host.open_failures-- }
	mut items := []ItemSlot{}
	for index in 0 .. paths.len {
		host.opened_paths << host.path_to_lossy(&paths[index])
		items << ItemSlot{ items: [Item{ native: fixture_entity(u64(index+10)), is_editor: true }] }
	}
	return job[OpenedProject](MockFuture[OpenedProject]{ gate: host.gates.get().opening.clone(), drops: host.gates.get().drops.clone(), marker: host.marker.clone(), message: if fail { 'opening failed'.to_owned() } else { ''.to_owned() }, values: [OpenedProject{ items: items }], owners: [NativeOwner(KeepAlive{ entities: [delegate, app], connections: [connection], receivers: [cancel] })] })
}
fn (mut host MockHost) track_worktree_trust(_ &Entity) { host.events << 'trust' }
fn (mut host MockHost) go_to_singleton_buffer_point(_ Window, _ &Item, point Point) ! { host.points << point }
fn (mut host MockHost) spawn_command(command Command) !Job[ExitStatus] {
	assert command.program == 'test' && command.args[0] == '-e' && command.env.len == 0
	host.commands << command.args[1].clone()
	if host.spawn_failure { return error('spawn failed') }
	success := host.existing_paths[command.args[1]] or { false }
	return job[ExitStatus](MockFuture[ExitStatus]{ gate: host.gates.get().command.clone(), drops: host.gates.get().drops.clone(), marker: host.marker.clone(), message: if host.status_failure { 'status failed'.to_owned() } else { ''.to_owned() }, values: [ExitStatus{ success: success }] })
}
fn (mut host MockHost) observe_remote_client(client arc.Arc[Entity], observer ReconnectObserver) NativeOwner {
	host.events << 'observe'
	state := arc.new(Observation{ observers: [observer], client: client })
	host.observations << state.downgrade()
	return Subscription{ state: state }
}
fn (mut host MockHost) log_info(message string) { host.events << 'info:${message}' }
fn (mut host MockHost) log_error(message string) { host.events << 'error:${message}' }

@[markused]
fn (mut host MockHost) drop() {
	for host.senders.len > 0 { drop_owned(host.senders.pop()) }
	for host.observations.len > 0 { drop_owned(host.observations.pop()) }
	for host.apps.len > 0 { drop_owned(host.apps.pop()) }
	unsafe {
		host.prompt_answers.free(); host.existing_outcomes.free(); host.existing_paths.free()
		host.events.free(); host.commands.free(); host.points.free(); host.opened_paths.free()
		host.senders.free(); host.observations.free(); host.apps.free()
	}
	host.gates.drop(); host.marker.drop(); host.workspace.drop(); host.client.drop(); host.prompt.drop(); host.buffer.drop(); host.connection.drop()
}

fn path(text string) Path { return Path{ bytes: text.bytes() } }
fn options() RemoteConnectionOptions { return SshConnectionOptions{ host: HostName{ value: 'host'.to_owned() } } }
fn task(options OpenOptions, paths []Path) OpenTask { return open_remote_project(RemoteConnectionOptions(SshConnectionOptions{ host: HostName{ value: 'host'.to_owned() } }), paths, fixture_entity(1), options) }
fn count_event(host &MockHost, event string) int { mut count := 0; for value in host.events { if value == event { count++ } }; return count }

fn test_settings_match_all_identity_fields_and_first_match_wins() {
	settings := RemoteSettings{ ssh: [
		SshConnection{ host: 'host', username: 'other', port: 22, nickname: 'wrong' },
		SshConnection{ host: 'host', username: 'user', port: 22, nickname: 'first', args: ['-A'], port_forwards: [PortForward{ local_port: 12, remote_port: 34 }] },
		SshConnection{ host: 'host', username: 'user', port: 22, nickname: 'last', upload_binary_over_ssh: true },
	], wsl: [WslConnection{ distro_name: 'Ubuntu' }], read_ssh_config: true }
	host := mock_host(.unix)
	mut options := SshConnectionOptions{ host: HostName{ value: 'host' }, username: 'user', port: 22, password: 'keep', upload_binary_over_ssh: true }
	settings.fill_connection_options_from_settings(mut options, &host)
	assert options.nickname == ?string('first') && !options.upload_binary_over_ssh
	assert options.password == ?string('keep')
	assert (options.args or { panic('args absent') }) == ['-A']
	assert (options.port_forwards or { panic('forwards absent') })[0].remote_port == 34
	independent := settings.ssh_connections()
	assert independent.len == 3 && settings.wsl_connections()[0].distro_name == 'Ubuntu'
	created := settings.connection_options_for('host'.to_owned(), 22, 'user'.to_owned(), &host)
	assert created.nickname == ?string('first')
	missing := settings.connection_options_for('host'.to_owned(), none, none, &host)
	assert missing.nickname == none && missing.args == none
}

fn test_settings_defaults_and_all_connection_conversions() {
	settings := remote_settings_from_content(&SettingsContent{ read_ssh_config: false })
	assert settings.ssh.len == 0 && settings.wsl.len == 0 && !settings.read_ssh_config
	host := mock_host(.unix)
	ssh := connection_into_options(connection_from_ssh(SshConnection{ host: 'ssh'.to_owned() }), &host)
	assert ssh is SshConnectionOptions
	wsl := connection_into_options(connection_from_wsl(WslConnection{ distro_name: 'Linux'.to_owned(), user: 'u'.to_owned() }), &host)
	assert wsl is WslConnectionOptions
	docker := connection_into_options(Connection(DevContainerConnection{ name: 'dev'.to_owned(), remote_user: 'u'.to_owned(), container_id: 'id'.to_owned(), use_podman: true, remote_env: {'A': 'B'} }), &host)
	if docker is DockerConnectionOptions {
		assert docker.name == ?string('dev') && docker.remote_user == ?string('u')
		assert docker.container_id == 'id' && docker.use_podman && docker.remote_env['A'] == 'B'
		assert !docker.upload_binary_over_docker_exec
	} else { assert false }
}

fn test_url_conversion_waits_for_remote_style_and_preserves_non_utf8() {
	host := mock_host(.windows)
	mut paths := [path('/C:/work/file:3:2'.to_owned()), Path{ bytes: [u8(255)] }]
	url_paths_to_paths(mut paths, .windows, &host)
	assert host.path_to_lossy(unsafe { &paths[0] }) == 'C:\\work\\file:3:2'
	assert paths[1].bytes == [u8(255)]
}

fn test_position_suffix_is_stripped_only_when_literal_path_is_absent() {
	mut host := mock_host(.unix)
	host.existing_paths['/literal:3:2'] = true
	connection := host.connection.clone()
	mut resolver := determine_paths_with_positions(&connection, [path('/missing:3:2'.to_owned()), path('/literal:3:2'.to_owned()), path('/plain'.to_owned()), Path{ bytes: [u8(255)] }], mut host)
	result := resolver.poll(mut host) or { panic('expected paths') }
	assert result.paths.len == 4 && result.positions.len == 4
	assert host.path_to_lossy(&result.paths[0]) == '/missing' && result.positions[0].row == ?u32(3) && result.positions[0].column == ?u32(2)
	assert host.path_to_lossy(&result.paths[1]) == '/literal:3:2' && result.positions[1].row == none
	assert result.positions[2].row == none && result.paths[3].bytes == [u8(255)]
	assert host.commands == ['/missing:3:2', '/literal:3:2']
	assert resolver.poll(mut host) == none
}

fn test_path_resolution_suspends_on_status_without_repeating_command() {
	mut host := mock_host(.unix)
	host.gates.get().command.store(false)
	connection := host.connection.clone()
	mut resolver := determine_paths_with_positions(&connection, [path('/missing:3:2'.to_owned())], mut host)
	assert resolver.poll(mut host) == none
	assert resolver.poll(mut host) == none && host.commands.len == 1
	host.gates.get().command.store(true)
	result := resolver.poll(mut host) or { panic('status was ready') }
	assert result.positions[0].row == ?u32(3)
}

fn test_path_exists_maps_build_spawn_and_status_errors_to_false() {
	mut host := mock_host(.unix)
	bad_connection := remote_connection(MockRemote{ fail_build: true, marker: host.marker.clone() })
	value := path('/file'.to_owned())
	mut build_failed := path_exists(&bad_connection, &value, mut host)
	assert build_failed.poll() == ?bool(false) && host.commands.len == 0
	connection := host.connection.clone()
	host.spawn_failure = true
	mut spawn_failed := path_exists(&connection, &value, mut host)
	assert spawn_failed.poll() == ?bool(false)
	host.spawn_failure = false; host.status_failure = true
	mut status_failed := path_exists(&connection, &value, mut host)
	assert status_failed.poll() == ?bool(false)
}

fn test_navigation_zip_downcast_singleton_and_saturating_positions() {
	mut host := mock_host(.unix)
	positions := [PathWithPosition{ path: path('/a'), row: 0, column: 0 }, PathWithPosition{ path: path('/b'), row: 3 }, PathWithPosition{ path: path('/c'), row: 5 }]
	items := [ItemSlot{ items: [Item{ native: fixture_entity(10), is_editor: true }] }, ItemSlot{}, ItemSlot{ items: [Item{ native: fixture_entity(11), is_editor: false }] }, ItemSlot{ items: [Item{ native: fixture_entity(12), is_editor: true }] }]
	navigate_to_positions(Window{}, items, &positions, mut host)
	assert host.points == [Point{}]
	host.no_singleton = true
	navigate_to_positions(Window{}, [ItemSlot{ items: [Item{ native: fixture_entity(10), is_editor: true }] }], &positions, mut host)
	assert host.points.len == 1
}

fn test_existing_workspace_reuses_window_reports_per_item_errors_and_navigates() {
	mut host := mock_host(.unix)
	host.existing = true
	host.existing_outcomes = [.opened, .failed, .missing]
	mut future := task(OpenOptions{}, [path('/a:3:2'), path('/b:3:2'), path('/c:3:2')])
	mut result := future.poll(mut host)
	assert result.state == .ready && result.take().id == 9
	assert count_event(&host, 'open_existing') == 1 && count_event(&host, 'connect') == 0 && count_event(&host, 'position') == 0
	assert count_event(&host, 'show:file failed') == 1
	assert host.points == [Point{ row: 2, column: 1 }]
	assert host.opened_paths == ['/a', '/b', '/c']
}

fn test_reconnect_observation_is_one_shot_and_subscription_is_released() {
	mut host := mock_host(.unix)
	host.existing = true; host.client_state = .reconnecting
	mut future := task(OpenOptions{}, []Path{})
	assert future.poll(mut host).state == .pending
	assert host.observations.len == 1
	observation := host.observations[0].upgrade() or { panic('missing observer') }
	observation.get().observers[0].changed(.reconnecting)
	assert future.poll(mut host).state == .pending
	observation.get().observers[0].changed(.connected)
	observation.get().observers[0].changed(.disconnected)
	drop_owned(observation)
	assert future.poll(mut host).state == .ready
	assert host.observations[0].upgrade() == none
	assert count_event(&host, 'activate:9') == 2
}

fn test_dead_existing_connection_falls_through_to_requested_window() {
	mut host := mock_host(.unix)
	host.existing = true; host.has_connection = false
	mut future := task(OpenOptions{ requesting_window: Window{ id: 7 } }, []Path{})
	mut result := future.poll(mut host)
	assert result.state == .ready && result.take().id == 7
	assert count_event(&host, 'connect') == 1 && count_event(&host, 'position') == 0 && count_event(&host, 'new_window') == 0
	assert host.events.any(it.starts_with('info:existing remote workspace'))
}

fn test_new_window_preserves_saved_position_and_untrusted_initial_project() {
	mut host := mock_host(.unix)
	mut future := task(OpenOptions{}, [path('/new:3:2')])
	mut result := future.poll(mut host)
	assert result.state == .ready && result.take().id == 8
	assert count_event(&host, 'new_window') == 1 && count_event(&host, 'open_new') == 1
	assert count_event(&host, 'finish_modal') == 1 && count_event(&host, 'trust') == 0 && count_event(&host, 'remove') == 0
	assert host.opened_paths == ['/new'] && host.points == [Point{ row: 2, column: 1 }]
}

fn test_database_await_and_error_context_precede_window_creation() {
	mut host := mock_host(.unix)
	host.gates.get().database.store(false)
	host.db_failure = true
	mut future := task(OpenOptions{}, []Path{})
	assert future.poll(mut host).state == .pending
	assert count_event(&host, 'new_window') == 0
	host.gates.get().database.store(true)
	result := future.poll(mut host)
	assert result.state == .failed && result.message == 'fetching remote workspace position from db: database failed'
	assert future.is_done()
}

fn test_missing_modal_and_cancelled_connection_return_window_without_removing_it() {
	mut host := mock_host(.unix)
	host.modal_missing = true
	mut missing := task(OpenOptions{}, []Path{})
	assert missing.poll(mut host).state == .ready && count_event(&host, 'connect') == 0
	host.modal_missing = false; host.gates.get().connect.store(false)
	mut cancelled := task(OpenOptions{}, []Path{})
	assert cancelled.poll(mut host).state == .pending
	host.senders[0].send()
	assert cancelled.poll(mut host).state == .ready
	assert count_event(&host, 'remove') == 0 && count_event(&host, 'finish_modal') == 1
}

fn test_connect_error_cancel_removes_only_new_window_and_does_not_track_trust() {
	for requested in [?Window(none), ?Window(Window{ id: 7 })] {
		mut host := mock_host(.unix)
		host.connect_failures = 1
		mut future := task(OpenOptions{ requesting_window: requested }, []Path{})
		assert future.poll(mut host).state == .ready
		assert count_event(&host, 'Failed to connect over SSH') == 1 && count_event(&host, 'finish_modal') == 1
		assert count_event(&host, 'remove') == if requested == none { 1 } else { 0 }
		assert count_event(&host, 'trust') == 0
	}
}

fn test_connect_retry_recreates_attempt_and_prompt_itself_can_suspend() {
	mut host := mock_host(.unix)
	host.connect_failures = 1; host.prompt_answers = [0]; host.gates.get().prompt.store(false)
	mut future := task(OpenOptions{}, []Path{})
	assert future.poll(mut host).state == .pending
	assert count_event(&host, 'connect') == 1
	host.gates.get().prompt.store(true)
	assert future.poll(mut host).state == .ready
	assert count_event(&host, 'connect') == 2 && count_event(&host, 'modal:8') == 2 && count_event(&host, 'open_new') == 1
}

fn test_open_failure_cancel_tracks_trust_even_when_window_removal_fails() {
	mut host := mock_host(.unix)
	host.open_failures = 1; host.remove_failure = true
	mut future := task(OpenOptions{}, []Path{})
	assert future.poll(mut host).state == .ready
	assert count_event(&host, 'finish_modal') == 1 && count_event(&host, 'remove') == 1 && count_event(&host, 'trust') == 1
}

fn test_open_retry_retains_original_paths_and_uses_same_window() {
	mut host := mock_host(.unix)
	host.open_failures = 1; host.prompt_answers = [0]
	mut future := task(OpenOptions{}, [path('/a:3:2')])
	assert future.poll(mut host).state == .ready
	assert count_event(&host, 'new_window') == 1 && count_event(&host, 'connect') == 2 && count_event(&host, 'open_new') == 2
	assert host.commands == ['/a:3:2', '/a:3:2'] && host.opened_paths == ['/a', '/a']
	assert host.points == [Point{ row: 2, column: 1 }] && count_event(&host, 'trust') == 0
}

fn test_select_preserves_both_simultaneously_ready_branch_orders() {
	for cancel_first in [true, false] {
		mut host := mock_host(.unix)
		host.cancel_first = cancel_first; host.gates.get().connect.store(false)
		mut future := task(OpenOptions{}, []Path{})
		assert future.poll(mut host).state == .pending
		host.senders[0].send(); host.gates.get().connect.store(true)
		assert future.poll(mut host).state == .ready
		assert count_event(&host, 'open_new') == if cancel_first { 0 } else { 1 }
	}
}

fn test_dropping_pending_open_releases_native_future_captures() {
	mut host := mock_host(.unix)
	host.gates.get().connect.store(false)
	weak := host.marker.downgrade()
	drops := host.gates.get().drops.clone()
	mut future := task(OpenOptions{}, []Path{})
	assert future.poll(mut host).state == .pending
	assert drops.load() == 1
	drop_owned(host)
	guard := weak.upgrade() or { panic('pending task lost capture') }
	drop_owned(guard)
	drop_owned(future)
	assert weak.upgrade() == none
	assert drops.load() == 2
}

fn test_reconnect_cancellation_drops_callback_without_firing_it() {
	mut host := mock_host(.unix)
	client := host.client.clone()
	waiter := wait_while_reconnecting(&client, mut host)
	assert !waiter.poll()
	weak := host.observations[0].clone()
	drop_owned(waiter)
	assert weak.upgrade() == none
}

fn test_password_conversion_is_optional_and_error_titles_follow_transport() {
	mut host := mock_host(.unix)
	mut ssh := open_remote_project(RemoteConnectionOptions(SshConnectionOptions{ password: 'valid'.to_owned() }), []Path{}, fixture_entity(1), OpenOptions{})
	assert ssh.poll(mut host).state == .ready && count_event(&host, 'password') == 1
	assert error_title(&RemoteConnectionOptions(WslConnectionOptions{})) == 'Failed to connect to WSL'
	assert error_title(&RemoteConnectionOptions(DockerConnectionOptions{})) == 'Failed to connect to Dev Container'
	assert password(&RemoteConnectionOptions(SshConnectionOptions{ password: 'bad'.to_owned() }), &host) == none
}
