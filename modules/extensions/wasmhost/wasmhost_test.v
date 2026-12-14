// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhost

import sync.arc
import modules.extensions.wasmhostv080 as api
import modules.extensions.wasmwit as wit

const fixture = arc.new(Fixture{ data: FixtureData{}, jobs: JobRegistry{}, bundles: BundleRegistry{}, epochs: EpochRegistry{} })

struct Fixture {
	data    shared FixtureData
	jobs    shared JobRegistry
	bundles shared BundleRegistry
	epochs  shared EpochRegistry
}

struct ParserFixture implements IClone {
	custom bool
	name   string
	data   []u8
	error  string
}

struct CallRecord implements IClone {
	operation wit.Operation
	texts     []string
	resources []u32
	status    ?u64
	counts    []int
}

struct CacheEntry implements IClone {
	key   []u8
	value []u8
}

struct FixtureData {
mut:
	next_id           u64 = 100
	released          map[u64]int
	kinds             map[u64]string
	parser_steps      []ParserFixture
	parsed            int
	parsed_bytes      []u8
	compile_error     string
	initialize_error  string
	instantiate_error string
	guest_error       string
	trap_error        string
	error_operation   wit.Operation = .init_extension
	table_error       string
	read_error        string
	open_error        string
	create_error      string
	canonical_error   string
	call_pending      int = 1
	io_pending        int = 1
	load_pending      int = 1
	compile_pending   int = 1
	status            ?u64
	status_changes    []?u64
	calls             []CallRecord
	events            []string
	wasi_configs      []WasiConfig
	exists            map[string]bool
	symlinks          map[string]string
	canonical_calls   []string
	file_bytes        []u8
	cache_configs     []u64
	cache             []CacheEntry
	engines           int
	increments        int
	deadlines         []u64
	yields            []u64
	main_started      int
	extension_started int
	resource_ids      []u64
	caps_count        int
}

interface TestJob {
	job_id() u64
mut:
	dispose()
}

struct JobRegistry {
mut:
	items []TestJob
}

struct Bundle implements Drop {
	id u64
mut:
	handles []api.Handle
	stores  []StoreOwners
}

struct BundleRegistry {
mut:
	items []Bundle
}

struct EpochRegistry {
mut:
	tickers []EpochTicker
}

struct TypedJobData[T] {
mut:
	pending  int
	values   []T
	errors   []api.Failure
	compile  []CompileWork
	load     []LoadWork
	requests []wit.Request
	owners   []api.Handle
	done     bool
}

struct TypedJobOwner[T] implements Drop {
	data shared TypedJobData[T]
}

@[markused]
fn (mut owner TypedJobOwner[T]) drop[T]() { dispose_job_payload[T](&owner) }

fn dispose_job_payload[T](owner &TypedJobOwner[T]) {
	lock owner.data {
		for owner.data.values.len > 0 { drop_owned(owner.data.values.pop()) }
		owner.data.values = []T{}
		owner.data.errors = []api.Failure{}
		owner.data.compile = []CompileWork{}
		owner.data.load = []LoadWork{}
		owner.data.requests = []wit.Request{}
		owner.data.owners = []api.Handle{}
	}
}

struct TypedJob[T] implements Drop {
	id u64
mut:
	owner    arc.Arc[TypedJobOwner[T]] @[required]
	disposed bool
}

fn (job &TypedJob[T]) job_id[T]() u64 { return job.id }

@[markused]
fn (mut job TypedJob[T]) drop[T]() { job.dispose() }

fn (mut job TypedJob[T]) dispose[T]() {
	if job.disposed { return }
	job.disposed = true
	dispose_job_payload[T](job.owner.get())
	job.owner.drop()
}

fn native_handle(kind string) api.Handle {
	state := fixture.get()
	mut id := u64(0)
	lock state.data {
		id = state.data.next_id
		state.data.next_id++
		state.data.kinds[id] = kind
	}
	return api.handle(id, .state, release_native)
}

fn release_native(id u64) {
	state := fixture.get()
	lock state.data {
		state.data.released[id]++
	}
	mut removed_jobs := []TestJob{}
	mut retained_jobs := []TestJob{}
	lock state.jobs {
		for state.jobs.items.len > 0 {
			job := state.jobs.items.pop()
			if job.job_id() == id { removed_jobs << job } else { retained_jobs << job }
		}
		for retained_jobs.len > 0 { state.jobs.items << retained_jobs.pop() }
	}
	mut removed_bundles := []Bundle{}
	mut retained_bundles := []Bundle{}
	lock state.bundles {
		for state.bundles.items.len > 0 {
			bundle := state.bundles.items.pop()
			if bundle.id == id { removed_bundles << bundle } else { retained_bundles << bundle }
		}
		for retained_bundles.len > 0 { state.bundles.items << retained_bundles.pop() }
	}
	for removed_jobs.len > 0 {
		mut job := removed_jobs.pop()
		job.dispose()
	}
	removed_jobs = []TestJob{}
	for removed_bundles.len > 0 {
		mut bundle := removed_bundles.pop()
		bundle.drop()
	}
	removed_bundles = []Bundle{}
}

fn retain_bundle(handle &api.Handle, owners []api.Handle, stores []StoreOwners) {
	state := fixture.get()
	lock state.bundles {
		state.bundles.items << Bundle{ id: handle.id(), handles: owners, stores: stores }
	}
}

fn make_native_job[T](data TypedJobData[T]) api.Job[T] {
	handle := native_handle('job')
	owner := arc.new(TypedJobOwner[T]{ data: data })
	state := fixture.get()
	lock state.jobs {
		state.jobs.items << TypedJob[T]{ id: handle.id(), owner: owner }
	}
	return api.job[T](handle, poll_native_job[T])
}

fn lookup_job[T](id u64) arc.Arc[TypedJobOwner[T]] {
	state := fixture.get()
	rlock state.jobs {
		for i in 0 .. state.jobs.items.len {
			if state.jobs.items[i].job_id() == id {
				if state.jobs.items[i] is TypedJob[T] {
					return clone_job_owner[T](&state.jobs.items[i])
				}
			}
		}
	}
	panic('missing typed native job ${id}')
}

fn poll_native_job[T](handle &api.Handle) api.NativePoll[T] {
	mut owner := lookup_job[T](handle.id())
	defer { owner.drop() }
	state := owner.get()
	lock state.data {
		assert !state.data.done
		if state.data.pending > 0 {
			state.data.pending--
			return api.native_pending[T]()
		}
		if state.data.errors.len > 0 {
			state.data.done = true
			return api.native_failed[T](state.data.errors.pop())
		}
		$if T is CompiledComponent {
			if state.data.compile.len > 0 {
				compiled := state.data.compile[0].run() or {
					state.data.done = true
					return api.native_failed[T](api.failure_from(err))
				}
				state.data.done = true
				return api.native_ready[T](compiled)
			}
		}
		$if T is LoadedExtension {
			if state.data.load.len > 0 {
				result := state.data.load[0].poll()
				if result.state != .pending { state.data.done = true }
				return result
			}
		}
		assert state.data.values.len == 1
		state.data.done = true
		return api.native_ready[T](state.data.values.pop())
	}
}

fn ready_job[T](value T, pending int) api.Job[T] {
	return make_native_job[T](TypedJobData[T]{ pending: pending, values: [value] })
}

