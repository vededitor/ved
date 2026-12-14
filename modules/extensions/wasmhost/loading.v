// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhost

import sync.arc
import modules.extensions.wasmhostv080 as api
import modules.extensions.wasmwit as wit

pub struct CompileWork implements Owned {
pub:
	host        WasmHost @[required]
	manifest_id string
	wasm_bytes  []u8
}

pub struct CompiledComponent {
pub:
	version wit.Version
pub mut:
	components []api.Handle
}

// The required background-executor adapter runs this CPU-bound entry point.
pub fn (work &CompileWork) run() !CompiledComponent {
	host := work.host.owner.get()
	version := parse_wasm_extension_version(&work.manifest_id, &work.wasm_bytes, &host.runtime)!
	component := host.runtime.compile_component(&host.engine, &work.wasm_bytes) or {
		return contextual_failure(api.failure_from(err), 'failed to compile wasm component')
	}
	return CompiledComponent{ version: version, components: [component] }
}

pub enum LoadStage {
	wasi
	instantiate
	initialize
}

pub struct LoadWork implements Owned {
mut:
	host           WasmHost                   @[required]
	manifest       arc.Arc[ExtensionManifest] @[required]
	version        wit.Version
	components     []api.Handle
	stage          LoadStage
	wasi           []WasiBuildTask
	states         []WasmState
	bindings       []wit.Bindings
	instantiation  []wit.InstantiateTask
	extensions     []wit.Extension
	initialization []wit.CallTask
	done           bool
}

pub struct LoadedExtension {
pub:
	manifest arc.Arc[ExtensionManifest] @[required]
	work_dir api.NativePath
	version  wit.Version
pub mut:
	states     []WasmState
	bindings   []wit.Bindings
	extensions []wit.Extension
}

// Every poll of this owned continuation runs on Tokio; the load adapter must
// not poll it from the CPU executor. Its Store and component remain live even
// while instantiate_async or init_extension is suspended.
pub fn (mut work LoadWork) poll() api.NativePoll[LoadedExtension] {
	assert !work.done, 'polled completed extension load'
	for {
		match work.stage {
			.wasi {
				if work.wasi.len == 0 { work.wasi << work.host.build_wasi_ctx(&work.manifest) }
				mut ctx := work.wasi[0].poll()
				if ctx.state == .pending { return api.native_pending[LoadedExtension]() }
				work.wasi = []WasiBuildTask{}
				if ctx.state == .failed {
					work.done = true
					return api.native_failed[LoadedExtension](ctx.take_error())
				}
				wasi := ctx.take()
				host := work.host.owner.get()
				table := host.runtime.new_resource_table()
				granter := host.runtime.new_capability_granter(host.granted_capabilities.clone(), work.manifest.clone())
				native := host.runtime.new_store(&host.engine, StoreOwners{ manifest: work.manifest.clone(), host: work.host.clone(), ctx: wasi.clone(), table: table.clone(), capability_granter: granter.clone() })
				host.runtime.set_epoch_deadline(&native, 1)
				host.runtime.epoch_deadline_async_yield_and_update(&native, 1)
				work.states << WasmState{ manifest: work.manifest.clone(), native: native, table: table, wasi: wasi, host: work.host.clone(), capability_granter: granter }
				work.bindings << host.runtime.new_bindings()
				work.instantiation << wit.instantiate_async(&host.services.executor, mut work.states[0].native, host.release_channel, work.version.clone(), &work.components[0], mut work.bindings[0])
				work.stage = .instantiate
			}
			.instantiate {
				mut instance := work.instantiation[0].poll(mut work.bindings[0])
				if instance.state == .pending { return api.native_pending[LoadedExtension]() }
				work.instantiation = []wit.InstantiateTask{}
				if instance.state == .failed {
					work.done = true
					return api.native_failed[LoadedExtension](instance.take_error())
				}
				work.extensions << instance.take()
				work.initialization << work.extensions[0].call_init_extension(mut work.states[0].native, mut work.bindings[0])
				work.stage = .initialize
			}
			.initialize {
				mut initialized := work.initialization[0].poll(mut work.bindings[0])
				if initialized.state == .pending { return api.native_pending[LoadedExtension]() }
				work.initialization = []wit.CallTask{}
				work.done = true
				if initialized.state != .ready {
					return api.native_failed[LoadedExtension](contextual_failure(take_wit_error(mut initialized), 'failed to initialize wasm extension'))
				}
				work.components = []api.Handle{}
				work_dir := work.states[0].work_dir()
				return api.native_ready[LoadedExtension](LoadedExtension{
					manifest:   work.manifest.clone()
					work_dir:   work_dir
					version:    work.version.clone()
					states:     [work.states.pop()]
					bindings:   [work.bindings.pop()]
					extensions: [work.extensions.pop()]
				})
			}
		}
	}
	return api.native_pending[LoadedExtension]()
}

pub struct LoadExtensionTask implements Owned {
mut:
	hosts     []WasmHost
	manifests []arc.Arc[ExtensionManifest]
	compiling []api.Job[CompiledComponent]
	loading   []api.Job[LoadedExtension]
	done      bool
}

