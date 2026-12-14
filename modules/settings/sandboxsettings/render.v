// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxsettings

import modules.foundation.utilpaths

pub fn render_sandbox_settings_page(settings_window &SettingsWindow, scroll_handle u64, empty_border Hsla, cx &Context) !Element {
	// Sandbox permissions are a user-level setting; they aren't configurable
	// per-project, so always operate against the global value here.
	permissions := cx.global_permissions
	// Read the list values from the raw user settings content rather than the
	// compiled `AgentSettings`. The compiled `write_paths` are lexically
	// normalized (see `compile_sandbox_permissions`), so editing or removing a
	// row by the normalized value would fail to match the literal entry stored
	// in settings.json and silently leave the permission in place.
	mut network_hosts, mut write_paths := raw_sandbox_lists(cx)
	mut host_rows := []Element{}
	mut index := 0
	for network_hosts.len > 0 {
		host_rows << render_host_row(index, network_hosts.pop_left(), cx)
		index++
	}
	add_host_input := render_add_host_input(cx)
	mut path_rows := []Element{}
	index = 0
	for write_paths.len > 0 {
		path_rows << render_path_row(index, write_paths.pop_left(), cx)
		index++
	}
	add_path_input := render_add_path_input(cx)
	sandbox_enabled := !permissions.allow_unsandboxed
	fragment := 'persistent-sandbox-permissions'
	docs_url := cx.adapters.sandboxing_docs(&fragment)!
	tooltip := 'Opens ${docs_url}'
	mut page := Element{
		kind: .v_flex
		id: 'sandbox-settings-page'
		styles: ['size_full', 'pt_2p5', 'px_8', 'pb_16', 'gap_6', 'overflow_y_scroll']
		scroll_handle: scroll_handle
		children: [
			switch_field('sandbox-enabled', 'Enable Sandbox', "Wrap agent-run terminal commands in an OS-level sandbox. When off, commands run with Zed's own permissions.", sandbox_enabled, .set_sandbox_enabled),
			// Wrap in a row so the button shrinks to its content width instead
			// of stretching across the settings page.
			Element{
				kind: .h_flex
				children: [Element{
					kind: .button
					id: 'sandbox-docs-link'
					text: 'Learn more about sandboxing'
					styles: ['label_size_small', 'color_muted']
					tooltip: tooltip
					children: [Element{kind: .icon, icon: 'arrow_up_right', styles: ['end_icon', 'color_muted', 'size_xsmall']}]
					on_click: Action{kind: .open_docs, text: docs_url}
				}]
			},
		]
	}
	if sandbox_enabled {
		if validation_error := settings_window.sandbox_host_validation_error {
			page.children << Element{
				kind: .banner
				styles: ['severity_warning']
				children: [Element{kind: .label, text: validation_error.clone(), styles: ['size_small']}]
				action_slot: [Element{
					kind: .button
					id: 'dismiss-sandbox-host-error'
					text: 'Dismiss'
					styles: ['style_tinted_warning']
					on_click: Action{kind: .dismiss_error, window: cx.weak_window()}
				}]
			}
		}
		page.children << Element{
			kind: .v_flex
			styles: ['gap_4']
			children: [
				section_header('Network'),
				switch_field('sandbox-allow-all-hosts', 'Allow All Domains', 'Let sandboxed commands reach any domain over the network without prompting.', permissions.allow_all_hosts, .set_allow_all_hosts),
				render_list_section('Allowed Domains', domains_description, host_rows, add_host_input, empty_border),
			]
		}
		page.children << Element{kind: .divider, styles: ['horizontal']}
		page.children << Element{
			kind: .v_flex
			styles: ['gap_4']
			children: [
				section_header('File System'),
				switch_field('sandbox-allow-fs-write-all', 'Allow All File System Writes', 'Let sandboxed commands write anywhere except protected Git metadata without prompting.', permissions.allow_fs_write_all, .set_allow_fs_write_all),
				render_list_section('Writable Paths', write_paths_description, path_rows, add_path_input, empty_border),
			]
		}
		page.children << Element{kind: .divider, styles: ['horizontal']}
		page.children << Element{
			kind: .v_flex
			styles: ['gap_4']
			children: [
				section_header('Escalation Prompts'),
				switch_field('sandbox-warn-confusable-unicode', 'Warn About Confusable Unicode', 'Warn when an approval prompt requests a domain or write path that contains potentially confusable Unicode characters, such as homoglyphs (i.e. two symbols that look similar, such as a Cyrillic `а`)', permissions.warn_confusable_unicode, .set_warn_confusable_unicode),
			]
		}
	}
	return page
}

