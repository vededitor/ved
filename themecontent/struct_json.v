module themecontent

pub fn theme_settings_content_from_json(source &string) !ThemeSettingsContent {
	mut context := ParseContext{}
	json_validate(source)!
	return decode_theme_settings_content(source, mut context)
}

pub fn theme_settings_content_from_json_recover(source &string) !ParseResult[ThemeSettingsContent] {
	mut context := ParseContext{ recover: true }
	json_validate(source)!
	value := decode_theme_settings_content(source, mut context)!
	return ParseResult[ThemeSettingsContent]{ value: value, issues: context.issues }
}

fn decode_theme_settings_content(source &string, mut context ParseContext) !ThemeSettingsContent {
	known := ['ui_font_size', 'ui_font_family', 'ui_font_fallbacks', 'ui_font_features',
		'ui_font_weight', 'buffer_font_family', 'buffer_font_fallbacks', 'buffer_font_size',
		'buffer_font_weight', 'buffer_line_height', 'buffer_font_features', 'agent_ui_font_family',
		'agent_ui_font_size', 'agent_buffer_font_family', 'agent_buffer_font_size',
		'git_commit_buffer_font_size', 'mermaid_font_family', 'theme', 'icon_theme',
		'unstable.ui_density', 'unnecessary_code_fade', 'experimental.theme_overrides',
		'theme_overrides']
	members := json_members(source, json_root_span(source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(source, &members)
	mut result := ThemeSettingsContent{}
	if raw := fields['ui_font_size'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := font_size_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'ui_font_size: ' + err.msg()
				accepted = false
				FontSize{}
			}
			if accepted { result.ui_font_size = decoded }
		}
	}
	if raw := fields['ui_font_family'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := font_family_name_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'ui_font_family: ' + err.msg()
				accepted = false
				font_family_name('')
			}
			if accepted { result.ui_font_family = decoded }
		}
	}
	if raw := fields['ui_font_fallbacks'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := font_family_array_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'ui_font_fallbacks: ' + err.msg()
				accepted = false
				[]FontFamilyName{}
			}
			if accepted { result.ui_font_fallbacks = decoded }
		}
	}
	if raw := fields['ui_font_features'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := font_features_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'ui_font_features: ' + err.msg()
				accepted = false
				FontFeaturesContent{}
			}
			if accepted { result.ui_font_features = decoded }
		}
	}
	if raw := fields['ui_font_weight'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := font_weight_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'ui_font_weight: ' + err.msg()
				accepted = false
				FontWeightContent{}
			}
			if accepted { result.ui_font_weight = decoded }
		}
	}
	if raw := fields['buffer_font_family'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := font_family_name_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'buffer_font_family: ' + err.msg()
				accepted = false
				font_family_name('')
			}
			if accepted { result.buffer_font_family = decoded }
		}
	}
	if raw := fields['buffer_font_fallbacks'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := font_family_array_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'buffer_font_fallbacks: ' + err.msg()
				accepted = false
				[]FontFamilyName{}
			}
			if accepted { result.buffer_font_fallbacks = decoded }
		}
	}
	if raw := fields['buffer_font_size'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := font_size_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'buffer_font_size: ' + err.msg()
				accepted = false
				FontSize{}
			}
			if accepted { result.buffer_font_size = decoded }
		}
	}
	if raw := fields['buffer_font_weight'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := font_weight_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'buffer_font_weight: ' + err.msg()
				accepted = false
				FontWeightContent{}
			}
			if accepted { result.buffer_font_weight = decoded }
		}
	}
	if raw := fields['buffer_line_height'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := buffer_line_height_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'buffer_line_height: ' + err.msg()
				accepted = false
				BufferLineHeight{}
			}
			if accepted { result.buffer_line_height = decoded }
		}
	}
	if raw := fields['buffer_font_features'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := font_features_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'buffer_font_features: ' + err.msg()
				accepted = false
				FontFeaturesContent{}
			}
			if accepted { result.buffer_font_features = decoded }
		}
	}
	if raw := fields['agent_ui_font_family'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := font_family_name_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'agent_ui_font_family: ' + err.msg()
				accepted = false
				font_family_name('')
			}
			if accepted { result.agent_ui_font_family = decoded }
		}
	}
	if raw := fields['agent_ui_font_size'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := font_size_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'agent_ui_font_size: ' + err.msg()
				accepted = false
				FontSize{}
			}
			if accepted { result.agent_ui_font_size = decoded }
		}
	}
	if raw := fields['agent_buffer_font_family'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := font_family_name_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'agent_buffer_font_family: ' + err.msg()
				accepted = false
				font_family_name('')
			}
			if accepted { result.agent_buffer_font_family = decoded }
		}
	}
	if raw := fields['agent_buffer_font_size'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := font_size_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'agent_buffer_font_size: ' + err.msg()
				accepted = false
				FontSize{}
			}
			if accepted { result.agent_buffer_font_size = decoded }
		}
	}
	if raw := fields['git_commit_buffer_font_size'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := font_size_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'git_commit_buffer_font_size: ' + err.msg()
				accepted = false
				FontSize{}
			}
			if accepted { result.git_commit_buffer_font_size = decoded }
		}
	}
	if raw := fields['mermaid_font_family'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := font_family_name_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'mermaid_font_family: ' + err.msg()
				accepted = false
				font_family_name('')
			}
			if accepted { result.mermaid_font_family = decoded }
		}
	}
	if raw := fields['theme'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_selection_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'theme: ' + err.msg()
				accepted = false
				default_theme_selection()
			}
			if accepted { result.theme = decoded }
		}
	}
	if raw := fields['icon_theme'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := icon_theme_selection_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'icon_theme: ' + err.msg()
				accepted = false
				icon_theme_static(icon_theme_name(''))
			}
			if accepted { result.icon_theme = decoded }
		}
	}
	if raw := fields['unstable.ui_density'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := ui_density_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'unstable.ui_density: ' + err.msg()
				accepted = false
				UiDensity.default_
			}
			if accepted { result.ui_density = decoded }
		}
	}
	if raw := fields['unnecessary_code_fade'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := code_fade_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'unnecessary_code_fade: ' + err.msg()
				accepted = false
				CodeFade{}
			}
			if accepted { result.unnecessary_code_fade = decoded }
		}
	}
	if raw := fields['experimental.theme_overrides'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := decode_theme_style_content(&raw_text, mut context) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'experimental.theme_overrides: ' + err.msg()
				accepted = false
				ThemeStyleContent{}
			}
			if accepted { result.experimental_theme_overrides = decoded }
		}
	}
	if raw := fields['theme_overrides'] {
		raw_text := (*source)[raw.start..raw.end]
		result.theme_overrides = theme_style_map_from_json(&raw_text)!
	}
	return result
}

