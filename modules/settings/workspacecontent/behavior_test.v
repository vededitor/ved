// SPDX-License-Identifier: GPL-3.0-or-later
module workspacecontent

import json2
import math

fn test_platform_window_and_encoding_helpers() {
	assert CloseWindowWhenNoItems.platform_default.should_close_on_platform(true)
	assert !CloseWindowWhenNoItems.platform_default.should_close_on_platform(false)
	assert CloseWindowWhenNoItems.close_window.should_close_on_platform(false)
	assert !CloseWindowWhenNoItems.keep_window_open.should_close_on_platform(true)
	assert !OnLastWindowClosed.platform_default.is_quit_app()
	assert OnLastWindowClosed.quit_app.is_quit_app()
	for utf8 in [false, true] {
		for bom in [false, true] {
			assert EncodingDisplayOptions.enabled.should_show(utf8, bom)
			assert !EncodingDisplayOptions.disabled.should_show(utf8, bom)
			assert EncodingDisplayOptions.non_utf8.should_show(utf8, bom) == !(utf8 && !bom)
		}
	}
}

fn test_folder_sort_and_language_feature_helpers() {
	assert FolderIndicator.icon.shows_icon() && !FolderIndicator.icon.shows_chevron()
	assert FolderIndicator.chevron.shows_chevron() && !FolderIndicator.chevron.shows_icon()
	assert FolderIndicator.both.shows_icon() && FolderIndicator.both.shows_chevron()
	assert ProjectPanelSortMode.directories_first.to_sort_mode() == .directories_first
	assert ProjectPanelSortMode.mixed.to_sort_mode() == .mixed
	assert ProjectPanelSortMode.files_first.to_sort_mode() == .files_first
	assert ProjectPanelSortOrder.default_.to_sort_order() == .default_
	assert ProjectPanelSortOrder.upper.to_sort_order() == .upper
	assert ProjectPanelSortOrder.lower.to_sort_order() == .lower
	assert ProjectPanelSortOrder.unicode.to_sort_order() == .unicode
	assert ProjectPanelSortOrder.extension.to_sort_order() == .extension
	assert !SemanticTokens.off.enabled() && SemanticTokens.off.use_tree_sitter()
	assert SemanticTokens.combined.enabled() && SemanticTokens.combined.use_tree_sitter()
	assert SemanticTokens.full.enabled() && !SemanticTokens.full.use_tree_sitter()
	assert !DocumentFoldingRanges.off.enabled() && DocumentFoldingRanges.on.enabled()
	assert !DocumentSymbols.off.lsp_enabled() && DocumentSymbols.on.lsp_enabled()
}

struct PrimitiveDefaults {
	close_position    ClosePosition
	show_close_button ShowCloseButton
	restore           RestoreOnStartupBehavior
	encoding          EncodingDisplayOptions
	new_window        OnNewWindow
}

fn test_enum_defaults_aliases_and_names() {
	defaults := PrimitiveDefaults{}
	assert defaults.close_position == .right
	assert defaults.show_close_button == .hover
	assert defaults.restore == .last_session
	assert defaults.encoding == .non_utf8
	assert defaults.new_window == .launchpad
	literal_1 := '"none"'
	assert restore_on_startup_behavior_from_json(&literal_1)! == .empty_tab
	literal_2 := '"tree_sitter"'
	assert document_symbols_from_json(&literal_2)! == .off
	literal_3 := '{"language_server":null}'
	assert document_symbols_from_json(&literal_3)! == .on
	assert DocumentSymbols.on.to_json() == '"on"'
	assert RestoreOnStartupBehavior.empty_tab.to_json() == '"empty_tab"'
	assert close_position_variants() == [ClosePosition.left, .right]
	assert close_position_variant_names() == ['Left', 'Right']
	assert cli_default_open_behavior_variant_names() == ['Add to Existing Window', 'Open a New Window']
	assert default_open_behavior_variant_names() == ['Add to Existing Window', 'Open a New Window']
	literal_4 := '"left_aligned"'
	assert bottom_dock_layout_from_json(&literal_4)! == .left_aligned
	literal_5 := '"LeftAligned"'
	if _ := bottom_dock_layout_from_json(&literal_5) {
		assert false
	}
	literal_6 := '{"left":true}'
	if _ := close_position_from_json(&literal_6) {
		assert false
	}
	literal_7 := '"unknown"'
	if _ := text_rendering_mode_from_json(&literal_7) {
		assert false
	}
}

