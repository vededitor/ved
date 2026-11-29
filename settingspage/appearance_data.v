// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// Metadata and lens wiring translated from the pinned page_data.rs source.

// page_data.rs:561 — theme$
fn appearance_theme_section_field_561() SettingItem {
	return SettingItem{
		source_line: 561
		title:       'Theme Mode'
		description: 'Choose a static, fixed theme or dynamically select themes based on appearance and light/dark modes.'
		field:       SettingField{
			source_line: 561
			json_path:   'theme\$'
			pick_fn:     appearance_theme_mode_pick
			write_fn:    appearance_theme_mode_write
		}
		files:       user
	}
}

// page_data.rs:625 — theme
fn appearance_theme_section_field_625() SettingItem {
	return SettingItem{
		source_line: 625
		title:       'Theme Name'
		description: 'The name of your selected theme.'
		field:       SettingField{
			source_line: 625
			json_path:   'theme'
			pick_fn:     appearance_theme_name_pick
			write_fn:    appearance_theme_name_write
		}
		files:       user
	}
}

// page_data.rs:654 — theme.mode
fn appearance_theme_section_field_654() SettingItem {
	return SettingItem{
		source_line: 654
		title:       'Mode'
		description: 'Choose whether to use the selected light or dark theme or to follow your OS appearance configuration.'
		field:       SettingField{
			source_line: 654
			json_path:   'theme.mode'
			pick_fn:     appearance_theme_appearance_pick
			write_fn:    appearance_theme_appearance_write
		}
		files:       user
	}
}

// page_data.rs:681 — theme.light
fn appearance_theme_section_field_681() SettingItem {
	return SettingItem{
		source_line: 681
		title:       'Light Theme'
		description: 'The theme to use when mode is set to light, or when mode is set to system and it is in light mode.'
		field:       SettingField{
			source_line: 681
			json_path:   'theme.light'
			pick_fn:     appearance_theme_light_pick
			write_fn:    appearance_theme_light_write
		}
		files:       user
	}
}

// page_data.rs:708 — theme.dark
fn appearance_theme_section_field_708() SettingItem {
	return SettingItem{
		source_line: 708
		title:       'Dark Theme'
		description: 'The theme to use when mode is set to dark, or when mode is set to system and it is in dark mode.'
		field:       SettingField{
			source_line: 708
			json_path:   'theme.dark'
			pick_fn:     appearance_theme_dark_pick
			write_fn:    appearance_theme_dark_write
		}
		files:       user
	}
}

// page_data.rs:740 — icon_theme$
fn appearance_theme_section_field_740() SettingItem {
	return SettingItem{
		source_line: 740
		title:       'Icon Theme'
		description: 'The custom set of icons Zed will associate with files and directories.'
		field:       SettingField{
			source_line: 740
			json_path:   'icon_theme\$'
			pick_fn:     appearance_icon_theme_mode_pick
			write_fn:    appearance_icon_theme_mode_write
		}
		files:       user
	}
}

// page_data.rs:806 — icon_theme$string
fn appearance_theme_section_field_806() SettingItem {
	return SettingItem{
		source_line: 806
		title:       'Icon Theme Name'
		description: 'The name of your selected icon theme.'
		field:       SettingField{
			source_line: 806
			json_path:   'icon_theme\$string'
			pick_fn:     appearance_icon_theme_name_pick
			write_fn:    appearance_icon_theme_name_write
		}
		files:       user
	}
}

// page_data.rs:835 — icon_theme
fn appearance_theme_section_field_835() SettingItem {
	return SettingItem{
		source_line: 835
		title:       'Mode'
		description: 'Choose whether to use the selected light or dark icon theme or to follow your OS appearance configuration.'
		field:       SettingField{
			source_line: 835
			json_path:   'icon_theme'
			pick_fn:     appearance_icon_theme_appearance_pick
			write_fn:    appearance_icon_theme_appearance_write
		}
		files:       user
	}
}

// page_data.rs:862 — icon_theme.light
fn appearance_theme_section_field_862() SettingItem {
	return SettingItem{
		source_line: 862
		title:       'Light Icon Theme'
		description: 'The icon theme to use when mode is set to light, or when mode is set to system and it is in light mode.'
		field:       SettingField{
			source_line: 862
			json_path:   'icon_theme.light'
			pick_fn:     appearance_icon_theme_light_pick
			write_fn:    appearance_icon_theme_light_write
		}
		files:       user
	}
}