pub fn (value &ThemeSettingsContent) to_json() string {
	mut fields := []string{}
	if field := value.ui_font_size { fields << '"ui_font_size":' + field.to_json() }
	if field := value.ui_font_family { fields << '"ui_font_family":' + field.to_json() }
	if field := value.ui_font_fallbacks {
		fields << '"ui_font_fallbacks":' + font_family_array_to_json(&field)
	}
	if field := value.ui_font_features { fields << '"ui_font_features":' + field.to_json() }
	if field := value.ui_font_weight { fields << '"ui_font_weight":' + field.to_json() }
	if field := value.buffer_font_family { fields << '"buffer_font_family":' + field.to_json() }
	if field := value.buffer_font_fallbacks {
		fields << '"buffer_font_fallbacks":' + font_family_array_to_json(&field)
	}
	if field := value.buffer_font_size { fields << '"buffer_font_size":' + field.to_json() }
	if field := value.buffer_font_weight { fields << '"buffer_font_weight":' + field.to_json() }
	if field := value.buffer_line_height { fields << '"buffer_line_height":' + field.to_json() }
	if field := value.buffer_font_features { fields << '"buffer_font_features":' + field.to_json() }
	if field := value.agent_ui_font_family { fields << '"agent_ui_font_family":' + field.to_json() }
	if field := value.agent_ui_font_size { fields << '"agent_ui_font_size":' + field.to_json() }
	if field := value.agent_buffer_font_family {
		fields << '"agent_buffer_font_family":' + field.to_json()
	}
	if field := value.agent_buffer_font_size {
		fields << '"agent_buffer_font_size":' + field.to_json()
	}
	if field := value.git_commit_buffer_font_size {
		fields << '"git_commit_buffer_font_size":' + field.to_json()
	}
	if field := value.mermaid_font_family { fields << '"mermaid_font_family":' + field.to_json() }
	if field := value.theme { fields << '"theme":' + field.to_json() }
	if field := value.icon_theme { fields << '"icon_theme":' + field.to_json() }
	if field := value.ui_density { fields << '"unstable.ui_density":' + field.to_json() }
	if field := value.unnecessary_code_fade {
		fields << '"unnecessary_code_fade":' + field.to_json()
	}
	if field := value.experimental_theme_overrides {
		fields << '"experimental.theme_overrides":' + field.to_json()
	}
	fields << '"theme_overrides":' + theme_style_map_to_json(&value.theme_overrides)
	return '{' + fields.join(',') + '}'
}

pub fn theme_style_content_from_json(source &string) !ThemeStyleContent {
	mut context := ParseContext{}
	json_validate(source)!
	return decode_theme_style_content(source, mut context)
}

pub fn theme_style_content_from_json_recover(source &string) !ParseResult[ThemeStyleContent] {
	mut context := ParseContext{ recover: true }
	json_validate(source)!
	value := decode_theme_style_content(source, mut context)!
	return ParseResult[ThemeStyleContent]{ value: value, issues: context.issues }
}

fn decode_theme_style_content(source &string, mut context ParseContext) !ThemeStyleContent {
	known := ['background.appearance', 'accents', 'players', 'syntax']
	members := json_members(source, json_root_span(source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(source, &members)
	mut result := ThemeStyleContent{}
	if raw := fields['background.appearance'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := window_background_content_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'background.appearance: ' + err.msg()
				accepted = false
				WindowBackgroundContent.opaque
			}
			if accepted { result.window_background_appearance = decoded }
		}
	}
	if raw := fields['accents'] {
		raw_text := (*source)[raw.start..raw.end]
		result.accents = accents_from_json(&raw_text)!
	}
	result.colors = decode_theme_colors_content(source, mut context)!
	result.status = decode_status_colors_content(source, mut context)!
	if raw := fields['players'] {
		raw_text := (*source)[raw.start..raw.end]
		result.players = players_from_json(&raw_text)!
	}
	if raw := fields['syntax'] {
		raw_text := (*source)[raw.start..raw.end]
		result.syntax = syntax_styles_from_json(&raw_text)!
	}
	return result
}

pub fn (value &ThemeStyleContent) to_json() string {
	mut fields := []string{}
	if field := value.window_background_appearance {
		fields << '"background.appearance":' + field.to_json()
	}
	fields << '"accents":' + accents_to_json(&value.accents)
	colors_text := value.colors.to_json()
	if colors_text.len > 2 { fields << colors_text[1..colors_text.len - 1] }
	status_text := value.status.to_json()
	if status_text.len > 2 { fields << status_text[1..status_text.len - 1] }
	fields << '"players":' + players_to_json(&value.players)
	fields << '"syntax":' + value.syntax.to_json()
	return '{' + fields.join(',') + '}'
}

pub fn player_color_content_from_json(source &string) !PlayerColorContent {
	mut context := ParseContext{}
	json_validate(source)!
	return decode_player_color_content(source, mut context)
}

pub fn player_color_content_from_json_recover(source &string) !ParseResult[PlayerColorContent] {
	mut context := ParseContext{ recover: true }
	json_validate(source)!
	value := decode_player_color_content(source, mut context)!
	return ParseResult[PlayerColorContent]{ value: value, issues: context.issues }
}

fn decode_player_color_content(source &string, mut context ParseContext) !PlayerColorContent {
	known := ['cursor', 'background', 'selection']
	members := json_members(source, json_root_span(source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(source, &members)
	mut result := PlayerColorContent{}
	if raw := fields['cursor'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			result.cursor = theme_color_from_json(&raw_text)!
		}
	}
	if raw := fields['background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			result.background = theme_color_from_json(&raw_text)!
		}
	}
	if raw := fields['selection'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			result.selection = theme_color_from_json(&raw_text)!
		}
	}
	return result
}

pub fn (value &PlayerColorContent) to_json() string {
	mut fields := []string{}
	if field := value.cursor {
		fields << '"cursor":' + field.to_json()
	} else {
		fields << '"cursor":null'
	}
	if field := value.background {
		fields << '"background":' + field.to_json()
	} else {
		fields << '"background":null'
	}
	if field := value.selection {
		fields << '"selection":' + field.to_json()
	} else {
		fields << '"selection":null'
	}
	return '{' + fields.join(',') + '}'
}

pub fn theme_colors_content_from_json(source &string) !ThemeColorsContent {
	mut context := ParseContext{}
	json_validate(source)!
	return decode_theme_colors_content(source, mut context)
}

pub fn theme_colors_content_from_json_recover(source &string) !ParseResult[ThemeColorsContent] {
	mut context := ParseContext{ recover: true }
	json_validate(source)!
	value := decode_theme_colors_content(source, mut context)!
	return ParseResult[ThemeColorsContent]{ value: value, issues: context.issues }
}