fn switch_field(id string, text string, description string, state bool, kind ActionKind) Element {
	return Element{kind: .switch_field, id: id, text: text, description: description, state: state, tab_index: 0, on_toggle: Action{kind: kind}}
}

fn section_header(text string) Element {
	return Element{kind: .settings_section_header, text: text, styles: ['no_padding']}
}

pub fn render_list_section(title string, description string, rows []Element, add_input Element, empty_border Hsla) Element {
	mut content := Element{kind: .v_flex, styles: ['mt_2', 'w_full', 'gap_1p5']}
	if rows.len == 0 {
		content.children << render_empty_state(empty_border)
	} else {
		content.children << Element{kind: .v_flex, styles: ['gap_1p5'], children: rows}
	}
	content.children << add_input
	return Element{kind: .v_flex, styles: ['gap_0p5'], children: [
		Element{kind: .label, text: title},
		Element{kind: .label, text: description, styles: ['size_small', 'color_muted']},
		content,
	]}
}

pub fn render_empty_state(border_color Hsla) Element {
	return Element{
		kind: .h_flex
		styles: ['p_2', 'rounded_md', 'border_1', 'border_dashed']
		border_color: border_color
		children: [Element{kind: .label, text: 'Nothing configured', styles: ['size_small', 'color_disabled']}]
	}
}

pub fn render_host_row(index int, host string, cx &Context) Element {
	host_for_delete := host.clone()
	host_for_update := host.clone()
	settings_window := cx.weak_window()
	return Element{
		kind: .settings_input_field
		id: 'sandbox-host-${index}'
		text: host
		tab_index: 0
		styles: ['buffer_font', 'color_default']
		action_slot: [Element{
			kind: .icon_button
			id: 'sandbox-host-delete-${index}'
			icon: 'trash'
			styles: ['icon_size_small', 'icon_color_muted']
			tooltip: 'Remove Domain'
			on_click: Action{kind: .remove_host, window: settings_window, text: host_for_delete}
		}]
		on_confirm: Action{kind: .update_host, window: settings_window, text: host_for_update}
	}
}

pub fn render_add_host_input(cx &Context) Element {
	return Element{
		kind: .settings_input_field
		id: 'sandbox-host-new'
		placeholder: 'Add domain (e.g. github.com or *.npmjs.org)…'
		tab_index: 0
		styles: ['buffer_font', 'display_clear_button', 'display_confirm_button', 'clear_on_confirm']
		on_confirm: Action{kind: .add_host, window: cx.weak_window()}
	}
}

pub fn render_path_row(index int, path utilpaths.Path, cx &Context) Element {
	path_for_delete := utilpaths.clone_path(&path)
	path_for_update := utilpaths.clone_path(&path)
	settings_window := cx.weak_window()
	return Element{
		kind: .settings_input_field
		id: 'sandbox-path-${index}'
		text: utilpaths.lossy_os(&path.raw, path.style)
		tab_index: 0
		styles: ['buffer_font', 'color_default']
		action_slot: [Element{
			kind: .icon_button
			id: 'sandbox-path-delete-${index}'
			icon: 'trash'
			styles: ['icon_size_small', 'icon_color_muted']
			tooltip: 'Remove Path'
			on_click: Action{kind: .remove_path, window: settings_window, path: path_for_delete}
		}]
		on_confirm: Action{kind: .update_path, window: settings_window, path: path_for_update}
	}
}

pub fn render_add_path_input(cx &Context) Element {
	return Element{
		kind: .settings_input_field
		id: 'sandbox-path-new'
		placeholder: 'Add an absolute path (e.g. /path/to/directory)…'
		tab_index: 0
		styles: ['buffer_font', 'display_clear_button', 'display_confirm_button', 'clear_on_confirm']
		on_confirm: Action{kind: .add_path, window: cx.weak_window()}
	}
}