// Parse version and compile component on gpui's background executor.
// These are cpu-bound operations that don't require a tokio runtime.
// Store will yield after 1 tick, and get a new deadline of 1 tick after each yield.
// Run wasi-dependent operations on tokio.
// wasmtime_wasi internally uses tokio for I/O operations.
// Run the extension message loop on tokio since extension
// calls may invoke wasi functions that require a tokio runtime.
pub fn (host &WasmHost) load_extension(wasm_bytes []u8, manifest &arc.Arc[ExtensionManifest]) LoadExtensionTask {
	work := CompileWork{ host: host.clone(), manifest_id: manifest.get().id.clone(), wasm_bytes: wasm_bytes }
	compile_task := host.owner.get().runtime.spawn_compile(work)
	return LoadExtensionTask{ hosts: [host.clone()], manifests: [manifest.clone()], compiling: [compile_task] }
}

pub fn (mut task LoadExtensionTask) poll() api.NativePoll[WasmExtension] {
	assert !task.done, 'polled completed extension load task'
	if task.compiling.len > 0 {
		mut result := task.compiling[0].poll()
		if result.state == .pending { return api.native_pending[WasmExtension]() }
		task.compiling = []api.Job[CompiledComponent]{}
		if result.state == .failed {
			task.done = true
			task.hosts = []WasmHost{}
			task.manifests = []arc.Arc[ExtensionManifest]{}
			return api.native_failed[WasmExtension](result.take_error())
		}
		mut compiled := result.take()
		assert compiled.components.len == 1
		work := LoadWork{ host: task.hosts[0].clone(), manifest: task.manifests[0].clone(), version: compiled.version.clone(), components: [compiled.components.pop()] }
		task.loading << task.hosts[0].owner.get().runtime.spawn_load(work)
	}
	mut loaded := task.loading[0].poll()
	if loaded.state == .pending { return api.native_pending[WasmExtension]() }
	task.loading = []api.Job[LoadedExtension]{}
	task.done = true
	if loaded.state == .failed {
		task.hosts = []WasmHost{}
		task.manifests = []arc.Arc[ExtensionManifest]{}
		return api.native_failed[WasmExtension](loaded.take_error())
	}
	extension := start_loaded_extension(loaded.take())
	task.hosts = []WasmHost{}
	task.manifests = []arc.Arc[ExtensionManifest]{}
	return api.native_ready[WasmExtension](extension)
}

fn start_loaded_extension(loaded LoadedExtension) WasmExtension {
	mut owned := loaded
	assert owned.states.len == 1 && owned.extensions.len == 1 && owned.bindings.len == 1
	host := owned.states[0].host.clone()
	worker := ExtensionWorker{
		owner: arc.new(SharedExtensionWorker{
			inbox:     arc.new(ExtensionInbox{ data: ExtensionQueue{} })
			execution: ExtensionExecution{ states: [owned.states.pop()], extensions: [owned.extensions.pop()], bindings: [owned.bindings.pop()] }
		})
	}
	task := host.owner.get().runtime.start_extension_loop(worker.downgrade())
	return WasmExtension{ manifest_owner: owned.manifest.clone(), work_dir_owner: arc.new(owned.work_dir.clone()), zed_api_version: owned.version.clone(), worker: worker, hosts: [host], task: task }
}

pub struct FileLoadTask implements Owned {
mut:
	hosts     []WasmHost
	manifests []arc.Arc[ExtensionManifest]
	path      api.NativePath
	opening   []api.Job[api.Handle]
	loading   []LoadExtensionTask
	done      bool
}

pub fn load_extension_from_dir(extension_dir &api.NativePath, manifest &arc.Arc[ExtensionManifest], host WasmHost) FileLoadTask {
	filename := api.native_path('extension.wasm')
	path := host.owner.get().services.paths.join(extension_dir, &filename)
	job := host.owner.get().services.fs.open_sync(path.clone())
	return FileLoadTask{ hosts: [host], manifests: [manifest.clone()], path: path, opening: [job] }
}

pub fn (mut task FileLoadTask) poll() api.NativePoll[WasmExtension] {
	assert !task.done, 'polled completed extension file load'
	if task.opening.len > 0 {
		mut opened := task.opening[0].poll()
		if opened.state == .pending { return api.native_pending[WasmExtension]() }
		task.opening = []api.Job[api.Handle]{}
		path := task.hosts[0].owner.get().services.paths.debug(&task.path)
		if opened.state == .failed {
			task.done = true
			task.hosts = []WasmHost{}
			task.manifests = []arc.Arc[ExtensionManifest]{}
			return api.native_failed[WasmExtension](contextual_failure(opened.take_error(), 'opening wasm file, path: ${path}'))
		}
		file := opened.take()
		bytes := task.hosts[0].owner.get().services.fs.read_to_end(&file) or {
			task.done = true
			task.hosts = []WasmHost{}
			task.manifests = []arc.Arc[ExtensionManifest]{}
			return api.native_failed[WasmExtension](contextual_failure(api.failure_from(err), 'reading wasm file, path: ${path}'))
		}
		task.loading << task.hosts[0].load_extension(bytes, &task.manifests[0])
	}
	mut loaded := task.loading[0].poll()
	if loaded.state == .pending { return api.native_pending[WasmExtension]() }
	task.loading = []LoadExtensionTask{}
	task.done = true
	id := task.manifests[0].get().id.clone()
	task.hosts = []WasmHost{}
	task.manifests = []arc.Arc[ExtensionManifest]{}
	if loaded.state == .failed {
		return api.native_failed[WasmExtension](contextual_failure(loaded.take_error(), 'loading wasm extension: ${id}'))
	}
	return api.native_ready[WasmExtension](loaded.take())
}