fn decode_theme_colors_content(source &string, mut context ParseContext) !ThemeColorsContent {
	known := ['border', 'border.variant', 'border.focused', 'border.selected', 'border.transparent',
		'border.disabled', 'elevated_surface.background', 'surface.background', 'background',
		'element.background', 'element.hover', 'element.active', 'element.selected', 'element.disabled',
		'element.selection_background', 'drop_target.background', 'drop_target.border',
		'ghost_element.background', 'ghost_element.hover', 'ghost_element.active',
		'ghost_element.selected', 'ghost_element.disabled', 'text', 'text.muted', 'text.placeholder',
		'text.disabled', 'text.accent', 'icon', 'icon.muted', 'icon.disabled', 'icon.placeholder',
		'icon.accent', 'debugger.accent', 'status_bar.background', 'title_bar.background',
		'title_bar.inactive_background', 'toolbar.background', 'tab_bar.background',
		'tab.inactive_background', 'tab.active_background', 'search.match_background',
		'search.active_match_background', 'panel.background', 'panel.focused_border',
		'panel.indent_guide', 'panel.indent_guide_hover', 'panel.indent_guide_active',
		'panel.overlay_background', 'panel.overlay_hover', 'pane.focused_border', 'pane_group.border',
		'scrollbar_thumb.background', 'scrollbar.thumb.background', 'scrollbar.thumb.hover_background',
		'scrollbar.thumb.active_background', 'scrollbar.thumb.border', 'scrollbar.track.background',
		'scrollbar.track.border', 'minimap.thumb.background', 'minimap.thumb.hover_background',
		'minimap.thumb.active_background', 'minimap.thumb.border', 'editor.foreground',
		'editor.code_lens.foreground', 'editor.background', 'editor.gutter.background',
		'editor.subheader.background', 'editor.active_line.background',
		'editor.highlighted_line.background', 'editor.debugger_active_line.background',
		'editor.line_number', 'editor.active_line_number', 'editor.hover_line_number',
		'editor.invisible', 'editor.wrap_guide', 'editor.active_wrap_guide', 'editor.indent_guide',
		'editor.indent_guide_active', 'editor.document_highlight.read_background',
		'editor.document_highlight.write_background', 'editor.document_highlight.bracket_background',
		'editor.diff_hunk.added.background', 'editor.diff_hunk.added.hollow_background',
		'editor.diff_hunk.added.hollow_border', 'editor.diff_hunk.deleted.background',
		'editor.diff_hunk.deleted.hollow_background', 'editor.diff_hunk.deleted.hollow_border',
		'terminal.background', 'terminal.foreground', 'terminal.ansi.background',
		'terminal.bright_foreground', 'terminal.dim_foreground', 'terminal.ansi.black',
		'terminal.ansi.bright_black', 'terminal.ansi.dim_black', 'terminal.ansi.red',
		'terminal.ansi.bright_red', 'terminal.ansi.dim_red', 'terminal.ansi.green',
		'terminal.ansi.bright_green', 'terminal.ansi.dim_green', 'terminal.ansi.yellow',
		'terminal.ansi.bright_yellow', 'terminal.ansi.dim_yellow', 'terminal.ansi.blue',
		'terminal.ansi.bright_blue', 'terminal.ansi.dim_blue', 'terminal.ansi.magenta',
		'terminal.ansi.bright_magenta', 'terminal.ansi.dim_magenta', 'terminal.ansi.cyan',
		'terminal.ansi.bright_cyan', 'terminal.ansi.dim_cyan', 'terminal.ansi.white',
		'terminal.ansi.bright_white', 'terminal.ansi.dim_white', 'link_text.hover',
		'version_control.added', 'version_control.deleted', 'version_control.modified',
		'version_control.renamed', 'version_control.conflict', 'version_control.ignored',
		'version_control.word_added', 'version_control.word_deleted',
		'version_control.conflict_marker.ours', 'version_control.conflict_marker.theirs',
		'version_control_conflict_ours_background', 'version_control_conflict_theirs_background',
		'vim.normal.background', 'vim.insert.background', 'vim.replace.background',
		'vim.visual.background', 'vim.visual_line.background', 'vim.visual_block.background',
		'vim.yank.background', 'vim.helix_jump_label.foreground', 'vim.helix_normal.background',
		'vim.helix_select.background', 'vim.normal.foreground', 'vim.insert.foreground',
		'vim.replace.foreground', 'vim.visual.foreground', 'vim.visual_line.foreground',
		'vim.visual_block.foreground', 'vim.helix_normal.foreground', 'vim.helix_select.foreground']
	members := json_members(source, json_root_span(source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(source, &members)
	mut result := ThemeColorsContent{}
	if raw := fields['border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.border = decoded }
		}
	}
	if raw := fields['border.variant'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'border.variant: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.border_variant = decoded }
		}
	}
	if raw := fields['border.focused'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'border.focused: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.border_focused = decoded }
		}
	}
	if raw := fields['border.selected'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'border.selected: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.border_selected = decoded }
		}
	}
	if raw := fields['border.transparent'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'border.transparent: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.border_transparent = decoded }
		}
	}
	if raw := fields['border.disabled'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'border.disabled: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.border_disabled = decoded }
		}
	}
	if raw := fields['elevated_surface.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'elevated_surface.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.elevated_surface_background = decoded }
		}
	}
	if raw := fields['surface.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'surface.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.surface_background = decoded }
		}
	}
	if raw := fields['background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.background = decoded }
		}
	}
	if raw := fields['element.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'element.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.element_background = decoded }
		}
	}
	if raw := fields['element.hover'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'element.hover: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.element_hover = decoded }
		}
	}
	if raw := fields['element.active'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'element.active: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.element_active = decoded }
		}
	}
	if raw := fields['element.selected'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'element.selected: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.element_selected = decoded }
		}
	}
	if raw := fields['element.disabled'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'element.disabled: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.element_disabled = decoded }
		}
	}
	if raw := fields['element.selection_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'element.selection_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.element_selection_background = decoded }
		}
	}
	if raw := fields['drop_target.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'drop_target.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.drop_target_background = decoded }
		}
	}
	if raw := fields['drop_target.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'drop_target.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.drop_target_border = decoded }
		}
	}
	if raw := fields['ghost_element.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'ghost_element.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.ghost_element_background = decoded }
		}
	}
	if raw := fields['ghost_element.hover'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'ghost_element.hover: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.ghost_element_hover = decoded }
		}
	}
	if raw := fields['ghost_element.active'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'ghost_element.active: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.ghost_element_active = decoded }
		}
	}
	if raw := fields['ghost_element.selected'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'ghost_element.selected: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.ghost_element_selected = decoded }
		}
	}
	if raw := fields['ghost_element.disabled'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'ghost_element.disabled: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.ghost_element_disabled = decoded }
		}
	}
	if raw := fields['text'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'text: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.text = decoded }
		}
	}
	if raw := fields['text.muted'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'text.muted: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.text_muted = decoded }
		}
	}
	if raw := fields['text.placeholder'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'text.placeholder: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.text_placeholder = decoded }
		}
	}
	if raw := fields['text.disabled'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'text.disabled: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.text_disabled = decoded }
		}
	}
	if raw := fields['text.accent'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'text.accent: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.text_accent = decoded }
		}
	}
	if raw := fields['icon'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'icon: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.icon = decoded }
		}
	}
	if raw := fields['icon.muted'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'icon.muted: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.icon_muted = decoded }
		}
	}
	if raw := fields['icon.disabled'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'icon.disabled: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.icon_disabled = decoded }
		}
	}
	if raw := fields['icon.placeholder'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'icon.placeholder: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.icon_placeholder = decoded }
		}
	}
	if raw := fields['icon.accent'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'icon.accent: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.icon_accent = decoded }
		}
	}
	if raw := fields['debugger.accent'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'debugger.accent: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.debugger_accent = decoded }
		}
	}
	if raw := fields['status_bar.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'status_bar.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.status_bar_background = decoded }
		}
	}
	if raw := fields['title_bar.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'title_bar.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.title_bar_background = decoded }
		}
	}
	if raw := fields['title_bar.inactive_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'title_bar.inactive_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.title_bar_inactive_background = decoded }
		}
	}
	if raw := fields['toolbar.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'toolbar.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.toolbar_background = decoded }
		}
	}
	if raw := fields['tab_bar.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'tab_bar.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.tab_bar_background = decoded }
		}
	}
	if raw := fields['tab.inactive_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'tab.inactive_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.tab_inactive_background = decoded }
		}
	}
	if raw := fields['tab.active_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'tab.active_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.tab_active_background = decoded }
		}
	}
	if raw := fields['search.match_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'search.match_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.search_match_background = decoded }
		}
	}
	if raw := fields['search.active_match_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'search.active_match_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.search_active_match_background = decoded }
		}
	}
	if raw := fields['panel.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'panel.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.panel_background = decoded }
		}
	}
	if raw := fields['panel.focused_border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'panel.focused_border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.panel_focused_border = decoded }
		}
	}
	if raw := fields['panel.indent_guide'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'panel.indent_guide: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.panel_indent_guide = decoded }
		}
	}
	if raw := fields['panel.indent_guide_hover'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'panel.indent_guide_hover: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.panel_indent_guide_hover = decoded }
		}
	}
	if raw := fields['panel.indent_guide_active'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'panel.indent_guide_active: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.panel_indent_guide_active = decoded }
		}
	}
	if raw := fields['panel.overlay_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'panel.overlay_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.panel_overlay_background = decoded }
		}
	}
	if raw := fields['panel.overlay_hover'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'panel.overlay_hover: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.panel_overlay_hover = decoded }
		}
	}
	if raw := fields['pane.focused_border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'pane.focused_border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.pane_focused_border = decoded }
		}
	}
	if raw := fields['pane_group.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'pane_group.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.pane_group_border = decoded }
		}
	}
	if raw := fields['scrollbar_thumb.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'scrollbar_thumb.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.deprecated_scrollbar_thumb_background = decoded }
		}
	}
	if raw := fields['scrollbar.thumb.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'scrollbar.thumb.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.scrollbar_thumb_background = decoded }
		}
	}
	if raw := fields['scrollbar.thumb.hover_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'scrollbar.thumb.hover_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.scrollbar_thumb_hover_background = decoded }
		}
	}
	if raw := fields['scrollbar.thumb.active_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'scrollbar.thumb.active_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.scrollbar_thumb_active_background = decoded }
		}
	}
	if raw := fields['scrollbar.thumb.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'scrollbar.thumb.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.scrollbar_thumb_border = decoded }
		}
	}
	if raw := fields['scrollbar.track.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'scrollbar.track.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.scrollbar_track_background = decoded }
		}
	}
	if raw := fields['scrollbar.track.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'scrollbar.track.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.scrollbar_track_border = decoded }
		}
	}
	if raw := fields['minimap.thumb.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'minimap.thumb.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.minimap_thumb_background = decoded }
		}
	}
	if raw := fields['minimap.thumb.hover_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'minimap.thumb.hover_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.minimap_thumb_hover_background = decoded }
		}
	}
	if raw := fields['minimap.thumb.active_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'minimap.thumb.active_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.minimap_thumb_active_background = decoded }
		}
	}
	if raw := fields['minimap.thumb.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'minimap.thumb.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.minimap_thumb_border = decoded }
		}
	}
	if raw := fields['editor.foreground'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.foreground: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_foreground = decoded }
		}
	}
	if raw := fields['editor.code_lens.foreground'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.code_lens.foreground: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_code_lens_foreground = decoded }
		}
	}
	if raw := fields['editor.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_background = decoded }
		}
	}
	if raw := fields['editor.gutter.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.gutter.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_gutter_background = decoded }
		}
	}
	if raw := fields['editor.subheader.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.subheader.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_subheader_background = decoded }
		}
	}
	if raw := fields['editor.active_line.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.active_line.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_active_line_background = decoded }
		}
	}
	if raw := fields['editor.highlighted_line.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.highlighted_line.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_highlighted_line_background = decoded }
		}
	}
	if raw := fields['editor.debugger_active_line.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.debugger_active_line.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_debugger_active_line_background = decoded }
		}
	}
	if raw := fields['editor.line_number'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.line_number: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_line_number = decoded }
		}
	}
	if raw := fields['editor.active_line_number'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.active_line_number: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_active_line_number = decoded }
		}
	}
	if raw := fields['editor.hover_line_number'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.hover_line_number: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_hover_line_number = decoded }
		}
	}
	if raw := fields['editor.invisible'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.invisible: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_invisible = decoded }
		}
	}
	if raw := fields['editor.wrap_guide'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.wrap_guide: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_wrap_guide = decoded }
		}
	}
	if raw := fields['editor.active_wrap_guide'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.active_wrap_guide: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_active_wrap_guide = decoded }
		}
	}
	if raw := fields['editor.indent_guide'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.indent_guide: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_indent_guide = decoded }
		}
	}
	if raw := fields['editor.indent_guide_active'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.indent_guide_active: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_indent_guide_active = decoded }
		}
	}
	if raw := fields['editor.document_highlight.read_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.document_highlight.read_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_document_highlight_read_background = decoded }
		}
	}
	if raw := fields['editor.document_highlight.write_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.document_highlight.write_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_document_highlight_write_background = decoded }
		}
	}
	if raw := fields['editor.document_highlight.bracket_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.document_highlight.bracket_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_document_highlight_bracket_background = decoded }
		}
	}
	if raw := fields['editor.diff_hunk.added.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.diff_hunk.added.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_diff_hunk_added_background = decoded }
		}
	}
	if raw := fields['editor.diff_hunk.added.hollow_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.diff_hunk.added.hollow_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_diff_hunk_added_hollow_background = decoded }
		}
	}
	if raw := fields['editor.diff_hunk.added.hollow_border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.diff_hunk.added.hollow_border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_diff_hunk_added_hollow_border = decoded }
		}
	}
	if raw := fields['editor.diff_hunk.deleted.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.diff_hunk.deleted.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_diff_hunk_deleted_background = decoded }
		}
	}
	if raw := fields['editor.diff_hunk.deleted.hollow_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.diff_hunk.deleted.hollow_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_diff_hunk_deleted_hollow_background = decoded }
		}
	}
	if raw := fields['editor.diff_hunk.deleted.hollow_border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'editor.diff_hunk.deleted.hollow_border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.editor_diff_hunk_deleted_hollow_border = decoded }
		}
	}
	if raw := fields['terminal.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_background = decoded }
		}
	}
	if raw := fields['terminal.foreground'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.foreground: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_foreground = decoded }
		}
	}
	if raw := fields['terminal.ansi.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_background = decoded }
		}
	}
	if raw := fields['terminal.bright_foreground'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.bright_foreground: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_bright_foreground = decoded }
		}
	}
	if raw := fields['terminal.dim_foreground'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.dim_foreground: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_dim_foreground = decoded }
		}
	}
	if raw := fields['terminal.ansi.black'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.black: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_black = decoded }
		}
	}
	if raw := fields['terminal.ansi.bright_black'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.bright_black: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_bright_black = decoded }
		}
	}
	if raw := fields['terminal.ansi.dim_black'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.dim_black: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_dim_black = decoded }
		}
	}
	if raw := fields['terminal.ansi.red'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.red: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_red = decoded }
		}
	}
	if raw := fields['terminal.ansi.bright_red'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.bright_red: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_bright_red = decoded }
		}
	}
	if raw := fields['terminal.ansi.dim_red'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.dim_red: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_dim_red = decoded }
		}
	}
	if raw := fields['terminal.ansi.green'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.green: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_green = decoded }
		}
	}
	if raw := fields['terminal.ansi.bright_green'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.bright_green: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_bright_green = decoded }
		}
	}
	if raw := fields['terminal.ansi.dim_green'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.dim_green: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_dim_green = decoded }
		}
	}
	if raw := fields['terminal.ansi.yellow'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.yellow: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_yellow = decoded }
		}
	}
	if raw := fields['terminal.ansi.bright_yellow'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.bright_yellow: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_bright_yellow = decoded }
		}
	}
	if raw := fields['terminal.ansi.dim_yellow'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.dim_yellow: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_dim_yellow = decoded }
		}
	}
	if raw := fields['terminal.ansi.blue'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.blue: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_blue = decoded }
		}
	}
	if raw := fields['terminal.ansi.bright_blue'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.bright_blue: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_bright_blue = decoded }
		}
	}
	if raw := fields['terminal.ansi.dim_blue'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.dim_blue: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_dim_blue = decoded }
		}
	}
	if raw := fields['terminal.ansi.magenta'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.magenta: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_magenta = decoded }
		}
	}
	if raw := fields['terminal.ansi.bright_magenta'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.bright_magenta: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_bright_magenta = decoded }
		}
	}
	if raw := fields['terminal.ansi.dim_magenta'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.dim_magenta: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_dim_magenta = decoded }
		}
	}
	if raw := fields['terminal.ansi.cyan'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.cyan: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_cyan = decoded }
		}
	}
	if raw := fields['terminal.ansi.bright_cyan'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.bright_cyan: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_bright_cyan = decoded }
		}
	}
	if raw := fields['terminal.ansi.dim_cyan'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.dim_cyan: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_dim_cyan = decoded }
		}
	}
	if raw := fields['terminal.ansi.white'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.white: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_white = decoded }
		}
	}
	if raw := fields['terminal.ansi.bright_white'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.bright_white: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_bright_white = decoded }
		}
	}
	if raw := fields['terminal.ansi.dim_white'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'terminal.ansi.dim_white: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.terminal_ansi_dim_white = decoded }
		}
	}
	if raw := fields['link_text.hover'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'link_text.hover: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.link_text_hover = decoded }
		}
	}
	if raw := fields['version_control.added'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'version_control.added: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.version_control_added = decoded }
		}
	}
	if raw := fields['version_control.deleted'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'version_control.deleted: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.version_control_deleted = decoded }
		}
	}
	if raw := fields['version_control.modified'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'version_control.modified: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.version_control_modified = decoded }
		}
	}
	if raw := fields['version_control.renamed'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'version_control.renamed: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.version_control_renamed = decoded }
		}
	}
	if raw := fields['version_control.conflict'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'version_control.conflict: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.version_control_conflict = decoded }
		}
	}
	if raw := fields['version_control.ignored'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'version_control.ignored: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.version_control_ignored = decoded }
		}
	}
	if raw := fields['version_control.word_added'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'version_control.word_added: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.version_control_word_added = decoded }
		}
	}
	if raw := fields['version_control.word_deleted'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'version_control.word_deleted: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.version_control_word_deleted = decoded }
		}
	}
	if raw := fields['version_control.conflict_marker.ours'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'version_control.conflict_marker.ours: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.version_control_conflict_marker_ours = decoded }
		}
	}
	if raw := fields['version_control.conflict_marker.theirs'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'version_control.conflict_marker.theirs: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.version_control_conflict_marker_theirs = decoded }
		}
	}
	if raw := fields['version_control_conflict_ours_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'version_control_conflict_ours_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.version_control_conflict_ours_background = decoded }
		}
	}
	if raw := fields['version_control_conflict_theirs_background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'version_control_conflict_theirs_background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.version_control_conflict_theirs_background = decoded }
		}
	}
	if raw := fields['vim.normal.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.normal.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_normal_background = decoded }
		}
	}
	if raw := fields['vim.insert.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.insert.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_insert_background = decoded }
		}
	}
	if raw := fields['vim.replace.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.replace.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_replace_background = decoded }
		}
	}
	if raw := fields['vim.visual.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.visual.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_visual_background = decoded }
		}
	}
	if raw := fields['vim.visual_line.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.visual_line.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_visual_line_background = decoded }
		}
	}
	if raw := fields['vim.visual_block.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.visual_block.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_visual_block_background = decoded }
		}
	}
	if raw := fields['vim.yank.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.yank.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_yank_background = decoded }
		}
	}
	if raw := fields['vim.helix_jump_label.foreground'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.helix_jump_label.foreground: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_helix_jump_label_foreground = decoded }
		}
	}
	if raw := fields['vim.helix_normal.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.helix_normal.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_helix_normal_background = decoded }
		}
	}
	if raw := fields['vim.helix_select.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.helix_select.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_helix_select_background = decoded }
		}
	}
	if raw := fields['vim.normal.foreground'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.normal.foreground: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_normal_foreground = decoded }
		}
	}
	if raw := fields['vim.insert.foreground'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.insert.foreground: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_insert_foreground = decoded }
		}
	}
	if raw := fields['vim.replace.foreground'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.replace.foreground: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_replace_foreground = decoded }
		}
	}
	if raw := fields['vim.visual.foreground'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.visual.foreground: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_visual_foreground = decoded }
		}
	}
	if raw := fields['vim.visual_line.foreground'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.visual_line.foreground: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_visual_line_foreground = decoded }
		}
	}
	if raw := fields['vim.visual_block.foreground'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.visual_block.foreground: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_visual_block_foreground = decoded }
		}
	}
	if raw := fields['vim.helix_normal.foreground'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.helix_normal.foreground: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_helix_normal_foreground = decoded }
		}
	}
	if raw := fields['vim.helix_select.foreground'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'vim.helix_select.foreground: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.vim_helix_select_foreground = decoded }
		}
	}
	return result
}

