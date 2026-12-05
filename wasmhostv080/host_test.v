// vtest vflags: -ownership
module wasmhostv080

import sync.arc

// The fixture is the native boundary: each lease owns its input leases, while
// the real translated continuations own and poll the resulting Job values.
struct HostCounts implements IClone {
mut:
	created   arc.Atomic[int]
	released  arc.Atomic[int]
	cancelled arc.Atomic[int]
	polls     arc.Atomic[int]
}

fn host_counts() HostCounts {
	return HostCounts{ created: arc.new_atomic(0), released: arc.new_atomic(0), cancelled: arc.new_atomic(0), polls: arc.new_atomic(0) }
}

struct HostScript implements IClone {
	pending     int
	failed      bool
	text        string
	buffer      []u8
	status      u16 = 200
	chunk_len   int = 3
	absent      bool
	output_kind NativeKind = .response
}

struct HostNative {
mut:
	counts    HostCounts
	owners    []Handle
	script    HostScript
	remaining int
	future    bool
	complete  bool
}

fn host_native(kind NativeKind, counts &HostCounts, owners []Handle, script HostScript) Handle {
	counts.created.add(1)
	ptr := unsafe { vcalloc(int(sizeof(HostNative))) }
	unsafe {
		*(&HostNative(ptr)) = HostNative{ counts: counts.clone(), owners: owners, remaining: script.pending, script: script, future: kind == .future }
	}
	return handle(u64(ptr), kind, host_native_release)
}

fn host_native_release(id u64) {
	mut data := unsafe { &HostNative(voidptr(id)) }
	data.counts.released.add(1)
	if data.future && !data.complete { data.counts.cancelled.add(1) }
	data.owners = []Handle{}
	data.script = HostScript{}
	data.counts.created.drop()
	data.counts.released.drop()
	data.counts.cancelled.drop()
	data.counts.polls.drop()
	unsafe { free(data) }
}

fn host_poll[T](native &Handle, produce fn (&HostNative) T) NativePoll[T] {
	mut data := unsafe { &HostNative(voidptr(native.id())) }
	assert data.future && !data.complete
	data.counts.polls.add(1)
	if data.remaining > 0 {
		data.remaining--
		return native_pending[T]()
	}
	data.complete = true
	if data.script.failed {
		return native_failed[T](Failure{ display: 'native display failure', debug: 'native debug failure' })
	}
	return native_ready[T](produce(data))
}

fn host_unit(_ &HostNative) Unit { return Unit{} }

fn poll_host_unit(native &Handle) NativePoll[Unit] { return host_poll[Unit](native, host_unit) }

fn host_text(data &HostNative) string { return data.script.text.clone() }

fn poll_host_text(native &Handle) NativePoll[string] { return host_poll[string](native, host_text) }

fn host_environment(_ &HostNative) map[string]string {
	return {
		'PATH':  '/native/bin'
		'EMPTY': ''
	}
}

fn poll_host_environment(native &Handle) NativePoll[map[string]string] {
	return host_poll[map[string]string](native, host_environment)
}

fn host_optional_text(data &HostNative) OptionalText {
	return if data.script.absent {
		OptionalText{}
	} else {
		OptionalText{ values: [data.script.text.clone()] }
	}
}

fn poll_host_optional_text(native &Handle) NativePoll[OptionalText] {
	return host_poll[OptionalText](native, host_optional_text)
}

fn host_path(data &HostNative) NativePath { return native_path(data.script.text.clone()) }

fn poll_host_path(native &Handle) NativePoll[NativePath] {
	return host_poll[NativePath](native, host_path)
}

fn host_version(data &HostNative) VersionText {
	return VersionText{ text: data.script.text.clone() }
}

fn poll_host_version(native &Handle) NativePoll[VersionText] {
	return host_poll[VersionText](native, host_version)
}

fn host_optional_version(data &HostNative) OptionalVersion {
	return if data.script.absent {
		OptionalVersion{}
	} else {
		OptionalVersion{ values: [VersionText{ text: data.script.text.clone() }] }
	}
}

fn poll_host_optional_version(native &Handle) NativePoll[OptionalVersion] {
	return host_poll[OptionalVersion](native, host_optional_version)
}

fn host_release(data &HostNative) NativeGithubRelease {
	return NativeGithubRelease{ tag_name: data.script.text.clone(), assets: [NativeGithubReleaseAsset{ name: 'server.zip', browser_download_url: 'https://example.invalid/server.zip', digest: 'sha256:abc' }] }
}

fn poll_host_release(native &Handle) NativePoll[NativeGithubRelease] {
	return host_poll[NativeGithubRelease](native, host_release)
}

fn host_process(_ &HostNative) NativeProcessOutput {
	return NativeProcessOutput{ status: 7, stdout: [u8(0), 255, 65], stderr: [u8(69), 0] }
}

fn poll_host_process(native &Handle) NativePoll[NativeProcessOutput] {
	return host_poll[NativeProcessOutput](native, host_process)
}

fn host_tcp(_ &HostNative) NativeTcpArguments {
	return NativeTcpArguments{ host: NativeIpAddress{ family: .ipv4, ipv4: [u8(127), 0, 0, 1]! }, port: 65535, timeout: u64(9223372036854775810) }
}

fn poll_host_tcp(native &Handle) NativePoll[NativeTcpArguments] {
	return host_poll[NativeTcpArguments](native, host_tcp)
}

fn host_handle(data &HostNative) Handle {
	mut parents := []Handle{}
	for i in 0 .. data.owners.len { parents << data.owners[i].clone() }
	return host_native(data.script.output_kind, &data.counts, parents, HostScript{ status: data.script.status })
}

fn poll_host_handle(native &Handle) NativePoll[Handle] {
	return host_poll[Handle](native, host_handle)
}

fn host_bytes(data &HostNative) []u8 { return data.script.buffer.clone() }

fn poll_host_bytes(native &Handle) NativePoll[[]u8] { return host_poll[[]u8](native, host_bytes) }

fn host_chunk(data &HostNative) ChunkRead {
	return ChunkRead{ bytes_read: data.script.chunk_len, buffer: data.script.buffer.clone() }
}

fn poll_host_chunk(native &Handle) NativePoll[ChunkRead] {
	return host_poll[ChunkRead](native, host_chunk)
}

struct HostResource implements Owned {
	id    u32
	value Handle
}

struct HostFixture {
mut:
	counts            HostCounts
	table             []HostResource
	log               []string
	pending           map[string]int
	failures          map[string]bool
	requests          []NativeHttpRequest
	chunk_sizes       []int
	locations         []SettingsLocation
	keys              []string
	payloads          []SettingsPayload
	commands          []Command
	packages          []EnvVar
	tcp_templates     []NativeTcpArgumentsTemplate
	statuses          []BinaryStatus
	header_prefix     string = 'dynamic-'
	http_status       u16    = 200
	chunk_len         int    = 3
	absent            bool
	os                string = 'linux'
	arch              string = 'x86_64'
	context_kind      ContextServerKind
	path_absent       bool
	lsp_absent        bool
	context_absent    bool
	linkers           int
	linker_extensions int
}

fn host_fixture(counts &HostCounts) HostFixture { return HostFixture{ counts: counts.clone() } }

fn host_state(counts &HostCounts) WasmState {
	return WasmState{ native: host_native(.state, counts, []Handle{}, HostScript{}) }
}

fn (mut h HostFixture) remember(id u32, kind NativeKind) {
	h.table << HostResource{ id: id, value: host_native(kind, &h.counts, []Handle{}, HostScript{}) }
}

fn (mut h HostFixture) future(op string, parents []Handle, script HostScript) Handle {
	h.log << op.clone()
	return host_native(.future, &h.counts, parents, HostScript{ ...script, pending: h.pending[op], failed: h.failures[op] })
}

fn (mut h HostFixture) resource(_ &Handle, resource Resource, kind NativeKind) !Handle {
	h.log << 'resource:${kind}:${resource.id}'
	for i in 0 .. h.table.len {
		if h.table[i].id == resource.id && h.table[i].value.kind() == kind {
			return h.table[i].value.clone()
		}
	}
	return Failure{ display: 'missing resource', debug: 'resource lookup failed' }
}