// page_data.rs:889 — icon_theme.dark
fn appearance_theme_section_field_889() SettingItem {
	return SettingItem{
		source_line: 889
		title:       'Dark Icon Theme'
		description: 'The icon theme to use when mode is set to dark, or when mode is set to system and it is in dark mode.'
		field:       SettingField{
			source_line: 889
			json_path:   'icon_theme.dark'
			pick_fn:     appearance_icon_theme_dark_pick
			write_fn:    appearance_icon_theme_dark_write
		}
		files:       user
	}
}

// page_data.rs:926 — buffer_font_family
fn appearance_buffer_font_section_field_926() SettingItem {
	return SettingItem{
		source_line: 926
		title:       'Font Family'
		description: 'Font family for editor text.'
		field:       SettingField{
			source_line: 926
			json_path:   'buffer_font_family'
			path:        'theme.buffer_font_family'
		}
		files:       user
	}
}

// page_data.rs:940 — buffer_font_size
fn appearance_buffer_font_section_field_940() SettingItem {
	return SettingItem{
		source_line: 940
		title:       'Font Size'
		description: 'Font size for editor text.'
		field:       SettingField{
			source_line: 940
			json_path:   'buffer_font_size'
			path:        'theme.buffer_font_size'
		}
		files:       user
	}
}

// page_data.rs:954 — buffer_font_weight
fn appearance_buffer_font_section_field_954() SettingItem {
	return SettingItem{
		source_line: 954
		title:       'Font Weight'
		description: 'Font weight for editor text (100-900).'
		field:       SettingField{
			source_line: 954
			json_path:   'buffer_font_weight'
			path:        'theme.buffer_font_weight'
		}
		files:       user
	}
}

// page_data.rs:969 — buffer_line_height$
fn appearance_buffer_font_section_field_969() SettingItem {
	return SettingItem{
		source_line: 969
		title:       'Line Height'
		description: 'Line height for editor text.'
		field:       SettingField{
			source_line: 969
			json_path:   'buffer_line_height\$'
			pick_fn:     appearance_buffer_line_height_mode_pick
			write_fn:    appearance_buffer_line_height_mode_write
		}
		files:       user
	}
}

// page_data.rs:1029 — buffer_line_height
fn appearance_buffer_font_section_field_1029() SettingItem {
	return SettingItem{
		source_line: 1029
		title:       'Custom Line Height'
		description: 'Custom line height value (must be at least 1.0).'
		field:       SettingField{
			source_line: 1029
			json_path:   'buffer_line_height'
			pick_fn:     appearance_buffer_custom_line_height_pick
			write_fn:    appearance_buffer_custom_line_height_write
		}
		files:       user
	}
}

// page_data.rs:1061 — buffer_font_features
fn appearance_buffer_font_section_field_1061() SettingItem {
	return SettingItem{
		source_line: 1061
		title:       'Font Features'
		description: 'The OpenType features to enable for rendering in text buffers.'
		field:       SettingField{
			source_line:   1061
			json_path:     'buffer_font_features'
			path:          'theme.buffer_font_features'
			unimplemented: true
		}
		files:       user
	}
}

// page_data.rs:1080 — buffer_font_fallbacks
fn appearance_buffer_font_section_field_1080() SettingItem {
	return SettingItem{
		source_line: 1080
		title:       'Font Fallbacks'
		description: 'The font fallbacks to use for rendering in text buffers.'
		field:       SettingField{
			source_line:   1080
			json_path:     'buffer_font_fallbacks'
			path:          'theme.buffer_font_fallbacks'
			unimplemented: true
		}
		files:       user
	}
}

// page_data.rs:1105 — ui_font_family
fn appearance_ui_font_section_field_1105() SettingItem {
	return SettingItem{
		source_line: 1105
		title:       'Font Family'
		description: 'Font family for UI elements.'
		field:       SettingField{
			source_line: 1105
			json_path:   'ui_font_family'
			path:        'theme.ui_font_family'
		}
		files:       user
	}
}

