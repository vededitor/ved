// SPDX-License-Identifier: GPL-3.0-or-later
module titlebar

import sync.arc

fn native(entity arc.Arc[titlebar.Resource]) Element {
	return Element{ kind: .native, resources: [entity] }
}

pub fn (mut bar TitleBar) render(window &Window, host &Host) Element {
	if bar.multi_workspace.len == 0 {
		if workspace := bar.workspace.upgrade() {
			if multi := host.workspace_multi(workspace.get()) {
				bar.multi_workspace = [multi.clone()]
				host.platform_set_multi(bar.platform_titlebar.get(), multi)
			}
			drop_owned(workspace)
		}
	}
	settings := host.settings()
	git_enabled := host.git_enabled()
	show_menus := host.show_menus()
	identity := bar.project_identity(host)
	mut children := []Element{}
	mut left := []Element{}
	mut render_projects := settings.show_branch_name || settings.show_project_items
	if bar.application_menu.len > 0 && !show_menus {
		// Hide the project/branch items to make room when the
		// menu bar is expanded -- except in accessible mode,
		// where the menu bar is always expanded but those
		// controls must still remain reachable.
		render_projects = render_projects && (!host.all_menus_shown(bar.application_menu[0].get()) || host.accessible_mode())
		left << native(bar.application_menu[0].clone())
	}
	if restricted := bar.render_restricted_mode(host) { left << restricted }
	if render_projects {
		if settings.show_project_items {
			if project_host := bar.render_project_host(host) { left << project_host }
			left << bar.render_project_name(identity.name, host)
		}
		if identity.repository.len > 0 && git_enabled {
			if branches := bar.render_worktree_and_branch(identity.repository[0].clone(), identity.linked_worktree_name, host) {
				left << branches
			}
		}
	}
	children << Element{ kind: .horizontal, style: Style{ height_full: true, gap: 0.5 }, children: left, mouse_down: .stop_propagation }
	children << host.render_collaborators(bar, window)
	if settings.show_onboarding_banner && bar.banner.len > 0 {
		children << native(bar.banner[0].clone())
	}
	status := host.client_status(bar.client.get())
	users := host.users(bar.user_store.get())
	signed_out := users.current.len == 0
	signing_in := signed_out && status in [.authenticating, .authenticated, .connecting]
	auth_error := signed_out && status in [.signed_out, .authentication_error]
	mut right := []Element{}
	right << host.render_call_controls(bar, window)
	if connection := bar.render_connection_status(status, host) { right << connection }
	right << native(bar.update_version.clone())
	if signed_out && auth_error && settings.show_sign_in { right << bar.render_sign_in_button() }
	if signing_in {
		right << Element{ kind: .label, text: 'Signing in…', style: Style{ small: true }, color: .muted, animation: Animation{ enabled: true, duration_seconds: 2, repeat: true, alpha_low: 0.4, alpha_high: 0.8 } }
	}
	if settings.show_user_menu { right << bar.render_user_menu_button(host) }
	children << Element{ kind: .horizontal, style: Style{ pad_right: 1, gap: 1 }, children: right, mouse_down: .stop_propagation }
	if show_menus {
		mut menus := []Element{}
		if bar.application_menu.len > 0 { menus << native(bar.application_menu[0].clone()) }
		host.platform_set_children(bar.platform_titlebar.get(), settings.button_layout, menus)
		height := host.platform_height(window)
		color := host.platform_color(bar.platform_titlebar.get(), window)
		return Element{
			kind:     .vertical
			owner:    [bar.owner.downgrade()]
			style:    Style{ width_full: true }
			children: [
				native(bar.platform_titlebar.clone()),
				Element{ kind: .horizontal, color: color, style: Style{ height_px: height, pad_left: 2, justify_between: true, width_full: true }, children: children },
			]
		}
	}
	host.platform_set_children(bar.platform_titlebar.get(), settings.button_layout, children)
	return Element{ kind: .native, owner: [bar.owner.downgrade()], resources: [bar.platform_titlebar.clone()] }
}

