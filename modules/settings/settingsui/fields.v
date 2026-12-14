// SPDX-License-Identifier: GPL-3.0-or-later
module settingsui

import modules.settings.settingspage

// Rust: settings_ui.rs:144
pub fn clone_setting_field(field settingspage.SettingField) settingspage.SettingField {
	return field.clone()
}

// Rust: settings_ui.rs:159
pub fn unimplemented_field_eq() bool { return true }

// Rust: settings_ui.rs:165
pub fn unimplemented_setting_field(field settingspage.SettingField) settingspage.SettingField {
	mut result := field.clone()
	result.unimplemented = true
	result.organization_override = none
	result.value_type = 'UnimplementedSettingField'
	return result
}

// Rust: settings_ui.rs:195
pub fn field_as_any(field settingspage.SettingField) settingspage.SettingField {
	return field.clone()
}

// Rust: settings_ui.rs:199
pub fn field_type_name(field &settingspage.SettingField, cx &Host) string {
	if field.unimplemented { return 'UnimplementedSettingField' }
	if field.value_type != '' { return field.value_type.clone() }
	if data := cx.field_types[field.path] { return data.name.clone() }
	return ''
}

// Rust: settings_ui.rs:203
pub fn field_type_id(field &settingspage.SettingField, cx &Host) string {
	return field_type_name(field, cx)
}

// Rust: settings_ui.rs:207
pub fn file_set_in(field &settingspage.SettingField, file &SettingsUiFile, cx &Host) (SettingsUiFile, bool) {
	resolved := cx.settings.resolve(field, file, false, cx)
	return resolved.file.clone(), resolved.value != none
}

// Rust: settings_ui.rs:214
pub fn reset_to_default_fn(field &settingspage.SettingField, current &SettingsUiFile, source &SettingsUiFile, cx &Host) ?UiBinding {
	if source.kind == .defaults || source.to_settings() != current.to_settings() { return none }
	defaults := cx.settings.contents[SettingsUiFile{ kind: .defaults }.key()] or { return none }
	default_value := field.pick(&defaults, &cx.page_context)
	mut current_value := ?settingspage.Value(none)
	if content := cx.settings.contents[source.key()] {
		current_value = field.pick(&content, &cx.page_context)
	}
	if optional_value_equal(current_value, default_value) { return none }
	return UiBinding{ kind: .reset_field, field: field.clone(), file: current.clone() }
}

pub fn (mut window SettingsWindow) reset_field(binding &UiBinding, mut cx Host) {
	defaults := cx.settings.contents[SettingsUiFile{ kind: .defaults }.key()] or {
		cx.log_error('Default settings snapshot unavailable')
		return
	}
	default_value := binding.field.pick(&defaults, &cx.page_context)
	lower := cx.settings.resolve(&binding.field, binding.file, true, &cx)
	value := if lower.file.kind != .defaults { default_value } else { none }
	update_settings_file(binding.file, none, SettingUpdate{ field: binding.field.clone(), value: value }, window.id, mut cx) or { cx.log_error(err.msg()) }
}

// Rust: settings_ui.rs:264
pub fn field_json_path(field &settingspage.SettingField) ?string { return field.json_path }

// Rust: settings_ui.rs:268
pub fn is_overridden_by_organization(field &settingspage.SettingField, cx &Host) bool {
	org := cx.page_context.organization or { return false }
	return field.organization_value(&org) != none
}

// Rust: settings_ui.rs:1608
pub fn dynamic_item_eq(a &settingspage.DynamicItem, b &settingspage.DynamicItem) bool {
	if !setting_item_eq(&a.discriminant, &b.discriminant) || a.fields.len != b.fields.len {
		return false
	}
	for i, fields in a.fields {
		if fields.len != b.fields[i].len { return false }
		for j, item in fields { if !setting_item_eq(&item, &b.fields[i][j]) { return false } }
	}
	return true
}

// Rust: settings_ui.rs:1617
pub fn file_mask_debug(mask u8) string {
	mut parts := []string{}
	if file_mask_contains(mask, settingspage.user) { parts << 'USER' }
	if file_mask_contains(mask, settingspage.project) { parts << 'LOCAL' }
	if file_mask_contains(mask, settingspage.server) { parts << 'SERVER' }
	return 'FileMask(' + parts.join(' | ') + ')'
}

// Rust: settings_ui.rs:1642
pub fn file_mask_bitand(a u8, b u8) u8 { return a & b }

// Rust: settings_ui.rs:1650
pub fn file_mask_bitor(a u8, b u8) u8 { return a | b }

// Rust: settings_ui.rs:1656
pub fn file_mask_contains(a u8, b u8) bool { return a & b != 0 }

// Rust: settings_ui.rs:1662
pub fn setting_item_eq(a &settingspage.SettingItem, b &settingspage.SettingItem) bool {
	if a.title != b.title || a.description != b.description { return false }
	if first := a.metadata {
		if second := b.metadata { return first.placeholder == second.placeholder }
		return false
	}
	return b.metadata == none
}