fn test_autosave_and_tooltip_data_enums() {
	for raw in ['"off"', '{"off":null}'] {
		setting := autosave_setting_from_json(&raw)!
		assert !setting.should_save_on_close() && setting.to_json() == '"off"'
	}
	literal_8 := '{"after_delay":{"milliseconds":18446744073709551615,"ignored":9}}'
	delayed := autosave_setting_from_json(&literal_8)!
	assert delayed.kind == .after_delay && delayed.milliseconds == ~u64(0)
	assert delayed.should_save_on_close()
	assert delayed.to_json() == '{"after_delay":{"milliseconds":18446744073709551615}}'
	literal_9 := '{"after_delay":[5]}'
	positional := autosave_setting_from_json(&literal_9)!
	assert positional.milliseconds == 5
	literal_10 := '"on_focus_change"'
	assert autosave_setting_from_json(&literal_10)!.should_save_on_close()
	literal_11 := '"on_window_change"'
	assert autosave_setting_from_json(&literal_11)!.should_save_on_close()
	for bad in ['{"after_delay":{}}', '{"after_delay":{"milliseconds":-1}}',
		'{"after_delay":{"milliseconds":1.0}}', '{"after_delay":{"milliseconds":1,"milliseconds":2}}',
		'{"after_delay":[1,2]}'] {
		if _ := autosave_setting_from_json(&bad) {
			assert false
		}
	}
	literal_12 := '{"custom":125}'
	custom := project_panel_title_tooltip_delay_from_json(&literal_12)!
	assert custom.kind == .custom && custom.milliseconds == 125 && custom.to_json() == '{"custom":125}'
	literal_13 := '"default"'
	assert project_panel_title_tooltip_delay_from_json(&literal_13)!.kind == .default_
	literal_14 := '{"disabled":null}'
	assert project_panel_title_tooltip_delay_from_json(&literal_14)!.kind == .disabled
	literal_15 := '{"custom":null}'
	if _ := project_panel_title_tooltip_delay_from_json(&literal_15) {
		assert false
	}
	assert autosave_kind_from_repr(3)? == .on_window_change && autosave_kind_from_repr(4) == none
	assert tooltip_delay_kind_from_repr(2)? == .disabled && tooltip_delay_kind_from_repr(3) == none
	assert autosave_kind_variant_names() == ['Off', 'AfterDelay', 'OnFocusChange', 'OnWindowChange']
	assert tooltip_delay_kind_variants() == [TooltipDelayKind.default_, .custom, .disabled]
}

fn test_empty_struct_defaults_and_serialization() {
	empty := '{}'
	workspace := workspace_settings_content_from_json(&empty)!
	assert workspace.confirm_quit == none && workspace.max_tabs == none
	assert workspace.command_aliases.len == 0 && workspace.to_json() == '{"command_aliases":{}}'
	assert item_settings_content_from_json(&empty)!.to_json() == '{}'
	assert preview_tabs_settings_content_from_json(&empty)!.to_json() == '{}'
	assert active_pane_modifiers_from_json(&empty)!.to_json() == '{}'
	assert tab_bar_settings_content_from_json(&empty)!.to_json() == '{}'
	assert status_bar_settings_content_from_json(&empty)!.to_json() == '{}'
	assert centered_layout_settings_from_json(&empty)!.to_json() == '{}'
	assert project_panel_auto_open_settings_from_json(&empty)!.to_json() == '{}'
	assert project_panel_settings_content_from_json(&empty)!.to_json() == '{}'
	assert project_panel_scrollbar_settings_content_from_json(&empty)!.to_json() == '{}'
	assert project_panel_indent_guides_settings_from_json(&empty)!.to_json() == '{}'
	assert focus_follows_mouse_from_json(&empty)!.to_json() == '{}'
}