fn failed_job[T](message string, pending int) api.Job[T] {
	return make_native_job[T](TypedJobData[T]{ pending: pending, errors: [api.failure(message)] })
}

fn setup() {
	state := fixture.get()
	lock state.data {
		state.data.parser_steps = [ParserFixture{ custom: true, name: 'zed:api-version', data: [
			u8(0),
			0,
			0,
			8,
			0,
			0,
		] }]
		state.data.parsed = 0
		state.data.parsed_bytes = []u8{}
		state.data.compile_error = ''
		state.data.initialize_error = ''
		state.data.instantiate_error = ''
		state.data.guest_error = ''
		state.data.trap_error = ''
		state.data.table_error = ''
		state.data.read_error = ''
		state.data.open_error = ''
		state.data.create_error = ''
		state.data.canonical_error = ''
		state.data.error_operation = .init_extension
		state.data.status = none
		state.data.status_changes = []?u64{}
		state.data.calls = []CallRecord{}
		state.data.events = []string{}
		state.data.wasi_configs = []WasiConfig{}
		state.data.exists = {
			'/':                   true
			'/work':               true
			'/work/ext':           true
			'/work/ext/legit.txt': true
			'/outside':            true
			'/outside/secret.txt': true
		}
		state.data.symlinks = {
			'/work/ext/escape': '/outside'
		}
		state.data.canonical_calls = []string{}
		state.data.file_bytes = [u8(0), 97, 115, 109, 1, 0, 0, 0]
		state.data.call_pending = 1
		state.data.io_pending = 1
		state.data.compile_pending = 1
		state.data.load_pending = 1
		state.data.deadlines = []u64{}
		state.data.yields = []u64{}
		state.data.resource_ids = []u64{}
	}
}

struct TestRuntime {}

struct TestParser {
	bytes arc.Arc[[]u8] @[required]
	steps []ParserFixture
mut:
	index int
}

fn (_ TestRuntime) parser(bytes arc.Arc[[]u8]) WasmParser {
	state := fixture.get()
	lock state.data {
		state.data.parsed_bytes = bytes.get().clone()
		return TestParser{ bytes: bytes, steps: state.data.parser_steps.clone() }
	}
}

fn (mut parser TestParser) next() !ParserStep {
	state := fixture.get()
	lock state.data {
		state.data.parsed++
	}
	assert parser.bytes.get().len > 0
	if parser.index == parser.steps.len { return ParserStep{} }
	step := &parser.steps[parser.index]
	parser.index++
	if step.error != '' { return error(step.error.clone()) }
	return ParserStep{ values: [WasmPayload{ custom: step.custom, name: step.name.clone(), data: step.data.clone() }] }
}

struct TestCache {}

fn (_ TestRuntime) new_cache(config CacheConfig) CacheBackend {
	state := fixture.get()
	assert config.weight(3, 4) == 7
	assert config.weight(u64(0xffffffff), 1) == u32(0xffffffff)
	lock state.data {
		state.data.cache_configs << config.max_capacity
	}
	return TestCache{}
}

fn (_ TestCache) get(key &[]u8) ?[]u8 {
	state := fixture.get()
	rlock state.data {
		for entry in state.data.cache { if entry.key == *key { return entry.value.clone() } }
	}
	return none
}

fn (_ TestCache) insert(key []u8, value []u8) {
	state := fixture.get()
	lock state.data {
		for i in 0 .. state.data.cache.len {
			if state.data.cache[i].key == key {
				state.data.cache[i] = CacheEntry{ key: key, value: value }
				return
			}
		}
		state.data.cache << CacheEntry{ key: key, value: value }
	}
}

fn (_ TestRuntime) new_engine(config EngineConfig, cache arc.Arc[IncrementalCompilationCache]) !api.Handle {
	assert config.component_model && config.incremental_compilation && config.epoch_interruption
	assert cache.get().insert(&[u8(1)], [u8(2)])
	state := fixture.get()
	lock state.data {
		state.data.engines++
	}
	return native_handle('engine')
}

fn (_ TestRuntime) timer(executor api.Handle, milliseconds u64) api.Job[api.Unit] {
	assert milliseconds == 100
	return make_native_job[api.Unit](TypedJobData[api.Unit]{ pending: 1, values: [api.Unit{}], owners: [executor] })
}

fn (_ TestRuntime) increment_epoch(engine &api.Handle) {
	assert engine.id() > 0
	state := fixture.get()
	lock state.data {
		state.data.increments++
	}
}

fn (_ TestRuntime) detach_epoch_task(executor api.Handle, ticker EpochTicker) {
	assert executor.id() > 0
	state := fixture.get()
	lock state.epochs {
		state.epochs.tickers << ticker
	}
}

fn (_ TestRuntime) spawn_compile(work CompileWork) api.Job[CompiledComponent] {
	state := fixture.get()
	mut pending := 0
	lock state.data {
		state.data.events << 'background-compile'
		pending = state.data.compile_pending
	}
	return make_native_job[CompiledComponent](TypedJobData[CompiledComponent]{ pending: pending, compile: [work] })
}

fn (_ TestRuntime) compile_component(engine &api.Handle, bytes &[]u8) !api.Handle {
	assert engine.id() > 0 && bytes.len > 0
	state := fixture.get()
	lock state.data {
		state.data.events << 'compile-component'
		if state.data.compile_error != '' { return error(state.data.compile_error.clone()) }
	}
	return native_handle('component')
}

fn (_ TestRuntime) spawn_load(work LoadWork) api.Job[LoadedExtension] {
	state := fixture.get()
	mut pending := 0
	lock state.data {
		state.data.events << 'tokio-load'
		pending = state.data.load_pending
	}
	return make_native_job[LoadedExtension](TypedJobData[LoadedExtension]{ pending: pending, load: [work] })
}

fn (_ TestRuntime) build_wasi(config WasiConfig) !api.Handle {
	state := fixture.get()
	lock state.data {
		state.data.wasi_configs << config
	}
	return native_handle('wasi')
}

fn (_ TestRuntime) new_resource_table() api.Handle {
	handle := native_handle('table')
	retain_bundle(&handle, []api.Handle{}, []StoreOwners{})
	return handle
}

fn (_ TestRuntime) new_capability_granter(capabilities []ExtensionCapability, manifest arc.Arc[ExtensionManifest]) api.Handle {
	assert manifest.get().id == 'ext'
	state := fixture.get()
	lock state.data {
		state.data.caps_count = capabilities.len
	}
	handle := native_handle('granter')
	mut owners := []api.Handle{}
	for i in 0 .. capabilities.len { owners << capabilities[i].native.clone() }
	owners << manifest.get().native.clone()
	retain_bundle(&handle, owners, []StoreOwners{})
	return handle
}

fn (_ TestRuntime) new_store(engine &api.Handle, owners StoreOwners) api.WasmState {
	handle := native_handle('store')
	retain_bundle(&handle, [engine.clone()], [owners])
	return api.WasmState{ native: handle }
}

fn (_ TestRuntime) set_epoch_deadline(store &api.WasmState, ticks u64) {
	assert store.native.id() > 0
	state := fixture.get()
	lock state.data {
		state.data.deadlines << ticks
	}
}

fn (_ TestRuntime) epoch_deadline_async_yield_and_update(store &api.WasmState, ticks u64) {
	assert store.native.id() > 0
	state := fixture.get()
	lock state.data {
		state.data.yields << ticks
	}
}