// page_data.rs:1119 — ui_font_size
fn appearance_ui_font_section_field_1119() SettingItem {
	return SettingItem{
		source_line: 1119
		title:       'Font Size'
		description: 'Font size for UI elements.'
		field:       SettingField{
			source_line: 1119
			json_path:   'ui_font_size'
			path:        'theme.ui_font_size'
		}
		files:       user
	}
}

// page_data.rs:1133 — ui_font_weight
fn appearance_ui_font_section_field_1133() SettingItem {
	return SettingItem{
		source_line: 1133
		title:       'Font Weight'
		description: 'Font weight for UI elements (100-900).'
		field:       SettingField{
			source_line: 1133
			json_path:   'ui_font_weight'
			path:        'theme.ui_font_weight'
		}
		files:       user
	}
}

// page_data.rs:1147 — ui_font_features
fn appearance_ui_font_section_field_1147() SettingItem {
	return SettingItem{
		source_line: 1147
		title:       'Font Features'
		description: 'The OpenType features to enable for rendering in UI elements.'
		field:       SettingField{
			source_line:   1147
			json_path:     'ui_font_features'
			path:          'theme.ui_font_features'
			unimplemented: true
		}
		files:       user
	}
}

// page_data.rs:1164 — ui_font_fallbacks
fn appearance_ui_font_section_field_1164() SettingItem {
	return SettingItem{
		source_line: 1164
		title:       'Font Fallbacks'
		description: 'The font fallbacks to use for rendering in the UI.'
		field:       SettingField{
			source_line:   1164
			json_path:     'ui_font_fallbacks'
			path:          'theme.ui_font_fallbacks'
			unimplemented: true
		}
		files:       user
	}
}

// page_data.rs:1187 — agent_ui_font_family
fn appearance_agent_panel_font_section_field_1187() SettingItem {
	return SettingItem{
		source_line: 1187
		title:       'UI Font Family'
		description: 'Font family for agent response text in the agent panel. Falls back to the regular UI font family.'
		field:       SettingField{
			source_line:    1187
			json_path:      'agent_ui_font_family'
			path:           'theme.agent_ui_font_family'
			fallback_paths: ['theme.ui_font_family']
		}
		files:       user
	}
}

// page_data.rs:1207 — agent_ui_font_size
fn appearance_agent_panel_font_section_field_1207() SettingItem {
	return SettingItem{
		source_line: 1207
		title:       'UI Font Size'
		description: 'Font size for agent response text in the agent panel. Falls back to the regular UI font size.'
		field:       SettingField{
			source_line:    1207
			json_path:      'agent_ui_font_size'
			path:           'theme.agent_ui_font_size'
			fallback_paths: ['theme.ui_font_size']
		}
		files:       user
	}
}

// page_data.rs:1227 — agent_buffer_font_family
fn appearance_agent_panel_font_section_field_1227() SettingItem {
	return SettingItem{
		source_line: 1227
		title:       'Buffer Font Family'
		description: 'Font family for user messages in the agent panel. Falls back to the regular buffer font family.'
		field:       SettingField{
			source_line:    1227
			json_path:      'agent_buffer_font_family'
			path:           'theme.agent_buffer_font_family'
			fallback_paths: ['theme.buffer_font_family']
		}
		files:       user
	}
}

// page_data.rs:1247 — agent_buffer_font_size
fn appearance_agent_panel_font_section_field_1247() SettingItem {
	return SettingItem{
		source_line: 1247
		title:       'Buffer Font Size'
		description: 'Font size for user messages text in the agent panel.'
		field:       SettingField{
			source_line:    1247
			json_path:      'agent_buffer_font_size'
			path:           'theme.agent_buffer_font_size'
			fallback_paths: ['theme.buffer_font_size']
		}
		files:       user
	}
}

// page_data.rs:1273 — markdown_preview.font_family
fn appearance_markdown_preview_font_section_field_1273() SettingItem {
	return SettingItem{
		source_line: 1273
		title:       'Font Family'
		description: 'Font family for the markdown preview. Falls back to the UI font family.'
		field:       SettingField{
			source_line: 1273
			json_path:   'markdown_preview.font_family'
			path:        'markdown_preview.font_family'
			pick_fn:     appearance_markdown_font_family_pick
		}
		files:       user
	}
}