fn test_workspace_nested_roundtrip_and_exact_unsigned_limits() {
	source := '{"confirm_quit":true,"text_rendering_mode":"grayscale","max_tabs":18446744073709551615,"focus_follows_mouse":{"enabled":false,"debounce_ms":18446744073709551615},"resize_all_panels_in_dock":["left","bottom"],"active_pane_modifiers":{"border_size":3.5,"inactive_opacity":1.2},"centered_layout":{"left_padding":0.7},"window_title_format":"hello 世界","window_title_separator":" / ","command_aliases":{"open":"workspace::Open"}}'
	value := workspace_settings_content_from_json(&source)!
	assert value.confirm_quit? && value.text_rendering_mode? == .grayscale
	assert value.max_tabs?.get() == ~u64(0)
	assert value.focus_follows_mouse?.debounce_ms? == ~u64(0)
	assert value.resize_all_panels_in_dock? == [DockPosition.left, .bottom]
	assert value.active_pane_modifiers?.inactive_opacity?.value == f32(1.2)
	assert value.centered_layout?.left_padding?.value == f32(0.7)
	assert value.command_aliases['open'].value == 'workspace::Open'
	encoded := value.to_json()
	decoded := workspace_settings_content_from_json(&encoded)!
	assert decoded == value
	for bad in ['{"max_tabs":0}', '{"max_tabs":18446744073709551616}',
		'{"focus_follows_mouse":{"debounce_ms":-1}}', '{"focus_follows_mouse":{"debounce_ms":1e1}}',
		'{"focus_follows_mouse":{"debounce_ms":"2"}}'] {
		if _ := workspace_settings_content_from_json(&bad) {
			assert false
		}
	}
}

fn test_project_panel_nested_fields_and_renamed_status() {
	source := '{"button":true,"dock":"right","default_width":240,"title_tooltip_delay":{"custom":300},"entry_spacing":"standard","folder_indicator":"both","sort_mode":"files_first","sort_order":"extension","scrollbar":{"show":"system","horizontal_scroll":false},"indent_guides":{"show":"never"},"auto_open":{"on_create":false,"on_drop":true}}'
	panel := project_panel_settings_content_from_json(&source)!
	assert panel.button? && panel.dock? == .right && panel.default_width?.value == 240
	assert panel.title_tooltip_delay?.milliseconds == 300 && panel.folder_indicator? == .both
	assert panel.scrollbar?.show? == .system && !panel.scrollbar?.horizontal_scroll?
	assert panel.indent_guides?.show? == .never && !panel.auto_open?.on_create?
	encoded := panel.to_json()
	assert project_panel_settings_content_from_json(&encoded)! == panel
	literal_16 := '{"show":false,"experimental.show":true,"active_encoding_button":"non_utf8"}'
	status := status_bar_settings_content_from_json(&literal_16)!
	assert status.show? && status.active_encoding_button? == .non_utf8
	assert status.to_json().contains('"experimental.show":true')
	assert !status.to_json().contains('"show":')
}

fn test_strict_duplicates_ignored_fields_and_positional_records() {
	for bad in ['{"confirm_quit":false,"confirm_quit":true}',
		'{"confirm_quit":null,"confirm_quit":null}',
		'{"centered_layout":{"left_padding":0.2,"left_padding":0.3}}',
		'{"command_aliases":{},"command_aliases":{}}'] {
		if _ := workspace_settings_content_from_json(&bad) {
			assert false
		}
	}
	literal_17 := '{"unknown":1,"unknown":2,"command_aliases":{"a":"old","a":"new"}}'
	ignored := workspace_settings_content_from_json(&literal_17)!
	assert ignored.command_aliases['a'].value == 'new'
	literal_18 := '[true,"left",false,"neighbour","errors","always"]'
	positional := item_settings_content_from_json(&literal_18)!
	assert positional.git_status? && positional.close_position? == .left
	assert positional.activate_on_close? == .neighbour && positional.show_diagnostics? == .errors
	literal_19 := '[]'
	assert item_settings_content_from_json(&literal_19)!.show_close_button == none
	literal_20 := '[null,null,null,null,null,null,null]'
	if _ := item_settings_content_from_json(&literal_20) {
		assert false
	}
	literal_21 := '{"command_aliases":null}'
	if _ := workspace_settings_content_from_json(&literal_21) {
		assert false
	}
}