pub fn (value &ThemeColorsContent) to_json() string {
	mut fields := []string{}
	if field := value.border { fields << '"border":' + field.to_json() }
	if field := value.border_variant { fields << '"border.variant":' + field.to_json() }
	if field := value.border_focused { fields << '"border.focused":' + field.to_json() }
	if field := value.border_selected { fields << '"border.selected":' + field.to_json() }
	if field := value.border_transparent { fields << '"border.transparent":' + field.to_json() }
	if field := value.border_disabled { fields << '"border.disabled":' + field.to_json() }
	if field := value.elevated_surface_background {
		fields << '"elevated_surface.background":' + field.to_json()
	}
	if field := value.surface_background { fields << '"surface.background":' + field.to_json() }
	if field := value.background { fields << '"background":' + field.to_json() }
	if field := value.element_background { fields << '"element.background":' + field.to_json() }
	if field := value.element_hover { fields << '"element.hover":' + field.to_json() }
	if field := value.element_active { fields << '"element.active":' + field.to_json() }
	if field := value.element_selected { fields << '"element.selected":' + field.to_json() }
	if field := value.element_disabled { fields << '"element.disabled":' + field.to_json() }
	if field := value.element_selection_background {
		fields << '"element.selection_background":' + field.to_json()
	}
	if field := value.drop_target_background {
		fields << '"drop_target.background":' + field.to_json()
	}
	if field := value.drop_target_border { fields << '"drop_target.border":' + field.to_json() }
	if field := value.ghost_element_background {
		fields << '"ghost_element.background":' + field.to_json()
	}
	if field := value.ghost_element_hover { fields << '"ghost_element.hover":' + field.to_json() }
	if field := value.ghost_element_active { fields << '"ghost_element.active":' + field.to_json() }
	if field := value.ghost_element_selected {
		fields << '"ghost_element.selected":' + field.to_json()
	}
	if field := value.ghost_element_disabled {
		fields << '"ghost_element.disabled":' + field.to_json()
	}
	if field := value.text { fields << '"text":' + field.to_json() }
	if field := value.text_muted { fields << '"text.muted":' + field.to_json() }
	if field := value.text_placeholder { fields << '"text.placeholder":' + field.to_json() }
	if field := value.text_disabled { fields << '"text.disabled":' + field.to_json() }
	if field := value.text_accent { fields << '"text.accent":' + field.to_json() }
	if field := value.icon { fields << '"icon":' + field.to_json() }
	if field := value.icon_muted { fields << '"icon.muted":' + field.to_json() }
	if field := value.icon_disabled { fields << '"icon.disabled":' + field.to_json() }
	if field := value.icon_placeholder { fields << '"icon.placeholder":' + field.to_json() }
	if field := value.icon_accent { fields << '"icon.accent":' + field.to_json() }
	if field := value.debugger_accent { fields << '"debugger.accent":' + field.to_json() }
	if field := value.status_bar_background {
		fields << '"status_bar.background":' + field.to_json()
	}
	if field := value.title_bar_background { fields << '"title_bar.background":' + field.to_json() }
	if field := value.title_bar_inactive_background {
		fields << '"title_bar.inactive_background":' + field.to_json()
	}
	if field := value.toolbar_background { fields << '"toolbar.background":' + field.to_json() }
	if field := value.tab_bar_background { fields << '"tab_bar.background":' + field.to_json() }
	if field := value.tab_inactive_background {
		fields << '"tab.inactive_background":' + field.to_json()
	}
	if field := value.tab_active_background {
		fields << '"tab.active_background":' + field.to_json()
	}
	if field := value.search_match_background {
		fields << '"search.match_background":' + field.to_json()
	}
	if field := value.search_active_match_background {
		fields << '"search.active_match_background":' + field.to_json()
	}
	if field := value.panel_background { fields << '"panel.background":' + field.to_json() }
	if field := value.panel_focused_border { fields << '"panel.focused_border":' + field.to_json() }
	if field := value.panel_indent_guide { fields << '"panel.indent_guide":' + field.to_json() }
	if field := value.panel_indent_guide_hover {
		fields << '"panel.indent_guide_hover":' + field.to_json()
	}
	if field := value.panel_indent_guide_active {
		fields << '"panel.indent_guide_active":' + field.to_json()
	}
	if field := value.panel_overlay_background {
		fields << '"panel.overlay_background":' + field.to_json()
	}
	if field := value.panel_overlay_hover { fields << '"panel.overlay_hover":' + field.to_json() }
	if field := value.pane_focused_border { fields << '"pane.focused_border":' + field.to_json() }
	if field := value.pane_group_border { fields << '"pane_group.border":' + field.to_json() }
	if field := value.scrollbar_thumb_background {
		fields << '"scrollbar.thumb.background":' + field.to_json()
	}
	if field := value.scrollbar_thumb_hover_background {
		fields << '"scrollbar.thumb.hover_background":' + field.to_json()
	}
	if field := value.scrollbar_thumb_active_background {
		fields << '"scrollbar.thumb.active_background":' + field.to_json()
	}
	if field := value.scrollbar_thumb_border {
		fields << '"scrollbar.thumb.border":' + field.to_json()
	}
	if field := value.scrollbar_track_background {
		fields << '"scrollbar.track.background":' + field.to_json()
	}
	if field := value.scrollbar_track_border {
		fields << '"scrollbar.track.border":' + field.to_json()
	}
	if field := value.minimap_thumb_background {
		fields << '"minimap.thumb.background":' + field.to_json()
	}
	if field := value.minimap_thumb_hover_background {
		fields << '"minimap.thumb.hover_background":' + field.to_json()
	}
	if field := value.minimap_thumb_active_background {
		fields << '"minimap.thumb.active_background":' + field.to_json()
	}
	if field := value.minimap_thumb_border { fields << '"minimap.thumb.border":' + field.to_json() }
	if field := value.editor_foreground { fields << '"editor.foreground":' + field.to_json() }
	if field := value.editor_code_lens_foreground {
		fields << '"editor.code_lens.foreground":' + field.to_json()
	}
	if field := value.editor_background { fields << '"editor.background":' + field.to_json() }
	if field := value.editor_gutter_background {
		fields << '"editor.gutter.background":' + field.to_json()
	}
	if field := value.editor_subheader_background {
		fields << '"editor.subheader.background":' + field.to_json()
	}
	if field := value.editor_active_line_background {
		fields << '"editor.active_line.background":' + field.to_json()
	}
	if field := value.editor_highlighted_line_background {
		fields << '"editor.highlighted_line.background":' + field.to_json()
	}
	if field := value.editor_debugger_active_line_background {
		fields << '"editor.debugger_active_line.background":' + field.to_json()
	}
	if field := value.editor_line_number { fields << '"editor.line_number":' + field.to_json() }
	if field := value.editor_active_line_number {
		fields << '"editor.active_line_number":' + field.to_json()
	}
	if field := value.editor_hover_line_number {
		fields << '"editor.hover_line_number":' + field.to_json()
	}
	if field := value.editor_invisible { fields << '"editor.invisible":' + field.to_json() }
	if field := value.editor_wrap_guide { fields << '"editor.wrap_guide":' + field.to_json() }
	if field := value.editor_active_wrap_guide {
		fields << '"editor.active_wrap_guide":' + field.to_json()
	}
	if field := value.editor_indent_guide { fields << '"editor.indent_guide":' + field.to_json() }
	if field := value.editor_indent_guide_active {
		fields << '"editor.indent_guide_active":' + field.to_json()
	}
	if field := value.editor_document_highlight_read_background {
		fields << '"editor.document_highlight.read_background":' + field.to_json()
	}
	if field := value.editor_document_highlight_write_background {
		fields << '"editor.document_highlight.write_background":' + field.to_json()
	}
	if field := value.editor_document_highlight_bracket_background {
		fields << '"editor.document_highlight.bracket_background":' + field.to_json()
	}
	if field := value.editor_diff_hunk_added_background {
		fields << '"editor.diff_hunk.added.background":' + field.to_json()
	}
	if field := value.editor_diff_hunk_added_hollow_background {
		fields << '"editor.diff_hunk.added.hollow_background":' + field.to_json()
	}
	if field := value.editor_diff_hunk_added_hollow_border {
		fields << '"editor.diff_hunk.added.hollow_border":' + field.to_json()
	}
	if field := value.editor_diff_hunk_deleted_background {
		fields << '"editor.diff_hunk.deleted.background":' + field.to_json()
	}
	if field := value.editor_diff_hunk_deleted_hollow_background {
		fields << '"editor.diff_hunk.deleted.hollow_background":' + field.to_json()
	}
	if field := value.editor_diff_hunk_deleted_hollow_border {
		fields << '"editor.diff_hunk.deleted.hollow_border":' + field.to_json()
	}
	if field := value.terminal_background { fields << '"terminal.background":' + field.to_json() }
	if field := value.terminal_foreground { fields << '"terminal.foreground":' + field.to_json() }
	if field := value.terminal_ansi_background {
		fields << '"terminal.ansi.background":' + field.to_json()
	}
	if field := value.terminal_bright_foreground {
		fields << '"terminal.bright_foreground":' + field.to_json()
	}
	if field := value.terminal_dim_foreground {
		fields << '"terminal.dim_foreground":' + field.to_json()
	}
	if field := value.terminal_ansi_black { fields << '"terminal.ansi.black":' + field.to_json() }
	if field := value.terminal_ansi_bright_black {
		fields << '"terminal.ansi.bright_black":' + field.to_json()
	}
	if field := value.terminal_ansi_dim_black {
		fields << '"terminal.ansi.dim_black":' + field.to_json()
	}
	if field := value.terminal_ansi_red { fields << '"terminal.ansi.red":' + field.to_json() }
	if field := value.terminal_ansi_bright_red {
		fields << '"terminal.ansi.bright_red":' + field.to_json()
	}
	if field := value.terminal_ansi_dim_red {
		fields << '"terminal.ansi.dim_red":' + field.to_json()
	}
	if field := value.terminal_ansi_green { fields << '"terminal.ansi.green":' + field.to_json() }
	if field := value.terminal_ansi_bright_green {
		fields << '"terminal.ansi.bright_green":' + field.to_json()
	}
	if field := value.terminal_ansi_dim_green {
		fields << '"terminal.ansi.dim_green":' + field.to_json()
	}
	if field := value.terminal_ansi_yellow { fields << '"terminal.ansi.yellow":' + field.to_json() }
	if field := value.terminal_ansi_bright_yellow {
		fields << '"terminal.ansi.bright_yellow":' + field.to_json()
	}
	if field := value.terminal_ansi_dim_yellow {
		fields << '"terminal.ansi.dim_yellow":' + field.to_json()
	}
	if field := value.terminal_ansi_blue { fields << '"terminal.ansi.blue":' + field.to_json() }
	if field := value.terminal_ansi_bright_blue {
		fields << '"terminal.ansi.bright_blue":' + field.to_json()
	}
	if field := value.terminal_ansi_dim_blue {
		fields << '"terminal.ansi.dim_blue":' + field.to_json()
	}
	if field := value.terminal_ansi_magenta {
		fields << '"terminal.ansi.magenta":' + field.to_json()
	}
	if field := value.terminal_ansi_bright_magenta {
		fields << '"terminal.ansi.bright_magenta":' + field.to_json()
	}
	if field := value.terminal_ansi_dim_magenta {
		fields << '"terminal.ansi.dim_magenta":' + field.to_json()
	}
	if field := value.terminal_ansi_cyan { fields << '"terminal.ansi.cyan":' + field.to_json() }
	if field := value.terminal_ansi_bright_cyan {
		fields << '"terminal.ansi.bright_cyan":' + field.to_json()
	}
	if field := value.terminal_ansi_dim_cyan {
		fields << '"terminal.ansi.dim_cyan":' + field.to_json()
	}
	if field := value.terminal_ansi_white { fields << '"terminal.ansi.white":' + field.to_json() }
	if field := value.terminal_ansi_bright_white {
		fields << '"terminal.ansi.bright_white":' + field.to_json()
	}
	if field := value.terminal_ansi_dim_white {
		fields << '"terminal.ansi.dim_white":' + field.to_json()
	}
	if field := value.link_text_hover { fields << '"link_text.hover":' + field.to_json() }
	if field := value.version_control_added {
		fields << '"version_control.added":' + field.to_json()
	}
	if field := value.version_control_deleted {
		fields << '"version_control.deleted":' + field.to_json()
	}
	if field := value.version_control_modified {
		fields << '"version_control.modified":' + field.to_json()
	}
	if field := value.version_control_renamed {
		fields << '"version_control.renamed":' + field.to_json()
	}
	if field := value.version_control_conflict {
		fields << '"version_control.conflict":' + field.to_json()
	}
	if field := value.version_control_ignored {
		fields << '"version_control.ignored":' + field.to_json()
	}
	if field := value.version_control_word_added {
		fields << '"version_control.word_added":' + field.to_json()
	}
	if field := value.version_control_word_deleted {
		fields << '"version_control.word_deleted":' + field.to_json()
	}
	if field := value.version_control_conflict_marker_ours {
		fields << '"version_control.conflict_marker.ours":' + field.to_json()
	}
	if field := value.version_control_conflict_marker_theirs {
		fields << '"version_control.conflict_marker.theirs":' + field.to_json()
	}
	if field := value.version_control_conflict_ours_background {
		fields << '"version_control_conflict_ours_background":' + field.to_json()
	}
	if field := value.version_control_conflict_theirs_background {
		fields << '"version_control_conflict_theirs_background":' + field.to_json()
	}
	if field := value.vim_normal_background {
		fields << '"vim.normal.background":' + field.to_json()
	}
	if field := value.vim_insert_background {
		fields << '"vim.insert.background":' + field.to_json()
	}
	if field := value.vim_replace_background {
		fields << '"vim.replace.background":' + field.to_json()
	}
	if field := value.vim_visual_background {
		fields << '"vim.visual.background":' + field.to_json()
	}
	if field := value.vim_visual_line_background {
		fields << '"vim.visual_line.background":' + field.to_json()
	}
	if field := value.vim_visual_block_background {
		fields << '"vim.visual_block.background":' + field.to_json()
	}
	if field := value.vim_yank_background { fields << '"vim.yank.background":' + field.to_json() }
	if field := value.vim_helix_jump_label_foreground {
		fields << '"vim.helix_jump_label.foreground":' + field.to_json()
	}
	if field := value.vim_helix_normal_background {
		fields << '"vim.helix_normal.background":' + field.to_json()
	}
	if field := value.vim_helix_select_background {
		fields << '"vim.helix_select.background":' + field.to_json()
	}
	if field := value.vim_normal_foreground {
		fields << '"vim.normal.foreground":' + field.to_json()
	}
	if field := value.vim_insert_foreground {
		fields << '"vim.insert.foreground":' + field.to_json()
	}
	if field := value.vim_replace_foreground {
		fields << '"vim.replace.foreground":' + field.to_json()
	}
	if field := value.vim_visual_foreground {
		fields << '"vim.visual.foreground":' + field.to_json()
	}
	if field := value.vim_visual_line_foreground {
		fields << '"vim.visual_line.foreground":' + field.to_json()
	}
	if field := value.vim_visual_block_foreground {
		fields << '"vim.visual_block.foreground":' + field.to_json()
	}
	if field := value.vim_helix_normal_foreground {
		fields << '"vim.helix_normal.foreground":' + field.to_json()
	}
	if field := value.vim_helix_select_foreground {
		fields << '"vim.helix_select.foreground":' + field.to_json()
	}
	return '{' + fields.join(',') + '}'
}