// page_data.rs:1297 — markdown_preview.code_font_family
fn appearance_markdown_preview_font_section_field_1297() SettingItem {
	return SettingItem{
		source_line: 1297
		title:       'Code Font Family'
		description: 'Font family for code blocks in the markdown preview. Falls back to the editor font family.'
		field:       SettingField{
			source_line: 1297
			json_path:   'markdown_preview.code_font_family'
			path:        'markdown_preview.code_font_family'
			pick_fn:     appearance_markdown_code_font_family_pick
		}
		files:       user
	}
}

// page_data.rs:1321 — markdown_preview.font_size
fn appearance_markdown_preview_font_section_field_1321() SettingItem {
	return SettingItem{
		source_line: 1321
		title:       'Font Size'
		description: 'Font size for the markdown preview. Falls back to the editor font size.'
		field:       SettingField{
			source_line:    1321
			json_path:      'markdown_preview.font_size'
			path:           'markdown_preview.font_size'
			fallback_paths: ['theme.buffer_font_size']
		}
		files:       user
	}
}

// page_data.rs:1344 — markdown_preview.heading_font_weight
fn appearance_markdown_preview_font_section_field_1344() SettingItem {
	return SettingItem{
		source_line: 1344
		title:       'Heading Font Weight'
		description: 'Font weight for headings in the markdown preview, in CSS units from 100 to 900.'
		field:       SettingField{
			source_line: 1344
			json_path:   'markdown_preview.heading_font_weight'
			path:        'markdown_preview.heading_font_weight'
		}
		files:       user
	}
}

// page_data.rs:1373 — mermaid_font_family
fn appearance_mermaid_font_section_field_1373() SettingItem {
	return SettingItem{
		source_line: 1373
		title:       'Font Family'
		description: 'Font family for Mermaid diagrams in the agent panel and markdown preview. Falls back to the UI font family.'
		field:       SettingField{
			source_line:    1373
			json_path:      'mermaid_font_family'
			path:           'theme.mermaid_font_family'
			fallback_paths: ['theme.ui_font_family']
		}
		files:       user
	}
}

// page_data.rs:1399 — text_rendering_mode
fn appearance_text_rendering_section_field_1399() SettingItem {
	return SettingItem{
		source_line: 1399
		title:       'Text Rendering Mode'
		description: 'The text rendering mode to use.'
		field:       SettingField{
			source_line: 1399
			json_path:   'text_rendering_mode'
			path:        'workspace.text_rendering_mode'
		}
		files:       user
	}
}

// page_data.rs:1415 — use_display_p3
fn appearance_text_rendering_section_field_1415() SettingItem {
	return SettingItem{
		source_line: 1415
		title:       'Display P3'
		description: '(macOS only) render windows using the Display P3 color space.'
		field:       SettingField{
			source_line: 1415
			json_path:   'use_display_p3'
			path:        'workspace.use_display_p3'
		}
		files:       user
	}
}

// page_data.rs:1435 — multi_cursor_modifier
fn appearance_cursor_section_field_1435() SettingItem {
	return SettingItem{
		source_line: 1435
		title:       'Multi Cursor Modifier'
		description: 'Modifier key for adding multiple cursors.'
		field:       SettingField{
			source_line: 1435
			json_path:   'multi_cursor_modifier'
			path:        'editor.multi_cursor_modifier'
		}
		files:       user
	}
}

// page_data.rs:1449 — cursor_blink
fn appearance_cursor_section_field_1449() SettingItem {
	return SettingItem{
		source_line: 1449
		title:       'Cursor Blink'
		description: 'Whether the cursor blinks in the editor.'
		field:       SettingField{
			source_line: 1449
			json_path:   'cursor_blink'
			path:        'editor.cursor_blink'
		}
		files:       user
	}
}

// page_data.rs:1463 — cursor_animation.enabled
fn appearance_cursor_section_field_1463() SettingItem {
	return SettingItem{
		source_line: 1463
		title:       'Cursor Animation'
		description: 'Whether the cursor smoothly animates when moving around the editor.'
		field:       SettingField{
			source_line: 1463
			json_path:   'cursor_animation.enabled'
			path:        'editor.cursor_animation.enabled'
		}
		files:       user
	}
}