fn test_fallible_options_keep_valid_nested_siblings() {
	source := '{"confirm_quit":"bad","use_display_p3":true,"active_pane_modifiers":{"border_size":"bad","inactive_opacity":0.6},"max_tabs":0,"focus_follows_mouse":{"enabled":true,"debounce_ms":-5}}'
	result := parse_workspace_settings_content(&source)
	assert result.status == .failed && result.issues.len == 4
	value := result.clone_value()?
	assert value.confirm_quit == none && value.use_display_p3?
	assert value.active_pane_modifiers?.border_size == none
	assert value.active_pane_modifiers?.inactive_opacity?.value == f32(0.6)
	assert value.max_tabs == none && value.focus_follows_mouse?.enabled?
	assert value.focus_follows_mouse?.debounce_ms == none
	assert result.issues.join('|').contains('active_pane_modifiers.border_size')
	literal_22 := '{"command_aliases":{"a":42},"confirm_quit":true}'
	fatal := parse_workspace_settings_content(&literal_22)
	assert fatal.status == .failed && !fatal.has_value()
}

fn test_lenient_json_comments_trailing_commas_and_literal_contents() {
	source := '// head\n{"confirm_quit": true, /* interior */ "window_title_format":"/* literal */ // text,}", "resize_all_panels_in_dock":["left",],}'
	result := parse_workspace_settings_content(&source)
	assert result.status == .success && result.issues.len == 0
	recovered := result.clone_value()?
	assert recovered.window_title_format? == '/* literal */ // text,}'
	assert recovered.resize_all_panels_in_dock? == [DockPosition.left]
	if _ := workspace_settings_content_from_json(&source) {
		assert false
	}
	literal_23 := '{/* unterminated'
	broken := parse_workspace_settings_content(&literal_23)
	assert !broken.has_value() && broken.status == .failed
	literal_24 := '{"ignored":1,"ignored":2}'
	unknown_duplicate := parse_workspace_settings_content(&literal_24)
	assert unknown_duplicate.status == .success
}

fn test_recursive_merge_and_owned_alias_independence() {
	literal_25 := '{"active_pane_modifiers":{"border_size":2},"centered_layout":{"left_padding":0.2},"confirm_quit":true,"resize_all_panels_in_dock":["left"],"window_title_format":"base","command_aliases":{"old":"one","keep":"two"}}'
	mut base := workspace_settings_content_from_json(&literal_25)!
	literal_26 := '{"active_pane_modifiers":{"inactive_opacity":0.5},"centered_layout":{"right_padding":0.3},"confirm_quit":null,"resize_all_panels_in_dock":["bottom"],"window_title_format":"incoming","command_aliases":{"old":"changed","new":"three"}}'
	mut incoming := workspace_settings_content_from_json(&literal_26)!
	base.merge_from(&incoming)
	assert base.active_pane_modifiers?.border_size?.value == 2
	assert base.active_pane_modifiers?.inactive_opacity?.value == f32(0.5)
	assert base.centered_layout?.left_padding?.value == f32(0.2)
	assert base.centered_layout?.right_padding?.value == f32(0.3)
	assert base.confirm_quit? && base.resize_all_panels_in_dock? == [DockPosition.bottom]
	assert base.command_aliases.len == 3 && base.command_aliases['old'].value == 'changed'
	incoming.command_aliases['old'] = new_command_alias('later')
	incoming.window_title_format = 'later'
	assert base.command_aliases['old'].value == 'changed' && base.window_title_format? == 'incoming'
	mut copy := base.clone()
	copy.command_aliases['keep'] = new_command_alias('copy')
	assert base.command_aliases['keep'].value == 'two'
	aliases := base.aliases()
	assert *(*aliases)['new'].as_str() == 'three'
}

