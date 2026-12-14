// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// page_data.rs:556
pub fn appearance_page(cx &PageContext) SettingsPage {
	return SettingsPage{
		title: 'Appearance'
		items: concat_sections([
			appearance_theme_section(cx),
			appearance_buffer_font_section(cx),
			appearance_ui_font_section(cx),
			appearance_agent_panel_font_section(cx),
			appearance_markdown_preview_font_section(cx),
			appearance_mermaid_font_section(cx),
			appearance_text_rendering_section(cx),
			appearance_cursor_section(cx),
			appearance_highlighting_section(cx),
			appearance_guides_section(cx),
		])
	}
}

// These defaults are the external constructors used by the source. Their
// values were checked in settings_content/src/theme.rs and theme/icon_theme.rs
// at the same pinned revision; they do not represent the effective user theme.
fn appearance_default_theme() Value {
	return sv_variant('Dynamic', {
		'mode':  sv_variant('System', {})
		'light': sv_text('One Light')
		'dark':  sv_text('One Dark')
	})
}

fn appearance_default_icon_theme() Value {
	return sv_variant('Static', {
		'value': sv_text('Zed (Default)')
	})
}

fn appearance_variant_pick(settings &SettingsContent, path string) ?Value {
	current := settings.read(path)?
	return sv_variant(current.variant_name(), {})
}

fn appearance_theme_variant_index(settings &SettingsContent, path string) ?int {
	current := settings.read(path)?
	return match current.variant_name() {
		'Static' { 0 }
		'Dynamic' { 1 }
		else { return none }
	}
}

fn appearance_variant_member(settings &SettingsContent, path string, tag string, member string) ?Value {
	current := settings.read(path)?
	if current.variant_name() != tag { return none }
	return current.field(member)
}

// Theme fields use get_or_insert_default before matching. Icon-theme fields
// instead use as_mut, so editing them cannot create an absent icon selection.
fn appearance_write_theme_member(mut settings SettingsContent, value ?Value, path string, tag string, member string, create_default bool) {
	selected := value or { return }
	mut current := Value{}
	if existing := settings.read(path) {
		current = existing
	} else {
		if !create_default { return }
		current = appearance_default_theme()
		settings.write(path, current.clone())
	}
	if current.variant_name() != tag { return }
	current.fields[member] = selected.clone()
	settings.write(path, current)
}

// page_data.rs:582,761. Changing between static and dynamic modes preserves
// the selected names and resolves System using the supplied app appearance.
fn appearance_write_theme_mode(mut settings SettingsContent, value ?Value, path string, default_selection Value, cx &PageContext) {
	selected := value or {
		settings.write(path, none)
		return
	}
	mut current := Value{}
	if existing := settings.read(path) {
		current = existing
	} else {
		current = default_selection.clone()
		settings.write(path, current.clone())
	}
	match selected.variant_name() {
		'Static' {
			if current.variant_name() == 'Static' { return }
			if current.variant_name() != 'Dynamic' { return }
			mode := current.field('mode') or { return }
			selected_side := match mode.variant_name() {
				'Light' { 'light' }
				'Dark' { 'dark' }
				'System' {
					if cx.system_appearance == .light { 'light' } else { 'dark' }
				}
				else { return }
			}
			name := current.field(selected_side) or { return }
			current = sv_variant('Static', {
				'value': name
			})
		}
		'Dynamic' {
			if current.variant_name() == 'Dynamic' { return }
			if current.variant_name() != 'Static' { return }
			name := current.payload() or { return }
			current = sv_variant('Dynamic', {
				'mode':  sv_variant('System', {})
				'light': name.clone()
				'dark':  name.clone()
			})
		}
		else { return }
	}
	settings.write(path, current)
}

fn appearance_theme_mode_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return appearance_variant_pick(settings, 'theme.theme')
}

fn appearance_theme_discriminant(settings &SettingsContent, _ &PageContext) ?int {
	return appearance_theme_variant_index(settings, 'theme.theme')
}

fn appearance_theme_mode_write(mut settings SettingsContent, value ?Value, cx &PageContext) {
	appearance_write_theme_mode(mut settings, value, 'theme.theme', appearance_default_theme(), cx)
}

fn appearance_theme_name_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return appearance_variant_member(settings, 'theme.theme', 'Static', 'value')
}

fn appearance_theme_name_write(mut settings SettingsContent, value ?Value, _ &PageContext) {
	appearance_write_theme_member(mut settings, value, 'theme.theme', 'Static', 'value', true)
}

fn appearance_theme_appearance_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return appearance_variant_member(settings, 'theme.theme', 'Dynamic', 'mode')
}

fn appearance_theme_appearance_write(mut settings SettingsContent, value ?Value, _ &PageContext) {
	appearance_write_theme_member(mut settings, value, 'theme.theme', 'Dynamic', 'mode', true)
}

fn appearance_theme_light_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return appearance_variant_member(settings, 'theme.theme', 'Dynamic', 'light')
}

fn appearance_theme_light_write(mut settings SettingsContent, value ?Value, _ &PageContext) {
	appearance_write_theme_member(mut settings, value, 'theme.theme', 'Dynamic', 'light', true)
}