// page_data.rs:1488 — cursor_shape
fn appearance_cursor_section_field_1488() SettingItem {
	return SettingItem{
		source_line: 1488
		title:       'Cursor Shape'
		description: 'Cursor shape for the editor.'
		field:       SettingField{
			source_line: 1488
			json_path:   'cursor_shape'
			path:        'editor.cursor_shape'
		}
		files:       user
	}
}

// page_data.rs:1502 — hide_mouse
fn appearance_cursor_section_field_1502() SettingItem {
	return SettingItem{
		source_line: 1502
		title:       'Hide Mouse'
		description: 'When to hide the mouse cursor.'
		field:       SettingField{
			source_line: 1502
			json_path:   'hide_mouse'
			path:        'hide_mouse'
		}
		files:       user
	}
}

// page_data.rs:1516 — reduce_motion
fn appearance_cursor_section_field_1516() SettingItem {
	return SettingItem{
		source_line: 1516
		title:       'Reduce Motion'
		description: 'Whether to reduce non-essential motion, such as loading spinners, by rendering them in a static state.'
		field:       SettingField{
			source_line: 1516
			json_path:   'reduce_motion'
			path:        'reduce_motion'
		}
		files:       user
	}
}

// page_data.rs:1536 — unnecessary_code_fade
fn appearance_highlighting_section_field_1536() SettingItem {
	return SettingItem{
		source_line: 1536
		title:       'Unnecessary Code Fade'
		description: 'How much to fade out unused code (0.0 - 0.9).'
		field:       SettingField{
			source_line: 1536
			json_path:   'unnecessary_code_fade'
			path:        'theme.unnecessary_code_fade'
		}
		files:       user
	}
}

// page_data.rs:1550 — current_line_highlight
fn appearance_highlighting_section_field_1550() SettingItem {
	return SettingItem{
		source_line: 1550
		title:       'Current Line Highlight'
		description: 'How to highlight the current line.'
		field:       SettingField{
			source_line: 1550
			json_path:   'current_line_highlight'
			path:        'editor.current_line_highlight'
		}
		files:       user
	}
}

// page_data.rs:1566 — selection_highlight
fn appearance_highlighting_section_field_1566() SettingItem {
	return SettingItem{
		source_line: 1566
		title:       'Selection Highlight'
		description: 'Highlight all occurrences of selected text.'
		field:       SettingField{
			source_line: 1566
			json_path:   'selection_highlight'
			path:        'editor.selection_highlight'
		}
		files:       user
	}
}

// page_data.rs:1580 — rounded_selection
fn appearance_highlighting_section_field_1580() SettingItem {
	return SettingItem{
		source_line: 1580
		title:       'Rounded Selection'
		description: 'Whether the text selection should have rounded corners.'
		field:       SettingField{
			source_line: 1580
			json_path:   'rounded_selection'
			path:        'editor.rounded_selection'
		}
		files:       user
	}
}

// page_data.rs:1594 — minimum_contrast_for_highlights
fn appearance_highlighting_section_field_1594() SettingItem {
	return SettingItem{
		source_line: 1594
		title:       'Minimum Contrast For Highlights'
		description: 'The minimum APCA perceptual contrast to maintain when rendering text over highlight backgrounds.'
		field:       SettingField{
			source_line: 1594
			json_path:   'minimum_contrast_for_highlights'
			path:        'editor.minimum_contrast_for_highlights'
		}
		files:       user
	}
}

// page_data.rs:1619 — show_wrap_guides
fn appearance_guides_section_field_1619() SettingItem {
	return SettingItem{
		source_line: 1619
		title:       'Show Wrap Guides'
		description: 'Show wrap guides (vertical rulers).'
		field:       SettingField{
			source_line: 1619
			json_path:   'show_wrap_guides'
			path:        'project.all_languages.defaults.show_wrap_guides'
		}
		files:       user | project
	}
}

// page_data.rs:1645 — wrap_guides
fn appearance_guides_section_field_1645() SettingItem {
	return SettingItem{
		source_line: 1645
		title:       'Wrap Guides'
		description: 'Character counts at which to show wrap guides.'
		field:       SettingField{
			source_line:   1645
			json_path:     'wrap_guides'
			path:          'project.all_languages.defaults.wrap_guides'
			unimplemented: true
		}
		files:       user | project
	}
}

