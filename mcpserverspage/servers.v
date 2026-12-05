module mcpserverspage

import sync.arc

pub fn get_context_server_store(window &SettingsWindow, mut host Host) []arc.Arc[Resource] {
	projects := host.active_project(window.identity.get())
	if projects.len == 0 { return []arc.Arc[Resource]{} }
	return [host.context_server_store(projects[0].get())]
}

pub fn resolve_extension_for_context_server(id &string, mut host Host) []ExtensionMatch {
	entries := host.installed_extensions()
	for i in 0 .. entries.len {
		entry := &entries[i]
		if *id in entry.manifest.get().context_servers {
			id_owner := entries[i].id.clone()
			manifest_owner := entries[i].manifest.clone()
			return [ExtensionMatch{ id: id_owner, manifest: manifest_owner }]
		}
	}
	return []ExtensionMatch{}
}

pub fn resolve_extension_display_name(id &string, mut host Host) ?string {
	entries := host.installed_extensions()
	for i in 0 .. entries.len {
		manifest := entries[i].manifest.get()
		if *id !in manifest.context_servers { continue }
		for suffix in [' MCP Server', ' MCP', ' Context Server'] {
			if manifest.name.ends_with(suffix) {
				return manifest.name[..manifest.name.len - suffix.len].clone()
			}
		}
		return manifest.name.clone()
	}
	return none
}

pub fn extension_only_provides_context_server(manifest &ExtensionManifest) bool {
	return manifest.context_servers.len == 1 && manifest.themes.len == 0 && manifest.icon_themes.len == 0 && manifest.languages.len == 0 && manifest.grammars.len == 0 && manifest.language_servers.len == 0 && manifest.slash_commands.len == 0 && manifest.snippets == none && manifest.debug_locators.len == 0
}

pub fn uninstall_server(id &string, provided_by_extension bool, mut host Host) {
	if provided_by_extension {
		matches := resolve_extension_for_context_server(id, mut host)
		if matches.len > 0 && extension_only_provides_context_server(matches[0].manifest.get()) {
			host.detach_operation(host.begin_uninstall(matches[0].id.clone()))
		}
	}
	host.schedule_settings_write(SettingsWrite{ fs: host.fs(), kind: .remove, id: id.clone() })
}

pub fn map_server_status(status &ServerStatus) StatusKind { return status.kind }

pub fn render_configure_button(id &string, window arc.Weak[Resource], settings ?ServerSettings) Element {
	return Element{
		kind:      'icon-button'
		id:        'mcp-configure-btn-${*id}'
		text:      'Settings'
		attrs:     [
			'icon-size:small',
			'tab-index:0',
			'tooltip:Configure MCP Server',
		]
		action:    'configure'
		server_id: id.clone()
		windows:   [window]
		settings:  if value := settings {
			[value]
		} else {
			[]ServerSettings{}
		}
	}
}

pub fn render_uninstall_button(id &string, provided_by_extension bool) Element {
	return Element{
		kind:      'icon-button'
		id:        'mcp-uninstall-btn-${*id}'
		text:      'Trash'
		attrs:     [
			'icon-size:small',
			'tab-index:0',
			'tooltip:Uninstall MCP Server',
		]
		action:    'uninstall'
		server_id: id.clone()
		flag:      provided_by_extension
	}
}

pub fn render_toggle_switch(id &string, store &arc.Arc[Resource], enabled bool, transitioning bool) Element {
	return Element{
		kind:      'switch'
		id:        'mcp-toggle-${*id}'
		attrs:     ['tab-index:0', if enabled { 'state:selected' } else { 'state:unselected' }]
		disabled:  transitioning
		flag:      enabled
		action:    'toggle-server'
		server_id: id.clone()
		owners:    [store.clone()]
	}
}

fn feedback(children []Element) Element {
	return Element{ kind: 'h-flex', attrs: ['py:1', 'min-w:0', 'w-full', 'gap:1', 'justify-between'], children: children }
}

