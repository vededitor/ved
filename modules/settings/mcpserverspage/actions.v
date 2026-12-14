module mcpserverspage

import sync.arc

pub fn dispatch_element(mut window SettingsWindow, element &Element, state ToggleState, mut host Host) {
	if element.disabled { return }
	if element.windows.len > 0 {
		mut owner := element.windows[0].upgrade() or {
			host.log_error('Settings window is no longer available.')
			return
		}
		valid := owner.get().id == window.identity.get().id
		owner.drop()
		if !valid {
			host.log_error('Settings window does not match the callback.')
			return
		}
	}
	match element.action {
		'configure' {
			mut existing := ?ExistingSettings(none)
			mut transport := McpTransport.stdio
			if element.settings.len > 0 {
				settings := &element.settings[0]
				if settings.kind == .http { transport = .http }
				existing = ExistingSettings{ id: element.server_id.clone(), settings: settings.clone() }
			}
			open_mcp_server_form(mut window, transport, existing, mut host)
		}
		'add-server' { open_mcp_server_form(mut window, element.transport, none, mut host) }
		'uninstall' { uninstall_server(&element.server_id, element.flag, mut host) }
		'toggle-server' {
			if element.owners.len == 0 { return }
			store := element.owners[0].get()
			enabled := state == .selected
			if enabled {
				mut servers := host.get_server(store, &element.server_id)
				if servers.len > 0 { host.start_server(store, servers.pop()) }
			} else {
				host.stop_server(store, &element.server_id) or { host.log_error(err.msg()) }
			}
			fs := host.fs()
			host.schedule_settings_write(SettingsWrite{ fs: fs, kind: .set_enabled, id: element.server_id.clone(), enabled: enabled })
		}
		'logout' {
			if element.owners.len > 0 {
				host.logout_server(element.owners[0].get(), &element.server_id) or { host.log_error(err.msg()) }
			}
		}
		'authenticate' {
			if element.owners.len > 0 {
				host.authenticate_server(element.owners[0].get(), &element.server_id) or { host.log_error(err.msg()) }
			}
		}
		'extensions' {
			if original := element.original_window {
				host.activate_application(true)
				host.activate_window(original) or {
					host.log_error(err.msg())
					return
				}
				host.show_context_server_extensions(original) or { host.log_error(err.msg()) }
			}
		}
		'remove-kv' {
			if window.forms.len > 0 {
				match element.kv_kind {
					.env {
						if element.row_index >= 0 && element.row_index < window.forms[0].env.len {
							window.forms[0].env.delete(element.row_index)
						}
					}
					.header {
						if element.row_index >= 0 && element.row_index < window.forms[0].headers.len {
							window.forms[0].headers.delete(element.row_index)
						}
					}
				}
			}
			host.notify(window.identity.get().id)
		}
		'add-kv' {
			row := new_kv_row(none, none, mut host)
			if window.forms.len > 0 {
				match element.kv_kind {
					.env { window.forms[0].env << row }
					.header { window.forms[0].headers << row }
				}
			}
			host.notify(window.identity.get().id)
		}
		'cancel-form' {
			window.forms = []McpServerForm{}
			host.pop_subpage(window.identity.get())
		}
		'save-form' { save_mcp_server_form(mut window, mut host) }
		else {}
	}
}

pub fn write_context_server_timeout(value ?u64, mut host Host) {
	fs := host.fs()
	host.schedule_settings_write(SettingsWrite{ fs: fs, kind: .timeout, timeout: value })
}

pub fn (window &'a SettingsWindow) identity['a]() &'a arc.Arc[Resource] { return &window.identity }
