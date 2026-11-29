// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// page_data.rs:9868. Global-only controls remain in the same positions as the
// two source branches; individual language pages still contain Code Lens.
pub fn language_settings_data(cx &PageContext) []SettingsPageItem {
	mut sections := [
		language_indentation_section(cx),
		language_wrapping_section(cx),
		language_indent_guides_section(cx),
		language_formatting_section(cx),
		language_autoclose_section(cx),
		language_whitespace_section(cx),
		language_completions_section(cx),
		language_inlay_hints_section(cx),
		[setting(language_setting_11235())],
	]
	if cx.active_language == none {
		sections << [setting(language_setting_11250())]
	}
	sections << language_tasks_section(cx)
	sections << language_miscellaneous_section(cx)
	if cx.active_language == none {
		sections << language_global_only_miscellaneous_sub_section(cx)
	}
	return concat_sections(sections)
}

// page_data.rs:11300.
pub fn non_editor_language_settings_data(cx &PageContext) []SettingsPageItem {
	return concat_sections([
		non_editor_lsp_section(cx),
		non_editor_lsp_completions_section(cx),
		non_editor_debugger_section(cx),
		non_editor_prettier_section(cx),
	])
}

// page_data.rs:11179. An absent MarkdownPreview parent short-circuits before
// applying the true default to its optional limit_content_width field.
fn language_markdown_width_discriminant(settings &SettingsContent, _ &PageContext) ?int {
	if !settings.has('markdown_preview') {
		return none
	}
	if enabled := settings.read('markdown_preview.limit_content_width') {
		return if enabled.boolean { 1 } else { 0 }
	}
	return 1
}

// page_data.rs:11419–11431. Enum documentation belongs to the external settings
// type. The V adapter supplies the same declaration order and documentation,
// and the source-local filtering, debug-name formatting, and join run here.
pub struct DocumentedVariant implements IClone {
pub:
	name          string
	documentation ?string
}

pub fn semantic_tokens_variants() []DocumentedVariant {
	return [
		DocumentedVariant{
			name:          'Off'
			documentation: 'Do not request semantic tokens from language servers.'
		},
		DocumentedVariant{
			name:          'Combined'
			documentation: 'Use LSP semantic tokens together with tree-sitter highlighting.'
		},
		DocumentedVariant{
			name:          'Full'
			documentation: 'Use LSP semantic tokens exclusively, replacing tree-sitter highlighting.'
		},
	]
}

pub fn semantic_tokens_description() string {
	mut descriptions := []string{}
	for variant in semantic_tokens_variants() {
		if documentation := variant.documentation {
			descriptions << '${variant.name}: ${documentation}'
		}
	}
	return descriptions.join('\n')
}

// page_data.rs:11728. Organization policy only overrides the field when
// feedback is disabled; it leaves the user's choice intact otherwise.
fn edit_prediction_data_collection_organization_override(organization &OrganizationConfiguration) ?Value {
	if !organization.edit_prediction_feedback_enabled {
		return sv_variant('No', {})
	}
	return none
}