fn (_ TestRuntime) new_bindings() wit.Bindings { return TestBindings{} }

fn (_ TestRuntime) table_push(table &api.Handle, value api.Handle) !api.Resource {
	state := fixture.get()
	lock state.data {
		if state.data.table_error != '' { return error(state.data.table_error.clone()) }
		state.data.resource_ids << value.id()
	}
	id := u32(value.id())
	lock state.bundles {
		for i in 0 .. state.bundles.items.len {
			if state.bundles.items[i].id == table.id() {
				state.bundles.items[i].handles << value
				return api.Resource{ id: id, ownership: .owned }
			}
		}
	}
	return error('missing native resource table')
}

fn (_ TestRuntime) set_status_source(store &api.WasmState, source ?u64) {
	assert store.native.id() > 0
	state := fixture.get()
	lock state.data {
		state.data.status = source
		state.data.status_changes << source
	}
}

fn (_ TestRuntime) start_extension_loop(worker WeakExtensionWorker) api.Handle {
	assert !worker.poll()
	state := fixture.get()
	lock state.data {
		state.data.events << 'tokio-loop'
		state.data.extension_started++
	}
	return native_handle('extension-task')
}

fn (_ TestRuntime) start_main_thread_loop(worker WeakMainThreadWorker) api.Handle {
	assert !worker.poll()
	state := fixture.get()
	lock state.data {
		state.data.main_started++
	}
	return native_handle('main-task')
}

fn (_ TestRuntime) release_channel(app &api.Handle) wit.ReleaseChannel {
	assert app.id() > 0
	return .dev
}

fn (_ TestRuntime) granted_capabilities(app &api.Handle) []ExtensionCapability {
	assert app.id() > 0
	return [ExtensionCapability{ native: native_handle('capability') }]
}

struct TestBindings {}

fn (mut _ TestBindings) new_linker(executor api.Handle) api.Handle {
	handle := native_handle('linker')
	retain_bundle(&handle, [executor], []StoreOwners{})
	return handle
}

fn (mut _ TestBindings) add_wasi(linker &api.Handle) ! {
	assert linker.id() > 0
}

fn (mut _ TestBindings) configure_linker(linker &api.Handle, level wit.ApiLevel) ! {
	assert linker.id() > 0
	assert level == .v0_8_0
}

fn (mut bindings TestBindings) linker_for(level wit.ApiLevel, executor &api.Handle) api.Handle {
	assert level == .v0_8_0
	return bindings.new_linker(executor.clone())
}

fn (mut _ TestBindings) begin_instantiate(level wit.ApiLevel, store api.Handle, component api.Handle, linker api.Handle) api.Job[api.Handle] {
	assert level == .v0_8_0
	state := fixture.get()
	mut failure := ''
	lock state.data {
		state.data.events << 'instantiate'
		failure = state.data.instantiate_error.clone()
	}
	if failure != '' {
		return make_native_job[api.Handle](TypedJobData[api.Handle]{ pending: 1, errors: [api.failure(failure)], owners: [
			store,
			component,
			linker,
		] })
	}
	return make_native_job[api.Handle](TypedJobData[api.Handle]{ pending: 1, values: [native_handle('instance')], owners: [
		store,
		component,
		linker,
	] })
}

fn capture_request(operation wit.Operation, request &wit.Request, status ?u64) CallRecord {
	mut texts := []string{}
	mut resources := []u32{}
	mut counts := []int{}
	match request {
		wit.InitRequest {}
		wit.LanguageRequest {
			texts = [request.server.clone(), request.language.clone(), request.target.clone()]
			resources << request.resource.id
		}
		wit.CompletionRequest {
			texts << request.server.clone()
			counts << request.completions.len
			for i in 0 .. request.completions.len { texts << request.completions[i].label.clone() }
		}
		wit.SymbolRequest {
			texts << request.server.clone()
			counts << request.symbols.len
			for i in 0 .. request.symbols.len { texts << request.symbols[i].name.clone() }
		}
		wit.SlashRequest {
			texts << request.command.name.clone()
			texts << request.arguments.clone()
			for i in 0 .. request.resources.len { resources << request.resources[i].id }
		}
		wit.ContextRequest {
			texts << request.server.clone()
			resources << request.project.id
		}
		wit.DocsRequest {
			texts = [request.provider.clone(), request.package_name.clone()]
			for i in 0 .. request.stores.len { resources << request.stores[i].id }
		}
		wit.DebugBinaryRequest {
			texts = [request.adapter.clone(), request.task.label.clone(), request.task.config.clone()]
			if path := request.path { texts << path.clone() }
			resources << request.resource.id
		}
		wit.DebugKindRequest { texts = [request.adapter.clone(), request.config.clone()] }
		wit.DebugConfigRequest {
			texts = [request.config.label.clone(), request.config.adapter.clone()]
		}
		wit.LocatorScenarioRequest {
			texts = [request.locator.clone(), request.task.label.clone(), request.label.clone(),
				request.adapter.clone()]
		}
		wit.LocatorRunRequest {
			texts = [request.locator.clone(), request.task.label.clone(), request.task.command.clone()]
		}
	}
	return CallRecord{ operation: operation, texts: texts, resources: resources, status: status, counts: counts }
}

fn (mut _ TestBindings) begin_call(level wit.ApiLevel, operation wit.Operation, instance api.Handle, store api.Handle, request wit.Request) api.Job[wit.GuestReply] {
	assert level == .v0_8_0
	state := fixture.get()
	mut status := ?u64(none)
	mut pending := 0
	mut guest_error := ''
	mut trap_error := ''
	lock state.data {
		status = state.data.status
		pending = state.data.call_pending
		if operation == .init_extension { trap_error = state.data.initialize_error.clone() }
		if operation == state.data.error_operation {
			guest_error = state.data.guest_error.clone()
			if state.data.trap_error != '' { trap_error = state.data.trap_error.clone() }
		}
	}
	record := capture_request(operation, &request, status)
	lock state.data {
		state.data.calls << record
	}
	if trap_error != '' {
		return make_native_job[wit.GuestReply](TypedJobData[wit.GuestReply]{ pending: pending, errors: [api.failure(trap_error)], owners: [
			instance,
			store,
		], requests: [request] })
	}
	reply := if guest_error != '' { wit.guest_error(guest_error) } else { fixture_reply(operation) }
	return make_native_job[wit.GuestReply](TypedJobData[wit.GuestReply]{ pending: pending, values: [reply], owners: [
		instance,
		store,
	], requests: [request] })
}