pub fn (bar &TitleBar) render_remote_project_connection(host &Host) ?Element {
	project := host.project_snapshot(bar.project.get())
	if project.remote.len == 0 { return none }
	remote := &project.remote[0]
	state := project.remote_state or { return none }
	tooltip_title := match remote.kind {
		.ssh, .wsl { 'Remote Project' }
		.docker { 'Dev Container' }
		.mock { 'Mock Remote Project' }
	}
	icon := match remote.kind {
		.ssh, .mock { Icon.server }
		.wsl { Icon.linux }
		.docker { Icon.box }
	}
	indicator := match state {
		.connecting { Color.info }
		.connected { Color.success }
		.heartbeat_missed, .reconnecting { Color.warning }
		.disconnected { Color.error }
	}
	icon_color := match state {
		.connecting { Color.info }
		.connected { Color.default_color }
		.heartbeat_missed, .reconnecting { Color.warning }
		.disconnected { Color.error }
	}
	meta := match state {
		.connecting { 'Connecting to: ${remote.display_name}' }
		.connected { 'Connected to: ${remote.display_name}' }
		.heartbeat_missed { 'Connection attempt to ${remote.display_name} missed. Retrying...' }
		.reconnecting { 'Lost connection to ${remote.display_name}. Reconnecting...' }
		.disconnected { 'Disconnected from ${remote.display_name}' }
	}
	return Element{
		kind:           .popover
		id:             'remote-project-menu'
		factories:      [MenuFactory{ kind: .remote, workspace: [bar.workspace.clone()] }]
		tooltip_title:  tooltip_title
		tooltip_meta:   meta
		tooltip_action: .open_remote
		children:       [Element{
			kind:     .button_like
			id:       'remote_project'
			style:    Style{ selected_accent: true }
			children: [Element{
				kind:     .horizontal
				style:    Style{ gap: 2, max_width: 32 }
				children: [
					Element{ kind: .icon, icon: icon, color: icon_color, style: Style{ small: true }, indicator: true, indicator_color: indicator, indicator_border_color: .title_bar_background },
					Element{ kind: .label, text: remote.display_name.clone(), style: Style{ small: true, truncate: true } },
				]
			}]
		}]
	}
}

pub fn (bar &TitleBar) render_restricted_mode(host &Host) ?Element {
	project := host.project_snapshot(bar.project.get())
	if !project.restricted { return none }
	button := Element{ kind: .button, id: 'restricted_mode_trigger', text: 'Restricted Mode', style: Style{ tinted_warning: true, small: true }, color: .warning, icon: .warning, tooltip_title: "You're in Restricted Mode", tooltip_meta: 'Mark this project as trusted and unlock all features', tooltip_action: .security, action: Action{ kind: .restricted_mode, workspace: [bar.workspace.clone()] } }
	if host.tahoe_spacing() {
		// Make up for Tahoe's traffic light buttons having less spacing around them
		return Element{ kind: .empty, style: Style{ margin_left: 0.5 }, children: [button] }
	}
	return button
}

pub fn (bar &TitleBar) render_project_host(host &Host) ?Element {
	project := host.project_snapshot(bar.project.get())
	if project.via_remote_server { return bar.render_remote_project_connection(host) }
	if project.disconnected {
		return Element{ kind: .button, id: 'disconnected', text: 'Disconnected', disabled: true, color: .disabled, style: Style{ small: true } }
	}
	owner := project.host or { return none }
	user := host.cached_user(bar.user_store.get(), owner.user_id) or { return none }
	index := host.participant_index(bar.user_store.get(), user.legacy_id) or { return none }
	return Element{ kind: .button, id: 'project_owner_trigger', text: user.username.clone(), color: .player, player_color_index: index, style: Style{ small: true }, tab_index: 0, tooltip_title: '${user.username} is sharing this project. Click to follow.', tooltip_meta: 'Click to Follow', action: Action{ kind: .follow_host, peer_id: owner.peer_id, workspace: [bar.workspace.clone()] } }
}

pub fn (bar &TitleBar) render_project_name(name OptionalText, host &Host) Element {
	display := if name.present {
		host.truncate_text(&name.text, max_project_name_length)
	} else {
		'Open Recent Project'
	}
	mut sidebar := false
	mut threads := false
	if bar.multi_workspace.len > 0 {
		if multi := bar.multi_workspace[0].upgrade() {
			snapshot := host.multi_snapshot(multi.get())
			sidebar = snapshot.sidebar_open
			threads = snapshot.threads_list_active
			drop_owned(multi)
		}
	}
	sidebar = sidebar && host.multi_enabled()
	if sidebar && threads { return bar.render_recent_projects_popover(display, name.present, host) }
	return bar.project_popover('recent-projects-menu', display, name.present, host)
}

pub fn (bar &TitleBar) render_recent_projects_popover(display string, selected bool, host &Host) Element {
	return bar.project_popover('sidebar-title-recent-projects-menu', display, selected, host)
}

fn (bar &TitleBar) project_popover(id string, display string, selected bool, host &Host) Element {
	focus := if workspace := bar.workspace.upgrade() {
		handle := host.workspace_focus(workspace.get())
		drop_owned(workspace)
		handle
	} else {
		host.new_focus()
	}
	mut groups := []string{}
	if bar.multi_workspace.len > 0 {
		if multi := bar.multi_workspace[0].upgrade() {
			snapshot := host.multi_snapshot(multi.get())
			groups = take_strings(snapshot.group_keys)
			drop_owned(multi)
		}
	}
	mut icons := []Element{}
	if bar.worktree_count(host) > 1 {
		icons << Element{ kind: .icon, icon: .chevron_down, color: .muted, style: Style{ xsmall: true } }
	}
	return Element{
		kind:           .popover
		id:             id
		factories:      [MenuFactory{ kind: .recent_projects, workspace: [bar.workspace.clone()], groups: groups, focus: [focus] }]
		tooltip_title:  'Recent Projects'
		tooltip_action: .open_recent
		children:       [Element{
			kind:      .button
			id:        'project_name_trigger'
			text:      display
			style:     Style{ small: true, selected_accent: true }
			tab_index: 0
			color:     if selected {
				Color.default_color
			} else {
				Color.muted
			}
			children:  icons
		}]
	}
}