fn (mut h HostFixture) push_stream(_ &Handle, stream Handle) !Resource {
	h.log << 'push_stream'
	if h.failures['push_stream'] {
		mut owned := stream
		owned.drop()
		return Failure{ display: 'push failed', debug: 'resource insertion failed' }
	}
	h.table << HostResource{ id: 90, value: stream }
	return Resource{ id: 90, ownership: .owned }
}

fn (mut h HostFixture) project_worktree_ids(_ &Handle) []u64 {
	h.log << 'project_ids'
	return [u64(7), 9007199254740993]
}

fn (mut h HostFixture) worktree_id(_ &Handle) u64 {
	h.log << 'worktree_id'
	return 9007199254740993
}

fn (mut h HostFixture) worktree_root_path(_ &Handle) string {
	h.log << 'root_path'
	return '/native/worktree'.clone()
}

fn (mut h HostFixture) relative_unix_path(path string) !string {
	h.log << 'relative:${path}'
	if path.starts_with('/') || path.starts_with('../') {
		return Failure{ display: 'invalid relative path', debug: 'invalid path debug' }
	}
	return path
}

fn (mut h HostFixture) begin_insert(store Handle, key string, value string) Job[Unit] {
	h.log << 'insert:${key}=${value}'
	return job[Unit](h.future('insert', [store], HostScript{}), poll_host_unit)
}

fn (mut h HostFixture) begin_read_text(worktree Handle, path string) Job[string] {
	h.log << 'read:${path}'
	return job[string](h.future('read_text', [worktree], HostScript{ text: 'native file\x00text' }), poll_host_text)
}

fn (mut h HostFixture) begin_shell_env(worktree Handle) Job[map[string]string] {
	return job[map[string]string](h.future('shell_env', [worktree], HostScript{}), poll_host_environment)
}

fn (mut h HostFixture) begin_which(worktree Handle, binary_name string) Job[OptionalText] {
	h.log << 'which:${binary_name}'
	return job[OptionalText](h.future('which', [worktree], HostScript{ text: '/native/bin/tool', absent: h.absent }), poll_host_optional_text)
}

fn (mut h HostFixture) build_http_request(request NativeHttpRequest) !Handle {
	h.log << 'build_request'
	h.requests << request
	if h.failures['build_request'] {
		return Failure{ display: 'invalid header', debug: 'request builder error' }
	}
	return host_native(.request, &h.counts, []Handle{}, HostScript{})
}

fn (mut h HostFixture) begin_send_http(state &Handle, request Handle) Job[Handle] {
	return job[Handle](h.future('send', [state.clone(), request], HostScript{ status: h.http_status, output_kind: .response }), poll_host_handle)
}

fn (mut h HostFixture) response_status(response &Handle) HttpStatus {
	h.log << 'response_status'
	data := unsafe { &HostNative(voidptr(response.id())) }
	return HttpStatus{ code: data.script.status, display: 'status ${data.script.status}' }
}

fn (mut h HostFixture) response_headers(_ &Handle) []ResponseHeader {
	h.log << 'response_headers'
	return [
		ResponseHeader{ name: h.header_prefix + 'name', utf8_value: h.header_prefix + 'value' },
		ResponseHeader{ name: h.header_prefix + 'invalid', utf8_value: none },
		ResponseHeader{ name: h.header_prefix + 'name', utf8_value: h.header_prefix + 'second' },
	]
}

fn (mut h HostFixture) begin_read_response(response Handle) Job[[]u8] {
	return job[[]u8](h.future('read_response', [response], HostScript{ buffer: [u8(0), 255, 42] }), poll_host_bytes)
}

fn (mut h HostFixture) response_stream(response Handle) Handle {
	h.log << 'response_stream'
	return host_native(.response_stream, &h.counts, [response], HostScript{})
}

fn (mut h HostFixture) begin_lock_stream(stream Handle) Job[Handle] {
	return job[Handle](h.future('lock_stream', [stream], HostScript{ output_kind: .stream_guard }), poll_host_handle)
}

fn (mut h HostFixture) begin_read_chunk(guard Handle, buffer []u8) Job[ChunkRead] {
	h.chunk_sizes << buffer.len
	mut bytes := buffer.clone()
	for i in 0 .. h.chunk_len { bytes[i] = u8(i + 1) }
	return job[ChunkRead](h.future('read_chunk', [guard], HostScript{ buffer: bytes, chunk_len: h.chunk_len }), poll_host_chunk)
}

fn (mut h HostFixture) begin_node_binary(state &Handle) Job[NativePath] {
	return job[NativePath](h.future('node', [state.clone()], HostScript{ text: '/native/node' }), poll_host_path)
}

fn (mut h HostFixture) begin_npm_latest(state &Handle, package string) Job[VersionText] {
	h.log << 'latest:${package}'
	return job[VersionText](h.future('npm_latest', [state.clone()], HostScript{ text: '1.2.3-beta' }), poll_host_version)
}

fn (mut h HostFixture) work_dir(_ &Handle) NativePath {
	h.log << 'work_dir'
	return native_path('/extension/work')
}

fn (mut h HostFixture) begin_npm_installed(state &Handle, directory NativePath, package string) Job[OptionalVersion] {
	h.log << 'installed:${directory.to_string_lossy()}:${package}'
	return job[OptionalVersion](h.future('npm_installed', [state.clone()], HostScript{ text: '0.8.0', absent: h.absent }), poll_host_optional_version)
}

fn (mut h HostFixture) grant_npm_install(_ &Handle, package &string) ! {
	h.log << 'grant_npm:${*package}'
	if h.failures['grant_npm'] {
		return Failure{ display: 'npm denied', debug: 'npm capability denied' }
	}
}

fn (mut h HostFixture) begin_npm_install(state &Handle, directory NativePath, packages []EnvVar) Job[Unit] {
	h.log << 'install_directory:${directory.to_string_lossy()}'
	h.packages = packages
	return job[Unit](h.future('npm_install', [state.clone()], HostScript{}), poll_host_unit)
}

fn (mut h HostFixture) begin_latest_release(state &Handle, repo string, require_assets bool, pre_release bool) Job[NativeGithubRelease] {
	h.log << 'release:${repo}:${require_assets}:${pre_release}'
	return job[NativeGithubRelease](h.future('latest_release', [state.clone()], HostScript{ text: 'v0.8.0' }), poll_host_release)
}

fn (mut h HostFixture) begin_release_by_tag(state &Handle, repo string, tag string) Job[NativeGithubRelease] {
	h.log << 'release_tag:${repo}:${tag}'
	return job[NativeGithubRelease](h.future('tag_release', [state.clone()], HostScript{ text: tag }), poll_host_release)
}

fn (mut h HostFixture) os_name() string { return h.os.clone() }

fn (mut h HostFixture) architecture_name() string { return h.arch.clone() }

fn (mut h HostFixture) grant_exec(_ &Handle, command &string, args &[]string) ! {
	h.log << 'grant_exec:${*command}:${args.join(',')}'
	if h.failures['grant_exec'] {
		return Failure{ display: 'exec denied', debug: 'exec capability denied' }
	}
}

fn (mut h HostFixture) begin_command(state &Handle, command Command) Job[NativeProcessOutput] {
	h.commands << command
	return job[NativeProcessOutput](h.future('command', [state.clone()], HostScript{}), poll_host_process)
}

fn (mut h HostFixture) begin_resolve_tcp(template NativeTcpArgumentsTemplate) Job[NativeTcpArguments] {
	h.tcp_templates << template
	return job[NativeTcpArguments](h.future('tcp', []Handle{}, HostScript{}), poll_host_tcp)
}

fn (mut h HostFixture) begin_main_thread(state &Handle) Job[Handle] {
	return job[Handle](h.future('main_thread', [state.clone()], HostScript{ output_kind: .main_thread }), poll_host_handle)
}

fn (mut h HostFixture) language_settings(permit &Handle, location &[]SettingsLocation, language &[]string) LanguageSettings {
	assert permit.kind() == .main_thread
	h.log << 'language_settings'
	h.locations = location.clone()
	h.keys = language.clone()
	return LanguageSettings{ tab_size: 8, hard_tabs: true, preferred_line_length: 120 }
}

