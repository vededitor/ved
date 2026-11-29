module settingspage

// Translated from page_data.rs:3685. Language discovery retains registry order.
// page_data.rs:3689–3714.
fn languages_languages_list_section(cx &PageContext) []SettingsPageItem {
	mut items := []SettingsPageItem{}
	items << section('Languages')
	for language_name in all_language_names(cx) {
		items << subpage(SubPageLink{
			source_line:    3691
			title:          language_name.clone()
			page_type:      .language
			description:    none
			search_aliases: []string{}
			json_path:      'languages.${language_name}'
			in_json:        true
			files:          user | project
			renderer:       'render_sub_page_items'
			items_fn:       languages_language_subpage_items
		})
	}
	return items
}

// The language subpage renders all three source sections, in the original order.
// page_data.rs:3699–3712.
fn languages_language_subpage_items(cx &PageContext) []SettingsPageItem {
	mut language_items := []SettingsPageItem{}
	language_items << language_settings_data(cx)
	language_items << non_editor_language_settings_data(cx)
	language_items << edit_prediction_language_settings_section(cx)
	return language_items
}
