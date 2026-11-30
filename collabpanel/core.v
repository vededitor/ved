// SPDX-License-Identifier: GPL-3.0-or-later
module collabpanel

import json2

struct SerializedCollabPanel {
	collapsed_channels []u64
}

// Rems, matching rems_from_px(26) at the source UI baseline of 16px.
pub fn panel_row_height() f32 { return 26.0 / 16.0 }

pub fn panel_row_height_rem() f32 { return panel_row_height() }

pub fn panel_row_height_pixels(rem_size f32) f32 { return panel_row_height_rem() * rem_size }

pub fn pending_name(state &EditingState) []string {
	if state.has_pending_name { return [state.pending_name.clone()] }
	return []string{}
}

pub fn is_collaboration_disabled_by_organization(p &CollabPanel) bool {
	return p.snapshot.organization_present && !p.snapshot.collaboration_enabled
}

pub fn is_signed_in_view_visible(status &Snapshot, disabled bool) bool {
	return !disabled && status.is_or_was_connected && !status.signing_in
}

pub fn new_panel(resources PanelResources, snapshot Snapshot, workspace WeakHandle, settings Settings, host Host) !CollabPanel {
	mut p := CollabPanel{ resources: resources, workspace: workspace, snapshot: snapshot, settings: settings, host: host }
	target := downgrade_handle(&p.resources.panel)
	host.detach_observe(.filter_editor, &target, &p.resources.filter_editor)!
	host.detach_observe(.name_editor, &target, &p.resources.name_editor)!
	host.effect(&Effect{ kind: .set_editor_text, target: p.resources.filter_editor.id, text: 'Search channels…', value: true })!
	update_entries(mut p, false)!
	p.subscriptions << host.observe(.users, &target, &p.resources.user_store)!
	p.subscriptions << host.observe(.channels, &target, &p.resources.channel_store)!
	p.subscriptions << host.observe(.active_call, &target, &p.resources.active_call)!
	p.subscriptions << host.observe(.channel_events, &target, &p.resources.channel_store)!
	p.subscriptions << host.observe(.notifications, &target, &p.resources.notification_store)!
	return p
}

pub fn load(resources PanelResources, snapshot Snapshot, workspace WeakHandle, settings Settings, host Host, database_id ?i64, session_id &string, has_session bool) !CollabPanel {
	validate_session_id(database_id, session_id, has_session)!
	mut saved := []u64{}
	mut saved_valid := false
	mut load_errors := []string{}
	key := serialization_key(database_id, session_id, has_session)
	if key.len > 0 {
		lookup := host.read_kvp(&key[0]) or {
			load_errors << 'reading collaboration panel from key value store: ' + err.msg()
			Lookup{}
		}
		if lookup.found {
			if data := json2.decode[SerializedCollabPanel](lookup.value) {
				saved = data.collapsed_channels.clone()
				saved_valid = true
			} else {
				load_errors << err.msg()
			}
		}
	}
	mut p := new_panel(resources, snapshot, workspace, settings, host)!
	p.database_id = database_id
	p.session_id = session_id.clone()
	p.has_session_id = has_session
	if saved_valid {
		p.collapsed_channels = saved
		notify(mut p)
	}
	filter_key := filter_occupied_channels_key
	filter_value := host.read_kvp(&filter_key) or { Lookup{} }
	p.filter_occupied_channels = filter_value.found
	if p.filter_occupied_channels { update_entries(mut p, false)! }
	favorite_key := favorite_channels_key
	favorites := host.read_kvp(&favorite_key) or { Lookup{} }
	if favorites.found {
		if ids := json2.decode[[]u64](favorites.value) {
			if ids.len > 0 {
				p.snapshot.favorites = ids.clone()
				emit(mut p, Effect{ kind: .set_favorites, ids: ids })
			}
		}
	}
	p.errors << load_errors
	return p
}

// Native production Workspace session IDs are canonical UUID strings. Enforce
// that adapter contract before using quoted Debug formatting; arbitrary Rust
// Session::new strings are not claimed to have this narrower domain.
pub fn validate_session_id(database_id ?i64, session_id &string, has_session bool) ! {
	if database_id != none || !has_session { return }
	if session_id.len != 36 { return error('native Workspace session_id must be a canonical UUID') }
	for i in 0 .. session_id.len {
		ch := (*session_id)[i]
		if i in [8, 13, 18, 23] {
			if ch != u8(45) { return error('native Workspace session_id must be a canonical UUID') }
		} else if !((ch >= u8(48) && ch <= u8(57)) || (ch >= u8(97) && ch <= u8(102))) {
			return error('native Workspace session_id must be a canonical UUID')
		}
	}
}

fn serialization_key(database_id ?i64, session_id &string, has_session bool) []string {
	if id := database_id {
		return [collaboration_panel_key + '-' + json2.encode(id.str(),
			escape_unicode: true
			time_as_unix:   true
		)]
	}
	if has_session {
		return [collaboration_panel_key + '-' + json2.encode(session_id,
			escape_unicode: true
			time_as_unix:   true
		)]
	}
	return []string{}
}

