// SPDX-License-Identifier: GPL-3.0-or-later
module headlessproject

import sync.stdatomic

__global (
	image_next_id u64 = 1
)

fn expand_tilde(host &Host, path &string) string {
	if *path == '~' { return host.home.clone() }
	if path.starts_with('~/') {
		return host.home + path[1..]
	}
	return path.clone()
}

fn join_path(host &Host, parent &string, child &string) string {
	return host.api.join_path(parent, child)
}

fn path_parent(host &Host, path &string) ?string { return host.api.path_parent(path) }

fn path_name(host &Host, path &string) ?string { return host.api.path_name(path) }

// We spawn this asynchronously, so that we can send the response back
// *before* `worktree_store.add()` can send out UpdateProject requests
// to the client about the new worktree.
//
// That lets the client manage the reference/handles of the newly-added
// worktree, before getting interrupted by an UpdateProject request.
//
// This fixes the problem of the client sending the AddWorktree request,
// headless project sending out a project update, client receiving it
// and immediately dropping the reference of the new client, causing it
// to be dropped on the headless project, and the client only then
// receiving a response to AddWorktree.
pub fn (project &HeadlessProject) handle_add_worktree(path_input string, visible bool) !AddWorktreeResponse {
	host := project.state.get().host.get()
	mut fs := project.service(.filesystem)
	defer { fs.drop() }
	path := expand_tilde(host, path_input)
	canonical := host.api.canonicalize(&fs, path) or {
		original := err.msg()
		parent := path_parent(host, path) or { return error('${path} does not exist: ${original}') }
		base := if parent == '' { host.home } else { parent }
		canonical_parent := host.api.canonicalize(&fs, base) or { return error('DevServerProjectPathDoesNotExist: path=${path}') }
		if name := path_name(host, path) {
			join_path(host, canonical_parent, name)
		} else {
			canonical_parent
		}
	}
	mut store := project.service(.worktree_store)
	defer { store.drop() }
	id := host.api.worktree_next_id(&store)
	worktree := host.api.create_worktree(&fs, canonical.clone(), visible, project.state.get().entry_counter.clone(), id)!
	info := host.api.worktree_info(&worktree)
	response := AddWorktreeResponse{ worktree_id: info.id, canonicalized_path: canonical, root_repo_common_dir: info.root_repo_common_dir, root_repo_is_linked_worktree: info.linked_worktree }
	host.api.detach(Job{
		kind:     .add_worktree
		hosts:    [project.state.get().host.clone()]
		projects: [project.clone()]
		entities: [
			store.clone(),
			worktree,
		]
	})
	return response
}

pub fn (project &HeadlessProject) handle_remove_worktree(id u64) {
	mut store := project.service(.worktree_store)
	defer { store.drop() }
	project.state.get().host.get().api.remove_worktree(&store, id)
}

fn (project &HeadlessProject) share_buffer(store &Entity, buffer &Entity) u64 {
	host := project.state.get().host.get()
	id := host.api.buffer_info(buffer).id
	task := host.api.transfer_buffer(store.clone(), buffer.clone(), remote_server_peer_id)
	host.api.detach(Job{ kind: .transfer_buffer, hosts: [project.state.get().host.clone()], tasks: [task] })
	return id
}

pub fn (project &HeadlessProject) handle_open_buffer_by_path(worktree_id u64, path_input string) !u64 {
	api := &project.state.get().host.get().api
	path := api.parse_relative_path(path_input)!
	mut store := project.service(.buffer_store)
	defer { store.drop() }
	mut buffer := api.open_buffer(&store, worktree_id, path)!
	defer { buffer.drop() }
	return project.share_buffer(&store, &buffer)
}

pub fn (project &HeadlessProject) handle_open_new_buffer() !u64 {
	mut store := project.service(.buffer_store)
	defer { store.drop() }
	mut buffer := project.state.get().host.get().api.new_buffer(&store, true)!
	defer { buffer.drop() }
	return project.share_buffer(&store, &buffer)
}

// 1MB chunks
pub fn (project &HeadlessProject) handle_open_image_by_path(worktree_id u64, path_input string, project_id u64) !u64 {
	api := &project.state.get().host.get().api
	path := api.parse_relative_path(path_input)!
	mut store := project.service(.worktree_store)
	defer { store.drop() }
	mut worktree := api.find_worktree(&store, worktree_id) or { return error('worktree not found') }
	defer { worktree.drop() }
	loaded := api.load_binary(&worktree, path)!
	id := stdatomic.fetch_add_u64(&image_next_id, 1)
	if id == 0 { panic('image id must be nonzero') }
	format := (api.guess_image_format(&loaded.content) or { 'unknown' }).to_lower()
	mut session := project.service(.session)
	defer { session.drop() }
	state := Message{ kind: .image_state, project_id: project_id, peer_id: remote_server_peer_id, id: id, file: loaded.file.clone(), content_size: u64(loaded.content.len), format: format }
	api.send(&session, &state)!
	for offset := 0; offset < loaded.content.len; offset += chunk_size {
		end := if offset + chunk_size < loaded.content.len {
			offset + chunk_size
		} else {
			loaded.content.len
		}
		message := Message{ kind: .image_chunk, project_id: project_id, peer_id: remote_server_peer_id, id: id, data: loaded.content[offset..end].clone() }
		api.send(&session, &message)!
	}
	return id
}