pub fn highlight_style_content_from_json(source &string) !HighlightStyleContent {
	mut context := ParseContext{}
	json_validate(source)!
	return decode_highlight_style_content(source, mut context)
}

pub fn highlight_style_content_from_json_recover(source &string) !ParseResult[HighlightStyleContent] {
	mut context := ParseContext{ recover: true }
	json_validate(source)!
	value := decode_highlight_style_content(source, mut context)!
	return ParseResult[HighlightStyleContent]{ value: value, issues: context.issues }
}

fn decode_highlight_style_content(source &string, mut context ParseContext) !HighlightStyleContent {
	known := ['color', 'background_color', 'font_style', 'font_weight']
	members := json_members(source, json_root_span(source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(source, &members)
	mut result := HighlightStyleContent{}
	if raw := fields['color'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			result.color = theme_color_from_json(&raw_text)!
		}
	}
	if raw := fields['background_color'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			result.background_color = treat_error_as_none[ThemeColor](&raw_text, theme_color_from_json)
		}
	}
	if raw := fields['font_style'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			result.font_style = treat_error_as_none[FontStyleContent](&raw_text, font_style_content_from_json)
		}
	}
	if raw := fields['font_weight'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			result.font_weight = treat_error_as_none[FontWeightContent](&raw_text, font_weight_from_json)
		}
	}
	return result
}