fn fixture_reply(operation wit.Operation) wit.GuestReply {
	return match operation {
		.init_extension, .index_docs { wit.reply(api.Unit{}) }
		.language_server_command, .context_server_command {
			wit.reply(wit.CommandValue{ value: api.Command{ command: '/bin/server'.clone(), args: ['--stdio'.clone()], env: [api.EnvVar{ key: 'KEY'.clone(), value: 'value'.clone() }] } })
		}
		.initialization_options, .workspace_configuration, .initialization_options_schema,
		.workspace_configuration_schema,
		.additional_initialization_options, .additional_workspace_configuration {
			wit.reply(wit.TextValue{ value: '{"enabled":true}'.clone() })
		}
		.labels_for_completions, .labels_for_symbols {
			wit.reply(wit.LabelsValue{
				values: [wit.OptionalLabel{}, wit.OptionalLabel{
					values: [api.CodeLabel{
						code:         'let value'.clone()
						filter_range: api.Range{ start: 4, end: 9 }
						spans:        [
							api.CodeLabelSpan(api.CodeRangeSpan{ range: api.Range{ start: 0, end: 3 } }),
							api.CodeLabelSpan(api.CodeLabelSpanLiteral{ text: ' x'.clone(), highlight_name: 'variable'.clone() }),
						]
					}]
				}]
			})
		}
		.complete_slash_argument {
			wit.reply(wit.ArgumentsValue{ values: [api.SlashCommandArgumentCompletion{ label: 'package'.clone(), new_text: 'serde'.clone(), run_command: true }] })
		}
		.run_slash_command {
			wit.reply(wit.SlashValue{ value: api.SlashCommandOutput{ text: 'docs'.clone(), sections: [api.SlashCommandOutputSection{ range: api.Range{ start: 0, end: 4 }, label: 'section'.clone() }] } })
		}
		.context_server_configuration {
			wit.reply(wit.ContextValue{ values: [api.ContextServerConfiguration{ installation_instructions: 'install'.clone(), settings_schema: '{"type":"object"}'.clone(), default_settings: '{}'.clone() }] })
		}
		.suggest_docs_packages {
			wit.reply(wit.PackagesValue{ values: ['one'.clone(), 'two'.clone()] })
		}
		.get_dap_binary {
			wit.reply(wit.DebugBinaryValue{
				value: api.DebugAdapterBinary{
					command:      'lldb'.clone()
					arguments:    ['--dap'.clone()]
					envs:         [api.EnvVar{ key: 'X'.clone(), value: '1'.clone() }]
					cwd:          '/work'.clone()
					connection:   api.TcpArguments{ host: api.IpAddress{ family: .ipv4, ipv4: [
						u8(127),
						0,
						0,
						1,
					]! }, port: 1234 }
					request_args: api.StartDebuggingRequestArguments{ configuration: '{"program":"a"}'.clone(), request: .launch }
				}
			})
		}
		.dap_request_kind { wit.reply(wit.DebugKindValue{ value: .attach }) }
		.dap_config_to_scenario {
			wit.reply(wit.GuestScenarioValue{ value: api.DebugScenario{ label: 'scenario'.clone(), adapter: 'adapter'.clone(), config: '{}'.clone(), build: api.BuildTaskByName{ name: 'build'.clone() } } })
		}
		.dap_locator_create_scenario {
			wit.reply(wit.GuestOptionalScenarioValue{ values: [api.DebugScenario{ label: 'located'.clone(), adapter: 'adapter'.clone(), config: '{}'.clone() }] })
		}
		.run_dap_locator {
			wit.reply(wit.GuestDebugRequestValue{ value: api.LaunchRequest{ program: 'binary'.clone(), cwd: '/work'.clone(), args: ['a'.clone()], envs: [api.EnvVar{ key: 'RUST_LOG'.clone(), value: 'debug'.clone() }] } })
		}
	}
}

fn (mut _ TestBindings) stringify_value(value &api.JsonValue) !string {
	if value.encoded == 'bad' { return error('invalid JSON') }
	return value.encoded.clone()
}

fn (mut _ TestBindings) debug_string(value &string) string { return '"${*value}"' }

fn (mut _ TestBindings) parse_json(text &string) !api.JsonValue {
	if *text == 'bad' { return error('invalid JSON') }
	return api.JsonValue{ encoded: text.clone() }
}

fn (mut _ TestBindings) stringify_json(value &api.JsonValue) string { return value.encoded.clone() }

fn (mut _ TestBindings) with_error_context(cause api.Failure, context string) api.Failure {
	return contextual_failure(cause, context)
}

struct TestPaths {
	windows_paths bool
}

fn (_ TestPaths) join(base &api.NativePath, child &api.NativePath) api.NativePath {
	left := base.bytes.bytestr()
	right := child.bytes.bytestr()
	if right.starts_with('/') { return child.clone() }
	if left == '/' { return api.native_path('/${right}') }
	return api.native_path('${left.trim_right('/')}/${right}')
}

fn (_ TestPaths) is_relative(path &api.NativePath) bool {
	return !path.bytes.bytestr().starts_with('/')
}

fn (_ TestPaths) normalize_lexically(path &api.NativePath) !api.NativePath {
	raw := path.bytes.bytestr()
	mut parts := []string{}
	for part in raw.split('/') {
		if part == '' || part == '.' { continue }
		if part == '..' {
			if parts.len == 0 { return error('above root') }
			parts.pop()
		} else {
			parts << part.clone()
		}
	}
	return api.native_path('/' + parts.join('/'))
}

fn (_ TestPaths) file_name(path &api.NativePath) ?api.NativePath {
	raw := path.bytes.bytestr().trim_right('/')
	if raw == '' { return none }
	return api.native_path(raw.all_after_last('/'))
}

fn (_ TestPaths) parent(path &api.NativePath) ?api.NativePath {
	raw := path.bytes.bytestr().trim_right('/')
	if raw == '' { return none }
	parent := raw.all_before_last('/')
	return api.native_path(if parent == '' { '/' } else { parent.clone() })
}

fn (_ TestPaths) starts_with(path &api.NativePath, prefix &api.NativePath) bool {
	left := path.bytes.bytestr()
	right := prefix.bytes.bytestr().trim_right('/')
	return left == right || left.starts_with(right + '/')
}

fn (paths TestPaths) sanitized(path &api.NativePath) string {
	text := path.bytes.bytestr()
	return if paths.windows_paths { text.replace('/', '\\') } else { text.clone() }
}

fn (_ TestPaths) debug(path &api.NativePath) string { return '"${path.bytes.bytestr()}"' }

fn (paths TestPaths) windows() bool { return paths.windows_paths }

struct TestFs {}

fn (_ TestFs) create_dir(path api.NativePath) api.Job[api.Unit] {
	state := fixture.get()
	mut failure := ''
	mut pending := 0
	lock state.data {
		failure = state.data.create_error.clone()
		pending = state.data.io_pending
		state.data.events << 'create-dir'
		if failure == '' { state.data.exists[path.bytes.bytestr()] = true }
	}
	if failure != '' { return failed_job[api.Unit](failure, pending) }
	return ready_job[api.Unit](api.Unit{}, pending)
}

fn (_ TestFs) canonicalize(path api.NativePath) api.Job[api.NativePath] {
	state := fixture.get()
	mut pending := 0
	mut resolved := path.bytes.bytestr().clone()
	mut failure := ''
	lock state.data {
		pending = state.data.io_pending
		state.data.canonical_calls << resolved.clone()
		failure = state.data.canonical_error.clone()
		if failure == '' {
			for _ in 0 .. 16 {
				mut changed := false
				for prefix, target in state.data.symlinks {
					if resolved == prefix || resolved.starts_with(prefix + '/') {
						resolved = target + resolved[prefix.len..]
						changed = true
						break
					}
				}
				if !changed { break }
			}
			if !state.data.exists[resolved] { failure = 'not found' }
		}
	}
	if failure != '' { return failed_job[api.NativePath](failure, pending) }
	return ready_job[api.NativePath](api.native_path(resolved), pending)
}

