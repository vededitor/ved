// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

pub fn (settings &SettingsContent) read(path string) ?Value {
	return settings.read_path(path.split('.'))
}

pub fn (settings &SettingsContent) read_path(path []string) ?Value {
	return value_at_path(&settings.root, path, 0)
}

fn value_at_path(value &Value, path []string, index int) ?Value {
	if index == path.len { return value.clone() }
	child := value.fields[path[index]] or { return none }
	return value_at_path(&child, path, index + 1)
}

pub fn (settings &SettingsContent) has(path string) bool { return settings.read(path) != none }

pub fn (mut settings SettingsContent) write(path string, value ?Value) {
	settings.write_path(path.split('.'), value)
}

pub fn (mut settings SettingsContent) write_path(path []string, value ?Value) {
	if path.len == 0 {
		if item := value { settings.root = item } else { settings.root = Value{ kind: .object } }
		return
	}
	write_value_path(mut settings.root, path, 0, value)
}

fn write_value_path(mut current Value, path []string, index int, value ?Value) {
	if current.kind !in [.object, .variant] { current = Value{ kind: .object } }
	key := path[index].clone()
	if index == path.len - 1 {
		if item := value { current.fields[key] = item } else { current.fields.delete(key) }
		return
	}
	// Keep the old map entry owned until replacement; the recursive edit owns
	// its independent copy instead of aliasing storage released on reinsertion.
	mut child := if key in current.fields { current.fields[key].clone() } else { Value{ kind: .object } }
	write_value_path(mut child, path, index + 1, value)
	current.fields[key] = child
}

pub fn (field &SettingField) pick(settings &SettingsContent, cx &PageContext) ?Value {
	if field.unimplemented { return Value{ kind: .unimplemented } }
	if pick := field.pick_fn { return pick(settings, cx) }
	if field.language { return language_settings_field(settings, field.path, cx) }
	if value := settings.read(field.path) { return value }
	for path in field.fallback_paths { if value := settings.read(path) { return value } }
	if value := field.default_value { return value.clone() }
	return none
}

pub fn (field &SettingField) write(mut settings SettingsContent, value ?Value, cx &PageContext) ! {
	if field.unimplemented {
		return error('This source setting is marked unimplemented and cannot be written through its UI field')
	}
	if write := field.write_fn {
		write(mut settings, value, cx)
		return
	}
	if field.language {
		language_settings_field_mut(mut settings, value, field.path, cx)
		return
	}
	settings.write(field.path, value)
}

pub fn (field &SettingField) organization_value(organization &OrganizationConfiguration) ?Value {
	if field.unimplemented { return none }
	if pick := field.organization_override { return pick(organization) }
	return none
}

pub fn (item &DynamicItem) active_fields(settings &SettingsContent, cx &PageContext) ?[]SettingItem {
	index := item.pick_discriminant(settings, cx)?
	if index < 0 || index >= item.fields.len { return none }
	return item.fields[index].clone()
}

// page_data.rs:9833. A missing selected-language field inherits the global
// language default, including when the language entry itself is absent.
pub fn language_settings_field(settings &SettingsContent, path string, cx &PageContext) ?Value {
	if language := cx.active_language {
		mut location := ['project', 'all_languages', 'languages', language.clone()]
		location << path.split('.')
		if value := settings.read_path(location) { return value }
	}
	return settings.read('project.all_languages.defaults.' + path)
}

// page_data.rs:9850. Writing None still creates the selected language entry,
// mirroring entry(...).or_default() before assigning the optional field.
pub fn language_settings_field_mut(mut settings SettingsContent, value ?Value, path string, cx &PageContext) {
	mut location := ['project', 'all_languages']
	if language := cx.active_language {
		location << ['languages', language.clone()]
	} else {
		location << 'defaults'
	}
	location << path.split('.')
	settings.write_path(location, value)
}

// page_data.rs:11803.
pub fn show_scrollbar_or_editor(settings &SettingsContent, show FieldPicker, cx &PageContext) ?Value {
	if value := show(settings, cx) { return value }
	return settings.read('editor.scrollbar.show')
}

// concat_sections!'s Vec and boxed-slice forms both preserve array order and
// allocate for the exact total length; V owns and initializes every element.
pub fn concat_sections(sections [][]SettingsPageItem) []SettingsPageItem {
	mut capacity := 0
	for items in sections { capacity += items.len }
	mut result := []SettingsPageItem{cap: capacity}
	for items in sections { result << items.clone() }
	assert result.len == capacity
	return result
}

// page_data.rs:11822.
pub fn write_vim_mode(mut settings SettingsContent, value ?Value, _ &PageContext) {
	write_vim_mode_inner(mut settings, value)
}

// page_data.rs:11828.
pub fn write_vim_mode_inner(mut settings SettingsContent, value ?Value) {
	if current := value {
		if current.kind == .boolean && current.boolean {
			if helix := settings.read('helix_mode') {
				if helix.kind == .boolean && helix.boolean {
					settings.write('helix_mode', sv_bool(false))
				}
			}
		}
		settings.write('vim_mode', current)
	} else {
		settings.write('vim_mode', none)
	}
}

// page_data.rs:11835.
pub fn write_helix_mode(mut settings SettingsContent, value ?Value, _ &PageContext) {
	write_helix_mode_inner(mut settings, value)
}

// page_data.rs:11841.
pub fn write_helix_mode_inner(mut settings SettingsContent, value ?Value) {
	if current := value {
		if current.kind == .boolean && current.boolean {
			if vim := settings.read('vim_mode') {
				if vim.kind == .boolean && vim.boolean {
					settings.write('vim_mode', sv_bool(false))
				}
			}
		}
		settings.write('helix_mode', current)
	} else {
		settings.write('helix_mode', none)
	}
}