fn (mut h HostFixture) lsp_settings(permit &Handle, location &[]SettingsLocation, key &string) ?LspSettings {
	assert permit.kind() == .main_thread
	h.log << 'lsp_settings:${*key}'
	h.locations = location.clone()
	h.keys = [key.clone()]
	if h.lsp_absent { return none }
	return LspSettings{
		binary:                 SettingsCommand{
			path:      '/bin/lsp'.clone()
			arguments: ['--stdio'.clone()]
			env:       {
				'X': '1'.clone()
			}
		}
		settings:               JsonValue{ encoded: '{"feature":true}'.clone() }
		initialization_options: JsonValue{ encoded: 'null'.clone() }
	}
}

fn (mut h HostFixture) context_settings(permit &Handle, location &[]SettingsLocation, key &string) ?NativeContextSettings {
	assert permit.kind() == .main_thread
	h.log << 'context_settings:${*key}'
	h.locations = location.clone()
	h.keys = [key.clone()]
	if h.context_absent { return none }
	return NativeContextSettings{
		kind:      h.context_kind
		path_utf8: if h.path_absent {
			none
		} else {
			'/bin/server'.clone()
		}
		arguments: ['--stdio'.clone()]
		env:       {
			'TOKEN': 'native'.clone()
		}
		settings:  JsonValue{ encoded: '{"extra":7}'.clone() }
	}
}

fn (mut h HostFixture) default_context_settings() NativeContextSettings {
	h.log << 'default_context'
	return NativeContextSettings{ kind: .extension, settings: JsonValue{ encoded: '{}'.clone() } }
}

fn (mut h HostFixture) serialize_settings(payload &SettingsPayload) !string {
	h.log << 'serialize'
	match payload {
		LanguageSettings {
			h.payloads << SettingsPayload(LanguageSettings{ tab_size: payload.tab_size, hard_tabs: payload.hard_tabs, preferred_line_length: payload.preferred_line_length })
		}
		LspSettings {
			binary := if value := payload.binary {
				?SettingsCommand(value.clone())
			} else {
				?SettingsCommand(none)
			}
			settings := if value := payload.settings {
				?JsonValue(value.clone())
			} else {
				?JsonValue(none)
			}
			initialization := if value := payload.initialization_options {
				?JsonValue(value.clone())
			} else {
				?JsonValue(none)
			}
			h.payloads << SettingsPayload(LspSettings{ binary: binary, settings: settings, initialization_options: initialization })
		}
		ContextSettings {
			command := if value := payload.command {
				?SettingsCommand(value.clone())
			} else {
				?SettingsCommand(none)
			}
			settings := if value := payload.settings {
				?JsonValue(value.clone())
			} else {
				?JsonValue(none)
			}
			h.payloads << SettingsPayload(ContextSettings{ command: command, settings: settings })
		}
	}
	if h.failures['serialize'] {
		return Failure{ display: 'serialization failed', debug: 'JSON serialization failed' }
	}
	return 'native serialized settings'.clone()
}

fn (mut h HostFixture) update_language_server_status(_ &Handle, name string, status BinaryStatus) {
	h.log << 'status:${name}'
	h.statuses << status
}

fn (mut h HostFixture) parse_url(url string) !Handle {
	h.log << 'parse_url:${url}'
	if h.failures['parse_url'] { return Failure{ display: 'bad url', debug: 'URL parse failed' } }
	return host_native(.url, &h.counts, []Handle{}, HostScript{})
}

fn (mut h HostFixture) grant_download(_ &Handle, url &Handle) ! {
	assert url.kind() == .url
	h.log << 'grant_download'
	if h.failures['grant_download'] {
		return Failure{ display: 'download denied', debug: 'download capability denied' }
	}
}

fn (mut h HostFixture) begin_create_dir(state &Handle, directory NativePath) Job[Unit] {
	h.log << 'directory:${directory.to_string_lossy()}'
	return job[Unit](h.future('create_dir', [state.clone()], HostScript{}), poll_host_unit)
}

fn (mut h HostFixture) begin_writeable_path(state &Handle, path NativePath) Job[NativePath] {
	h.log << 'writeable:${path.to_string_lossy()}'
	return job[NativePath](h.future('writeable', [state.clone()], HostScript{ text: '/resolved/' + path.to_string_lossy() }), poll_host_path)
}

fn (mut h HostFixture) begin_get(state &Handle, url string, headers []Header, follow_redirects bool) Job[Handle] {
	h.log << 'get:${url}:${headers.len}:${follow_redirects}'
	return job[Handle](h.future('get', [state.clone()], HostScript{ status: h.http_status, output_kind: .response }), poll_host_handle)
}

fn (mut h HostFixture) buffered_response_body(response Handle) Handle {
	h.log << 'buffered_body'
	return host_native(.reader, &h.counts, [response], HostScript{})
}

fn (mut h HostFixture) buffered_bytes(bytes []u8) Handle {
	h.log << 'buffered_bytes:${bytes.len}'
	return host_native(.reader, &h.counts, []Handle{}, HostScript{ buffer: bytes })
}

fn (mut h HostFixture) gzip_decoder(reader Handle) Handle {
	h.log << 'gzip_decoder'
	return host_native(.reader, &h.counts, [reader], HostScript{})
}

fn (mut h HostFixture) bzip2_decoder(reader Handle) Handle {
	h.log << 'bzip2_decoder'
	return host_native(.reader, &h.counts, [reader], HostScript{})
}

fn (mut h HostFixture) archive(reader Handle) Handle {
	h.log << 'archive'
	return host_native(.archive, &h.counts, [reader], HostScript{})
}

fn (mut h HostFixture) begin_create_file(state &Handle, destination NativePath, reader Handle) Job[Unit] {
	h.log << 'create_file:${destination.to_string_lossy()}'
	return job[Unit](h.future('create_file', [state.clone(), reader], HostScript{}), poll_host_unit)
}

fn (mut h HostFixture) begin_read_all(reader Handle) Job[[]u8] {
	return job[[]u8](h.future('read_all', [reader], HostScript{ buffer: [u8(1), 2, 3, 4] }), poll_host_bytes)
}

fn (mut h HostFixture) begin_extract_tar(state &Handle, destination NativePath, archive Handle) Job[Unit] {
	assert archive.kind() == .archive
	h.log << 'extract_tar:${destination.to_string_lossy()}'
	return job[Unit](h.future('extract_tar', [state.clone(), archive], HostScript{}), poll_host_unit)
}

fn (mut h HostFixture) begin_extract_zip(destination NativePath, reader Handle) Job[Unit] {
	h.log << 'extract_zip:${destination.to_string_lossy()}'
	return job[Unit](h.future('extract_zip', [reader], HostScript{}), poll_host_unit)
}

fn (mut h HostFixture) begin_make_executable(path NativePath) Job[Unit] {
	h.log << 'executable:${path.to_string_lossy()}'
	return job[Unit](h.future('executable', []Handle{}, HostScript{}), poll_host_unit)
}

fn (mut h HostFixture) path_debug(path &NativePath) string {
	return '"' + path.to_string_lossy() + '"'
}

fn (mut h HostFixture) with_error_context(error Failure, context string) Failure {
	h.log << 'context:${context}'
	return Failure{ display: context.clone(), debug: context + ': ' + error.debug, native_errors: error.native_errors }
}

fn (mut h HostFixture) new_linker(executor Handle) Handle {
	h.linkers++
	return host_native(.linker, &h.counts, [executor], HostScript{})
}

fn (mut h HostFixture) add_extension_to_linker(value &Handle) {
	assert value.kind() == .linker
	h.linker_extensions++
}

fn assert_host_released(counts &HostCounts, expected int) {
	assert counts.created.load() == expected
	assert counts.released.load() == expected
}

fn host_weak_alive(weak &WeakHandle) bool {
	if mut value := weak.upgrade() {
		value.drop()
		return true
	}
	return false
}

fn (weak &WeakHandle) host_alive() bool { return host_weak_alive(weak) }

fn basic_host_lifecycle(counts &HostCounts) {
	mut h := host_fixture(counts)
	state := host_state(counts)
	mut task := node_binary_path(&state, mut h)
	mut result := task.poll()
	assert result.state == .ready
	assert result.take() == '/native/node'
}

fn test_native_future_fixture_releases_real_owned_inputs() {
	counts := host_counts()
	basic_host_lifecycle(&counts)
	assert_host_released(&counts, 2)
	assert counts.cancelled.load() == 0
}

struct HostTrapCase implements Owned {
	error_weak WeakHandle
	state_weak WeakHandle
mut:
	result CallPoll[Unit]
}