fn (_ TestFs) open_sync(path api.NativePath) api.Job[api.Handle] {
	assert path.bytes.bytestr().ends_with('/extension.wasm')
	state := fixture.get()
	mut pending := 0
	mut failure := ''
	lock state.data {
		pending = state.data.io_pending
		failure = state.data.open_error.clone()
		state.data.events << 'open-sync'
	}
	if failure != '' { return failed_job[api.Handle](failure, pending) }
	return ready_job[api.Handle](native_handle('file'), pending)
}

fn (_ TestFs) read_to_end(file &api.Handle) ![]u8 {
	state := fixture.get()
	lock state.data {
		assert state.data.released[file.id()] == 0
		state.data.events << 'read-to-end'
		if state.data.read_error != '' { return error(state.data.read_error.clone()) }
		return state.data.file_bytes.clone()
	}
}

fn fixture_host(registry &EngineRegistry, windows bool) WasmHost {
	return new_host_with_registry(HostServices{ fs: TestFs{}, paths: TestPaths{ windows_paths: windows }, http_client: native_handle('http'), node_runtime: native_handle('node'), proxy: native_handle('proxy'), executor: native_handle('executor'), app: native_handle('app') }, TestRuntime{}, api.native_path('/work'), registry)
}

fn fixture_manifest() arc.Arc[ExtensionManifest] {
	return arc.new(ExtensionManifest{ native: native_handle('manifest'), id: 'ext'.clone(), name: 'Example'.clone(), version: '1.2.3'.clone() })
}

fn load_fixture(host &WasmHost) WasmExtension {
	manifest := fixture_manifest()
	mut task := host.load_extension([u8(0), 97, 115, 109, 1, 0, 0, 0], &manifest)
	for _ in 0 .. 40 {
		mut result := task.poll()
		if result.state == .pending { continue }
		if result.state == .failed { panic(result.take_error().msg()) }
		return result.take()
	}
	panic('fixture load did not finish')
}

fn call_ready[T](extension &WasmExtension, task ExtensionCallTask[T]) T {
	mut owned := task
	for _ in 0 .. 20 {
		extension.poll_worker()
		mut result := owned.poll()
		if result.state == .pending { continue }
		if result.state == .failed { panic(result.take_error().msg()) }
		return result.take()
	}
	panic('fixture call did not finish')
}

fn call_failure[T](extension &WasmExtension, task ExtensionCallTask[T]) string {
	mut owned := task
	for _ in 0 .. 20 {
		extension.poll_worker()
		mut result := owned.poll()
		if result.state == .pending { continue }
		assert result.state == .failed
		return result.take_error().msg()
	}
	panic('fixture error call did not finish')
}

fn test_version_parser_exhausts_payloads_and_uses_last_custom_version() {
	setup()
	state := fixture.get()
	lock state.data {
		state.data.parser_steps = [
			ParserFixture{ custom: true, name: 'zed:api-version', data: [u8(0), 1, 0, 2, 0, 3] },
			ParserFixture{ custom: true, name: 'other', data: []u8{} },
			ParserFixture{ custom: true, name: 'zed:api-version', data: [u8(255), 255, 0, 8, 0,
				9] },
			ParserFixture{},
		]
	}
	runtime := Runtime(TestRuntime{})
	version := parse_fixture_version(&[u8(0), 97, 115, 109], &runtime) or { panic(err) }
	assert version.major == 65535 && version.minor == 8 && version.patch == 9
	rlock state.data {
		assert state.data.parsed == 5
		assert state.data.parsed_bytes == [u8(0), 97, 115, 109]
	}
	lock state.data {
		state.data.parser_steps << ParserFixture{ error: 'malformed trailing section' }
	}
	parse_fixture_version(&[u8(0)], &runtime) or {
		assert err.msg() == 'error parsing wasm extension: malformed trailing section'
		return
	}
	assert false
}

fn test_version_section_sizes_missing_and_early_error_precedence() {
	setup()
	state := fixture.get()
	runtime := Runtime(TestRuntime{})
	for size in [0, 1, 5, 7] {
		lock state.data {
			state.data.parser_steps = [
				ParserFixture{ custom: true, name: 'zed:api-version', data: []u8{len: size} },
				ParserFixture{ error: 'later error' },
			]
		}
		parse_fixture_version(&[u8(0)], &runtime) or {
			assert err.msg().starts_with('extension ext has invalid zed:api-version section:')
			continue
		}
		assert false
	}
	lock state.data {
		state.data.parser_steps = [ParserFixture{}]
	}
	parse_fixture_version(&[u8(0)], &runtime) or {
		assert err.msg() == 'extension ext has no zed:api-version section'
		return
	}
	assert false
}

fn test_loading_runs_compile_before_tokio_initialization_and_preserves_metadata() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	extension := load_fixture(&host)
	assert extension.zed_api_version.minor == 8
	assert extension.manifest().get().name == 'Example'
	assert extension.work_dir().get().bytes.bytestr() == '/work/ext'
	state := fixture.get()
	rlock state.data {
		assert state.data.events == ['background-compile', 'compile-component', 'tokio-load',
			'create-dir', 'instantiate', 'tokio-loop']
		assert state.data.deadlines == [u64(1)] && state.data.yields == [u64(1)]
		assert state.data.caps_count == 1
		assert state.data.calls.len == 1 && state.data.calls[0].operation == .init_extension
	}
}

fn test_wasi_stdio_environment_and_both_preopens_include_windows_sanitizing() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, true)
	extension := load_fixture(&host)
	assert extension.manifest().get().id == 'ext'
	state := fixture.get()
	rlock state.data {
		assert state.data.wasi_configs.len == 1
		config := &state.data.wasi_configs[0]
		assert config.inherit_stdio
		assert config.env[0].key == 'PWD' && config.env[0].value == '/work/ext'
		assert config.env[1].key == 'RUST_BACKTRACE' && config.env[1].value == 'full'
		assert config.preopens.len == 2
		assert config.preopens[0].host_path == '/work/ext' && config.preopens[0].guest_path == '.' && config.preopens[0].read_write
		assert config.preopens[1].host_path == '/work/ext' && config.preopens[1].guest_path == '/work/ext' && config.preopens[1].read_write
	}
}

fn resolve_path(host &WasmHost, path string) !api.NativePath {
	input := api.native_path(path)
	id := 'ext'
	mut task := host.writeable_path_from_extension(&id, &input)
	for _ in 0 .. 50 {
		mut result := task.poll()
		if result.state == .pending { continue }
		if result.state == .failed { return result.take_error() }
		return result.take()
	}
	return error('path resolution did not finish')
}

fn test_paths_resolve_missing_descendants_and_reject_symlinks_traversal_and_sibling_prefixes() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	for path in ['legit.txt', '/work/ext/legit.txt', 'new-dir/nested/binary', './sub/../new'] {
		resolved := resolve_path(&host, path.clone()) or { panic(err) }
		assert resolved.bytes.bytestr().starts_with('/work/ext/')
	}
	for path in ['/work/ext/escape/secret.txt', '/work/ext/../../outside/secret.txt',
		'escape/deep/nested/file.txt', '/work/extension/file', '../../../../../x'] {
		resolve_path(&host, path.clone()) or {
			assert err.msg().contains('cannot write to path') || err.msg().contains('escapes its parent')
			continue
		}
		assert false, path
	}
	state := fixture.get()
	rlock state.data {
		assert '/work/ext/new-dir/nested/binary' in state.data.canonical_calls
		assert '/work/ext/new-dir/nested' in state.data.canonical_calls
		assert '/work/ext/new-dir' in state.data.canonical_calls
		assert '/work/ext' in state.data.canonical_calls
	}
}