// page_data.rs:560
fn appearance_theme_dynamic() DynamicItem {
	return DynamicItem{
		source_line:       560
		discriminant:      appearance_theme_section_field_561()
		pick_discriminant: appearance_theme_discriminant
		fields:            [
			[appearance_theme_section_field_625()],
			[appearance_theme_section_field_654(), appearance_theme_section_field_681(),
				appearance_theme_section_field_708()],
		]
	}
}

// page_data.rs:739
fn appearance_icon_theme_dynamic() DynamicItem {
	return DynamicItem{
		source_line:       739
		discriminant:      appearance_theme_section_field_740()
		pick_discriminant: appearance_icon_theme_discriminant
		fields:            [
			[appearance_theme_section_field_806()],
			[appearance_theme_section_field_835(), appearance_theme_section_field_862(),
				appearance_theme_section_field_889()],
		]
	}
}

// page_data.rs:968
fn appearance_buffer_line_height_dynamic() DynamicItem {
	return DynamicItem{
		source_line:       968
		discriminant:      appearance_buffer_font_section_field_969()
		pick_discriminant: appearance_buffer_line_height_discriminant
		fields:            [
			[]SettingItem{},
			[]SettingItem{},
			[appearance_buffer_font_section_field_1029()],
		]
	}
}

// page_data.rs:557
fn appearance_theme_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Theme'),
		dynamic(appearance_theme_dynamic()),
		dynamic(appearance_icon_theme_dynamic()),
	]
}

// page_data.rs:923
fn appearance_buffer_font_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Buffer Font'),
		setting(appearance_buffer_font_section_field_926()),
		setting(appearance_buffer_font_section_field_940()),
		setting(appearance_buffer_font_section_field_954()),
		dynamic(appearance_buffer_line_height_dynamic()),
		setting(appearance_buffer_font_section_field_1061()),
		setting(appearance_buffer_font_section_field_1080()),
	]
}

// page_data.rs:1102
fn appearance_ui_font_section(_ &PageContext) []SettingsPageItem {
	return [
		section('UI Font'),
		setting(appearance_ui_font_section_field_1105()),
		setting(appearance_ui_font_section_field_1119()),
		setting(appearance_ui_font_section_field_1133()),
		setting(appearance_ui_font_section_field_1147()),
		setting(appearance_ui_font_section_field_1164()),
	]
}

// page_data.rs:1184
fn appearance_agent_panel_font_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Agent Panel Font'),
		setting(appearance_agent_panel_font_section_field_1187()),
		setting(appearance_agent_panel_font_section_field_1207()),
		setting(appearance_agent_panel_font_section_field_1227()),
		setting(appearance_agent_panel_font_section_field_1247()),
	]
}

// page_data.rs:1270
fn appearance_markdown_preview_font_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Markdown Preview Font'),
		setting(appearance_markdown_preview_font_section_field_1273()),
		setting(appearance_markdown_preview_font_section_field_1297()),
		setting(appearance_markdown_preview_font_section_field_1321()),
		setting(appearance_markdown_preview_font_section_field_1344()),
	]
}

// page_data.rs:1370
fn appearance_mermaid_font_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Mermaid Font'),
		setting(appearance_mermaid_font_section_field_1373()),
	]
}

// page_data.rs:1396
fn appearance_text_rendering_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Text Rendering'),
		setting(appearance_text_rendering_section_field_1399()),
		setting(appearance_text_rendering_section_field_1415()),
	]
}

// page_data.rs:1432
fn appearance_cursor_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Cursor'),
		setting(appearance_cursor_section_field_1435()),
		setting(appearance_cursor_section_field_1449()),
		setting(appearance_cursor_section_field_1463()),
		setting(appearance_cursor_section_field_1488()),
		setting(appearance_cursor_section_field_1502()),
		setting(appearance_cursor_section_field_1516()),
	]
}

// page_data.rs:1533
fn appearance_highlighting_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Highlighting'),
		setting(appearance_highlighting_section_field_1536()),
		setting(appearance_highlighting_section_field_1550()),
		setting(appearance_highlighting_section_field_1566()),
		setting(appearance_highlighting_section_field_1580()),
		setting(appearance_highlighting_section_field_1594()),
	]
}

// page_data.rs:1616
fn appearance_guides_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Guides'),
		setting(appearance_guides_section_field_1619()),
		setting(appearance_guides_section_field_1645()),
	]
}
