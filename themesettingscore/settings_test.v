module themesettingscore

import sync.arc

fn test_mode_transition_and_system_appearance_rules() {
	mut content := SettingsContent{ theme: ThemeSelection{ static_name: 'Chosen' }, icon_theme: IconThemeSelection{ static_name: 'Icons' } }
	set_mode(mut content, .dark)
	assert (content.theme or { panic('theme') }).appearance_mode == .system
	icons := (content.icon_theme or { panic('icons') }).clone()
	assert icons.dynamic && icons.appearance_mode == .dark && icons.light == 'Icons' && icons.dark == 'Icons'
	set_theme(mut content, 'Light Selected', .light, .light)
	assert (content.theme or { panic('theme') }).appearance_mode == .system
	set_theme(mut content, 'Dark Selected', .dark, .light)
	assert (content.theme or { panic('theme') }).appearance_mode == .dark
	set_icon_theme(mut content, 'New Icons', .light)
	assert (content.icon_theme or { panic('icons') }).dark == 'New Icons'
}

fn test_zoom_fallback_clamping_and_refresh() {
	mut app := App{ settings: ThemeSettings{ configured_ui_size: 16, configured_buffer_size: 14, ui_font: Font{ family: 'UI' }, buffer_font: Font{ family: 'Code' }, buffer_line_height: BufferLineHeight{ kind: .custom, value: 0.2 } } }
	adjust_ui_font_size(mut app, fn (n f32) f32 { return n + 10 })
	assert app.settings.ui_font_size(&app) == 26
	assert app.settings.agent_ui_font_size(&app) == 26
	assert app.settings.markdown_preview_font_size(&app) == 16
	adjust_buffer_font_size(mut app, fn (n f32) f32 { return n - 100 })
	assert app.settings.buffer_font_size(&app) == 6
	assert adjusted_font_size(20, &app) == 12
	assert app.settings.line_height() == 1
	reset_buffer_font_size(mut app)
	reset_buffer_font_size(mut app)
	assert app.refresh_count == 3
	assert app.settings.buffer_font_size(&app) == 14
	mut window := Window{}
	font := setup_ui_font(mut window, &app)
	assert window.rem_size == 26 && font.family == 'UI'
}

fn test_arc_copy_on_write_override_order_and_color_preservation() {
	original := arc.new(Theme{ name: 'One Dark', appearance: .dark, colors: {
		'editor_code_lens_foreground': 'magenta'
		'text_muted':                  'gray'
	} })
	settings := ThemeSettings{ experimental_theme_overrides: ThemeStyleContent{ colors: {
		'text_muted': 'green'
	} }, theme_overrides: {
		'One Dark': ThemeStyleContent{ colors: {
			'text_muted': 'blue'
		} }
	} }
	result := settings.apply_theme_overrides(original.clone(), &ThemeAdapters{})
	assert original.get().colors['text_muted'] == 'gray'
	assert result.get().colors['text_muted'] == 'blue'
	assert result.get().colors['editor_code_lens_foreground'] == 'magenta'
	assert !arc.ptr_eq(&original, &result)
	plain := ThemeSettings{}
	unchanged := plain.apply_theme_overrides(original.clone(), &ThemeAdapters{})
	assert arc.ptr_eq(&original, &unchanged)
}