fn test_path_canonical_work_dir_errors_keep_context_and_aliases_use_canonical_root() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	state := fixture.get()
	lock state.data {
		state.data.symlinks['/work'] = '/canonical'
		state.data.exists['/canonical'] = true
		state.data.exists['/canonical/ext'] = true
	}
	resolved := resolve_path(&host, 'new/file') or { panic(err) }
	assert resolved.bytes.bytestr() == '/canonical/ext/new/file'
	lock state.data {
		state.data.canonical_error = 'permission denied'
	}
	resolve_path(&host, 'file') or {
		assert err.msg() == 'canonicalizing work dir "/work": permission denied'
		return
	}
	assert false
}

fn test_all_language_wrappers_convert_and_scope_installation_status() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	extension := load_fixture(&host)
	command := call_ready[api.NativeCommand](&extension, extension.language_server_command('server'.clone(), 'Rust'.clone(), native_handle('worktree'), 10))
	assert command.command.bytes.bytestr() == '/bin/server' && command.args == ['--stdio'] && command.env[0].value == 'value'
	options := call_ready[OptionalText](&extension, extension.language_server_initialization_options('server'.clone(), 'Rust'.clone(), native_handle('worktree'), 11))
	assert options.values == ['{"enabled":true}']
	call_ready[OptionalText](&extension, extension.language_server_workspace_configuration('server'.clone(), native_handle('worktree'), 12))
	call_ready[OptionalText](&extension, extension.language_server_initialization_options_schema('server'.clone(), native_handle('worktree'), 13))
	call_ready[OptionalText](&extension, extension.language_server_workspace_configuration_schema('server'.clone(), native_handle('worktree'), 14))
	call_ready[OptionalText](&extension, extension.language_server_additional_initialization_options('server'.clone(), 'target'.clone(), native_handle('worktree'), 15))
	call_ready[OptionalText](&extension, extension.language_server_additional_workspace_configuration('server'.clone(), 'target'.clone(), native_handle('worktree'), 16))
	state := fixture.get()
	rlock state.data {
		assert state.data.calls.len == 8 && state.data.resource_ids.len == 7
		assert state.data.calls[1].texts == ['server', 'Rust', '']
		assert state.data.calls[6].texts == ['server', '', 'target']
		assert state.data.status_changes.len == 14 && state.data.status == none
		for i in 0 .. 7 {
			assert state.data.calls[i + 1].status == ?u64(u64(10 + i))
			assert state.data.status_changes[2 * i + 1] == none
		}
	}
}

fn test_failed_calls_clear_status_and_preserve_schema_vs_extension_error_layers() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	extension := load_fixture(&host)
	state := fixture.get()
	lock state.data {
		state.data.error_operation = .language_server_command
		state.data.guest_error = 'bad command'
	}
	message := call_failure[api.NativeCommand](&extension, extension.language_server_command('server'.clone(), 'Rust'.clone(), native_handle('worktree'), 77))
	assert message == 'from extension "Example" version 1.2.3: bad command'
	call_ready[OptionalText](&extension, extension.language_server_workspace_configuration('server'.clone(), native_handle('worktree'), 78))
	lock state.data {
		assert state.data.status == none
		state.data.error_operation = .initialization_options_schema
		state.data.guest_error = 'schema failure'
	}
	assert call_failure[OptionalText](&extension, extension.language_server_initialization_options_schema('server'.clone(), native_handle('worktree'), 79)) == 'schema failure'
	lock state.data {
		state.data.guest_error = ''
		state.data.trap_error = 'native trap'
	}
	assert call_failure[OptionalText](&extension, extension.language_server_initialization_options_schema('server'.clone(), native_handle('worktree'), 80)) == 'native trap'
	rlock state.data {
		assert state.data.status == none
	}
}

fn test_labels_and_slash_commands_preserve_optional_labels_ranges_and_delegate_presence() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	extension := load_fixture(&host)
	labels := call_ready[[]OptionalCodeLabel](&extension, extension.labels_for_completions('server'.clone(), [api.NativeCompletion{ label: 'completion'.clone(), detail: 'detail'.clone(), kind: api.NativeCompletionKind{ tag: .other, other: 91 } }]))
	assert labels.len == 2 && labels[0].values.len == 0 && labels[1].values[0].code == 'let value'
	assert labels[1].values[0].filter_range.start == 4
	symbol_labels := call_ready[[]OptionalCodeLabel](&extension, extension.labels_for_symbols('server'.clone(), [api.NativeSymbol{ name: 'symbol'.clone(), kind: api.NativeSymbolKind{ tag: .function_ }, container_name: 'Container'.clone() }]))
	assert symbol_labels[1].values[0].spans.len == 2
	arguments := call_ready[[]api.NativeSlashCommandArgumentCompletion](&extension, extension.complete_slash_command_argument(api.NativeSlashCommand{ name: 'docs'.clone() }, ['ser'.clone()]))
	assert arguments[0].new_text == 'serde' && arguments[0].run_command
	for delegate in [false, true] {
		mut delegates := []api.Handle{}
		if delegate { delegates << native_handle('worktree') }
		output := call_ready[api.NativeSlashCommandOutput](&extension, extension.run_slash_command(api.NativeSlashCommand{ name: 'docs'.clone() }, ['serde'.clone()], delegates))
		assert output.text == 'docs' && output.sections[0].range.end == 4
	}
	state := fixture.get()
	rlock state.data {
		assert state.data.calls[1].texts == ['server', 'completion']
		assert state.data.calls[2].texts == ['server', 'symbol']
		assert state.data.calls[4].resources.len == 0 && state.data.calls[5].resources.len == 1
	}
}

fn test_context_configuration_options_and_json_conversion_errors() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	extension := load_fixture(&host)
	command := call_ready[api.NativeCommand](&extension, extension.context_server_command(arc.new('context'.clone()), native_handle('project')))
	assert command.command.bytes.bytestr() == '/bin/server'
	configuration := call_ready[OptionalConfiguration](&extension, extension.context_server_configuration(arc.new('context'.clone()), native_handle('project')))
	assert configuration.values[0].settings_schema.encoded == '{"type":"object"}'
	mut bindings := wit.Bindings(TestBindings{})
	none_value := wit.Value(wit.ContextValue{})
	missing := configuration_result(&none_value, mut bindings) or { panic(err) }
	assert missing.values.len == 0
	bad_value := wit.Value(wit.ContextValue{ values: [api.ContextServerConfiguration{ settings_schema: 'bad'.clone() }] })
	configuration_result(&bad_value, mut bindings) or {
		assert err.msg() == 'Failed to parse settings_schema: invalid JSON'
		return
	}
	assert false
}

