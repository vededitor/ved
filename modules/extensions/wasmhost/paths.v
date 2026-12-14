// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhost

import modules.extensions.wasmhostv080 as api

pub enum PathStage {
	work_dir
	existing_ancestor
}

pub struct WritablePathTask implements Owned {
mut:
	hosts              []WasmHost
	id                 string
	path               api.NativePath
	extension_work_dir api.NativePath
	existing           api.NativePath
	tail_components    []api.NativePath
	canonicalizing     []api.Job[api.NativePath]
	stage              PathStage
	done               bool
}

// Canonicalize the nearest existing ancestor to resolve any symlinks
// in the on-disk portion of the path. Components beyond that ancestor
// are re-appended, which lets this work for destinations that don't
// exist yet (e.g. nested directories created by tar extraction).
pub fn (host &WasmHost) writeable_path_from_extension(id &string, path &api.NativePath) WritablePathTask {
	job := host.owner.get().services.fs.canonicalize(host.owner.get().work_dir.clone())
	return WritablePathTask{ hosts: [host.clone()], id: id.clone(), path: path.clone(), canonicalizing: [job] }
}

pub fn (mut task WritablePathTask) poll() api.NativePoll[api.NativePath] {
	assert !task.done, 'polled completed writeable path'
	for {
		mut canonicalized := task.canonicalizing[0].poll()
		if canonicalized.state == .pending { return api.native_pending[api.NativePath]() }
		task.canonicalizing = []api.Job[api.NativePath]{}
		host := task.hosts[0].owner.get()
		if task.stage == .work_dir {
			if canonicalized.state == .failed {
				message := 'canonicalizing work dir ${host.services.paths.debug(&host.work_dir)}'
				task.done = true
				task.hosts = []WasmHost{}
				return api.native_failed[api.NativePath](contextual_failure(canonicalized.take_error(), message))
			}
			canonical_work_dir := canonicalized.take()
			id := api.native_path(task.id.clone())
			task.extension_work_dir = host.services.paths.join(&canonical_work_dir, &id)
			absolute := if host.services.paths.is_relative(&task.path) {
				host.services.paths.join(&task.extension_work_dir, &task.path)
			} else {
				task.path.clone()
			}
			normalized := host.services.paths.normalize_lexically(&absolute) or {
				message := 'path ${host.services.paths.debug(&task.path)} escapes its parent'
				task.done = true
				task.hosts = []WasmHost{}
				return api.native_failed[api.NativePath](api.failure(message))
			}
			task.existing = normalized
			task.stage = .existing_ancestor
			task.canonicalizing << host.services.fs.canonicalize(task.existing.clone())
			continue
		}
		if canonicalized.state == .failed {
			if file_name := host.services.paths.file_name(&task.existing) {
				task.tail_components << file_name
			}
			parent := host.services.paths.parent(&task.existing) or {
				message := 'cannot resolve path ${host.services.paths.debug(&task.path)}'
				task.done = true
				task.hosts = []WasmHost{}
				return api.native_failed[api.NativePath](api.failure(message))
			}
			task.existing = parent
			task.canonicalizing << host.services.fs.canonicalize(task.existing.clone())
			continue
		}
		mut resolved := canonicalized.take()
		for task.tail_components.len > 0 {
			component := task.tail_components.pop()
			resolved = host.services.paths.join(&resolved, &component)
		}
		task.done = true
		if !host.services.paths.starts_with(&resolved, &task.extension_work_dir) {
			message := 'cannot write to path ${host.services.paths.debug(&resolved)}'
			task.hosts = []WasmHost{}
			return api.native_failed[api.NativePath](api.failure(message))
		}
		task.hosts = []WasmHost{}
		return api.native_ready[api.NativePath](resolved)
	}
	return api.native_pending[api.NativePath]()
}
