module settingspage

// Source: zed/crates/settings_ui/src/page_data.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
// Data declarations retain source order, labels, descriptions, paths, scopes and metadata.

// Translated from page_data.rs:7226.
fn debugger_general_section(_ &PageContext) []SettingsPageItem {
	return [
		section('General'),
		setting(SettingItem{
			title:       'Stepping Granularity'
			description: 'Determines the stepping granularity for debug operations.'
			field:       SettingField{
				json_path:   'debugger.stepping_granularity'
				path:        'debugger.stepping_granularity'
				source_line: 7232
			}
			files:       user
			source_line: 7229
		}),
		setting(SettingItem{
			title:       'Save Breakpoints'
			description: 'Whether breakpoints should be reused across Zed sessions.'
			field:       SettingField{
				json_path:   'debugger.save_breakpoints'
				path:        'debugger.save_breakpoints'
				source_line: 7255
			}
			files:       user
			source_line: 7252
		}),
		setting(SettingItem{
			title:       'Timeout'
			description: 'Time in milliseconds until timeout error when connecting to a TCP debug adapter.'
			field:       SettingField{
				json_path:   'debugger.timeout'
				path:        'debugger.timeout'
				source_line: 7278
			}
			files:       user
			source_line: 7275
		}),
		setting(SettingItem{
			title:       'Log DAP Communications'
			description: 'Whether to log messages between active debug adapters and Zed.'
			field:       SettingField{
				json_path:   'debugger.log_dap_communications'
				path:        'debugger.log_dap_communications'
				source_line: 7292
			}
			files:       user
			source_line: 7289
		}),
		setting(SettingItem{
			title:       'Format DAP Log Messages'
			description: 'Whether to format DAP messages when adding them to debug adapter logger.'
			field:       SettingField{
				json_path:   'debugger.format_dap_log_messages'
				path:        'debugger.format_dap_log_messages'
				source_line: 7315
			}
			files:       user
			source_line: 7312
		}),
	]
}

// Translated from page_data.rs:7225.
pub fn debugger_page(cx &PageContext) SettingsPage {
	mut items := []SettingsPageItem{}
	items << debugger_general_section(cx)
	return SettingsPage{
		title: 'Debugger'
		items: items
	}
}