// 1MB chunks
pub fn (project &HeadlessProject) handle_download_file_by_path(worktree_id u64, path_input string, project_id u64, file_id u64) !u64 {
	api := &project.state.get().host.get().api
	api.log('debug', 'handle_download_file_by_path: received request: worktree_id=${worktree_id}, path=${path_input}, file_id=${file_id}')
	path := api.parse_relative_path(path_input)!
	api.log('debug', 'handle_download_file_by_path: worktree_id=${worktree_id}, path=${path}, file_id=${file_id}')
	mut store := project.service(.worktree_store)
	defer { store.drop() }
	mut worktree := api.find_worktree(&store, worktree_id) or { return error('worktree not found') }
	defer { worktree.drop() }
	loaded := api.load_binary(&worktree, path)!
	api.log('debug', 'handle_download_file_by_path: file loaded, content_size=${loaded.content.len}')
	api.log('debug', 'handle_download_file_by_path: using client-provided file_id=${file_id}')
	mut session := project.service(.session)
	defer { session.drop() }
	state := Message{ kind: .file_state, project_id: project_id, peer_id: remote_server_peer_id, id: file_id, file: loaded.file.clone(), content_size: u64(loaded.content.len) }
	api.log('debug', 'handle_download_file_by_path: sending State message')
	api.send(&session, &state)!
	count := (loaded.content.len + chunk_size - 1) / chunk_size
	api.log('debug', 'handle_download_file_by_path: sending ${count} chunks')
	for offset := 0; offset < loaded.content.len; offset += chunk_size {
		end := if offset + chunk_size < loaded.content.len {
			offset + chunk_size
		} else {
			loaded.content.len
		}
		api.log('trace', 'handle_download_file_by_path: sending chunk ${offset / chunk_size + 1}/${count}, size=${end - offset}')
		message := Message{ kind: .file_chunk, project_id: project_id, peer_id: remote_server_peer_id, id: file_id, data: loaded.content[offset..end].clone() }
		api.send(&session, &message)!
	}
	api.log('debug', 'handle_download_file_by_path: returning file_id=${file_id}')
	return file_id
}

pub fn (project &HeadlessProject) handle_trust_worktrees(values &[]ProtoTrust) ! {
	api := &project.state.get().host.get().api
	if !api.trusted_worktrees_available() { return error('missing trusted worktrees') }
	mut store := project.service(.worktree_store)
	defer { store.drop() }
	mut paths := []PathTrust{}
	for value in values { if path := api.decode_trust(value) { paths << path } }
	api.trust_worktrees(&store, paths)
}

pub fn (project &HeadlessProject) handle_restrict_worktrees(ids &[]u64) ! {
	api := &project.state.get().host.get().api
	if !api.trusted_worktrees_available() { return error('missing trusted worktrees') }
	mut store := project.service(.worktree_store)
	defer { store.drop() }
	mut paths := []PathTrust{}
	mut seen := map[u64]bool{}
	for id in ids {
		if *id !in seen {
			seen[*id] = true
			paths << PathTrust{ worktree_id: *id }
		}
	}
	api.restrict_worktrees(store.downgrade(), paths)
}

pub fn (project &HeadlessProject) handle_toggle_lsp_logs(server_id u64, log_type int, enabled bool, sender PeerId, original_sender ?PeerId) ! {
	api := &project.state.get().host.get().api
	if !api.log_store_available() { return error('lsp logs store is missing') }
	kind := match log_type {
		0 { LogKind.logs }
		1 { LogKind.trace }
		2 { LogKind.rpc }
		else { return error('invalid log type') }
	}
	mut lsp := project.service(.lsp_store)
	defer { lsp.drop() }
	api.toggle_logs(lsp.downgrade(), server_id, original_sender or { sender }, kind, enabled)
}

pub fn (project &HeadlessProject) handle_open_server_settings() !u64 {
	host := project.state.get().host.get()
	mut worktrees := project.service(.worktree_store)
	defer { worktrees.drop() }
	location := host.api.find_or_create_worktree(&worktrees, &host.settings_path, false)!
	defer { drop_owned(location) }
	mut store := project.service(.buffer_store)
	defer { store.drop() }
	mut buffer := host.api.open_buffer(&store, host.api.worktree_info(&location.worktree).id, location.path.clone())!
	defer { buffer.drop() }
	if host.api.buffer_info(&buffer).length == 0 {
		host.api.edit_buffer(&buffer, 0, 0, host.api.initial_settings_content())
	}
	return project.share_buffer(&store, &buffer)
}

pub fn (project &HeadlessProject) handle_list_remote_directory(path_input string, check_info bool) !DirectoryResponse {
	host := project.state.get().host.get()
	mut fs := project.service(.filesystem)
	defer { fs.drop() }
	path := expand_tilde(host, path_input)
	mut entries := []string{}
	mut entry_info := []bool{}
	for entry in host.api.read_dir(&fs, path)! {
		if name := path_name(host, entry) {
			entries << name
			if check_info { entry_info << host.api.is_dir(&fs, entry) }
		}
	}
	return DirectoryResponse{ entries: entries, entry_info: entry_info }
}

pub fn (project &HeadlessProject) handle_get_path_metadata(path_input string, canonicalize bool) !MetadataResponse {
	host := project.state.get().host.get()
	mut fs := project.service(.filesystem)
	defer { fs.drop() }
	expanded := expand_tilde(host, path_input)
	metadata := host.api.metadata(&fs, expanded)!
	mut is_dir := false
	mut exists := false
	if value := metadata.value {
		is_dir = value.is_dir
		exists = true
	}
	mut path := expanded
	if canonicalize && exists {
		path = host.api.canonicalize(&fs, path)!
		if !host.api.valid_utf8(path) { return error('canonical file path is not valid UTF-8') }
	}
	return MetadataResponse{ exists: exists, is_dir: is_dir, path: path }
}
