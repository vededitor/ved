// SPDX-License-Identifier: GPL-3.0-or-later
module lspcore

import x.json2

fn sorted_uris(values []string) []string {
	mut values_owned := values
	values_owned.sort()
	mut result := []string{}
	for i in 0 .. values_owned.len {
		if result.len == 0 || result[result.len - 1] != values_owned[i] {
			result << values_owned[i].clone()
		}
	}
	return result
}

fn notify_workspace_change(server &LanguageServer, added []WorkspaceFolder, removed []WorkspaceFolder) {
	params := '{"event":{"added":${json2.encode(added)},"removed":${json2.encode(removed)}}}'
	server.notify('workspace/didChangeWorkspaceFolders', json_payload(params)) or { drop_owned(err) }
}

pub fn (server &LanguageServer) add_workspace_folder(uri string) {
	capabilities := server.capabilities()
	if capabilities.workspace_change_notifications !in [.enabled, .registration_id] { return }
	if server.folders.len == 0 { return }
	mut guard := write_recover(&server.folders[0])
	mut folders := unsafe { guard.get() }
	is_new := uri !in folders.uris
	if is_new {
		folders.uris << uri.clone()
		folders.uris.sort()
	}
	release_guard(guard)
	if is_new {
		notify_workspace_change(server, [workspace_folder_for_uri(uri, &server.platform)], []WorkspaceFolder{})
	}
}

pub fn (server &LanguageServer) remove_workspace_folder(uri string) {
	capabilities := server.capabilities()
	// The pinned source intentionally has the opposite predicate to add: only
	// an explicit false change-notifications capability permits this removal.
	if capabilities.workspace_change_notifications != .disabled { return }
	if server.folders.len == 0 { return }
	mut guard := write_recover(&server.folders[0])
	mut folders := unsafe { guard.get() }
	mut kept := []string{}
	mut removed := false
	for folders.uris.len > 0 {
		value := folders.uris.pop()
		if value == uri {
			removed = true
			drop_owned(value)
		} else {
			kept << value
		}
	}
	kept.reverse_in_place()
	folders.uris = kept
	release_guard(guard)
	if removed {
		notify_workspace_change(server, []WorkspaceFolder{}, [workspace_folder_for_uri(uri, &server.platform)])
	}
}

pub fn (server &LanguageServer) set_workspace_folders(folders []string) {
	if server.folders.len == 0 { return }
	values := sorted_uris(folders)
	mut guard := write_recover(&server.folders[0])
	mut workspace := unsafe { guard.get() }
	mut added := []WorkspaceFolder{}
	mut removed := []WorkspaceFolder{}
	for i in 0 .. values.len {
		if values[i] !in workspace.uris {
			added << workspace_folder_for_uri(values[i].clone(), &server.platform)
		}
	}
	for i in 0 .. workspace.uris.len {
		if workspace.uris[i] !in values {
			removed << workspace_folder_for_uri(workspace.uris[i].clone(), &server.platform)
		}
	}
	workspace.uris = values
	release_guard(guard)
	if added.len > 0 || removed.len > 0 { notify_workspace_change(server, added, removed) }
}

pub fn (server &LanguageServer) workspace_folders() []string {
	if server.folders.len == 0 { return [server.root_uri.clone()] }
	mut guard := read_recover(&server.folders[0])
	defer { guard.drop() }
	return guard.get().uris.clone()
}

pub fn (server &LanguageServer) register_buffer(uri string, language_id string, version int, initial_text string) {
	params := '{"textDocument":{"uri":${json2.encode(uri)},"languageId":${json2.encode(language_id)},"version":${version},"text":${json2.encode(initial_text)}}}'
	server.notify('textDocument/didOpen', json_payload(params)) or { drop_owned(err) }
}

pub fn (server &LanguageServer) unregister_buffer(uri string) {
	server.notify('textDocument/didClose', json_payload('{"textDocument":{"uri":${json2.encode(uri)}}}')) or { drop_owned(err) }
}