fn test_documentation_and_all_debug_adapter_wrappers_keep_typed_payloads() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	extension := load_fixture(&host)
	packages := call_ready[[]string](&extension, extension.suggest_docs_packages(arc.new('docs'.clone())))
	assert packages == ['one', 'two']
	call_ready[api.Unit](&extension, extension.index_docs(arc.new('docs'.clone()), arc.new('one'.clone()), native_handle('kv-store')))
	binary := call_ready[api.NativeDebugAdapterBinary](&extension, extension.get_dap_binary(arc.new('lldb'.clone()), api.NativeDebugTaskDefinition{ label: 'debug'.clone(), adapter: 'lldb'.clone(), config: api.JsonValue{ encoded: '{}'.clone() } }, [api.native_path('/user/lldb')], native_handle('worktree')))
	assert binary.command == ?string('lldb') && binary.arguments == ['--dap'] && binary.envs['X'] == '1'
	assert binary.request_args.configuration.encoded == '{"program":"a"}'
	assert call_ready[api.NativeStartDebugRequest](&extension, extension.dap_request_kind(arc.new('lldb'.clone()), api.JsonValue{ encoded: '{}'.clone() })) == .attach
	scenario := call_ready[api.NativeDebugScenario](&extension, extension.dap_config_to_scenario(api.ZedDebugConfig{ label: 'debug'.clone(), adapter: 'lldb'.clone(), request: api.NativeAttachRequest{ process_id: u32(123) } }))
	assert scenario.label == 'scenario' && scenario.config.encoded == '{}'
	located := call_ready[OptionalScenario](&extension, extension.dap_locator_create_scenario('locator'.clone(), api.NativeBuildTaskTemplate{ label: 'build'.clone(), command: 'cargo'.clone(), args: ['build'.clone()] }, 'resolved'.clone(), 'lldb'.clone()))
	assert located.values.len == 1 && located.values[0].label == 'located'
	request := call_ready[api.NativeDebugRequest](&extension, extension.run_dap_locator('locator'.clone(), api.SpawnInTerminal{ label: 'build'.clone(), command: 'cargo'.clone(), args: ['build'.clone()], env: {
		'X': '1'.clone()
	}, cwd: api.native_path('/work') }))
	if request is api.NativeLaunchRequest {
		assert request.program == 'binary' && request.env['RUST_LOG'] == 'debug'
	} else {
		assert false
	}
	state := fixture.get()
	rlock state.data {
		assert state.data.calls[2].texts == ['docs', 'one']
		assert state.data.calls[3].texts == ['lldb', 'debug', '{}', '/user/lldb']
		assert state.data.calls[6].texts == ['locator', 'build', 'resolved', 'lldb']
		assert state.data.calls[7].texts == ['locator', 'build', 'cargo']
	}
}

fn load_failure(host &WasmHost) string {
	manifest := fixture_manifest()
	mut task := host.load_extension([u8(0), 1], &manifest)
	for _ in 0 .. 40 {
		mut result := task.poll()
		if result.state == .pending { continue }
		assert result.state == .failed
		return result.take_error().msg()
	}
	panic('failure load did not complete')
}

fn test_load_failure_contexts_at_compile_directory_instantiation_and_initialization() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	state := fixture.get()
	lock state.data {
		state.data.compile_error = 'compiler failed'
	}
	assert load_failure(&host) == 'failed to compile wasm component: compiler failed'
	lock state.data {
		state.data.compile_error = ''
		state.data.create_error = 'directory failed'
	}
	assert load_failure(&host) == 'failed to create extension work dir: directory failed'
	lock state.data {
		state.data.create_error = ''
		state.data.instantiate_error = 'link failed'
	}
	assert load_failure(&host) == 'failed to instantiate wasm extension: link failed'
	lock state.data {
		state.data.instantiate_error = ''
		state.data.initialize_error = 'init failed'
	}
	assert load_failure(&host) == 'failed to initialize wasm extension: init failed'
}

fn file_load_error(host &WasmHost) string {
	manifest := fixture_manifest()
	dir := api.native_path('/extensions/ext')
	mut task := load_extension_from_dir(&dir, &manifest, host.clone())
	for _ in 0 .. 50 {
		mut result := task.poll()
		if result.state == .pending { continue }
		assert result.state == .failed
		return result.take_error().msg()
	}
	panic('file failure did not complete')
}

fn test_file_loading_contexts_distinguish_open_read_and_host_loading() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	state := fixture.get()
	lock state.data {
		state.data.open_error = 'open failed'
	}
	assert file_load_error(&host) == 'opening wasm file, path: "/extensions/ext/extension.wasm": open failed'
	lock state.data {
		state.data.open_error = ''
		state.data.read_error = 'read failed'
	}
	assert file_load_error(&host) == 'reading wasm file, path: "/extensions/ext/extension.wasm": read failed'
	lock state.data {
		state.data.read_error = ''
		state.data.compile_error = 'bad component'
	}
	assert file_load_error(&host) == 'loading wasm extension: ext: failed to compile wasm component: bad component'
}

struct PendingNumber implements Drop {
	value int
mut:
	remaining int
	owners    []api.Handle
}

fn (mut body PendingNumber) poll(mut extension wit.Extension, mut state WasmState, mut _ wit.Bindings) api.NativePoll[int] {
	assert extension.native.id() > 0 && state.native.native.id() > 0
	if body.remaining > 0 {
		body.remaining--
		return api.native_pending[int]()
	}
	return api.native_ready[int](body.value)
}

fn test_serial_queue_cancellation_reports_receiver_error_and_releases_call_owners() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	extension := load_fixture(&host)
	owner := native_handle('call-owner')
	weak := owner.downgrade()
	mut first := extension.call[int](PendingNumber{ value: 1, remaining: 3, owners: [owner] })
	mut second := extension.call[int](PendingNumber{ value: 2 })
	assert !extension.poll_worker()
	assert first.poll().state == .pending && second.poll().state == .pending
	extension.cancel_worker()
	mut first_result := first.poll()
	mut second_result := second.poll()
	assert first_result.state == .failed
	assert first_result.take_error().msg() == 'wasm extension channel, extension Example (id ext)'
	assert second_result.take_error().msg() == 'wasm extension channel, extension Example (id ext)'
	assert !native_alive(&weak)
}

fn native_alive(weak &api.WeakHandle) bool {
	if owner := weak.upgrade() {
		release_owned_handle(owner)
		return true
	}
	return false
}

fn release_owned_handle(handle api.Handle) {
	mut owner := handle
	owner.drop()
}

fn test_extension_clone_drop_closes_channel_but_drains_accepted_calls() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	extension := load_fixture(&host)
	accepted := extension.call[int](PendingNumber{ value: 42, remaining: 1 })
	mut cloned := extension.clone()
	cloned.drop()
	assert call_ready[int](&extension, accepted) == 42
	assert call_failure[int](&extension, extension.call[int](PendingNumber{ value: 0 })) == 'wasm extension channel should not be closed yet, extension Example (id ext)'
}

struct MainNumber implements Drop {
	value int
mut:
	remaining int
	started   bool
	owners    []api.Handle
}

fn (mut body MainNumber) poll(app &api.Handle) api.NativePoll[int] {
	assert app.id() > 0
	if !body.started {
		state := fixture.get()
		lock state.data {
			state.data.events << 'main-${body.value}'
		}
		body.started = true
	}
	if body.remaining > 0 {
		body.remaining--
		return api.native_pending[int]()
	}
	return api.native_ready[int](body.value)
}

fn enqueue_main(extension &WasmExtension, value int, remaining int, owner api.Handle) MainThreadTask[int] {
	worker := extension.worker.owner.get()
	rlock worker.execution {
		return worker.execution.states[0].on_main_thread[int](MainNumber{ value: value, remaining: remaining, owners: [owner] })
	}
}

