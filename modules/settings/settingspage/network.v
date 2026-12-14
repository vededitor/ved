// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// Generated declarative data; see scripts/emit_settings_services.py.
// Nontrivial field callbacks are translated explicitly in the *_behavior.v files.

// page_data.rs:9787 — network_section
fn network_network_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Network'),
		setting(services_setting_9790()),
		setting(services_setting_9807()),
	]
}

// page_data.rs:9786 — network_page
pub fn network_page(cx &PageContext) SettingsPage {
	mut items := []SettingsPageItem{}
	items << network_network_section(cx)
	return SettingsPage{
		title: 'Network'
		items: items
	}
}

// page_data.rs:9790
fn services_setting_9790() SettingItem {
	return SettingItem{
		source_line: 9790
		title:       'Proxy'
		description: 'The proxy to use for network requests.'
		field:       SettingField{
			source_line: 9790
			json_path:   'proxy'
			path:        'proxy'
		}
		metadata:    SettingsFieldMetadata{
			placeholder: 'socks5h://localhost:10808'
		}
		files:       user
	}
}

// page_data.rs:9807
fn services_setting_9807() SettingItem {
	return SettingItem{
		source_line: 9807
		title:       'Server URL'
		description: 'The URL of the Zed server to connect to.'
		field:       SettingField{
			source_line: 9807
			json_path:   'server_url'
			path:        'server_url'
		}
		metadata:    SettingsFieldMetadata{
			placeholder: 'https://zed.dev'
		}
		files:       user
	}
}