fn host_trap_case(counts &HostCounts, through_interface bool) HostTrapCase {
	state := host_native(.state, counts, []Handle{}, HostScript{})
	native_error := host_native(.native_error, counts, []Handle{}, HostScript{})
	state_weak := state.downgrade()
	error_weak := native_error.downgrade()
	problem := if through_interface {
		failure_from(IError(Failure{
			display:       'native cause with retained backtrace'.clone()
			debug:         'outer trap: original native diagnostic'.clone()
			native_errors: [native_error]
		}))
	} else {
		Failure{
			display:       'native cause with retained backtrace'.clone()
			debug:         'outer trap: original native diagnostic'.clone()
			native_errors: [native_error]
		}
	}
	assert problem.native_errors.len == 1
	assert problem.native_errors[0].owner.strong_count() == 1
	mut task := failed_task[Unit, Unit](state, problem, true, same_unit)
	assert host_weak_alive(&state_weak) && host_weak_alive(&error_weak)
	result := task.poll()
	assert result.state == .trap
	assert result.message == 'outer trap: original native diagnostic'
	assert result.trap_errors.len == 1
	assert result.trap_errors[0].display == 'native cause with retained backtrace'
	assert result.trap_errors[0].debug == result.message
	assert result.trap_errors[0].native_errors[0].kind() == .native_error
	assert result.trap_errors[0].native_errors[0].owner.strong_count() == 1
	assert !host_weak_alive(&state_weak)
	assert host_weak_alive(&error_weak)
	return HostTrapCase{ error_weak: error_weak, state_weak: state_weak, result: result }
}

fn host_consume_trap(problem Failure) {
	assert problem.display == 'native cause with retained backtrace'
	assert problem.native_errors.len == 1
	assert problem.native_errors[0].owner.strong_count() == 1
}

fn host_trap_lifecycle(counts &HostCounts, through_interface bool, consume bool) WeakHandle {
	mut captured := host_trap_case(counts, through_interface)
	assert !captured.state_weak.host_alive()
	assert captured.error_weak.host_alive()
	assert counts.released.load() == 1
	if consume {
		problem := captured.result.trap_errors.pop()
		assert captured.result.trap_errors.len == 0
		host_consume_trap(problem)
		assert !captured.error_weak.host_alive()
	}
	return captured.error_weak.clone()
}

fn host_inner_error_lifecycle(counts &HostCounts) WeakHandle {
	native_error := host_native(.native_error, counts, []Handle{}, HostScript{})
	weak := native_error.downgrade()
	result := call_error[Unit](Failure{
		display:       'inner display'.clone()
		debug:         'inner debug'.clone()
		native_errors: [native_error]
	}, false, true)
	assert result.state == .failed && result.message == 'inner display'
	assert result.trap_errors.len == 0
	assert !host_weak_alive(&weak)
	return weak
}

fn test_native_trap_preserves_original_error_through_interface_and_releases_on_consume_or_drop() {
	for through_interface in [false, true] {
		for consume in [false, true] {
			counts := host_counts()
			weak := host_trap_lifecycle(&counts, through_interface, consume)
			assert_host_released(&counts, 2)
			assert !host_weak_alive(&weak)
		}
	}
	counts := host_counts()
	weak := host_inner_error_lifecycle(&counts)
	assert_host_released(&counts, 1)
	assert !host_weak_alive(&weak)
	plain := failure_from(error('ordinary imported error'))
	assert plain.display == 'ordinary imported error'
	assert plain.debug == plain.display && plain.native_errors.len == 0
}

fn linker_lifecycle(counts &HostCounts) {
	mut h := host_fixture(counts)
	mut executor := host_native(.executor, counts, []Handle{}, HostScript{})
	weak_executor := executor.downgrade()
	mut cache := LinkerCache{}
	mut first := linker(&executor, mut cache, mut h)
	weak_linker := first.downgrade()
	mut second := linker(&executor, mut cache, mut h)
	assert first.id() == second.id()
	assert h.linkers == 1 && h.linker_extensions == 1
	executor.drop()
	assert host_weak_alive(&weak_executor)
	cache.drop()
	cache.drop()
	assert host_weak_alive(&weak_linker)
	first.drop()
	assert host_weak_alive(&weak_linker)
	second.drop()
	assert !host_weak_alive(&weak_linker)
	assert !host_weak_alive(&weak_executor)
}

fn test_cached_linker_initializes_once_and_owns_executor_until_last_clone() {
	counts := host_counts()
	linker_lifecycle(&counts)
	assert_host_released(&counts, 2)
}

fn resource_lifecycle(counts &HostCounts) {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.remember(1, .project)
	h.remember(2, .worktree)
	h.remember(3, .key_value_store)
	mut ids := project_worktree_ids(&state, Resource{ id: 1 }, mut h)
	assert ids.state == .ready && ids.take() == [u64(7), 9007199254740993]
	mut id := worktree_id(&state, Resource{ id: 2 }, mut h)
	assert id.take() == 9007199254740993
	mut path := worktree_root_path(&state, Resource{ id: 2 }, mut h)
	assert path.take() == '/native/worktree'
	assert project_worktree_ids(&state, Resource{ id: 2 }, mut h).state == .trap
	assert worktree_id(&state, Resource{ id: 999 }, mut h).state == .trap
	assert worktree_root_path(&state, Resource{ id: 1 }, mut h).state == .trap
	h.pending['insert'] = 1
	mut insert := key_value_insert(&state, Resource{ id: 3 }, 'key'.clone(), 'value'.clone(), mut h)
	assert insert.poll().state == .pending
	assert insert.poll().state == .ready
	assert 'insert:key=value' in h.log
	mut bad_insert := key_value_insert(&state, Resource{ id: 2 }, 'key', 'value', mut h)
	failed := bad_insert.poll()
	assert failed.state == .trap && failed.message == 'resource lookup failed'
	assert key_value_drop(&state, Resource{ id: 3 }).state == .ready
	assert project_drop(&state, Resource{ id: 1 }).state == .ready
	assert worktree_drop(&state, Resource{ id: 2 }).state == .ready
	assert response_stream_drop(&state, Resource{ id: 90, ownership: .owned }).state == .ready
	assert h.table.len == 3
	for i in 0 .. h.table.len {
		assert h.table[i].value.owner.strong_count() == 1
	}
}

fn test_borrowed_resource_operations_and_drop_callbacks_do_not_remove_entries() {
	counts := host_counts()
	resource_lifecycle(&counts)
	assert_host_released(&counts, 5)
}

fn worktree_lifecycle(counts &HostCounts) {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.remember(2, .worktree)
	h.pending = {
		'read_text': 1
		'shell_env': 1
		'which':     1
	}
	mut read := worktree_read_text_file(&state, Resource{ id: 2 }, 'src/main.rs', mut h)
	assert read.poll().state == .pending
	mut text := read.poll()
	assert text.take() == 'native file\x00text'
	assert h.log.index('relative:src/main.rs') < h.log.index('read:src/main.rs')
	mut env := worktree_shell_env(&state, Resource{ id: 2 }, mut h)
	assert env.poll().state == .pending
	mut variables := env.poll()
	pairs := variables.take()
	mut values := map[string]string{}
	for i in 0 .. pairs.len { values[pairs[i].key] = pairs[i].value }
	assert values == {
		'PATH':  '/native/bin'
		'EMPTY': ''
	}
	mut which := worktree_which(&state, Resource{ id: 2 }, 'tool', mut h)
	assert which.poll().state == .pending
	mut found := which.poll()
	assert found.take().values == ['/native/bin/tool']
	h.absent = true
	mut missing := worktree_which(&state, Resource{ id: 2 }, 'absent', mut h)
	assert missing.poll().state == .pending
	mut absent := missing.poll()
	assert absent.take().values.len == 0
	mut invalid := worktree_read_text_file(&state, Resource{ id: 2 }, '../outside', mut h)
	invalid_result := invalid.poll()
	assert invalid_result.state == .trap && invalid_result.message == 'invalid path debug'
}

fn test_worktree_async_text_environment_and_optional_executable_paths() {
	counts := host_counts()
	worktree_lifecycle(&counts)
	assert_host_released(&counts, 6)
}

