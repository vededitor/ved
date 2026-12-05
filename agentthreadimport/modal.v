// SPDX-License-Identifier: GPL-3.0-or-later
module agentthreadimport

pub const acp_onboarding_key = 'dismissed-acp-thread-import'
pub const cross_channel_onboarding_key = 'dismissed-cross-channel-thread-import'

pub fn acp_onboarding_dismissed(mut host Host) bool {
	return host.onboarding_dismissed(&acp_onboarding_key)
}

pub fn dismiss_acp_onboarding(mut host Host) {
	host.set_onboarding_dismissed(&acp_onboarding_key, true)
}

pub fn cross_channel_onboarding_dismissed(mut host Host) bool {
	return host.onboarding_dismissed(&cross_channel_onboarding_key)
}

pub fn dismiss_cross_channel_onboarding(mut host Host) {
	host.set_onboarding_dismissed(&cross_channel_onboarding_key, true)
}

struct SortEntry {
	entry AgentEntry
	key   string
}

fn registry_name(registry &Handle, agent_id &string, mut host Host) string {
	if entry := host.registry_agent(registry, agent_id) { return entry.display_name.clone() }
	return agent_id.clone()
}

fn registry_icon(registry &Handle, agent_id &string, mut host Host) ?string {
	if entry := host.registry_agent(registry, agent_id) {
		return registry_entry_icon(&entry)
	}
	return none
}

fn registry_entry_icon(entry &RegistryAgent) ?string {
	if icon := entry.icon_path { return icon.clone() }
	return none
}

pub fn new_modal(server_store Handle, registry_store Handle, workspace WeakHandle, multi_workspace WeakHandle, mut host Host) SharedCell[ThreadImportModal] {
	mut server := server_store
	defer { server.drop() }
	mut registry := registry_store
	defer { registry.drop() }
	dismiss_acp_onboarding(mut host)
	ids := host.external_agents(&server)
	mut sorting := []SortEntry{}
	for id in ids {
		display_name := host.server_display_name(&server, &id) or { registry_name(&registry, &id, mut host) }
		icon_path := if icon := host.server_icon(&server, &id) {
			?string(icon.clone())
		} else {
			registry_icon(&registry, &id, mut host)
		}
		key := host.lowercase(&display_name)
		sorting << SortEntry{ entry: AgentEntry{ agent_id: id.clone(), display_name: display_name, icon_path: icon_path }, key: key }
	}
	mut entries := []AgentEntry{}
	for sorting.len > 0 {
		mut smallest := 0
		for i in 1 .. sorting.len { if sorting[i].key < sorting[smallest].key { smallest = i } }
		entries << sorting[smallest].entry.clone()
		sorting.delete(smallest)
	}
	focus := host.new_focus_handle()
	owner := shared_cell(ThreadImportModal{ focus: focus, workspace: workspace, multi_workspace: multi_workspace, agent_entries: entries })
	host.defer_fetch(DeferredFetch{ modal: owner.downgrade() })
	return owner
}

pub fn (modal &ThreadImportModal) agent_ids() []string {
	mut result := []string{}
	for entry in &modal.agent_entries { result << entry.agent_id.clone() }
	return result
}

fn existing_sessions(mut host Host) map[string]bool {
	mut sessions := map[string]bool{}
	metadata := host.metadata_entries()
	for item in &metadata { if id := item.session_id { sessions[id] = true } }
	return sessions
}

pub fn fetch_sessions(owner &SharedCell[ThreadImportModal], mut host Host) {
	mut guard := write_recover(owner)
	defer { guard.drop() }
	mut modal := unsafe { guard.get() }
	if modal.agent_entries.len == 0 { return }
	mut multi_workspace := modal.multi_workspace.upgrade() or {
		modal.mark_all_agents_failed('Could not find workspace to import from.'.to_owned())
		return
	}
	defer { multi_workspace.drop() }
	mut stores := resolve_agent_connection_stores(&multi_workspace, mut host)
	defer { unsafe { stores.free() } }
	if stores.len == 0 {
		host.log(.error, 'Did not find any workspaces to import from'.to_owned())
		modal.mark_all_agents_failed('Did not find any workspaces to import from.'.to_owned())
		return
	}
	modal.is_fetching_sessions = true
	modal.last_error = none
	modal.sessions_by_agent.clear()
	modal.agent_import_statuses.clear()
	ids := modal.agent_ids()
	for id in ids { modal.agent_import_statuses[id] = AgentImportStatus{ kind: .loading } }
	existing := existing_sessions(mut host)
	guard.drop()
	for id in ids {
		task := fetch_sessions_for_agent(id.clone(), existing.clone(), stores.clone(), mut host)
		host.detach_agent_fetch(AgentFetchDelivery{ modal: owner.downgrade(), task: task })
	}
}