fn take_strings(values []string) []string { return values }

pub fn (bar &TitleBar) render_worktree_and_branch(repository arc.Arc[titlebar.Resource], linked_name OptionalText, host &Host) ?Element {
	defer { drop_owned(repository) }
	workspace := bar.workspace.upgrade() or { return none }
	defer { drop_owned(workspace) }
	repo := host.repository_snapshot(repository.get())
	defer { drop_owned(repo) }
	detached := !repo.branch.present
	mut branch := OptionalText{}
	if repo.branch.present {
		branch = some_text(host.truncate_text(&repo.branch.text, max_branch_name_length))
	} else if repo.head_sha.present {
		runes := repo.head_sha.text.runes()
		branch = some_text(runes[..if runes.len < max_short_sha_length {
			runes.len
		} else {
			max_short_sha_length
		}].string())
	}
	info := branch_status_icon(repo.status)
	settings := host.settings()
	label := if linked_name.present { linked_name.text.clone() } else { 'main' }
	creation := host.workspace_creation(workspace.get())
	display := if creation.label.present {
		if creation.is_switch {
			'Loading ${creation.label.text}…'
		} else {
			'Creating ${creation.label.text}…'
		}
	} else {
		label.clone()
	}
	mut children := []Element{}
	if settings.show_worktree_name {
		// When opened from the title bar, focus is on the trigger
		// button (not a dock), so `focused_dock` is `None`. That's
		// fine — there's no prior dock focus to restore.
		children << Element{ kind: .popover, id: 'worktree-picker-menu', factories: [MenuFactory{ kind: .worktree, project: [bar.project.clone()], workspace: [workspace.downgrade()] }], tooltip_title: 'Worktree', tooltip_action: .worktree, tooltip_meta: 'Currently In Use: ${label}', children: [Element{ kind: .button, id: 'worktree_picker_trigger', text: display, style: Style{ small: true, selected_accent: true }, color: .muted, tab_index: 0, loading: creation.label.present, children: [Element{ kind: .icon, icon: .git_worktree, color: .muted, style: Style{ xsmall: true } }] }] }
	}
	if branch.present && settings.show_branch_name {
		if children.len > 0 {
			children << Element{ kind: .label, text: '/', style: Style{ small: true, alpha: 0.25 }, color: .muted }
		}
		chosen := if settings.show_branch_status_icon {
			info
		} else {
			IconInfo{ icon: .git_branch, color: .muted }
		}
		icon := if detached { Icon.git_branch_plus } else { chosen.icon }
		color := if detached { Color.muted } else { chosen.color }
		meta := if detached {
			'Detached HEAD: ${branch.text}'
		} else {
			'Currently Checked Out: ${branch.text}'
		}
		children << Element{
			kind:           .popover
			id:             'branch-menu'
			factories:      [MenuFactory{ kind: .branch, workspace_owner: [workspace.clone()], repository: [repository.clone()] }]
			tooltip_title:  'Branch & Stash'
			tooltip_action: .branch
			tooltip_meta:   meta
			children:       [Element{
				kind:      .button
				id:        'project_branch_trigger'
				text:      if detached {
					'Create Branch'
				} else {
					branch.text.clone()
				}
				style:     Style{ small: true, selected_accent: true }
				color:     if detached {
					Color.default_color
				} else {
					Color.muted
				}
				tab_index: 0
				children:  [Element{ kind: .icon, icon: icon, color: color, style: Style{ xsmall: true } }]
			}]
		}
	}
	if children.len == 0 { return none }
	return Element{ kind: .horizontal, style: Style{ gap_px: 1 }, children: children }
}

pub fn (_ &TitleBar) render_connection_status(status ClientStatus, host &Host) ?Element {
	if status in [.connection_error, .connection_lost, .reauthenticating, .reconnecting,
		.reconnection_error] {
		return Element{ kind: .empty, id: 'disconnected', children: [Element{ kind: .icon, icon: .disconnected, style: Style{ small: true } }], tooltip_title: 'Disconnected' }
	}
	if status != .upgrade_required { return none }
	update := host.auto_update_status()
	label := match update {
		.updated { 'Please restart Zed to Collaborate' }
		.installing, .downloading, .checking { 'Updating...' }
		else { 'Please update Zed to Collaborate' }
	}
	return Element{ kind: .button, id: 'connection-status', text: label, style: Style{ small: true }, action: Action{ kind: .connection_status } }
}

pub fn (bar &TitleBar) render_sign_in_button() Element {
	return Element{ kind: .button, id: 'sign_in', text: 'Sign In', style: Style{ small: true }, tab_index: 0, action: Action{ kind: .sign_in, client: [bar.client.clone()], workspace: [bar.workspace.clone()] } }
}
