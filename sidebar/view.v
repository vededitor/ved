// SPDX-License-Identifier: GPL-3.0-or-later
module sidebar

pub fn (mut s Sidebar) show_thread_import_modal(source string) {
	s.effects << Effect{ kind: .telemetry, text: 'Agent Threads Import Clicked', call: NativeCall{ source: source, text: s.side().str() } }
	id := s.active_workspace() or { return }
	settings := s.settings_snapshot()
	registry := settings.agent_registry_store or { return }
	ws := s.workspace_snapshot(id) or { return }
	s.emit_call(NativeCall{ operation: .import_modal, workspace: id, entity: registry, project: ws.agent_server_store, source: 'ThreadImportModal::new' })
}

pub fn (s &Sidebar) should_render_acp_import_onboarding() bool {
	id := s.active_workspace() or { return false }
	ws := s.workspace_snapshot(id) or { return false }
	return ws.has_external_agents && !s.world.settings.acp_onboarding_dismissed
}

pub fn (s &Sidebar) should_render_cross_channel_import_onboarding() bool {
	return !s.world.settings.cross_channel_onboarding_dismissed && s.state.cross_channel_import_channels.len > 0
}

pub fn (mut s Sidebar) toggle_archive() {
	if s.state.view == .thread_list { s.show_archive() } else { s.show_thread_list() }
}

pub fn (mut s Sidebar) show_archive() {
	s.effects << Effect{ kind: .telemetry, text: 'Thread History Viewed', call: NativeCall{ text: s.side().str() } }
	id := s.active_workspace() or { return }
	ws := s.workspace_snapshot(id) or { return }
	panel := ws.panel_snapshot() or { return }
	reply := s.invoke(NativeCall{ operation: .create_archive_view, workspace: id, project: ws.agent_server_store, entity: panel.connection_store }) or { return }
	if reply.id == 0 {
		s.log('native archive view returned no entity')
		return
	}
	if old := s.archive_id() { s.release_entity(old) }
	s.retain_entity(reply.id)
	s.state.subscriptions << s.subscribe(reply.id, .archive, id)
	s.state.archive_view = reply.id
	s.state.view = .archive
	s.focus(.archive_filter)
	s.serialize()
	s.notify()
}

pub fn (mut s Sidebar) show_thread_list() {
	if old := s.archive_id() { s.release_entity(old) }
	s.state.view = .thread_list
	s.state.archive_view = none
	for id in s.state.subscriptions.clone() { s.unsubscribe(id) }
	s.state.subscriptions.clear()
	s.focus(.filter)
	s.serialize()
	s.notify()
}