fn worktree_error_lifecycle(counts &HostCounts) {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.remember(2, .worktree)
	h.remember(3, .key_value_store)
	h.failures = {
		'read_text': true
		'shell_env': true
		'which':     true
		'insert':    true
	}
	mut read := worktree_read_text_file(&state, Resource{ id: 2 }, 'file', mut h)
	read_result := read.poll()
	assert read_result.state == .failed && read_result.message == 'native display failure'
	mut env := worktree_shell_env(&state, Resource{ id: 2 }, mut h)
	env_result := env.poll()
	assert env_result.state == .failed && env_result.message == 'native debug failure'
	mut which := worktree_which(&state, Resource{ id: 2 }, 'tool', mut h)
	assert which.poll().message == 'native debug failure'
	mut insert := key_value_insert(&state, Resource{ id: 3 }, 'key', 'value', mut h)
	assert insert.poll().message == 'native debug failure'
}

fn test_worktree_read_display_error_differs_from_debug_inner_errors() {
	counts := host_counts()
	worktree_error_lifecycle(&counts)
	assert_host_released(&counts, 7)
}

fn wrapper_lifecycle(counts &HostCounts) {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.pending = {
		'node':           1
		'npm_latest':     1
		'npm_installed':  1
		'npm_install':    1
		'latest_release': 1
		'tag_release':    1
		'command':        1
		'tcp':            1
	}
	mut node := node_binary_path(&state, mut h)
	assert node.poll().state == .pending
	mut node_result := node.poll()
	assert node_result.take() == '/native/node'
	mut latest := npm_package_latest_version(&state, 'language-server', mut h)
	assert latest.poll().state == .pending
	mut latest_result := latest.poll()
	assert latest_result.take() == '1.2.3-beta'
	mut installed := npm_package_installed_version(&state, 'language-server', mut h)
	assert installed.poll().state == .pending
	mut installed_result := installed.poll()
	assert installed_result.take().values == ['0.8.0']
	h.absent = true
	mut absent := npm_package_installed_version(&state, 'missing', mut h)
	assert absent.poll().state == .pending
	mut absent_result := absent.poll()
	assert absent_result.take().values.len == 0
	mut install := npm_install_package(&state, 'language-server', '1.2.3', mut h)
	assert install.poll().state == .pending
	assert install.poll().state == .ready
	assert h.packages == [EnvVar{ key: 'language-server', value: '1.2.3' }]
	assert 'installed:/extension/work:language-server' in h.log
	assert 'install_directory:/extension/work' in h.log
	assert h.log.index('grant_npm:language-server') < h.log.index('npm_install')
	mut release := latest_github_release(&state, 'owner/repo', GithubReleaseOptions{ require_assets: true, pre_release: true }, mut h)
	assert release.poll().state == .pending
	mut release_result := release.poll()
	released := release_result.take()
	assert released.version == 'v0.8.0'
	assert released.assets[0].download_url == 'https://example.invalid/server.zip'
	assert released.assets[0].digest or { '' } == 'sha256:abc'
	assert 'release:owner/repo:true:true' in h.log
	mut tagged := github_release_by_tag_name(&state, 'owner/repo', 'v4', mut h)
	assert tagged.poll().state == .pending
	mut tagged_result := tagged.poll()
	assert tagged_result.take().version == 'v4'
	assert 'release_tag:owner/repo:v4' in h.log
	mut command := run_command(&state, Command{
		command: 'program'
		args:    ['--flag', 'a b']
		env:     [
			EnvVar{ key: 'X', value: '1' },
			EnvVar{ key: 'X', value: '2' },
		]
	}, mut h)
	assert command.poll().state == .pending
	mut output := command.poll()
	process := output.take()
	assert process.status or { -1 } == 7
	assert process.stdout == [u8(0), 255, 65] && process.stderr == [u8(69), 0]
	assert h.commands[0].args == ['--flag', 'a b']
	assert h.commands[0].env.len == 2 && h.commands[0].env[1].value == '2'
	assert h.log.index('grant_exec:program:--flag,a b') < h.log.index('command')
	mut tcp := resolve_tcp_template(&state, TcpArgumentsTemplate{
		host:    IpAddress{
			family: .ipv6
			ipv6:   [
				u16(0),
				0,
				0,
				0,
				0,
				0,
				0,
				1,
			]!
		}
		port:    u16(0)
		timeout: u64(0)
	}, mut h)
	assert tcp.poll().state == .pending
	mut connected := tcp.poll()
	endpoint := connected.take()
	assert endpoint.port == 65535
	assert endpoint.timeout or { 0 } == u64(9223372036854775810)
	assert (h.tcp_templates[0].host or { panic('host omitted') }).family == .ipv6
	assert h.tcp_templates[0].port or { 99 } == 0
	assert h.tcp_templates[0].timeout or { 99 } == 0
}

fn test_node_npm_releases_command_and_tcp_wrappers_preserve_arguments_and_results() {
	counts := host_counts()
	wrapper_lifecycle(&counts)
	assert_host_released(&counts, 10)
}

fn capability_lifecycle(counts &HostCounts) {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.failures = {
		'grant_npm':  true
		'grant_exec': true
	}
	mut npm := npm_install_package(&state, 'denied', 'v1', mut h)
	npm_result := npm.poll()
	assert npm_result.state == .trap && npm_result.message == 'npm capability denied'
	mut command := run_command(&state, Command{ command: 'denied', args: ['arg'] }, mut h)
	command_result := command.poll()
	assert command_result.state == .failed && command_result.message == 'exec capability denied'
	assert 'work_dir' !in h.log && 'command' !in h.log && 'npm_install' !in h.log
	for kind in [InstallationKind.checking_for_update, .downloading, .none, .failed] {
		assert set_language_server_installation_status(&state, 'server', LanguageServerInstallationStatus{ kind: kind, error: 'reason' }, mut h).state == .ready
	}
	assert h.statuses.len == 4
	for i in 0 .. 3 {
		assert h.statuses[i].error == ''
	}
	assert h.statuses[3].kind == .failed && h.statuses[3].error == 'reason'
}

fn test_capability_denial_preserves_outer_vs_inner_errors_and_status_variants() {
	counts := host_counts()
	capability_lifecycle(&counts)
	assert_host_released(&counts, 1)
}

fn test_platform_all_supported_pairs_and_unsupported_traps() {
	counts := host_counts()
	mut h := host_fixture(&counts)
	for name in ['macos', 'linux', 'windows'] {
		for arch in ['aarch64', 'x86_64'] {
			h.os = name.clone()
			h.arch = arch.clone()
			mut result := current_platform(mut h)
			assert result.state == .ready
			value := result.take()
			assert value.os == if name == 'macos' {
				PlatformOs.mac
			} else if name == 'linux' {
				PlatformOs.linux
			} else {
				PlatformOs.windows
			}
			assert value.architecture == if arch == 'aarch64' {
				Architecture.aarch64
			} else {
				Architecture.x8664
			}
		}
	}
	h.os = 'other'
	unknown_os := current_platform(mut h)
	assert unknown_os.state == .trap && unknown_os.message == 'unsupported os'
	h.os = 'linux'
	h.arch = 'wasm32'
	unknown_arch := current_platform(mut h)
	assert unknown_arch.state == .trap && unknown_arch.message == 'unsupported architecture'
}

fn generic_cancellation(counts &HostCounts) []WeakHandle {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.pending['node'] = 3
	mut task := node_binary_path(&state, mut h)
	weak_state := state.native.downgrade()
	weak_job := task.jobs[0].native.downgrade()
	assert task.poll().state == .pending
	assert host_weak_alive(&weak_state) && host_weak_alive(&weak_job)
	return [weak_state, weak_job]
}

fn test_dropping_pending_generic_call_cancels_native_future_and_releases_state() {
	counts := host_counts()
	weak := generic_cancellation(&counts)
	assert_host_released(&counts, 2)
	assert counts.cancelled.load() == 1
	for i in 0 .. weak.len {
		assert !host_weak_alive(&weak[i])
	}
}