fn appearance_theme_dark_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return appearance_variant_member(settings, 'theme.theme', 'Dynamic', 'dark')
}

fn appearance_theme_dark_write(mut settings SettingsContent, value ?Value, _ &PageContext) {
	appearance_write_theme_member(mut settings, value, 'theme.theme', 'Dynamic', 'dark', true)
}

fn appearance_icon_theme_mode_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return appearance_variant_pick(settings, 'theme.icon_theme')
}

fn appearance_icon_theme_discriminant(settings &SettingsContent, _ &PageContext) ?int {
	return appearance_theme_variant_index(settings, 'theme.icon_theme')
}

fn appearance_icon_theme_mode_write(mut settings SettingsContent, value ?Value, cx &PageContext) {
	appearance_write_theme_mode(mut settings, value, 'theme.icon_theme', appearance_default_icon_theme(), cx)
}

fn appearance_icon_theme_name_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return appearance_variant_member(settings, 'theme.icon_theme', 'Static', 'value')
}

fn appearance_icon_theme_name_write(mut settings SettingsContent, value ?Value, _ &PageContext) {
	appearance_write_theme_member(mut settings, value, 'theme.icon_theme', 'Static', 'value', false)
}

fn appearance_icon_theme_appearance_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return appearance_variant_member(settings, 'theme.icon_theme', 'Dynamic', 'mode')
}

fn appearance_icon_theme_appearance_write(mut settings SettingsContent, value ?Value, _ &PageContext) {
	appearance_write_theme_member(mut settings, value, 'theme.icon_theme', 'Dynamic', 'mode', false)
}

fn appearance_icon_theme_light_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return appearance_variant_member(settings, 'theme.icon_theme', 'Dynamic', 'light')
}

fn appearance_icon_theme_light_write(mut settings SettingsContent, value ?Value, _ &PageContext) {
	appearance_write_theme_member(mut settings, value, 'theme.icon_theme', 'Dynamic', 'light', false)
}

fn appearance_icon_theme_dark_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return appearance_variant_member(settings, 'theme.icon_theme', 'Dynamic', 'dark')
}

fn appearance_icon_theme_dark_write(mut settings SettingsContent, value ?Value, _ &PageContext) {
	appearance_write_theme_member(mut settings, value, 'theme.icon_theme', 'Dynamic', 'dark', false)
}

fn appearance_buffer_line_height_mode_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return appearance_variant_pick(settings, 'theme.buffer_line_height')
}

fn appearance_buffer_line_height_discriminant(settings &SettingsContent, _ &PageContext) ?int {
	current := settings.read('theme.buffer_line_height')?
	return match current.variant_name() {
		'Comfortable' { 0 }
		'Standard' { 1 }
		'Custom' { 2 }
		else { return none }
	}
}

// page_data.rs:984. The conversion comes from theme::BufferLineHeight::value:
// Comfortable is 1.618f32, Standard is 1.3f32, and Custom retains its payload.
fn appearance_buffer_line_height_mode_write(mut settings SettingsContent, value ?Value, _ &PageContext) {
	selected := value or {
		settings.write('theme.buffer_line_height', none)
		return
	}
	current := settings.read('theme.buffer_line_height') or { sv_variant('Comfortable', {}) }
	converted := match selected.variant_name() {
		'Comfortable' { sv_variant('Comfortable', {}) }
		'Standard' { sv_variant('Standard', {}) }
		'Custom' {
			amount := match current.variant_name() {
				'Comfortable' { sv_float(f64(f32(1.618))) }
				'Standard' { sv_float(f64(f32(1.3))) }
				'Custom' { current.payload() or { return } }
				else { return }
			}
			sv_variant('Custom', {
				'value': amount
			})
		}
		else { return }
	}
	settings.write('theme.buffer_line_height', converted)
}

fn appearance_buffer_custom_line_height_pick(settings &SettingsContent, _ &PageContext) ?Value {
	return appearance_variant_member(settings, 'theme.buffer_line_height', 'Custom', 'value')
}

// page_data.rs:1042. As f32::max does, a NaN custom height becomes 1.0.
fn appearance_buffer_custom_line_height_write(mut settings SettingsContent, value ?Value, _ &PageContext) {
	selected := value or { return }
	mut current := settings.read('theme.buffer_line_height') or { return }
	if current.variant_name() != 'Custom' { return }
	amount := f32(selected.number)
	current.fields['value'] = sv_float(if amount >= 1.0 { f64(amount) } else { 1.0 })
	settings.write('theme.buffer_line_height', current)
}

// page_data.rs:1281,1305. The outer Option uses ?, so the fallback is only
// visited when a MarkdownPreviewSettingsContent object is already present.
fn appearance_markdown_font_family_pick(settings &SettingsContent, _ &PageContext) ?Value {
	if !settings.has('markdown_preview') { return none }
	if value := settings.read('markdown_preview.font_family') { return value }
	return settings.read('theme.ui_font_family')
}

fn appearance_markdown_code_font_family_pick(settings &SettingsContent, _ &PageContext) ?Value {
	if !settings.has('markdown_preview') { return none }
	if value := settings.read('markdown_preview.code_font_family') { return value }
	return settings.read('theme.buffer_font_family')
}
