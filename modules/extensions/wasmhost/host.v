// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhost

import sync.arc
import modules.extensions.wasmhostv080 as api
import modules.extensions.wasmwit as wit

pub fn new_host(services HostServices, runtime Runtime, work_dir api.NativePath) WasmHost {
	return new_host_with_registry(services, runtime, work_dir, global_engines.get())
}

pub fn new_host_with_registry(services HostServices, runtime Runtime, work_dir api.NativePath, registry &EngineRegistry) WasmHost {
	engine := wasm_engine_with_registry(&services.executor, runtime, registry)
	main_thread := new_main_thread_worker(services.app.clone())
	main_thread_task := runtime.start_main_thread_loop(main_thread.downgrade())
	channel := runtime.release_channel(&services.app)
	capabilities := runtime.granted_capabilities(&services.app)
	return WasmHost{
		owner: arc.new(HostData{
			engine:               engine
			release_channel:      channel
			services:             services
			runtime:              runtime
			work_dir:             work_dir
			granted_capabilities: capabilities
			main_thread:          main_thread
			main_thread_task:     main_thread_task
		})
	}
}

pub fn (extension &WasmExtension) clone() WasmExtension {
	assert !extension.released
	return WasmExtension{ manifest_owner: extension.manifest_owner.clone(), work_dir_owner: extension.work_dir_owner.clone(), zed_api_version: extension.zed_api_version.clone(), worker: extension.worker.clone(), hosts: extension.hosts.clone(), task: extension.task.clone() }
}

pub fn (mut extension WasmExtension) drop() {
	if extension.released { return }
	extension.released = true
	extension.worker.close()
	extension.task.drop()
	extension.worker.owner.drop()
	extension.hosts = []WasmHost{}
	extension.manifest_owner.drop()
	extension.work_dir_owner.drop()
	extension.zed_api_version = wit.Version{}
}

pub fn (extension &WasmExtension) manifest() arc.Arc[ExtensionManifest] {
	return extension.manifest_owner.clone()
}

pub fn (extension &WasmExtension) work_dir() arc.Arc[api.NativePath] {
	return extension.work_dir_owner.clone()
}

pub fn (extension &WasmExtension) poll_worker() bool { return extension.worker.poll() }

pub fn (extension &WasmExtension) cancel_worker() { extension.worker.cancel() }

pub fn (state &WasmState) work_dir() api.NativePath {
	id := api.native_path(state.manifest.get().id.clone())
	return state.host.owner.get().services.paths.join(&state.host.owner.get().work_dir, &id)
}

pub fn (state &WasmState) extension_error(message string) api.Failure {
	manifest := state.manifest.get()
	return api.failure('from extension "${manifest.name}" version ${manifest.version}: ${message}')
}

pub fn (state &'a WasmState) ctx['a]() WasiCtxView['a] {
	return WasiCtxView['a]{ ctx: &state.wasi, table: &state.table }
}

fn contextual_failure(cause api.Failure, context string) api.Failure {
	mut owners := []api.Handle{}
	for i in 0 .. cause.native_errors.len { owners << cause.native_errors[i].clone() }
	return api.Failure{ display: '${context}: ${cause.display}', debug: '${context}: ${cause.debug}', native_errors: owners }
}

fn take_wit_error(mut result api.CallPoll[wit.Value]) api.Failure {
	if result.state == .trap {
		assert result.trap_errors.len == 1
		return result.trap_errors.pop()
	}
	assert result.state == .failed
	return api.failure(result.message.clone())
}

pub struct WasiBuildTask implements Owned {
mut:
	hosts       []WasmHost
	work_dir    api.NativePath
	create_jobs []api.Job[api.Unit]
	done        bool
}

pub fn (host &WasmHost) build_wasi_ctx(manifest &arc.Arc[ExtensionManifest]) WasiBuildTask {
	id := api.native_path(manifest.get().id.clone())
	path := host.owner.get().services.paths.join(&host.owner.get().work_dir, &id)
	job := host.owner.get().services.fs.create_dir(path.clone())
	return WasiBuildTask{ hosts: [host.clone()], work_dir: path, create_jobs: [job] }
}

pub fn (mut task WasiBuildTask) poll() api.NativePoll[api.Handle] {
	assert !task.done, 'polled completed WASI context builder'
	mut created := task.create_jobs[0].poll()
	if created.state == .pending { return api.native_pending[api.Handle]() }
	task.create_jobs = []api.Job[api.Unit]{}
	task.done = true
	if created.state == .failed {
		task.hosts = []WasmHost{}
		return api.native_failed[api.Handle](contextual_failure(created.take_error(), 'failed to create extension work dir'))
	}
	host := task.hosts[0].owner.get()
	sanitized := host.services.paths.sanitized(&task.work_dir)
	path := if host.services.paths.windows() {
		sanitized.replace('\\', '/')
	} else {
		sanitized.clone()
	}
	ctx := host.runtime.build_wasi(WasiConfig{
		inherit_stdio: true
		env:           [api.EnvVar{ key: 'PWD', value: path.clone() },
			api.EnvVar{ key: 'RUST_BACKTRACE', value: 'full' }]
		preopens:      [
			WasiPreopen{ host_path: path.clone(), guest_path: '.', read_write: true },
			WasiPreopen{ host_path: path.clone(), guest_path: path.clone(), read_write: true },
		]
	}) or {
		task.hosts = []WasmHost{}
		return api.native_failed[api.Handle](api.failure_from(err))
	}
	task.hosts = []WasmHost{}
	return api.native_ready[api.Handle](ctx)
}