fn request_conversion_scope(counts &HostCounts) {
	mut h := host_fixture(counts)
	for method in [HttpMethod.get, .post, .put, .delete, .head, .options, .patch] {
		for policy in [RedirectKind.no_follow, .follow_limit, .follow_all] {
			request := HttpRequest{
				method:          method
				url:             'https://example.invalid/path?a=1'
				headers:         [
					Header{ name: 'x-test', value: 'one' },
					Header{ name: 'x-test', value: 'two' },
				]
				body:            [u8(0), 255, 17]
				redirect_policy: RedirectPolicy{ kind: policy, limit: 12 }
			}
			mut native := convert_request(&request, mut h) or { panic(err.msg()) }
			index := h.requests.len - 1
			assert h.requests[index].method == method_name(method)
			assert h.requests[index].url == request.url
			assert h.requests[index].headers == request.headers
			assert h.requests[index].body == [u8(0), 255, 17]
			assert h.requests[index].redirect_policy.kind == policy
			assert h.requests[index].redirect_policy.limit == if policy == .follow_limit {
				u32(12)
			} else {
				u32(0)
			}
			native.drop()
		}
	}
	mut empty := convert_request(&HttpRequest{ url: 'https://example.invalid/' }, mut h) or { panic(err.msg()) }
	assert h.requests[21].body.len == 0
	empty.drop()
}

fn test_http_request_methods_duplicate_headers_binary_body_and_redirect_policies() {
	counts := host_counts()
	request_conversion_scope(&counts)
	assert_host_released(&counts, 22)
}

fn completed_fetch(counts &HostCounts, status u16) HttpResponse {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.http_status = status
	h.header_prefix = 'allocated-${status}-'
	h.pending = {
		'send':          1
		'read_response': 1
	}
	mut task := fetch(&state, HttpRequest{ url: 'https://example.invalid/resource' }, mut h)
	assert task.poll(mut h).state == .pending
	mut response := HttpResponse{}
	if status >= 400 && status < 600 {
		failed := task.poll(mut h)
		assert failed.state == .failed
		assert failed.message == "failed to fetch 'https://example.invalid/resource': status code status ${status}"
		assert 'response_headers' !in h.log && 'read_response' !in h.log
	} else {
		assert task.poll(mut h).state == .pending
		mut ready := task.poll(mut h)
		assert ready.state == .ready
		response = ready.take()
	}
	return response
}

fn test_fetch_accepts_redirects_rejects_4xx_5xx_and_returns_owned_dynamic_headers() {
	for status in [u16(200), 302, 399, 400, 500, 599, 600] {
		counts := host_counts()
		response := completed_fetch(&counts, status)
		if status >= 400 && status < 600 {
			assert_host_released(&counts, 4)
		} else {
			assert_host_released(&counts, 5)
			// Read after the task, fixture and native response have all been released.
			assert response.body == [u8(0), 255, 42]
			assert response.headers.len == 3
			assert response.headers[0].name == 'allocated-${status}-name'
			assert response.headers[0].value == 'allocated-${status}-value'
			assert response.headers[1].name == 'allocated-${status}-invalid'
			assert response.headers[1].value == ''
			assert response.headers[2].name == response.headers[0].name
			assert response.headers[2].value == 'allocated-${status}-second'
		}
		assert counts.cancelled.load() == 0
	}
}

fn http_error_scope(counts &HostCounts, stage string, streaming bool) {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.failures[stage] = true
	h.pending[stage] = 1
	if streaming {
		mut task := fetch_stream(&state, HttpRequest{ url: 'https://example.invalid/' }, mut h)
		if stage != 'build_request' && stage != 'push_stream' {
			assert task.poll(mut h).state == .pending
		}
		failed := task.poll(mut h)
		assert failed.state == if stage == 'build_request' {
			CallState.trap
		} else {
			CallState.failed
		}
		assert failed.message == match stage {
			'build_request' { 'request builder error' }
			'push_stream' { 'resource insertion failed' }
			else { 'native debug failure' }
		}
	} else {
		mut task := fetch(&state, HttpRequest{ url: 'https://example.invalid/' }, mut h)
		if stage != 'build_request' {
			assert task.poll(mut h).state == .pending
		}
		failed := task.poll(mut h)
		assert failed.state == .failed
		assert failed.message == if stage == 'build_request' {
			'request builder error'
		} else {
			'native debug failure'
		}
	}
}

fn test_http_builder_send_read_and_resource_insertion_failure_categories() {
	for stage in ['build_request', 'send', 'read_response'] {
		counts := host_counts()
		http_error_scope(&counts, stage.clone(), false)
		assert_host_released(&counts, if stage == 'build_request' {
			1
		} else if stage == 'send' {
			3
		} else {
			5
		})
	}
	for stage in ['build_request', 'send', 'push_stream'] {
		counts := host_counts()
		http_error_scope(&counts, stage.clone(), true)
		assert_host_released(&counts, if stage == 'build_request' {
			1
		} else if stage == 'send' {
			3
		} else {
			5
		})
	}
}

fn stream_lifecycle(counts &HostCounts) {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.http_status = 503
	h.pending = {
		'send':        1
		'lock_stream': 1
		'read_chunk':  1
	}
	mut fetcher := fetch_stream(&state, HttpRequest{ url: 'https://example.invalid/error-response' }, mut h)
	assert fetcher.poll(mut h).state == .pending
	mut fetched := fetcher.poll(mut h)
	assert fetched.state == .ready
	resource := fetched.take()
	assert resource.id == 90 && resource.ownership == .owned
	assert 'response_status' !in h.log
	assert 'read_response' !in h.log
	assert h.table.len == 1 && h.table[0].value.kind() == .response_stream
	mut read := next_chunk(&state, resource, mut h)
	assert read.poll(mut h).state == .pending
	assert read.poll(mut h).state == .pending
	guard_weak := read.guards[0].downgrade()
	assert host_weak_alive(&guard_weak)
	assert h.chunk_sizes == [8192]
	mut chunk := read.poll(mut h)
	assert chunk.state == .ready
	assert chunk.take().values == [[u8(1), 2, 3]]
	assert !host_weak_alive(&guard_weak)
	assert response_stream_drop(&state, Resource{ id: 90, ownership: .owned }).state == .ready
	assert h.table.len == 1
}

fn test_stream_fetch_accepts_error_status_and_locks_before_reading_exact_8192_buffer() {
	counts := host_counts()
	stream_lifecycle(&counts)
	assert_host_released(&counts, 8)
	assert counts.cancelled.load() == 0
}

fn chunk_case(counts &HostCounts, failed_stage string, size int) {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.remember(90, .response_stream)
	h.chunk_len = size
	if failed_stage != '' { h.failures[failed_stage] = true }
	h.pending = {
		'lock_stream': 1
		'read_chunk':  1
	}
	mut task := next_chunk(&state, Resource{
		id: if failed_stage == 'resource' {
			u32(999)
		} else {
			u32(90)
		}
	}, mut h)
	if failed_stage == 'resource' {
		result := task.poll(mut h)
		assert result.state == .trap && result.message == 'resource lookup failed'
		return
	}
	assert task.poll(mut h).state == .pending
	if failed_stage == 'lock_stream' {
		result := task.poll(mut h)
		assert result.state == .failed && result.message == 'native debug failure'
		assert h.chunk_sizes.len == 0
		return
	}
	assert task.poll(mut h).state == .pending
	mut result := task.poll(mut h)
	if failed_stage == 'read_chunk' {
		assert result.state == .failed && result.message == 'native debug failure'
	} else {
		assert result.state == .ready
		value := result.take()
		if size == 0 {
			assert value.values.len == 0
		} else {
			assert value.values.len == 1 && value.values[0].len == size
			assert value.values[0][0] == 1 && value.values[0][size - 1] == u8(size)
		}
	}
	assert h.chunk_sizes == [8192]
}

fn test_chunk_eof_full_buffer_and_lock_read_lookup_failures() {
	for size in [0, 8192] {
		counts := host_counts()
		chunk_case(&counts, '', size)
		assert_host_released(&counts, 5)
	}
	for stage in ['resource', 'lock_stream', 'read_chunk'] {
		counts := host_counts()
		chunk_case(&counts, stage.clone(), 3)
		assert_host_released(&counts, if stage == 'resource' {
			2
		} else if stage == 'lock_stream' {
			3
		} else {
			5
		})
	}
}