fn feedback_message(name string, color string, text string, error_layout bool) Element {
	message := label(text, ['color:muted', 'size:small'])
	return Element{
		kind:     'h-flex'
		attrs:    ['min-w:0', 'w-full', 'gap:2']
		children: [
			icon(name, color),
			if error_layout {
				Element{ kind: 'div', attrs: ['min-w:0', 'flex:1'], children: [message] }
			} else {
				message
			},
		]
	}
}

fn server_action_button(button_id string, text string, action string, id &string, store &arc.Arc[Resource]) Element {
	return Element{
		kind:      'button'
		id:        button_id
		text:      text
		attrs:     ['style:outlined', 'label-size:small']
		action:    action
		server_id: id.clone()
		owners:    [store.clone()]
	}
}

pub fn render_status_details(status &ServerStatus, id &string, store &arc.Arc[Resource], show_logout bool) []Element {
	match status.kind {
		.error {
			mut children := [feedback_message('XCircle', 'error', status.message.clone(), true)]
			if show_logout {
				children << server_action_button('error-logout', 'Log Out', 'logout', id, store)
			}
			return [feedback(children)]
		}
		.auth_required {
			return [feedback([
				feedback_message('Info', 'muted', 'Authenticate to connect this server', false),
				server_action_button('authenticate-server', 'Authenticate', 'authenticate', id, store),
			])]
		}
		.client_secret_required {
			return [feedback([feedback_message('Info', 'muted', 'A client secret is required to connect this server', false)])]
		}
		.authenticating {
			return [Element{
				kind:     'h-flex'
				attrs:    ['mt:1', 'min-w:0', 'w-full', 'gap:2']
				children: [Element{
					kind:  'div'
					attrs: [
						'size:3',
						'flex-shrink:0',
					]
				}, label('Authenticating…', [
					'color:muted',
					'size:small',
				])]
			}]
		}
		.running {
			if show_logout {
				return [Element{ kind: 'h-flex', attrs: ['py:1', 'w-full', 'justify-end'], children: [server_action_button('running-logout', 'Log Out', 'logout', id, store)] }]
			}
		}
		else {}
	}
	return []Element{}
}

// Determine the source from the configured settings rather than the runtime
// configuration: a custom (Stdio/HTTP) server that is disabled or not yet
// started has no runtime configuration, and must not be mistaken for an
// extension-provided server.
// ContextServerRegistry is per-project (not a global), so we skip tool count
// in the settings UI for now.
// Build toggle switch
// Surface invalid settings (which prevent the server from starting at all)
// ahead of runtime status feedback, so the misconfiguration is visible.
pub fn render_context_server(window &SettingsWindow, id &string, store &arc.Arc[Resource], mut host Host) Element {
	info := host.server_info(store.get(), id)
	status := info.status or { ServerStatus{ kind: .stopped } }
	transitioning := status.kind == .starting || status.kind == .authenticating
	provided_by_extension := info.extension_provided
	name := if provided_by_extension {
		resolve_extension_display_name(id, mut host) or { id.clone() }
	} else {
		id.clone()
	}
	show_logout := info.configuration_present && info.runtime_http && !info.static_auth_header
	tool_count := 0
	mut actions := []Element{}
	if !provided_by_extension {
		actions << render_configure_button(id, window.identity.downgrade(), info.settings)
	}
	actions << render_uninstall_button(id, provided_by_extension)
	actions << render_toggle_switch(id, store, info.enabled, transitioning)
	if status.kind == .running && tool_count > 0 {
		actions << label(if tool_count == 1 { '1 tool' } else { '${tool_count} tools' }, ['detail-label'])
	}
	if message := settings_validation_error(info.settings, mut host) {
		actions << render_form_error(message)
	} else {
		actions << render_status_details(&status, id, store, show_logout)
	}
	return Element{
		kind:     'ai-setting-item'
		id:       id.clone()
		text:     name
		attrs:    [
			'status:${map_server_status(&status)}',
			if provided_by_extension { 'source:extension' } else { 'source:custom' },
		]
		children: actions
	}
}

