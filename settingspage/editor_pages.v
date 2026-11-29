// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// page_data.rs:1782
pub fn editor_page(cx &PageContext) SettingsPage {
	return SettingsPage{
		title: 'Editor'
		items: concat_sections([
			editor_auto_save_section(cx),
			editor_which_key_section(cx),
			editor_multibuffer_section(cx),
			editor_scrolling_section(cx),
			editor_signature_help_section(cx),
			editor_hover_popover_section(cx),
			editor_drag_and_drop_selection_section(cx),
			editor_gutter_section(cx),
			editor_scrollbar_section(cx),
			editor_minimap_section(cx),
			editor_toolbar_section(cx),
			editor_vim_settings_section(cx),
			language_settings_data(cx),
		])
	}
}

fn editor_auto_save_mode_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return appearance_variant_pick(settings, 'workspace.autosave')
}

fn editor_auto_save_discriminant(settings &SettingsContent, _ &PageContext) ?int {
	current := settings.read('workspace.autosave')?
	return match current.variant_name() {
		'Off' { 0 }
		'AfterDelay' { 1 }
		'OnFocusChange' { 2 }
		'OnWindowChange' { 3 }
		else { return none }
	}
}

// page_data.rs:1803. Re-selecting AfterDelay preserves the current duration;
// entering it from any other variant initializes a 1000 millisecond delay.
fn editor_auto_save_mode_write(mut settings SettingsContent, value ?Value, _ &PageContext) {
	selected := value or {
		settings.write('workspace.autosave', none)
		return
	}
	current := settings.read('workspace.autosave') or { sv_variant('Off', {}) }
	converted := match selected.variant_name() {
		'Off' { sv_variant('Off', {}) }
		'AfterDelay' {
			milliseconds := if current.variant_name() == 'AfterDelay' {
				current.field('milliseconds') or { return }
			} else {
				sv_uint(1000)
			}
			sv_variant('AfterDelay', {
				'milliseconds': milliseconds
			})
		}
		'OnFocusChange' { sv_variant('OnFocusChange', {}) }
		'OnWindowChange' { sv_variant('OnWindowChange', {}) }
		else { return }
	}
	settings.write('workspace.autosave', converted)
}

fn editor_auto_save_delay_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return appearance_variant_member(settings, 'workspace.autosave', 'AfterDelay', 'milliseconds')
}

// page_data.rs:1858. Clearing this field removes autosave itself. A present
// delay only edits an existing AfterDelay variant; it does not select one.
fn editor_auto_save_delay_write(mut settings SettingsContent, value ?Value, _ &PageContext) {
	selected := value or {
		settings.write('workspace.autosave', none)
		return
	}
	mut current := settings.read('workspace.autosave') or { return }
	if current.variant_name() != 'AfterDelay' { return }
	current.fields['milliseconds'] = selected.clone()
	settings.write('workspace.autosave', current)
}

fn editor_git_gutter_width_mode_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return appearance_variant_pick(settings, 'editor.gutter.git_gutter_width')
}

fn editor_git_gutter_width_discriminant(settings &SettingsContent, _ &PageContext) ?int {
	current := settings.read('editor.gutter.git_gutter_width')?
	return match current.variant_name() {
		'Default' { 0 }
		'Custom' { 1 }
		else { return none }
	}
}

// page_data.rs:2516. Writing None still creates the optional gutter settings
// object; the common SettingsContent writer materializes missing parents.
fn editor_git_gutter_width_mode_write(mut settings SettingsContent, value ?Value, _ &PageContext) {
	selected := value or {
		settings.write('editor.gutter.git_gutter_width', none)
		return
	}
	converted := match selected.variant_name() {
		'Default' { sv_variant('Default', {}) }
		'Custom' {
			width := appearance_variant_member(settings, 'editor.gutter.git_gutter_width', 'Custom', 'value') or { sv_float(3.0) }
			sv_variant('Custom', {
				'value': width
			})
		}
		else { return }
	}
	settings.write('editor.gutter.git_gutter_width', converted)
}

fn editor_git_gutter_custom_width_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return appearance_variant_member(settings, 'editor.gutter.git_gutter_width', 'Custom', 'value')
}

fn editor_git_gutter_custom_width_write(mut settings SettingsContent, value ?Value, _ &PageContext) {
	selected := value or { return }
	mut current := settings.read('editor.gutter.git_gutter_width') or { return }
	if current.variant_name() != 'Custom' { return }
	current.fields['value'] = selected.clone()
	settings.write('editor.gutter.git_gutter_width', current)
}