pub fn (mut modal ThreadImportModal) mark_all_agents_failed(message string) {
	modal.is_fetching_sessions = false
	modal.sessions_by_agent.clear()
	modal.last_error = message.clone()
	modal.agent_import_statuses.clear()
	for id in modal.agent_ids() {
		modal.agent_import_statuses[id] = AgentImportStatus{ kind: .failed, message: message.clone() }
	}
}

pub fn (modal &ThreadImportModal) agent_is_selectable(agent_id &string) bool {
	if status := modal.agent_import_statuses[*agent_id] { return status.is_selectable() }
	return false
}

pub fn (modal &ThreadImportModal) has_checked_selectable_agent() bool {
	for entry in &modal.agent_entries {
		if modal.agent_is_selectable(&entry.agent_id) && entry.agent_id !in modal.unchecked_agents {
			return true
		}
	}
	return false
}

pub fn (modal &ThreadImportModal) has_loading_agents() bool {
	for _, status in modal.agent_import_statuses { if status.kind == .loading { return true } }
	return false
}

pub fn (mut modal ThreadImportModal) toggle_agent_checked(agent_id string, mut host Host) {
	if modal.is_importing || !modal.agent_is_selectable(&agent_id) { return }
	if agent_id in modal.unchecked_agents {
		modal.unchecked_agents.delete(agent_id)
	} else {
		modal.unchecked_agents[agent_id] = true
	}
	host.notify()
}

pub fn (mut modal ThreadImportModal) select_next(mut host Host) {
	if modal.agent_entries.len == 0 { return }
	modal.selected_index = if index := modal.selected_index {
		if index + 1 >= modal.agent_entries.len { 0 } else { index + 1 }
	} else {
		0
	}
	host.notify()
}

pub fn (mut modal ThreadImportModal) select_previous(mut host Host) {
	if modal.agent_entries.len == 0 { return }
	modal.selected_index = if index := modal.selected_index {
		if index == 0 { modal.agent_entries.len - 1 } else { index - 1 }
	} else {
		modal.agent_entries.len - 1
	}
	host.notify()
}

pub fn (mut modal ThreadImportModal) confirm(mut host Host) {
	if index := modal.selected_index {
		if index >= 0 && index < modal.agent_entries.len {
			modal.toggle_agent_checked(modal.agent_entries[index].agent_id.clone(), mut host)
		}
	}
}

pub fn (modal &ThreadImportModal) cancel(mut host Host) { host.emit_dismiss() }

pub fn (mut modal ThreadImportModal) import_threads(mut host Host) {
	if modal.is_importing || !modal.has_checked_selectable_agent() { return }
	modal.is_importing = true
	modal.last_error = none
	existing := existing_sessions(mut host)
	mut selected := []SessionByAgent{}
	for group in &modal.sessions_by_agent {
		if modal.agent_is_selectable(&group.agent_id) && group.agent_id !in modal.unchecked_agents {
			selected << group.clone()
		}
	}
	threads := collect_importable_threads(selected, existing, mut host)
	count := u64(threads.len)
	host.save_all(threads)
	modal.is_importing = false
	modal.show_imported_threads_toast(count, mut host)
	host.emit_dismiss()
}

pub fn (modal &ThreadImportModal) show_imported_threads_toast(count u64, mut host Host) {
	toast := if count == 0 {
		Toast{ message: 'No threads found to import.', icon: .info, color: .muted, small_icon: true }
	} else {
		Toast{ message: if count == 1 { 'Imported 1 thread.' } else { 'Imported ${count} threads.' }, icon: .check, color: .success, small_icon: true }
	}
	mut workspace := modal.workspace.upgrade() or {
		host.log(.error, 'workspace was released')
		return
	}
	defer { workspace.drop() }
	host.show_toast(&workspace, toast) or { host.log(.error, err.msg()) }
}

pub fn (modal &ThreadImportModal) focus_handle() Handle { return modal.focus.clone() }