// Rust: settings_ui.rs:1698
pub fn sub_page_link_eq(a &settingspage.SubPageLink, b &settingspage.SubPageLink) bool {
	return a.title == b.title
}

// Rust: settings_ui.rs:1713
pub fn action_link_eq(a &settingspage.ActionLink, b &settingspage.ActionLink) bool {
	return a.title == b.title
}

// Rust: settings_ui.rs:1718
pub fn all_language_names(cx &Host) []string {
	return settingspage.all_language_names(&cx.page_context)
}

// Rust: settings_ui.rs:1099
pub fn page_item_debug(item &settingspage.SettingsPageItem) string {
	return match item.kind {
		.section_header { 'SectionHeader(${item.header})' }
		.setting { 'SettingItem(${item.setting.title})' }
		.dynamic { 'DynamicItem(${item.dynamic.discriminant.title})' }
		.subpage { 'SubPageLink(${item.subpage.title})' }
		.action { 'ActionLink(${item.action.title})' }
	}
}

// Rust: settings_ui.rs:1119
pub fn header_text(item &settingspage.SettingsPageItem) ?string {
	if item.kind == .section_header { return item.header.clone() }
	return none
}

pub fn value_equal(a &settingspage.Value, b &settingspage.Value) bool {
	if a.kind != b.kind { return false }
	return match a.kind {
		.null_value, .unimplemented { true }
		.boolean { a.boolean == b.boolean }
		.integer { a.integer == b.integer }
		.unsigned { a.unsigned == b.unsigned }
		.floating { a.number == b.number }
		.text { a.text == b.text }
		.list {
			if a.items.len != b.items.len { return false }
			for i, v in a.items { if !value_equal(&v, &b.items[i]) { return false } }
			true
		}
		.object, .variant {
			if a.tag != b.tag || a.fields.len != b.fields.len { return false }
			for key, value in a.fields {
				other := b.fields[key] or { return false }
				if !value_equal(&value, &other) { return false }
			}
			true
		}
	}
}

pub fn optional_value_equal(a ?settingspage.Value, b ?settingspage.Value) bool {
	if av := a {
		if bv := b { return value_equal(&av, &bv) }
		return false
	}
	return b == none
}

pub struct CurrentSettingsValue implements IClone {
pub:
	value    settingspage.Value
	disabled bool
}

// Rust: settings_ui.rs:5015
pub fn get_current_value(file &SettingsUiFile, field &settingspage.SettingField, cx &Host) ?CurrentSettingsValue {
	resolved := cx.settings.resolve(field, file, false, cx)
	value := resolved.value or { return none }
	if org := cx.page_context.organization {
		if override := field.organization_value(&org) {
			return CurrentSettingsValue{ value: override, disabled: true }
		}
	}
	return CurrentSettingsValue{ value: value }
}

fn field_text(value settingspage.Value) string {
	if value.kind == .text { return value.text }
	if payload := value.payload() { return field_text(payload) }
	return value.text
}

// Rust: settings_ui.rs:5037
pub fn render_text_field(window &SettingsWindow, item &settingspage.SettingItem, file &SettingsUiFile, mut cx Host) UiElement {
	resolved := cx.settings.resolve(&item.field, file, false, &cx)
	metadata := item.metadata or { settingspage.SettingsFieldMetadata{} }
	mut initial := ?settingspage.Value(none)
	if metadata.treat_missing_text_as_empty {
		initial = settingspage.sv_text(if value := resolved.value { field_text(value) } else { '' })
	} else if value := resolved.value {
		text := field_text(value)
		if text != '' { initial = settingspage.sv_text(text) }
	}
	mut control := element('SettingsInputField', item.field.json_path or { 'settings-text-field' }, '')
	control.label = item.title
	control.description = item.description
	control.value = initial
	if placeholder := metadata.placeholder { control.prop('placeholder', placeholder) }
	control.prop('display_confirm_button', metadata.display_confirm_button.str())
	control.prop('display_clear_button', metadata.display_clear_button.str())
	control.prop('confirm_on_focus_out', metadata.confirm_on_focus_out.str())
	control.bind(UiBinding{ kind: .write_text, event: .confirm, owner: window.weak(), field: item.field.clone(), file: file.clone() }, mut cx)
	return control
}

// Rust: settings_ui.rs:5102
pub fn render_toggle_button(window &SettingsWindow, item &settingspage.SettingItem, file &SettingsUiFile, mut cx Host) UiElement {
	mut selected := false
	mut disabled := false
	if current := get_current_value(file, &item.field, &cx) {
		selected = current.value.boolean
		disabled = current.disabled
	}
	mut control := element('Switch', 'toggle_button', '')
	control.label = item.title
	control.description = item.description
	control.selected = selected
	control.disabled = disabled
	control.bind(UiBinding{ kind: .write_toggle, owner: window.weak(), field: item.field.clone(), file: file.clone() }, mut cx)
	return control
}