fn pending_http(counts &HostCounts, stage string) []WeakHandle {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.pending[stage] = 2
	mut weak := [state.native.downgrade()]
	if stage == 'send' || stage == 'read_response' {
		mut task := fetch(&state, HttpRequest{ url: 'https://example.invalid/' }, mut h)
		assert task.poll(mut h).state == .pending
		if stage == 'send' {
			weak << task.sends[0].native.downgrade()
		} else {
			weak << task.responses[0].reads[0].native.downgrade()
			weak << task.responses[0].responses[0].downgrade()
		}
		for i in 0 .. weak.len {
			assert weak[i].host_alive()
		}
	} else {
		h.remember(90, .response_stream)
		mut task := next_chunk(&state, Resource{ id: 90 }, mut h)
		assert task.poll(mut h).state == .pending
		if stage == 'lock_stream' {
			weak << task.locks[0].native.downgrade()
		} else {
			weak << task.reads[0].native.downgrade()
			weak << task.guards[0].downgrade()
		}
		for i in 0 .. weak.len {
			assert weak[i].host_alive()
		}
	}
	return weak
}

fn test_cancellation_during_send_body_stream_lock_and_chunk_read_releases_every_capture() {
	for stage in ['send', 'read_response', 'lock_stream', 'read_chunk'] {
		counts := host_counts()
		weak := pending_http(&counts, stage.clone())
		assert_host_released(&counts, if stage == 'send' || stage == 'lock_stream' { 3 } else { 5 })
		assert counts.cancelled.load() == 1
		for i in 0 .. weak.len {
			assert !host_weak_alive(&weak[i])
		}
	}
}

fn (h &HostFixture) assert_language_payload() {
	assert h.payloads.len == 1
	payload := &h.payloads[0]
	match payload {
		LanguageSettings {
			assert payload.tab_size == 8 && payload.hard_tabs && payload.preferred_line_length == 120
		}
		else {
			assert false, 'wrong language payload'
		}
	}
}

fn language_settings_scope(counts &HostCounts, key ?string, invalid bool) {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.pending['main_thread'] = 1
	path := if invalid { '/absolute' } else { 'src/main.rs' }
	mut task := get_settings(&state, SettingsLocation{ worktree_id: 9007199254740993, path: path }, 'language', key, mut h)
	assert h.log == ['main_thread']
	assert task.poll(mut h).state == .pending
	assert h.payloads.len == 0 && h.locations.len == 0
	mut ready := task.poll(mut h)
	assert ready.state == .ready && ready.take() == 'native serialized settings'
	h.assert_language_payload()
	if invalid {
		assert h.locations.len == 0
	} else {
		assert h.locations.len == 1
		assert h.locations[0].worktree_id == 9007199254740993 && h.locations[0].path == 'src/main.rs'
	}
	if value := key {
		assert h.keys == [value]
	} else {
		assert h.keys.len == 0
	}
}

fn test_settings_await_main_thread_preserve_optional_key_and_ignore_invalid_location() {
	for case in 0 .. 4 {
		counts := host_counts()
		key := if case == 0 {
			?string(none)
		} else if case == 1 {
			?string('')
		} else {
			?string('Rust')
		}
		language_settings_scope(&counts, key, case == 3)
		assert_host_released(&counts, 3)
	}
}

fn (mut h HostFixture) assert_lsp_payload(present bool) {
	assert h.payloads.len == 1
	payload := h.payloads.pop()
	match payload {
		LspSettings {
			if present {
				binary := if value := payload.binary {
					value.clone()
				} else {
					panic('missing binary')
				}
				path := if value := binary.path { value.clone() } else { '' }
				arguments := if value := binary.arguments { value.clone() } else { []string{} }
				environment := if value := binary.env { value.clone() } else { map[string]string{} }
				settings := if value := payload.settings { value.clone() } else { JsonValue{} }
				initialization := if value := payload.initialization_options {
					value.clone()
				} else {
					JsonValue{}
				}
				assert path == '/bin/lsp'
				assert arguments == ['--stdio']
				assert environment['X'] == '1'
				assert settings.encoded == '{"feature":true}'
				assert initialization.encoded == 'null'
			} else {
				assert payload.binary == none && payload.settings == none && payload.initialization_options == none
			}
		}
		else {
			assert false, 'wrong LSP payload'
		}
	}
}

fn lsp_settings_scope(counts &HostCounts, mode int) {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.lsp_absent = mode == 1
	key := if mode == 0 { ?string(none) } else { ?string('server') }
	mut task := get_settings(&state, none, 'lsp', key, mut h)
	assert task.poll(mut h).state == .ready
	h.assert_lsp_payload(mode == 2)
	assert ('lsp_settings:server' in h.log) == (mode != 0)
}

fn test_lsp_settings_default_missing_entry_and_complete_serialized_fields() {
	for mode in 0 .. 3 {
		counts := host_counts()
		lsp_settings_scope(&counts, mode)
		assert_host_released(&counts, 3)
	}
}

fn (mut h HostFixture) assert_context_payload(mode int) {
	assert h.payloads.len == 1, 'mode ${mode}, calls ${h.log}'
	payload := h.payloads.pop()
	match payload {
		ContextSettings {
			if mode == 0 || mode == 1 {
				command := if value := payload.command {
					value.clone()
				} else {
					panic('missing command')
				}
				path := if value := command.path { value.clone() } else { '' }
				arguments := if value := command.arguments { value.clone() } else { []string{} }
				environment := if value := command.env {
					value.clone()
				} else {
					map[string]string{}
				}
				if mode == 0 {
					assert path == '/bin/server'
				} else {
					assert command.path == none
				}
				assert arguments == ['--stdio']
				assert environment['TOKEN'] == 'native'
				assert payload.settings == none
			} else {
				assert payload.command == none
				settings := if value := payload.settings { value.clone() } else { JsonValue{} }
				assert settings.encoded == if mode == 2 { '{"extra":7}' } else { '{}' }
			}
		}
		else {
			assert false, 'wrong context server payload'
		}
	}
}

fn context_settings_scope(counts &HostCounts, mode int) {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.context_kind = if mode < 2 {
		ContextServerKind.stdio
	} else if mode == 5 {
		ContextServerKind.http
	} else {
		ContextServerKind.extension
	}
	h.path_absent = mode == 1
	h.context_absent = mode == 3
	key := if mode == 4 { ?string(none) } else { ?string('server') }
	mut task := get_settings(&state, none, 'context_servers', key, mut h)
	result := task.poll(mut h)
	if mode == 5 {
		assert result.state == .failed && result.message == 'remote context server settings not supported in 0.6.0'
		assert h.payloads.len == 0
	} else {
		assert result.state == .ready
		h.assert_context_payload(mode)
		assert ('default_context' in h.log) == (mode == 3 || mode == 4)
		assert ('context_settings:server' in h.log) == (mode != 4)
	}
}

fn test_context_settings_stdio_optional_path_extension_default_and_remote_failure() {
	for mode in 0 .. 6 {
		counts := host_counts()
		context_settings_scope(&counts, mode)
		assert_host_released(&counts, 3)
	}
}

fn settings_error_scope(counts &HostCounts, stage string) {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.failures[stage] = true
	mut task := get_settings(&state, none, if stage == 'unknown' { 'unknown' } else { 'language' }, none, mut h)
	result := task.poll(mut h)
	assert result.state == .failed
	assert result.message == match stage {
		'unknown' { 'Unknown settings category: unknown' }
		'serialize' { 'JSON serialization failed' }
		else { 'native debug failure' }
	}
}

fn pending_settings(counts &HostCounts) []WeakHandle {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.pending['main_thread'] = 5
	mut task := get_settings(&state, SettingsLocation{ worktree_id: 7, path: 'dir/file' }, 'language', 'Rust', mut h)
	assert task.poll(mut h).state == .pending
	assert h.payloads.len == 0
	return [state.native.downgrade(), task.entries[0].native.downgrade()]
}

fn test_settings_unknown_serialization_main_thread_errors_and_cancellation() {
	for stage in ['unknown', 'serialize', 'main_thread'] {
		counts := host_counts()
		settings_error_scope(&counts, stage.clone())
		assert_host_released(&counts, if stage == 'main_thread' { 2 } else { 3 })
	}
	counts := host_counts()
	weak := pending_settings(&counts)
	assert_host_released(&counts, 2)
	assert counts.cancelled.load() == 1
	for i in 0 .. weak.len {
		assert !host_weak_alive(&weak[i])
	}
}

