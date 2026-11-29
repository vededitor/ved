// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// page_data.rs:85
pub fn developer_page(cx &PageContext) SettingsPage {
	mut items := []SettingsPageItem{}
	if cx.feature_flag_overrides_enabled {
		items << section('Feature Flags')
		items << subpage(SubPageLink{
			source_line: 93
			title:       'Feature Flags'
			page_type:   .other
			json_path:   'feature_flags'
			in_json:     true
			files:       user
			renderer:    'crate::pages::render_feature_flags_page'
		})
	}
	items << section('Instrumentation')
	items << setting(developer_page_field_106())
	return SettingsPage{ title: 'Developer', items: items }
}

// page_data.rs:138
pub fn general_page(cx &PageContext) SettingsPage {
	return SettingsPage{
		title: 'General'
		items: concat_sections([
			general_general_settings_section(cx),
			general_security_section(cx),
			general_workspace_restoration_section(cx),
			general_scoped_settings_section(cx),
			general_privacy_section(cx),
			general_auto_update_section(cx),
			general_extensions_section(cx),
		])
	}
}

// page_data.rs:1691
pub fn keymap_page(cx &PageContext) SettingsPage {
	return SettingsPage{
		title: 'Keymap'
		items: concat_sections([
			keymap_keybindings_section(cx),
			keymap_base_keymap_section(cx),
			keymap_modal_editing_section(cx),
		])
	}
}

// page_data.rs:406,421. These underlying callbacks are deliberately retained
// even though the source wraps their fields in its unimplemented UI adapter.
fn general_entire_settings_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return settings.root.clone()
}

fn general_scoped_settings_write(mut _ SettingsContent, _ ?Value, _ &PageContext) {}

// page_data.rs:530. Unlike optional fields, this concrete bool resets to true.
fn general_suggest_extensions_write(mut settings SettingsContent, value ?Value, _ &PageContext) {
	settings.write('extension.suggest_extensions', value or { sv_bool(true) })
}

// page_data.rs:1700. A missing original window is a no-op. Once a handle was
// supplied, removal of this settings window still occurs when its update fails.
fn general_open_keymap(mut window PageWindow, mut cx PageContext) {
	original_id := original_page_window_id(&window) or { return }
	if original_id !in cx.window_update_errors {
		if mut original_window := cx.windows[original_id] {
			if original_window.available {
				dispatch_page_action('zed_actions::OpenKeymap', mut original_window, mut cx)
				activate_page_window(mut original_window, mut cx)
			}
		}
	}
	remove_page_window(mut window, mut cx)
}

// Borrow the retained optional handle before the mutable window callbacks.
fn original_page_window_id(window &PageWindow) ?string {
	if original_id := window.original_window { return original_id.clone() }
	return none
}
