// SPDX-License-Identifier: GPL-3.0-or-later
module titlebar

pub fn (bar &TitleBar) render_user_menu_button(host &Host) Element {
	show_update := host.show_update_in_menu(bar.update_version.get())
	users := host.users(bar.user_store.get())
	signed_in := users.current.len > 0
	settings := host.settings()
	mut username := OptionalText{}
	mut trigger_children := []Element{}
	if signed_in { username = some_text(users.current[0].username.clone()) }
	if signed_in && settings.show_user_picture {
		mut avatar_row := []Element{}
		mut gap := f32(0)
		if users.current_organization.len > 0 && !users.current_organization[0].is_personal {
			gap = 2
			avatar_row << Element{ kind: .label, text: users.current_organization[0].name.clone(), style: Style{ small: true } }
		}
		avatar_row << Element{
			kind:            .avatar
			avatar_uri:      users.current[0].avatar_uri.clone()
			indicator:       show_update
			indicator_color: .accent
			children:        if show_update {
				[Element{ kind: .empty, style: Style{ absolute: true, bottom_zero: true, right_zero: true }, indicator: true, indicator_color: .accent }]
			} else {
				[]Element{}
			}
		}
		trigger_children << Element{ kind: .horizontal, style: Style{ gap: gap }, children: avatar_row }
	} else {
		trigger_children << Element{ kind: .icon, icon: .chevron_down, style: Style{ small: true } }
	}
	factory := MenuFactory{ kind: .user, user_store: [bar.user_store.clone()], workspace: [bar.workspace.clone()], username: username, signed_in: signed_in, show_update: show_update, current_organization: users.current_organization, organizations: users.organizations }
	return Element{ kind: .popover, id: 'user-menu', anchor_top_right: true, factories: [factory], children: [Element{ kind: .button_like, id: 'user-menu', aria_label: 'User menu', tab_index: 0, children: trigger_children }] }
}

pub fn (factory &MenuFactory) open(window &Window, host &Host) ?Element {
	match factory.kind {
		.remote {
			if factory.workspace.len == 0 { return none }
			workspace := factory.workspace[0].upgrade() or { return none }
			fs := host.workspace_fs(workspace.get())
			drop_owned(workspace)
			return host.remote_popover(fs, factory.workspace[0].clone(), window)
		}
		.recent_projects {
			if factory.workspace.len == 0 || factory.focus.len == 0 { return none }
			return host.recent_popover(factory.workspace[0].clone(), factory.groups.clone(), factory.focus[0].clone(), window)
		}
		.worktree {
			if factory.project.len == 0 || factory.workspace.len == 0 { return none }
			return host.worktree_popover(factory.project[0].clone(), factory.workspace[0].clone(), window)
		}
		.branch {
			if factory.workspace_owner.len == 0 || factory.repository.len == 0 { return none }
			return host.branch_popover(factory.workspace_owner[0].downgrade(), factory.repository[0].clone(), window)
		}
		.user { return factory.user_menu(host) }
	}
}

fn action_entry(label string, action ExternalAction) Element {
	return Element{ kind: .menu_entry, text: label, action: Action{ kind: .dispatch, external: action } }
}