// Rust: settings_ui.rs:5143
pub fn render_editable_number_field(window &SettingsWindow, item &settingspage.SettingItem, file &SettingsUiFile, mut cx Host) UiElement {
	resolved := cx.settings.resolve(&item.field, file, false, &cx)
	schema := cx.field_types[item.field.path] or { FieldType{} }
	value := resolved.value or { schema.minimum.clone() }
	id := if path := item.field.json_path { 'numeric_stepper_' + path } else { 'numeric_stepper' }
	mut control := element('NumberField', id, '')
	control.label = item.title
	control.description = item.description
	control.value = value
	control.prop('mode', 'Edit')
	control.prop('number_type', field_type_name(&item.field, &cx))
	control.bind(UiBinding{ kind: .write_number, event: .change, owner: window.weak(), field: item.field.clone(), file: file.clone() }, mut cx)
	return control
}

// Rust: settings_ui.rs:5185
pub fn render_dropdown(window &SettingsWindow, item &settingspage.SettingItem, file &SettingsUiFile, mut cx Host) UiElement {
	schema := cx.field_types[item.field.path] or { FieldType{} }
	mut current := ?settingspage.Value(none)
	mut disabled := false
	if value := get_current_value(file, &item.field, &cx) {
		current = value.value
		disabled = value.disabled
	} else if schema.variants.len > 0 {
		current = schema.variants[0].clone()
	}
	holder := OptionalValue{ value: current }
	metadata := item.metadata or { settingspage.SettingsFieldMetadata{} }
	mut control := element('EnumVariantDropdown', 'dropdown', '')
	control.label = item.title
	control.description = item.description
	control.disabled = disabled
	control.value = holder.clone().value
	control.prop('title_case', (metadata.should_do_titlecase or { true }).str())
	for i, value in schema.variants {
		mut option := element('option', i.str(), schema.labels[i] or { value.tag })
		option.value = value.clone()
		option.selected = optional_value_equal(holder.clone().value, value.clone())
		control.add(option)
	}
	if schema.variants.len == 0 { control.prop('native_variants_pending', 'true') }
	control.bind(UiBinding{ kind: .write_dropdown, event: .change, owner: window.weak(), field: item.field.clone(), file: file.clone(), value: holder.clone().value }, mut cx)
	return control
}

// Rust: settings_ui.rs:5235
pub fn render_picker_trigger_button(id string, label string) UiElement {
	mut button := element('Button', id, label)
	button.role = 'ComboBox'
	button.prop('style', 'Outlined')
	button.prop('size', 'Medium')
	button.prop('end_icon', 'ChevronUpDown')
	button.prop('icon_size', 'Small')
	button.prop('icon_color', 'Muted')
	return button
}

// Rust: settings_ui.rs:5248
pub fn wire_picker_trigger_a11y(mut button UiElement, window &SettingsWindow, handle u64, mut cx Host) {
	button.bind(UiBinding{ kind: .show_picker, event: .expand, owner: window.weak(), focus: handle }, mut cx)
	button.bind(UiBinding{ kind: .hide_picker, event: .collapse, owner: window.weak(), focus: handle }, mut cx)
}

fn render_picker(window &SettingsWindow, item &settingspage.SettingItem, file &SettingsUiFile, kind RendererKind, mut cx Host) UiElement {
	resolved := cx.settings.resolve(&item.field, file, false, &cx)
	value := if current := resolved.value {
		field_text(current)
	} else if kind == .font {
		''
	} else {
		cx.theme_name
	}
	prefix := match kind {
		.font { 'font_family' }
		.theme { 'theme' }
		else { 'icon_theme' }
	}
	handle := cx.local_object(.subscription)
	mut trigger := render_picker_trigger_button(prefix + '_picker_trigger', value.clone())
	trigger.label = item.title
	trigger.description = item.description
	wire_picker_trigger_a11y(mut trigger, window, handle, mut cx)
	trigger.bind(UiBinding{ kind: .show_picker, owner: window.weak(), field: item.field.clone(), file: file.clone(), value: settingspage.sv_text(value), focus: handle, text: kind.str() }, mut cx)
	mut picker := element('PopoverMenu', kind.str() + '-picker', '')
	picker.prop('anchor', 'TopLeft')
	picker.prop('offset_y', '2')
	picker.prop('handle', handle.str())
	picker.add(trigger)
	picker.bind(UiBinding{ kind: .write_picker, event: .confirm, owner: window.weak(), field: item.field.clone(), file: file.clone(), focus: handle }, mut cx)
	cx.drop_object(handle)
	return picker
}

// Rust: settings_ui.rs:5266
pub fn render_font_picker(window &SettingsWindow, item &settingspage.SettingItem, file &SettingsUiFile, mut cx Host) UiElement {
	return render_picker(window, item, file, .font, mut cx)
}

// Rust: settings_ui.rs:5327
pub fn render_theme_picker(window &SettingsWindow, item &settingspage.SettingItem, file &SettingsUiFile, mut cx Host) UiElement {
	return render_picker(window, item, file, .theme, mut cx)
}

// Rust: settings_ui.rs:5388
pub fn render_icon_theme_picker(window &SettingsWindow, item &settingspage.SettingItem, file &SettingsUiFile, mut cx Host) UiElement {
	return render_picker(window, item, file, .icon_theme, mut cx)
}
