module lspstore

import json2

pub struct PathResolutionResult implements IClone {
pub mut:
	path ?ProjectPath
}

pub enum PathResolutionStage {
	canonicalize
	scan
	normalize
	canonicalize_root
	complete
}

pub struct PathResolutionOperation implements IClone {
pub mut:
	id             u64
	abs_path       string
	worktree_root  string
	canonical_path string
	worktree_id    u64
	relative_path  string
	stage          PathResolutionStage
	request_id     u64
	scan_requests  map[u64]u64
	scan_worktrees map[u64]Worktree
	result         PathResolutionResult
}

fn path_in_worktree(path string, worktree &Worktree) ?string {
	root := path_with_slashes(worktree.abs_path, worktree.path_style).trim_right('/')
	candidate := path_with_slashes(path, worktree.path_style)
	if candidate == root || (!worktree.case_sensitive && watcher_ascii_fold(candidate.clone()) == watcher_ascii_fold(root.clone())) {
		return ''
	}
	if candidate.starts_with(root + '/') { return candidate[root.len + 1..].clone() }
	if !worktree.case_sensitive && watcher_ascii_fold(candidate.clone()).starts_with(watcher_ascii_fold(root.clone()) + '/') {
		// Consume components rather than assuming case folding preserves byte length.
		root_parts := root.split('/')
		candidate_parts := candidate.split('/')
		if candidate_parts.len >= root_parts.len {
			return candidate_parts[root_parts.len..].join('/')
		}
	}
	return none
}

fn known_worktree_for_path(path string, cx &LspContext) ?ProjectPath {
	mut best := ?ProjectPath(none)
	mut longest := -1
	for id, worktree in cx.worktrees {
		if relative := path_in_worktree(path, worktree) {
			if worktree.abs_path.len > longest {
				longest = worktree.abs_path.len
				best = ProjectPath{ worktree_id: id, path: relative }
			}
		}
	}
	return best
}

pub fn find_worktree_for_lsp_path(abs_path string, mut cx LspContext) !u64 {
	if known := known_worktree_for_path(abs_path, cx) {
		return normalize_lsp_relative_path(known.worktree_id, abs_path, known.path, mut cx)
	}
	id := cx.allocate_id()
	request := cx.begin_request(0, 'fs.canonicalize', json2.encode(abs_path))
	cx.path_resolution_operations[id] = PathResolutionOperation{ id: id, abs_path: abs_path, stage: .canonicalize, request_id: request }
	return id
}

pub fn normalize_lsp_relative_path(worktree_id u64, abs_path string, relative_path string, mut cx LspContext) !u64 {
	worktree := cx.worktrees[worktree_id] or { return error('worktree is no longer present') }
	id := cx.allocate_id()
	mut operation := PathResolutionOperation{ id: id, worktree_id: worktree_id, abs_path: abs_path.clone(), worktree_root: worktree.abs_path.clone(), relative_path: relative_path.clone(), stage: .complete, result: PathResolutionResult{ path: ProjectPath{ worktree_id: worktree_id, path: relative_path.clone() } } }
	if worktree.is_local && !worktree.case_sensitive && relative_path != '' && relative_path !in worktree.entries {
		mut normalized := ''
		parts := relative_path.split('/')
		for index, component in parts {
			exact := if normalized == '' { component.clone() } else { normalized + '/' + component }
			if exact in worktree.entries {
				normalized = exact
				continue
			}
			mut matching := ?string(none)
			for entry_path, _ in worktree.entries {
				parent := if entry_path.contains('/') {
					entry_path.all_before_last('/')
				} else {
					''
				}
				if parent == normalized && watcher_ascii_fold(entry_path.all_after_last('/')) == watcher_ascii_fold(component) {
					matching = entry_path.clone()
					break
				}
			}
			if found := matching {
				normalized = found
				continue
			}
			operation.relative_path = if normalized == '' {
				parts[index..].join('/')
			} else {
				normalized + '/' + parts[index..].join('/')
			}
			operation.stage = .normalize
			operation.request_id = cx.begin_request(0, 'fs.canonicalize', json2.encode(abs_path))
			break
		}
		if operation.stage == .complete {
			operation.result.path = ProjectPath{ worktree_id: worktree_id, path: normalized }
		}
	}
	cx.path_resolution_operations[id] = operation
	return id
}

fn host_path(payload string) string { return json2.decode[string](payload) or { payload.clone() } }