pub fn (value &HighlightStyleContent) to_json() string {
	mut fields := []string{}
	if field := value.color {
		fields << '"color":' + field.to_json()
	} else {
		fields << '"color":null'
	}
	if field := value.background_color { fields << '"background_color":' + field.to_json() }
	if field := value.font_style { fields << '"font_style":' + field.to_json() }
	if field := value.font_weight { fields << '"font_weight":' + field.to_json() }
	return '{' + fields.join(',') + '}'
}

pub fn status_colors_content_from_json(source &string) !StatusColorsContent {
	mut context := ParseContext{}
	json_validate(source)!
	return decode_status_colors_content(source, mut context)
}

pub fn status_colors_content_from_json_recover(source &string) !ParseResult[StatusColorsContent] {
	mut context := ParseContext{ recover: true }
	json_validate(source)!
	value := decode_status_colors_content(source, mut context)!
	return ParseResult[StatusColorsContent]{ value: value, issues: context.issues }
}

fn decode_status_colors_content(source &string, mut context ParseContext) !StatusColorsContent {
	known := ['conflict', 'conflict.background', 'conflict.border', 'created', 'created.background',
		'created.border', 'deleted', 'deleted.background', 'deleted.border', 'error', 'error.background',
		'error.border', 'hidden', 'hidden.background', 'hidden.border', 'hint', 'hint.background',
		'hint.border', 'ignored', 'ignored.background', 'ignored.border', 'info', 'info.background',
		'info.border', 'modified', 'modified.background', 'modified.border', 'predictive',
		'predictive.background', 'predictive.border', 'renamed', 'renamed.background', 'renamed.border',
		'success', 'success.background', 'success.border', 'unreachable', 'unreachable.background',
		'unreachable.border', 'warning', 'warning.background', 'warning.border']
	members := json_members(source, json_root_span(source)!)!
	reject_known_duplicates(&members, &known)!
	fields := raw_fields(source, &members)
	mut result := StatusColorsContent{}
	if raw := fields['conflict'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'conflict: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.conflict = decoded }
		}
	}
	if raw := fields['conflict.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'conflict.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.conflict_background = decoded }
		}
	}
	if raw := fields['conflict.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'conflict.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.conflict_border = decoded }
		}
	}
	if raw := fields['created'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'created: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.created = decoded }
		}
	}
	if raw := fields['created.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'created.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.created_background = decoded }
		}
	}
	if raw := fields['created.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'created.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.created_border = decoded }
		}
	}
	if raw := fields['deleted'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'deleted: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.deleted = decoded }
		}
	}
	if raw := fields['deleted.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'deleted.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.deleted_background = decoded }
		}
	}
	if raw := fields['deleted.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'deleted.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.deleted_border = decoded }
		}
	}
	if raw := fields['error'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'error: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.error = decoded }
		}
	}
	if raw := fields['error.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'error.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.error_background = decoded }
		}
	}
	if raw := fields['error.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'error.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.error_border = decoded }
		}
	}
	if raw := fields['hidden'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'hidden: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.hidden = decoded }
		}
	}
	if raw := fields['hidden.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'hidden.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.hidden_background = decoded }
		}
	}
	if raw := fields['hidden.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'hidden.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.hidden_border = decoded }
		}
	}
	if raw := fields['hint'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'hint: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.hint = decoded }
		}
	}
	if raw := fields['hint.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'hint.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.hint_background = decoded }
		}
	}
	if raw := fields['hint.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'hint.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.hint_border = decoded }
		}
	}
	if raw := fields['ignored'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'ignored: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.ignored = decoded }
		}
	}
	if raw := fields['ignored.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'ignored.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.ignored_background = decoded }
		}
	}
	if raw := fields['ignored.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'ignored.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.ignored_border = decoded }
		}
	}
	if raw := fields['info'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'info: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.info = decoded }
		}
	}
	if raw := fields['info.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'info.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.info_background = decoded }
		}
	}
	if raw := fields['info.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'info.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.info_border = decoded }
		}
	}
	if raw := fields['modified'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'modified: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.modified = decoded }
		}
	}
	if raw := fields['modified.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'modified.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.modified_background = decoded }
		}
	}
	if raw := fields['modified.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'modified.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.modified_border = decoded }
		}
	}
	if raw := fields['predictive'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'predictive: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.predictive = decoded }
		}
	}
	if raw := fields['predictive.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'predictive.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.predictive_background = decoded }
		}
	}
	if raw := fields['predictive.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'predictive.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.predictive_border = decoded }
		}
	}
	if raw := fields['renamed'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'renamed: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.renamed = decoded }
		}
	}
	if raw := fields['renamed.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'renamed.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.renamed_background = decoded }
		}
	}
	if raw := fields['renamed.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'renamed.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.renamed_border = decoded }
		}
	}
	if raw := fields['success'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'success: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.success = decoded }
		}
	}
	if raw := fields['success.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'success.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.success_background = decoded }
		}
	}
	if raw := fields['success.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'success.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.success_border = decoded }
		}
	}
	if raw := fields['unreachable'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'unreachable: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.unreachable = decoded }
		}
	}
	if raw := fields['unreachable.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'unreachable.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.unreachable_background = decoded }
		}
	}
	if raw := fields['unreachable.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'unreachable.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.unreachable_border = decoded }
		}
	}
	if raw := fields['warning'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'warning: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.warning = decoded }
		}
	}
	if raw := fields['warning.background'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'warning.background: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.warning_background = decoded }
		}
	}
	if raw := fields['warning.border'] {
		raw_text := (*source)[raw.start..raw.end]
		if raw_text != 'null' {
			mut accepted := true
			decoded := theme_color_from_json(&raw_text) or {
				if !context.recover { return error(err.msg()) }
				context.issues << 'warning.border: ' + err.msg()
				accepted = false
				ThemeColor{}
			}
			if accepted { result.warning_border = decoded }
		}
	}
	return result
}