pub fn (factory &MenuFactory) user_menu(host &Host) Element {
	ai_enabled := !host.disable_ai()
	layout := host.current_layout()
	mut entries := []Element{}
	if factory.signed_in {
		entries << Element{ kind: .menu_entry, action: Action{ kind: .account_url }, children: [Element{ kind: .horizontal, style: Style{ width_full: true, justify_between: true }, children: [Element{ kind: .label, text: factory.username.text.clone() }] }] }
		entries << Element{ kind: .divider }
	}
	if factory.show_update {
		entries << Element{
			kind:     .menu_entry
			action:   Action{ kind: .reload }
			children: [Element{
				kind:     .horizontal
				style:    Style{ width_full: true, gap: 1, justify_between: true }
				children: [
					Element{ kind: .label, text: 'Restart to update Zed', color: .accent },
					Element{ kind: .icon, icon: .download, style: Style{ small: true }, color: .accent },
				]
			}]
		}
		entries << Element{ kind: .divider }
	}
	if factory.signed_in {
		entries << Element{ kind: .menu_header, text: 'Organization' }
		for organization in factory.organizations {
			current := factory.current_organization.len > 0 && factory.current_organization[0].id == organization.id
			mut label_children := [Element{ kind: .label, text: organization.name.clone() }]
			if current { label_children << Element{ kind: .icon, icon: .check, color: .accent } }
			mut row := [Element{ kind: .horizontal, style: Style{ gap: 1 }, children: label_children }]
			if organization.plan.present {
				row << Element{ kind: .plan_chip, text: organization.plan.text.clone() }
			}
			entries << Element{ kind: .menu_entry, action: Action{ kind: .set_organization, organization: [organization.clone()], user_store: factory.user_store.clone(), workspace: factory.workspace.clone() }, children: [Element{ kind: .horizontal, style: Style{ width_full: true, gap: 4, justify_between: true }, children: row }] }
		}
		entries << Element{ kind: .divider }
	}
	entries << action_entry('Settings', .open_settings)
	entries << action_entry('Keymap', .open_keymap)
	entries << action_entry('Themes…', .themes)
	entries << action_entry('Icon Themes…', .icon_themes)
	entries << action_entry('Extensions', .extensions)
	if ai_enabled {
		entries << Element{ kind: .divider }
		mut layouts := [
			Element{ kind: .menu_entry, text: 'Classic', selected: layout == .editor, action: Action{ kind: .dispatch, external: .classic_layout } },
			Element{ kind: .menu_entry, text: 'Agentic', selected: layout == .agent, action: Action{ kind: .dispatch, external: .agentic_layout } },
		]
		if layout == .custom {
			layouts << Element{ kind: .menu_entry, text: 'Custom', selected: true, disabled: true }
		}
		entries << Element{ kind: .submenu, text: 'Panel Layout', children: layouts }
	}
	if factory.signed_in {
		entries << Element{ kind: .divider }
		entries << action_entry('Sign Out', .sign_out)
	}
	return Element{ kind: .context_menu, children: entries }
}

pub fn (action &Action) execute(window &Window, host &Host) {
	match action.kind {
		.none {}
		.classic_layout { set_window_layout(.editor, host) }
		.agentic_layout { set_window_layout(.agent, host) }
		.simulate_update, .open_application_menu, .activate_menu_right, .activate_menu_left {}
		.restricted_mode, .follow_host {
			if action.workspace.len == 0 { return }
			workspace := action.workspace[0].upgrade() or {
				message := 'workspace no longer exists'
				host.log_error(&message)
				return
			}
			defer { drop_owned(workspace) }
			if action.kind == .restricted_mode {
				host.security_modal(workspace.get(), true, window)
			} else {
				host.follow(workspace.get(), action.peer_id, window)
			}
		}
		.connection_status {
			if host.auto_update_status() == .updated {
				host.reload()
				return
			}
			host.check_update(window)
		}
		.sign_in {
			if action.client.len == 0 || action.workspace.len == 0 { return }
			host.spawn_sign_in(SignInJob{ client: action.client[0].clone(), workspace: action.workspace[0].clone() }, window)
		}
		.account_url {
			url := host.account_url()
			host.open_url(&url)
		}
		.reload { host.reload() }
		.set_organization {
			if action.user_store.len == 0 || action.organization.len == 0 || action.workspace.len == 0 {
				return
			}
			task := host.set_organization(action.user_store[0].get(), action.organization[0].clone())
			host.spawn_native(NativeJob{ kind: .organization, task: task, workspace: [action.workspace[0].clone()] })
		}
		.dispatch { host.dispatch_action(action.external, window) }
		.stop_propagation { host.stop_propagation() }
	}
}