fn test_float_rounding_nonfinite_and_schema_only_ranges() {
	value := WorkspaceSettingsContent{ drop_target_size: ?f32(0.126) }
	assert value.to_json().contains('"drop_target_size":0.13')
	negative := WorkspaceSettingsContent{ drop_target_size: ?f32(-0.126) }
	assert negative.to_json().contains('"drop_target_size":-0.13')
	nonfinite := WorkspaceSettingsContent{ drop_target_size: ?f32(f32(math.inf(1))) }
	assert nonfinite.to_json().contains('"drop_target_size":null')
	literal_27 := '{"centered_layout":{"left_padding":0.8},"active_pane_modifiers":{"inactive_opacity":1.5}}'
	unclamped := workspace_settings_content_from_json(&literal_27)!
	assert unclamped.centered_layout?.left_padding?.value == f32(0.8)
	assert unclamped.active_pane_modifiers?.inactive_opacity?.value == f32(1.5)
	literal_28 := 'WorkspaceSettingsContent'
	schema := json_schema(&literal_28)!
	parsed := json2.decode[map[string]json2.Any](schema)!
	assert '$defs' in parsed && schema.contains('"maximum":0.4')
	assert schema.contains('"minimum":1') && schema.contains('"experimental.show"')
	literal_29 := 'MissingType'
	if _ := json_schema(&literal_29) {
		assert false
	}
}

fn build_owned_settings() WorkspaceSettingsContent {
	text := '{"command_aliases":{"x":"test::Action"},"window_title_format":"owned"}'
	return workspace_settings_content_from_json(&text) or { panic(err) }
}

fn test_owned_configuration_outlives_input() {
	value := build_owned_settings()
	clone := value.clone()
	assert clone.window_title_format? == 'owned'
	assert clone.command_aliases['x'].value == 'test::Action'
	assert value.aliases().len == 1
}

fn test_derived_enum_merges_and_message_metadata() {
	mut mode := SemanticTokens.off
	replacement := SemanticTokens.full
	mode.merge_from(&replacement)
	assert mode == .full && mode.get_message() == none && mode.get_detailed_message() == none
	assert mode.get_documentation()? == 'Use LSP semantic tokens exclusively, replacing tree-sitter highlighting.'
	assert mode.get_serializations() == ['Full']
	mut autosave := AutosaveSetting{}
	delayed := AutosaveSetting{ kind: .after_delay, milliseconds: 12 }
	autosave.merge_from(&delayed)
	assert autosave.kind == .after_delay && autosave.milliseconds == 12
	mut tooltip := ProjectPanelTitleTooltipDelay{}
	disabled := ProjectPanelTitleTooltipDelay{ kind: .disabled }
	tooltip.merge_from(&disabled)
	assert tooltip.kind == .disabled
	invalid_ignored := '{"after_delay":{"milliseconds":1,"ignored":invalid}}'
	if _ := autosave_setting_from_json(&invalid_ignored) {
		assert false
	}
}

fn consume_parsed_settings_after_input_scope() WorkspaceSettingsContent {
	source := '{"confirm_quit":"invalid","window_title_format":"original","command_aliases":{"action":"workspace::Open"}}'
	result := parse_workspace_settings_content(&source)
	assert result.status == .failed && result.issues.len == 1 && result.has_value()
	return result.into_value() or { panic('missing recoverable settings') }
}

fn test_parse_result_accessors_preserve_diagnostics_and_independent_owners() {
	source := '{"confirm_quit":"invalid","window_title_format":"original","command_aliases":{"action":"workspace::Open"}}'
	result := parse_workspace_settings_content(&source)
	assert result.has_value() && result.issues.len == 1
	mut first := result.clone_value() or { panic('missing first settings clone') }
	second := result.clone_value() or { panic('missing second settings clone') }
	first.command_aliases['action'] = new_command_alias('changed')
	first.window_title_format = 'changed'
	assert second.command_aliases['action'].value == 'workspace::Open'
	assert second.window_title_format? == 'original'
	assert result.status == .failed && result.issues[0].contains('confirm_quit')
	consumed := result.into_value() or { panic('missing consumed settings') }
	assert consumed.command_aliases['action'].value == 'workspace::Open'
	assert consumed.window_title_format? == 'original'
	from_scope := consume_parsed_settings_after_input_scope()
	assert from_scope.command_aliases['action'].value == 'workspace::Open'
	assert from_scope.window_title_format? == 'original'
	invalid := '{"command_aliases":false}'
	failed := parse_workspace_settings_content(&invalid)
	assert !failed.has_value() && failed.issues.len == 1
	assert failed.clone_value() == none
	assert failed.into_value() == none
}