pub fn (value &StatusColorsContent) to_json() string {
	mut fields := []string{}
	if field := value.conflict { fields << '"conflict":' + field.to_json() }
	if field := value.conflict_background { fields << '"conflict.background":' + field.to_json() }
	if field := value.conflict_border { fields << '"conflict.border":' + field.to_json() }
	if field := value.created { fields << '"created":' + field.to_json() }
	if field := value.created_background { fields << '"created.background":' + field.to_json() }
	if field := value.created_border { fields << '"created.border":' + field.to_json() }
	if field := value.deleted { fields << '"deleted":' + field.to_json() }
	if field := value.deleted_background { fields << '"deleted.background":' + field.to_json() }
	if field := value.deleted_border { fields << '"deleted.border":' + field.to_json() }
	if field := value.error { fields << '"error":' + field.to_json() }
	if field := value.error_background { fields << '"error.background":' + field.to_json() }
	if field := value.error_border { fields << '"error.border":' + field.to_json() }
	if field := value.hidden { fields << '"hidden":' + field.to_json() }
	if field := value.hidden_background { fields << '"hidden.background":' + field.to_json() }
	if field := value.hidden_border { fields << '"hidden.border":' + field.to_json() }
	if field := value.hint { fields << '"hint":' + field.to_json() }
	if field := value.hint_background { fields << '"hint.background":' + field.to_json() }
	if field := value.hint_border { fields << '"hint.border":' + field.to_json() }
	if field := value.ignored { fields << '"ignored":' + field.to_json() }
	if field := value.ignored_background { fields << '"ignored.background":' + field.to_json() }
	if field := value.ignored_border { fields << '"ignored.border":' + field.to_json() }
	if field := value.info { fields << '"info":' + field.to_json() }
	if field := value.info_background { fields << '"info.background":' + field.to_json() }
	if field := value.info_border { fields << '"info.border":' + field.to_json() }
	if field := value.modified { fields << '"modified":' + field.to_json() }
	if field := value.modified_background { fields << '"modified.background":' + field.to_json() }
	if field := value.modified_border { fields << '"modified.border":' + field.to_json() }
	if field := value.predictive { fields << '"predictive":' + field.to_json() }
	if field := value.predictive_background {
		fields << '"predictive.background":' + field.to_json()
	}
	if field := value.predictive_border { fields << '"predictive.border":' + field.to_json() }
	if field := value.renamed { fields << '"renamed":' + field.to_json() }
	if field := value.renamed_background { fields << '"renamed.background":' + field.to_json() }
	if field := value.renamed_border { fields << '"renamed.border":' + field.to_json() }
	if field := value.success { fields << '"success":' + field.to_json() }
	if field := value.success_background { fields << '"success.background":' + field.to_json() }
	if field := value.success_border { fields << '"success.border":' + field.to_json() }
	if field := value.unreachable { fields << '"unreachable":' + field.to_json() }
	if field := value.unreachable_background {
		fields << '"unreachable.background":' + field.to_json()
	}
	if field := value.unreachable_border { fields << '"unreachable.border":' + field.to_json() }
	if field := value.warning { fields << '"warning":' + field.to_json() }
	if field := value.warning_background { fields << '"warning.background":' + field.to_json() }
	if field := value.warning_border { fields << '"warning.border":' + field.to_json() }
	return '{' + fields.join(',') + '}'
}