fn download_scope(counts &HostCounts, format DownloadedFileType) {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.pending = {
		'create_dir':  1
		'writeable':   1
		'get':         1
		'read_all':    1
		'create_file': 1
		'extract_tar': 1
		'extract_zip': 1
	}
	mut task := download_file(&state, 'https://example.invalid/archive', 'bin/server', format, mut h)
	assert h.log == ['parse_url:https://example.invalid/archive', 'grant_download', 'work_dir',
		'directory:/extension/work', 'create_dir']
	assert task.poll(mut h).state == .pending
	assert task.stage == .directory
	assert task.poll(mut h).state == .pending
	assert task.stage == .destination
	assert task.poll(mut h).state == .pending
	assert task.stage == .response
	assert task.poll(mut h).state == .pending
	if format == .gzip_tar || format == .bzip2_tar {
		assert task.stage == .tar_bytes
		assert 'gzip_decoder' !in h.log && 'bzip2_decoder' !in h.log
		assert task.poll(mut h).state == .pending
		assert task.stage == .extract
	} else {
		assert task.stage == .extract
	}
	assert task.poll(mut h).state == .ready
	assert 'writeable:bin/server' in h.log
	assert 'get:https://example.invalid/archive:0:true' in h.log
	assert h.log.index('create_dir') < h.log.index('writeable')
	assert h.log.index('writeable') < h.log.index('get')
	assert h.log.index('get') < h.log.index('buffered_body')
	match format {
		.uncompressed {
			assert 'create_file:/resolved/bin/server' in h.log
			assert 'gzip_decoder' !in h.log && 'bzip2_decoder' !in h.log && 'archive' !in h.log
		}
		.gzip, .bzip2 {
			decoder := if format == .gzip { 'gzip_decoder' } else { 'bzip2_decoder' }
			assert h.log.index('buffered_body') < h.log.index(decoder)
			assert h.log.index(decoder) < h.log.index('create_file:/resolved/bin/server')
			assert 'read_all' !in h.log && 'archive' !in h.log
		}
		.gzip_tar, .bzip2_tar {
			decoder := if format == .gzip_tar { 'gzip_decoder' } else { 'bzip2_decoder' }
			assert h.log.index('read_all') < h.log.index('buffered_bytes:4')
			assert h.log.index('buffered_bytes:4') < h.log.index(decoder)
			assert h.log.index(decoder) < h.log.index('archive')
			assert h.log.index('archive') < h.log.index('extract_tar:/resolved/bin/server')
		}
		.zip {
			assert 'extract_zip:/resolved/bin/server' in h.log
			assert 'read_all' !in h.log && 'archive' !in h.log
		}
	}
}

fn download_expected(format DownloadedFileType) int {
	return match format {
		.uncompressed, .zip { 8 }
		.gzip, .bzip2 { 9 }
		.gzip_tar, .bzip2_tar { 12 }
	}
}

fn test_all_six_download_formats_preserve_stage_order_paths_and_streaming_vs_buffering() {
	for format in [DownloadedFileType.uncompressed, .gzip, .gzip_tar, .zip, .bzip2, .bzip2_tar] {
		counts := host_counts()
		download_scope(&counts, format)
		assert_host_released(&counts, download_expected(format))
		assert counts.cancelled.load() == 0
	}
}

fn download_error_scope(counts &HostCounts, stage string, format DownloadedFileType) {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.failures[stage] = true
	if stage == 'status' { h.http_status = 302 }
	mut task := download_file(&state, 'https://example.invalid/archive', 'bin/server', format, mut h)
	result := task.poll(mut h)
	assert result.state == .failed
	assert result.message == match stage {
		'parse_url' { 'URL parse failed' }
		'grant_download' { 'download capability denied' }
		'get' { 'downloading release: native debug failure' }
		'status' { 'download failed with status status 302' }
		'extract_zip' { 'unzipping "bin/server" archive: native debug failure' }
		else { 'native debug failure' }
	}
	if stage == 'parse_url' || stage == 'grant_download' {
		assert 'work_dir' !in h.log && 'create_dir' !in h.log && 'get' !in h.log
	}
	if stage == 'status' {
		assert 'buffered_body' !in h.log
	}
}

fn test_download_capabilities_each_async_failure_status_check_and_exact_error_contexts() {
	stages := ['parse_url', 'grant_download', 'create_dir', 'writeable', 'get', 'status', 'read_all',
		'extract_tar', 'extract_zip', 'create_file']
	expected := [1, 2, 3, 4, 5, 6, 8, 12, 8, 8]
	for i in 0 .. stages.len {
		counts := host_counts()
		format := if stages[i] == 'read_all' || stages[i] == 'extract_tar' {
			DownloadedFileType.gzip_tar
		} else if stages[i] == 'extract_zip' {
			DownloadedFileType.zip
		} else {
			DownloadedFileType.uncompressed
		}
		download_error_scope(&counts, stages[i].clone(), format)
		assert_host_released(&counts, expected[i])
		assert counts.cancelled.load() == 0
	}
}

fn pending_download(counts &HostCounts, stage string) []WeakHandle {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.pending[stage] = 3
	format := if stage == 'read_all' || stage == 'extract_tar' {
		DownloadedFileType.gzip_tar
	} else if stage == 'extract_zip' {
		DownloadedFileType.zip
	} else {
		DownloadedFileType.uncompressed
	}
	mut task := download_file(&state, 'https://example.invalid/archive', 'bin/server', format, mut h)
	assert task.poll(mut h).state == .pending
	mut weak := [state.native.downgrade()]
	if task.units.len > 0 { weak << task.units[0].native.downgrade() }
	if task.paths.len > 0 { weak << task.paths[0].native.downgrade() }
	if task.responses.len > 0 { weak << task.responses[0].native.downgrade() }
	if task.reads.len > 0 { weak << task.reads[0].native.downgrade() }
	if task.response_owners.len > 0 { weak << task.response_owners[0].downgrade() }
	for i in 0 .. weak.len {
		assert weak[i].host_alive()
	}
	return weak
}

fn test_download_cancellation_in_every_stage_releases_futures_readers_archives_and_state() {
	stages := ['create_dir', 'writeable', 'get', 'read_all', 'extract_tar', 'extract_zip', 'create_file']
	expected := [3, 4, 5, 8, 12, 8, 8]
	for i in 0 .. stages.len {
		counts := host_counts()
		weak := pending_download(&counts, stages[i].clone())
		assert_host_released(&counts, expected[i])
		assert counts.cancelled.load() == 1
		for j in 0 .. weak.len {
			assert !host_weak_alive(&weak[j])
		}
	}
}

fn executable_scope(counts &HostCounts, stage string) {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.pending = {
		'writeable':  1
		'executable': 1
	}
	if stage != '' { h.failures[stage] = true }
	mut task := make_file_executable(&state, 'bin/server', mut h)
	assert task.poll(mut h).state == .pending
	if stage == 'writeable' {
		failed := task.poll(mut h)
		assert failed.state == .trap && failed.message == 'native debug failure'
		assert 'executable:/resolved/bin/server' !in h.log
		return
	}
	assert task.poll(mut h).state == .pending
	result := task.poll(mut h)
	assert 'executable:/resolved/bin/server' in h.log
	if stage == 'executable' {
		assert result.state == .failed && result.message == 'setting permissions for path "/resolved/bin/server": native debug failure'
	} else {
		assert result.state == .ready
	}
}

fn pending_executable(counts &HostCounts, stage string) []WeakHandle {
	mut h := host_fixture(counts)
	state := host_state(counts)
	h.pending[stage] = 4
	mut task := make_file_executable(&state, 'bin/server', mut h)
	assert task.poll(mut h).state == .pending
	return if stage == 'writeable' {
		[state.native.downgrade(), task.paths[0].native.downgrade()]
	} else {
		[state.native.downgrade(), task.modes[0].native.downgrade()]
	}
}

fn test_executable_awaits_resolved_path_outer_error_and_permission_context_then_cancels_cleanly() {
	for stage in ['', 'writeable', 'executable'] {
		counts := host_counts()
		executable_scope(&counts, stage.clone())
		assert_host_released(&counts, if stage == 'writeable' { 2 } else { 3 })
	}
	for stage in ['writeable', 'executable'] {
		counts := host_counts()
		weak := pending_executable(&counts, stage.clone())
		assert_host_released(&counts, if stage == 'writeable' { 2 } else { 3 })
		assert counts.cancelled.load() == 1
		for i in 0 .. weak.len {
			assert !host_weak_alive(&weak[i])
		}
	}
}