pub fn resume_find_worktree_for_lsp_path(id u64, mut cx LspContext) !Pending[PathResolutionResult] {
	mut operation := cx.path_resolution_operations[id] or { return error('unknown path resolution operation') }
	for {
		match operation.stage {
			.complete { return Pending[PathResolutionResult]{ value: operation.result.clone() } }
			.canonicalize {
				response := cx.request_result(operation.request_id) or {
					operation.stage = .complete
					cx.path_resolution_operations[id] = operation
					return Pending[PathResolutionResult]{ value: PathResolutionResult{} }
				}
				payload := response.value or { return Pending[PathResolutionResult]{} }
				operation.canonical_path = host_path(payload)
				if known := known_worktree_for_path(operation.canonical_path.clone(), cx) {
					operation.result.path = known
					operation.stage = .complete
					cx.path_resolution_operations[id] = operation.clone()
					continue
				}
				for worktree_id, worktree in cx.worktrees {
					if worktree.is_local {
						operation.scan_worktrees[worktree_id] = worktree.clone()
						operation.scan_requests[worktree_id] = if worktree.scan_complete {
							u64(0)
						} else {
							cx.begin_request(worktree_id, 'worktree.scan_complete', '')
						}
					}
				}
				operation.stage = .scan
			}
			.scan {
				mut pending := false
				for worktree_id, request_id in operation.scan_requests.clone() {
					if request_id != 0 {
						response := cx.request_result(request_id) or {
							operation.scan_requests.delete(worktree_id)
							continue
						}
						if response.value == none {
							pending = true
							continue
						}
					}
					operation.scan_requests.delete(worktree_id)
					if saved := operation.scan_worktrees[worktree_id] {
						worktree := cx.worktrees[worktree_id] or { saved }
						for external, relative in worktree.external_paths {
							if operation.canonical_path == external || operation.canonical_path.starts_with(external.trim_right('/') + '/') {
								suffix := operation.canonical_path[external.trim_right('/').len..].trim_left('/')
								operation.result.path = ProjectPath{
									worktree_id: worktree_id
									path:        if suffix == '' {
										relative.clone()
									} else {
										relative.trim_right('/') + '/' + suffix
									}
								}
								operation.stage = .complete
								break
							}
						}
					}
					if operation.stage == .complete { break }
				}
				if operation.stage != .complete {
					if pending {
						cx.path_resolution_operations[id] = operation
						return Pending[PathResolutionResult]{}
					}
					operation.stage = .complete
				}
			}
			.normalize {
				response := cx.request_result(operation.request_id) or {
					operation.result.path = ProjectPath{ worktree_id: operation.worktree_id, path: operation.relative_path.clone() }
					operation.stage = .complete
					cx.path_resolution_operations[id] = operation.clone()
					continue
				}
				payload := response.value or { return Pending[PathResolutionResult]{} }
				operation.canonical_path = host_path(payload)
				operation.request_id = cx.begin_request(0, 'fs.canonicalize', json2.encode(operation.worktree_root.clone()))
				operation.stage = .canonicalize_root
			}
			.canonicalize_root {
				response := cx.request_result(operation.request_id) or {
					operation.result.path = ProjectPath{ worktree_id: operation.worktree_id, path: operation.relative_path.clone() }
					operation.stage = .complete
					cx.path_resolution_operations[id] = operation.clone()
					continue
				}
				payload := response.value or { return Pending[PathResolutionResult]{} }
				canonical_root := host_path(payload).trim_right('/\\')
				mut relative := operation.relative_path.clone()
				if operation.canonical_path == canonical_root {
					relative = ''
				} else if operation.canonical_path.starts_with(canonical_root + '/') || operation.canonical_path.starts_with(canonical_root + '\\') {
					candidate := operation.canonical_path[canonical_root.len + 1..].replace('\\', '/')
					if !candidate.split('/').any(it == '..') { relative = candidate }
				}
				operation.result.path = ProjectPath{ worktree_id: operation.worktree_id, path: relative }
				operation.stage = .complete
			}
		}
		cx.path_resolution_operations[id] = operation.clone()
	}
	return Pending[PathResolutionResult]{}
}

pub fn subscribe_to_binary_statuses(languages_id u64, store_id u64, mut cx LspContext) u64 {
	return cx.begin_request(languages_id, 'language_registry.subscribe_binary_statuses', json2.encode({
		'store_id': store_id.str()
	}))
}

pub fn (store &LspStore) handle_binary_status_update(source ?u64, name string, status BinaryStatus, mut cx LspContext) {
	if source_id := source {
		if source_id != store.id { return }
	} else if !store.should_forward_untagged_binary_status(name) {
		return
	}
	cx.emit('language_server_update', 0, {
		'name':    name
		'status':  status.kind.str()
		'message': status.error.clone()
		'binary':  'true'
	})
}
