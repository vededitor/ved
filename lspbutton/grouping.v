// SPDX-License-Identifier: GPL-3.0-or-later
module lspbutton

import sync.arc

struct IdWorktree {
	id       u64
	worktree arc.Arc[lspbutton.Resource]
}

struct NamedWorktree {
	name      string
	server_id u64
	worktree  arc.Arc[lspbutton.Resource]
}

struct WorktreeGroup {
	name string
mut:
	items []LspMenuItem
}

fn put_id_worktree(mut bindings []IdWorktree, id u64, worktree arc.Arc[lspbutton.Resource]) {
	for i, binding in bindings {
		if binding.id == id {
			bindings[i] = IdWorktree{ id: id, worktree: worktree }
			return
		}
	}
	bindings << IdWorktree{ id: id, worktree: worktree }
}

fn put_named_worktree(mut bindings []NamedWorktree, name string, id u64, worktree arc.Arc[lspbutton.Resource]) {
	for binding in bindings {
		if binding.name == name && binding.server_id == id && binding.worktree.get().id == worktree.get().id {
			return
		}
	}
	bindings << NamedWorktree{ name: name, server_id: id, worktree: worktree }
}

fn selected_named_worktree(bindings &[]NamedWorktree, name &string, active &map[u64]bool) ?int {
	mut first := -1
	for i, binding in bindings {
		if binding.name != *name { continue }
		if first == -1 { first = i }
		if binding.worktree.get().id in *active { return i }
	}
	if first >= 0 { return first }
	return none
}

fn selected_id_worktree(bindings &[]IdWorktree, id u64) ?int {
	for i, binding in bindings { if binding.id == id { return i } }
	return none
}

fn add_group_item(mut groups []WorktreeGroup, name string, item LspMenuItem) {
	for i, group in groups {
		if group.name == name {
			groups[i].items << item
			return
		}
	}
	groups << WorktreeGroup{ name: name, items: [item] }
}

pub fn (mut button LspButton) regenerate_items(host &Host) {
	cell := button.server_state.get()
	{
		mut locked_cell := cell.borrow_mut()
		next := regenerated_items(locked_cell.data, host)
		locked_cell.data.items = next

		drop_owned(locked_cell)
	}
}

fn regenerated_items(state &LanguageServerState, host &Host) []LspMenuItem {
	mut active_worktrees := map[u64]bool{}
	if state.active_editor.len > 0 {
		if editor := state.active_editor[0].editor.upgrade() {
			buffers := host.editor_buffers(editor.get())
			for buffer in buffers {
				if buffer.is_project_file && buffer.worktree.len > 0 {
					active_worktrees[buffer.worktree[0].get().id] = true
				}
			}
			drop_owned(buffers)

			drop_owned(editor)
		}
	}
	mut ids := []IdWorktree{}
	mut names := []NamedWorktree{}
	for entry in state.language_servers.servers_per_buffer_abs_path {
		if entry.value.worktree.len == 0 { continue }
		if worktree := entry.value.worktree[0].upgrade() {
			for server in entry.value.servers {
				put_id_worktree(mut ids, server.id, worktree.clone())
				if server.name.present {
					put_named_worktree(mut names, server.name.text.clone(), server.id, worktree.clone())
				}
			}

			drop_owned(worktree)
		}
	}
	if store := state.lsp_store.upgrade() {
		statuses := host.language_server_statuses(store.get())
		for status in statuses {
			if worktree_id := status.worktree_id {
				if worktree := host.worktree_for_id(store.get(), worktree_id) {
					put_id_worktree(mut ids, status.id, worktree.clone())
					put_named_worktree(mut names, status.name.clone(), status.id, worktree.clone())

					drop_owned(worktree)
				}
			}
		}

		drop_owned(store)
	}
	mut groups := []WorktreeGroup{}
	mut with_health := map[string]bool{}
	for i in 0 .. state.language_servers.health_statuses.len {
		entry := &state.language_servers.health_statuses[i]
		health := &entry.value
		with_health[health.name] = true
		mut worktree_name := OptionalText{}
		if index := selected_id_worktree(&ids, entry.id) {
			worktree_name = some_text(host.worktree_snapshot(ids[index].worktree.get()).root_name)
		} else if index := selected_named_worktree(&names, &health.name, &active_worktrees) {
			worktree_name = some_text(host.worktree_snapshot(names[index].worktree.get()).root_name)
		}
		data := ServerData{
			kind:          .with_health_check
			server_id:     entry.id
			health:        health
			binary_status: state.language_servers.binary_status(&health.name)
		}
		if worktree_name.present {
			add_group_item(mut groups, worktree_name.text.clone(), data.into_lsp_item())
		}
	}
	mut can_stop_all := state.language_servers.health_statuses.len > 0
	mut can_restart_all := state.language_servers.health_statuses.len == 0
	for i in 0 .. state.language_servers.binary_statuses.len {
		entry := &state.language_servers.binary_statuses[i]
		if entry.name in with_health { continue }
		match entry.value.status.kind {
			.idle {
				can_restart_all = false
				can_stop_all = true
			}
			.checking_for_update, .downloading, .starting, .stopping {
				can_restart_all = false
				can_stop_all = false
			}
			.stopped, .failed {}
		}
		if index := selected_named_worktree(&names, &entry.name, &active_worktrees) {
			worktree_name := host.worktree_snapshot(names[index].worktree.get()).root_name
			data := ServerData{
				kind:          .with_binary_status
				server_id:     names[index].server_id
				server_name:   &entry.name
				binary_status: &entry.value
			}
			add_group_item(mut groups, worktree_name, data.into_lsp_item())
		}
	}
	groups.sort(a.name < b.name)
	mut result := []LspMenuItem{cap: groups.len + 1}
	for group in groups {
		if group.items.len == 0 { continue }
		result << LspMenuItem{ kind: .header, header: some_text(group.name.clone()) }
		result << group.items.clone()
	}
	if result.len > 0 {
		if can_stop_all {
			result << LspMenuItem{ kind: .toggle_servers_button, restart: true }
			result << LspMenuItem{ kind: .toggle_servers_button, restart: false }
		} else if can_restart_all {
			result << LspMenuItem{ kind: .toggle_servers_button, restart: true }
		}
	}
	drop_owned(ids)
	drop_owned(names)
	return result
}