pub fn render_server_list(window &SettingsWindow, ids &[]string, store &arc.Arc[Resource], mut host Host) Element {
	mut children := []Element{}
	for i, id in ids {
		if i > 0 { children << Element{ kind: 'divider', attrs: ['horizontal', 'dashed'] } }
		children << render_context_server(window, id, store, mut host)
	}
	return Element{ kind: 'v-flex', attrs: ['w-full', 'gap:1'], children: children }
}

pub fn render_empty_state() Element {
	return empty_state('No MCP servers added yet. Click "Add Server" to get started.')
}

pub fn render_no_project_state() Element {
	return empty_state('No active project found. Open a workspace to manage MCP servers.')
}

fn empty_state(text string) Element {
	return Element{
		kind:     'h-flex'
		attrs:    ['p:4', 'justify-center', 'border:1', 'border-dashed', 'border-color:border/0.6',
			'rounded:sm']
		children: [label(text, ['color:muted', 'size:small'])]
	}
}

pub fn render_context_server_timeout() Element {
	return Element{
		kind:        'setting-item'
		text:        'MCP Server Timeout'
		description: 'Default timeout in seconds for MCP server tool calls.'
		attrs:       [
			'json-path:context_server_timeout',
			'organization-override:none',
			'metadata:none',
			'files:user|project',
			'index:0',
			'flags:false,false',
		]
		action:      'context-server-timeout'
	}
}

pub fn render_mcp_servers_page(window &SettingsWindow, scroll &arc.Arc[Resource], mut host Host) Element {
	stores := get_context_server_store(window, mut host)
	mut server_list := Element{}
	if stores.len > 0 {
		ids := host.server_ids(stores[0].get())
		server_list = if ids.len == 0 {
			render_empty_state()
		} else {
			render_server_list(window, &ids, &stores[0], mut host)
		}
	} else {
		server_list = render_no_project_state()
	}
	return Element{
		kind:     'v-flex'
		id:       'mcp-servers-page'
		attrs:    ['track-scroll', 'size-full', 'pt:2.5', 'pb:16', 'overflow-y-scroll']
		owners:   [scroll.clone()]
		children: [
			Element{
				kind:     'v-flex'
				attrs:    ['w-full', 'px:8', 'gap:2']
				children: [Element{
					kind:     'v-flex'
					children: [
						label('Configured Servers', []string{}),
						label('Manage servers connected directly or via extensions.', [
							'size:small',
							'color:muted',
						]),
					]
				}, server_list, Element{ kind: 'divider', attrs: ['horizontal'] }]
			},
			render_context_server_timeout(),
		]
	}
}

// Stable handle so the button keeps focus state across renders and can show a
// focus ring even when the page is opened (and the button auto-focused) via a
// mouse click, where `focus_visible` styling is suppressed.
pub fn render_add_server_popover(window &SettingsWindow, mut host Host) Element {
	focused := host.is_focused(window.add_server_focus.get())
	return Element{
		kind:     'div'
		attrs:    ['rounded:md', 'border:1',
			if focused { 'border-color:border_focused' } else { 'border-color:transparent-black' }]
		children: [Element{
			kind:     'popover'
			id:       'add-mcp-server-popover'
			attrs:    ['anchor:top-right']
			children: [
				Element{
					kind:   'button'
					id:     'add-mcp-server'
					text:   'Add Server'
					attrs:  [
						'style:outlined',
						'track-focus',
						'tab-index:0',
						'tab-stop:true',
						'start-icon:Plus',
						'icon-size:small',
						'icon-color:muted',
						'label-size:small',
					]
					owners: [window.add_server_focus.clone()]
				},
				Element{
					kind:     'context-menu'
					children: [
						Element{ kind: 'entry', text: 'Add Local Server', action: 'add-server', transport: .stdio, windows: [window.identity.downgrade()] },
						Element{ kind: 'entry', text: 'Add Remote Server', action: 'add-server', transport: .http, windows: [window.identity.downgrade()] },
						Element{ kind: 'separator' },
						Element{ kind: 'entry', text: 'Install from Extensions', action: 'extensions', original_window: window.original_window },
					]
				},
			]
		}]
	}
}
