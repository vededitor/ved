// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/extension_host/src/wasm_host.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module wasmhost

import sync.arc
import modules.extensions.wasmwit as wit
import modules.extensions.wasmhostv080 as api

// Imported manifests retain the full native manifest, including fields that
// this source file never inspects. The three projections must match that owner.
pub struct ExtensionManifest implements IClone {
pub:
	native  api.Handle @[required]
	id      string
	name    string
	version string
}

pub fn (manifest &ExtensionManifest) clone() ExtensionManifest {
	return ExtensionManifest{ native: manifest.native.clone(), id: manifest.id.clone(), name: manifest.name.clone(), version: manifest.version.clone() }
}

pub struct ExtensionCapability implements IClone {
pub:
	// The native capability includes all process, download, or npm constraints.
	native api.Handle @[required]
}

pub fn (capability &ExtensionCapability) clone() ExtensionCapability {
	return ExtensionCapability{ native: capability.native.clone() }
}

pub struct HostServices {
pub:
	fs           Filesystem @[required]
	paths        Paths      @[required]
	http_client  api.Handle @[required]
	node_runtime api.Handle @[required]
	proxy        api.Handle @[required]
	executor     api.Handle @[required]
	app          api.Handle @[required]
}

pub interface Filesystem {
	create_dir(path api.NativePath) api.Job[api.Unit]
	canonicalize(path api.NativePath) api.Job[api.NativePath]
	open_sync(path api.NativePath) api.Job[api.Handle]
	read_to_end(file &api.Handle) ![]u8
}

// std::path, util::paths, and SanitizedPath are external to this source file.
// These required operations preserve native path bytes and platform prefixes;
// starts_with compares components, never a string prefix.
pub interface Paths {
	join(base &api.NativePath, child &api.NativePath) api.NativePath
	is_relative(path &api.NativePath) bool
	normalize_lexically(path &api.NativePath) !api.NativePath
	file_name(path &api.NativePath) ?api.NativePath
	parent(path &api.NativePath) ?api.NativePath
	starts_with(path &api.NativePath, prefix &api.NativePath) bool
	sanitized(path &api.NativePath) string
	debug(path &api.NativePath) string
	windows() bool
}

pub struct WasmPayload {
pub:
	custom bool
	name   string
	data   []u8
}

pub struct ParserStep {
pub mut:
	values []WasmPayload
}

pub interface WasmParser {
	// Each next operation validates the same payload as wasmparser::parse_all.
	// None is only returned after the entire binary (including nested modules).
mut:
	next() !ParserStep
}

pub interface ParserFactory {
	parser(bytes arc.Arc[[]u8]) WasmParser
}

pub struct EngineConfig {
pub:
	component_model         bool = true
	incremental_compilation bool = true
	epoch_interruption      bool = true
}

pub struct CacheConfig {
pub:
	max_capacity u64
	weight       fn (u64, u64) u32 @[required]
}

pub interface CacheBackend {
	get(key &[]u8) ?[]u8
	insert(key []u8, value []u8)
}

pub struct IncrementalCompilationCache {
pub:
	cache CacheBackend @[required]
}

pub struct WasiPreopen implements IClone {
pub:
	host_path  string
	guest_path string
	read_write bool = true
}

pub struct WasiConfig implements IClone {
pub:
	inherit_stdio bool = true
	env           []api.EnvVar
	preopens      []WasiPreopen
}

pub struct StoreOwners {
pub:
	manifest           arc.Arc[ExtensionManifest] @[required]
	host               WasmHost                   @[required]
	ctx                api.Handle                 @[required]
	table              api.Handle                 @[required]
	capability_granter api.Handle                 @[required]
}