fn test_main_thread_calls_are_serial_and_return_owned_async_results() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	extension := load_fixture(&host)
	owner := native_handle('main-call')
	weak := owner.downgrade()
	mut first := enqueue_main(&extension, 11, 1, owner)
	mut second := enqueue_main(&extension, 22, 0, native_handle('main-call'))
	assert first.poll().state == .pending
	assert !host.poll_main_thread()
	assert native_alive(&weak)
	state := fixture.get()
	rlock state.data {
		assert 'main-11' in state.data.events && 'main-22' !in state.data.events
	}
	assert !host.poll_main_thread()
	mut first_result := first.poll()
	mut second_result := second.poll()
	assert first_result.take() == 11 && second_result.take() == 22
	assert !native_alive(&weak)
}

fn canceled_load_manifest(host &WasmHost) api.WeakHandle {
	manifest := fixture_manifest()
	weak := manifest.get().native.downgrade()
	mut task := host.load_extension([u8(0), 1], &manifest)
	assert task.poll().state == .pending
	return weak
}

fn test_pending_load_cancellation_releases_retained_manifest() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	weak := canceled_load_manifest(&host)
	assert !native_alive(&weak)
}

fn poll_epoch_tasks() {
	state := fixture.get()
	mut tickers := []EpochTicker{}
	lock state.epochs {
		for state.epochs.tickers.len > 0 { tickers << state.epochs.tickers.pop() }
	}
	mut pending := []EpochTicker{}
	for tickers.len > 0 {
		mut ticker := tickers.pop()
		if !ticker.poll(TestRuntime{}) { pending << ticker }
	}
	lock state.epochs {
		for pending.len > 0 { state.epochs.tickers << pending.pop() }
	}
}

fn scoped_engine() api.WeakHandle {
	registry := new_engine_registry()
	executor := native_handle('executor')
	first := wasm_engine_with_registry(&executor, TestRuntime{}, &registry)
	second := wasm_engine_with_registry(&executor, TestRuntime{}, &registry)
	assert first.id() == second.id()
	poll_epoch_tasks()
	poll_epoch_tasks()
	return first.downgrade()
}

fn test_engine_once_cache_bounds_and_epoch_weak_owner_release() {
	setup()
	state := fixture.get()
	mut before := 0
	rlock state.data {
		before = state.data.increments
	}
	weak := scoped_engine()
	assert !native_alive(&weak)
	poll_epoch_tasks()
	poll_epoch_tasks()
	rlock state.data {
		assert state.data.increments > before
		assert state.data.cache_configs.all(it == 32 * 1024 * 1024)
	}
	cache := new_incremental_compilation_cache(TestRuntime{})
	assert cache.insert(&[u8(17), 18], [u8(19), 20])
	mut bytes := cache.get(&[u8(17), 18]) or { panic('missing cached value') }
	bytes[0] = 99
	assert cache.get(&[u8(17), 18]) or { panic('missing cached value') } == [u8(19), 20]
	assert compilation_cache_weight(u64(0xffffffffffffffff), 1) == u32(0xffffffff)
}

fn parse_fixture_version(bytes &[]u8, runtime &Runtime) !wit.Version {
	id := 'ext'
	return parse_wasm_extension_version(&id, bytes, runtime)
}

fn clone_job_owner[U](job &TypedJob[U]) arc.Arc[TypedJobOwner[U]] {
	return job.owner.clone()
}

fn (_ TestRuntime) wake_extension_task(task &api.Handle) {
	assert task.id() > 0
}

fn (_ TestRuntime) wake_main_thread_task(task &api.Handle) {
	assert task.id() > 0
}

fn (mut body PendingNumber) drop() { body.owners = []api.Handle{} }

fn (mut body MainNumber) drop() { body.owners = []api.Handle{} }

fn (mut body PendingNumber) cancel() { body.drop() }

fn (mut body MainNumber) cancel() { body.drop() }

fn scoped_delegate_owner() api.WeakHandle {
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	extension := load_fixture(&host)
	delegate := native_handle('worktree-lifetime')
	weak := delegate.downgrade()
	call_ready[api.NativeCommand](&extension, extension.language_server_command('server'.clone(), 'Rust'.clone(), delegate, 70))
	assert native_alive(&weak)
	return weak
}

fn test_resource_table_retains_delegate_until_last_store_and_worker_owner_drops() {
	setup()
	weak := scoped_delegate_owner()
	if native_alive(&weak) { trace_native_owners() }
	assert !native_alive(&weak)
}

fn trace_native_owners() {
	state := fixture.get()
	mut minimum := u64(0)
	rlock state.data {
		for id, kind in state.data.kinds { if kind == 'worktree-lifetime' { minimum = id - 30 } }
	}
	rlock state.data {
		for id, kind in state.data.kinds {
			if id >= minimum { eprintln('${id} ${kind} released=${state.data.released[id]}') }
		}
	}
	rlock state.bundles {
		for i in 0 .. state.bundles.items.len {
			if state.bundles.items[i].id >= minimum {
				eprintln('bundle ${state.bundles.items[i].id} handles=${state.bundles.items[i].handles.len} stores=${state.bundles.items[i].stores.len}')
			}
		}
	}
}

fn shared_text_alive(weak &arc.Weak[string]) bool {
	if value := weak.upgrade() {
		mut owned := value
		owned.drop()
		return true
	}
	return false
}

fn test_pending_wit_call_retains_shared_text_and_cancel_releases_unstarted_delegate() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	extension := load_fixture(&host)
	provider := arc.new('shared-provider'.clone())
	weak_text := provider.downgrade()
	mut task := extension.suggest_docs_packages(provider)
	assert !extension.poll_worker()
	assert task.poll().state == .pending
	assert shared_text_alive(&weak_text)
	assert !extension.poll_worker()
	mut result := task.poll()
	assert result.take() == ['one', 'two']
	assert !shared_text_alive(&weak_text)
	delegate := native_handle('unstarted-worktree')
	weak_delegate := delegate.downgrade()
	mut canceled := extension.language_server_command('server'.clone(), 'Rust'.clone(), delegate, 71)
	extension.cancel_worker()
	mut canceled_result := canceled.poll()
	assert canceled_result.take_error().msg() == 'wasm extension channel, extension Example (id ext)'
	assert !native_alive(&weak_delegate)
}

fn (mut bundle Bundle) drop() {
	for bundle.handles.len > 0 { release_owned_handle(bundle.handles.pop()) }
	for bundle.stores.len > 0 { drop_owned(bundle.stores.pop()) }
	bundle.handles = []api.Handle{}
	bundle.stores = []StoreOwners{}
}

fn test_closed_extension_queue_drops_rejected_worktree_owner() {
	setup()
	registry := new_engine_registry()
	host := fixture_host(&registry, false)
	extension := load_fixture(&host)
	mut clone := extension.clone()
	clone.drop()
	delegate := native_handle('rejected-worktree')
	weak := delegate.downgrade()
	mut task := extension.language_server_command('server'.clone(), 'Rust'.clone(), delegate, 90)
	mut result := task.poll()
	assert result.take_error().msg() == 'wasm extension channel should not be closed yet, extension Example (id ext)'
	assert !native_alive(&weak)
}