pub fn serialize(mut p CollabPanel) {
	validate_session_id(p.database_id, &p.session_id, p.has_session_id) or {
		p.errors << err.msg()
		return
	}
	if !workspace_alive(&p) { return }
	key := serialization_key(p.database_id, &p.session_id, p.has_session_id)
	if key.len == 0 { return }
	mut work := panel_work(&p, .write_panel)
	work.key = key[0].clone()
	work.payload = if p.collapsed_channels.len == 0 {
		'{"collapsed_channels":null}'
	} else {
		'{"collapsed_channels":' + json2.encode(p.collapsed_channels,
			escape_unicode: true
			time_as_unix:   true
		) + '}'
	}
	pending := start_attached(mut p, work) or {
		p.errors << err.msg()
		return
	}
	p.pending_panel = [pending]
}

pub fn scroll_to_item(mut p CollabPanel, ix int) {
	p.scroll.scroll_to = ix
	emit(mut p, Effect{ kind: .scroll_nearest, index: ix })
}

pub fn row_height(p &CollabPanel, item_count int) ?f32 {
	if item_count == 0 { return none }
	height := (p.scroll.last_contents_height or { return none }) / f32(item_count)
	if height > 0 { return height }
	return none
}

pub fn bounds_for_item(p &CollabPanel, ix int) ?Bounds {
	height := row_height(p, p.entries.len) or { return none }
	return Bounds{ origin: Point{ x: p.scroll.bounds.origin.x, y: p.scroll.bounds.origin.y + p.scroll.offset.y + height * f32(ix) }, width: p.scroll.bounds.width, height: height }
}

pub fn dock_side(p &CollabPanel) DockPosition {
	return if p.settings.dock == .right { .right } else { .left }
}

fn refresh(mut p CollabPanel, same bool) {
	update_entries(mut p, same) or { p.errors << err.msg() }
}

pub fn stores_changed(mut p CollabPanel, snapshot Snapshot) {
	p.snapshot = snapshot
	refresh(mut p, true)
}

pub fn filter_edited(mut p CollabPanel, text string) {
	p.filter_text = text
	if p.filter_text.len > 0 { p.selection = none }
	refresh(mut p, true)
	if p.filter_text.len > 0 {
		for i in 0 .. p.entries.len {
			if p.entries[i].kind != .header {
				p.selection = i
				break
			}
		}
	}
}

pub fn name_editor_blurred(mut p CollabPanel) {
	if !p.snapshot.window_active { return }
	if p.editing.len > 0 && p.editing[0].has_pending_name { return }
	take_editing_state(mut p)
	refresh(mut p, false)
	notify(mut p)
}

pub fn channel_created_or_renamed(mut p CollabPanel, id u64) {
	if take_editing_state(mut p) {
		refresh(mut p, false)
		p.selection = none
		for i in 0 .. p.entries.len {
			if p.entries[i].kind == .channel && p.entries[i].channel.id == id {
				p.selection = i
				break
			}
		}
	}
}

pub fn take_editing_state(mut p CollabPanel) bool {
	if p.editing.len == 0 { return false }
	p.editing.clear()
	p.name_text = ''
	emit(mut p, Effect{ kind: .set_editor_text, target: p.resources.name_editor.id })
	return true
}

pub fn focus_handle(p &CollabPanel) NativeHandle { return p.resources.focus.clone() }

pub fn activation_focus_handle(p &CollabPanel) NativeHandle {
	if is_signed_in_view_visible(&p.snapshot, is_collaboration_disabled_by_organization(p)) {
		return p.resources.filter_focus.clone()
	}
	return p.resources.focus.clone()
}

fn activate_focus(mut p CollabPanel) {
	id := if is_signed_in_view_visible(&p.snapshot, is_collaboration_disabled_by_organization(&p)) {
		p.resources.filter_focus.id
	} else {
		p.resources.focus.id
	}
	focus_id(mut p, id)
}

pub fn position(p &CollabPanel) DockPosition { return p.settings.dock }

pub fn position_is_valid(_ &CollabPanel, value DockPosition) bool {
	return value == .left || value == .right
}

pub fn set_position(mut p CollabPanel, value DockPosition) {
	mut work := panel_work(&p, .settings_dock)
	work.text = value.str()
	work.strong = [p.resources.filesystem.clone()]
	schedule(mut p, work)
}

pub fn default_size(p &CollabPanel) f32 { return p.settings.default_width }

pub fn set_active(mut p CollabPanel, active bool) {
	if active && p.current_toast.len > 0 {
		p.current_toast.clear()
		if workspace_alive(&p) {
			emit(mut p, Effect{ kind: .dismiss_toast, target: p.workspace.id, value: true })
		}
	}
}

pub fn icon(p &CollabPanel) ?string {
	if p.settings.button { return 'UserGroup' }
	return none
}

pub fn icon_tooltip(_ &CollabPanel) string { return 'Collab Panel' }

pub fn toggle_action(_ &CollabPanel) string { return 'ToggleFocus' }

pub fn persistent_name() string { return 'CollabPanel' }

pub fn panel_key() string { return collaboration_panel_key }

pub fn activation_priority(_ &CollabPanel) u32 { return 5 }

pub fn hide_button_setting(mut p CollabPanel) {
	mut work := panel_work(&p, .hide_button)
	work.strong = [p.resources.filesystem.clone()]
	schedule(mut p, work)
}