// Native GPUI, Tokio, Wasmtime, WASI, Moka and capability-granter entry points.
// All jobs own their requests and register executor wakes. Dropping a job
// cancels it and releases those owners. No method defaults to successful work.
pub interface Runtime {
	parser(bytes arc.Arc[[]u8]) WasmParser
	new_cache(config CacheConfig) CacheBackend
	new_engine(config EngineConfig, cache arc.Arc[IncrementalCompilationCache]) !api.Handle
	timer(executor api.Handle, milliseconds u64) api.Job[api.Unit]
	increment_epoch(engine &api.Handle)
	detach_epoch_task(executor api.Handle, ticker EpochTicker)
	spawn_compile(work CompileWork) api.Job[CompiledComponent]
	compile_component(engine &api.Handle, bytes &[]u8) !api.Handle
	spawn_load(work LoadWork) api.Job[LoadedExtension]
	build_wasi(config WasiConfig) !api.Handle
	new_resource_table() api.Handle
	new_capability_granter(capabilities []ExtensionCapability, manifest arc.Arc[ExtensionManifest]) api.Handle
	new_store(engine &api.Handle, owners StoreOwners) api.WasmState
	set_epoch_deadline(store &api.WasmState, ticks u64)
	epoch_deadline_async_yield_and_update(store &api.WasmState, ticks u64)
	new_bindings() wit.Bindings
	table_push(table &api.Handle, value api.Handle) !api.Resource
	set_status_source(store &api.WasmState, source ?u64)
	start_extension_loop(worker WeakExtensionWorker) api.Handle
	start_main_thread_loop(worker WeakMainThreadWorker) api.Handle
	wake_extension_task(task &api.Handle)
	wake_main_thread_task(task &api.Handle)
	release_channel(app &api.Handle) wit.ReleaseChannel
	granted_capabilities(app &api.Handle) []ExtensionCapability
}

pub struct WasmHost implements IClone {
mut:
	owner arc.Arc[HostData] @[required]
}

struct HostData {
	engine          api.Handle @[required]
	release_channel wit.ReleaseChannel
	services        HostServices @[required]
	runtime         Runtime      @[required]
	work_dir        api.NativePath
	/// The capabilities granted to extensions running on the host.
	granted_capabilities []ExtensionCapability
	main_thread          MainThreadWorker @[required]
	main_thread_task     api.Handle       @[required]
}

pub fn (host &WasmHost) clone() WasmHost { return WasmHost{ owner: host.owner.clone() } }

pub fn (host &'a WasmHost) engine['a]() &'a api.NativeLease {
	return host.owner.get().engine.lease()
}

pub fn (host &WasmHost) work_dir() api.NativePath { return host.owner.get().work_dir.clone() }

pub struct WasmState {
pub:
	manifest arc.Arc[ExtensionManifest] @[required]
pub mut:
	native api.WasmState @[required]
pub:
	table              api.Handle @[required]
	wasi               api.Handle @[required]
	host               WasmHost   @[required]
	capability_granter api.Handle @[required]
pub mut:
	language_server_status_source ?u64
}

// A view can only live as long as its Store owner. Mutating native WASI state
// requires the exclusive state borrow supplied to a serialized call body.
pub struct WasiCtxView['a] {
pub:
	ctx   &'a api.Handle
	table &'a api.Handle
}

pub struct WasmExtension implements IClone, Drop {
pub mut:
	zed_api_version wit.Version
mut:
	manifest_owner arc.Arc[ExtensionManifest] @[required]
	work_dir_owner arc.Arc[api.NativePath]    @[required]
	worker         ExtensionWorker            @[required]
	hosts          []WasmHost
	task           api.Handle @[required]
	released       bool
}

pub struct OptionalText {
pub mut:
	values []string
}

pub struct OptionalCodeLabel {
pub mut:
	values []api.NativeCodeLabel
}

pub struct OptionalConfiguration {
pub mut:
	values []api.NativeContextServerConfiguration
}

pub struct OptionalScenario {
pub mut:
	values []api.NativeDebugScenario
}

pub interface CallBody[T] {
mut:
	poll(mut extension wit.Extension, mut state WasmState, mut bindings wit.Bindings) api.NativePoll[T]
	cancel()
}

pub interface MainThreadBody[T] {
mut:
	poll(app &api.Handle) api.NativePoll[T]
	cancel()
}
