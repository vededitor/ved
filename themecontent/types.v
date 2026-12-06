// SPDX-License-Identifier: GPL-3.0-or-later
// Generated field/derive expansion from pinned theme.rs; see generate_types.py.
module themecontent

pub struct ThemeSettingsContent implements IClone {
pub mut:
	/// The default font size for text in the UI.
	ui_font_size ?FontSize
	/// The name of a font to use for rendering in the UI.
	ui_font_family ?FontFamilyName
	/// The font fallbacks to use for rendering in the UI.
	ui_font_fallbacks ?[]FontFamilyName
	/// The OpenType features to enable for text in the UI.
	ui_font_features ?FontFeaturesContent
	/// The weight of the UI font in CSS units from 100 to 900.
	ui_font_weight ?FontWeightContent
	/// The name of a font to use for rendering in text buffers.
	buffer_font_family ?FontFamilyName
	/// The font fallbacks to use for rendering in text buffers.
	buffer_font_fallbacks ?[]FontFamilyName
	/// The default font size for rendering in text buffers.
	buffer_font_size ?FontSize
	/// The weight of the editor font in CSS units from 100 to 900.
	buffer_font_weight ?FontWeightContent
	/// The buffer's line height.
	buffer_line_height ?BufferLineHeight
	/// The OpenType features to enable for rendering in text buffers.
	buffer_font_features ?FontFeaturesContent
	/// The name of a font to use for agent responses in the agent panel. Falls back to the UI font if unset.
	agent_ui_font_family ?FontFamilyName
	/// The font size for agent responses in the agent panel. Falls back to the UI font size if unset.
	agent_ui_font_size ?FontSize
	/// The name of a font to use for user messages in the agent panel. Falls back to the buffer font if unset.
	agent_buffer_font_family ?FontFamilyName
	/// The font size for user messages in the agent panel.
	agent_buffer_font_size      ?FontSize
	git_commit_buffer_font_size ?FontSize
	/// The name of a font to use for rendering Mermaid diagrams in the agent
	/// panel and markdown preview. Falls back to the UI font if unset.
	mermaid_font_family ?FontFamilyName
	/// The name of the Zed theme to use.
	theme ?ThemeSelection
	/// The name of the icon theme to use.
	icon_theme ?IconThemeSelection
	/// UNSTABLE: Expect many elements to be broken.
	///
	ui_density ?UiDensity
	/// How much to fade out unused code.
	unnecessary_code_fade ?CodeFade
	/// EXPERIMENTAL: Overrides for the current theme.
	///
	/// These values will override the ones on the current theme specified in `theme`.
	experimental_theme_overrides ?ThemeStyleContent
	/// Overrides per theme
	///
	/// These values will override the ones on the specified theme
	theme_overrides map[string]ThemeStyleContent
}

pub struct ThemeStyleContent implements IClone {
pub mut:
	window_background_appearance ?WindowBackgroundContent
	accents                      []AccentContent
	colors                       ThemeColorsContent
	status                       StatusColorsContent
	players                      []PlayerColorContent
	/// The styles for syntax nodes.
	syntax SyntaxStyles
}

pub struct PlayerColorContent implements IClone {
pub mut:
	cursor     ?ThemeColor
	background ?ThemeColor
	selection  ?ThemeColor
}

pub struct ThemeColorsContent implements IClone {
pub mut:
	/// Border color. Used for most borders, is usually a high contrast color.
	border ?ThemeColor
	/// Border color. Used for deemphasized borders, like a visual divider between two sections
	border_variant ?ThemeColor
	/// Border color. Used for focused elements, like keyboard focused list item.
	border_focused ?ThemeColor
	/// Border color. Used for selected elements, like an active search filter or selected checkbox.
	border_selected ?ThemeColor
	/// Border color. Used for transparent borders. Used for placeholder borders when an element gains a border on state change.
	border_transparent ?ThemeColor
	/// Border color. Used for disabled elements, like a disabled input or button.
	border_disabled ?ThemeColor
	/// Background color. Used for elevated surfaces, like a context menu, popup, or dialog.
	elevated_surface_background ?ThemeColor
	/// Background Color. Used for grounded surfaces like a panel or tab.
	surface_background ?ThemeColor
	/// Background Color. Used for the app background and blank panels or windows.
	background ?ThemeColor
	/// Background Color. Used for the background of an element that should have a different background than the surface it's on.
	///
	/// Elements might include: Buttons, Inputs, Checkboxes, Radio Buttons...
	///
	/// For an element that should have the same background as the surface it's on, use `ghost_element_background`.
	element_background ?ThemeColor
	/// Background Color. Used for the hover state of an element that should have a different background than the surface it's on.
	///
	/// Hover states are triggered by the mouse entering an element, or a finger touching an element on a touch screen.
	element_hover ?ThemeColor
	/// Background Color. Used for the active state of an element that should have a different background than the surface it's on.
	///
	/// Active states are triggered by the mouse button being pressed down on an element, or the Return button or other activator being pressed.
	element_active ?ThemeColor
	/// Background Color. Used for the selected state of an element that should have a different background than the surface it's on.
	///
	/// Selected states are triggered by the element being selected (or "activated") by the user.
	///
	/// This could include a selected checkbox, a toggleable button that is toggled on, etc.
	element_selected ?ThemeColor
	/// Background Color. Used for the disabled state of an element that should have a different background than the surface it's on.
	///
	/// Disabled states are shown when a user cannot interact with an element, like a disabled button or input.
	element_disabled ?ThemeColor
	/// Background Color. Used for the background of selections in a UI element.
	element_selection_background ?ThemeColor
	/// Background Color. Used for the area that shows where a dragged element will be dropped.
	drop_target_background ?ThemeColor
	/// Border Color. Used for the border that shows where a dragged element will be dropped.
	drop_target_border ?ThemeColor
	/// Used for the background of a ghost element that should have the same background as the surface it's on.
	///
	/// Elements might include: Buttons, Inputs, Checkboxes, Radio Buttons...
	///
	/// For an element that should have a different background than the surface it's on, use `element_background`.
	ghost_element_background ?ThemeColor
	/// Background Color. Used for the hover state of a ghost element that should have the same background as the surface it's on.
	///
	/// Hover states are triggered by the mouse entering an element, or a finger touching an element on a touch screen.
	ghost_element_hover ?ThemeColor
	/// Background Color. Used for the active state of a ghost element that should have the same background as the surface it's on.
	///
	/// Active states are triggered by the mouse button being pressed down on an element, or the Return button or other activator being pressed.
	ghost_element_active ?ThemeColor
	/// Background Color. Used for the selected state of a ghost element that should have the same background as the surface it's on.
	///
	/// Selected states are triggered by the element being selected (or "activated") by the user.
	///
	/// This could include a selected checkbox, a toggleable button that is toggled on, etc.
	ghost_element_selected ?ThemeColor
	/// Background Color. Used for the disabled state of a ghost element that should have the same background as the surface it's on.
	///
	/// Disabled states are shown when a user cannot interact with an element, like a disabled button or input.
	ghost_element_disabled ?ThemeColor
	/// Text Color. Default text color used for most text.
	text ?ThemeColor
	/// Text Color. Color of muted or deemphasized text. It is a subdued version of the standard text color.
	text_muted ?ThemeColor
	/// Text Color. Color of the placeholder text typically shown in input fields to guide the user to enter valid data.
	text_placeholder ?ThemeColor
	/// Text Color. Color used for text denoting disabled elements. Typically, the color is faded or grayed out to emphasize the disabled state.
	text_disabled ?ThemeColor
	/// Text Color. Color used for emphasis or highlighting certain text, like an active filter or a matched character in a search.
	text_accent ?ThemeColor
	/// Fill Color. Used for the default fill color of an icon.
	icon ?ThemeColor
	/// Fill Color. Used for the muted or deemphasized fill color of an icon.
	///
	/// This might be used to show an icon in an inactive pane, or to deemphasize a series of icons to give them less visual weight.
	icon_muted ?ThemeColor
	/// Fill Color. Used for the disabled fill color of an icon.
	///
	/// Disabled states are shown when a user cannot interact with an element, like a icon button.
	icon_disabled ?ThemeColor
	/// Fill Color. Used for the placeholder fill color of an icon.
	///
	/// This might be used to show an icon in an input that disappears when the user enters text.
	icon_placeholder ?ThemeColor
	/// Fill Color. Used for the accent fill color of an icon.
	///
	/// This might be used to show when a toggleable icon button is selected.
	icon_accent ?ThemeColor
	/// Color used to accent some of the debuggers elements
	/// Only accent breakpoint & breakpoint related symbols right now
	debugger_accent                ?ThemeColor
	status_bar_background          ?ThemeColor
	title_bar_background           ?ThemeColor
	title_bar_inactive_background  ?ThemeColor
	toolbar_background             ?ThemeColor
	tab_bar_background             ?ThemeColor
	tab_inactive_background        ?ThemeColor
	tab_active_background          ?ThemeColor
	search_match_background        ?ThemeColor
	search_active_match_background ?ThemeColor
	panel_background               ?ThemeColor
	panel_focused_border           ?ThemeColor
	panel_indent_guide             ?ThemeColor
	panel_indent_guide_hover       ?ThemeColor
	panel_indent_guide_active      ?ThemeColor
	panel_overlay_background       ?ThemeColor
	panel_overlay_hover            ?ThemeColor
	pane_focused_border            ?ThemeColor
	pane_group_border              ?ThemeColor
	/// The deprecated version of `scrollbar.thumb.background`.
	///
	/// Don't use this field.
	deprecated_scrollbar_thumb_background ?ThemeColor
	/// The color of the scrollbar thumb.
	scrollbar_thumb_background ?ThemeColor
	/// The color of the scrollbar thumb when hovered over.
	scrollbar_thumb_hover_background ?ThemeColor
	/// The color of the scrollbar thumb whilst being actively dragged.
	scrollbar_thumb_active_background ?ThemeColor
	/// The border color of the scrollbar thumb.
	scrollbar_thumb_border ?ThemeColor
	/// The background color of the scrollbar track.
	scrollbar_track_background ?ThemeColor
	/// The border color of the scrollbar track.
	scrollbar_track_border ?ThemeColor
	/// The color of the minimap thumb.
	minimap_thumb_background ?ThemeColor
	/// The color of the minimap thumb when hovered over.
	minimap_thumb_hover_background ?ThemeColor
	/// The color of the minimap thumb whilst being actively dragged.
	minimap_thumb_active_background ?ThemeColor
	/// The border color of the minimap thumb.
	minimap_thumb_border ?ThemeColor
	editor_foreground    ?ThemeColor
	/// Text color used for CodeLens items in the editor.
	editor_code_lens_foreground        ?ThemeColor
	editor_background                  ?ThemeColor
	editor_gutter_background           ?ThemeColor
	editor_subheader_background        ?ThemeColor
	editor_active_line_background      ?ThemeColor
	editor_highlighted_line_background ?ThemeColor
	/// Background of active line of debugger
	editor_debugger_active_line_background ?ThemeColor
	/// Text Color. Used for the text of the line number in the editor gutter.
	editor_line_number ?ThemeColor
	/// Text Color. Used for the text of the line number in the editor gutter when the line is highlighted.
	editor_active_line_number ?ThemeColor
	/// Text Color. Used for the text of the line number in the editor gutter when the line is hovered over.
	editor_hover_line_number ?ThemeColor
	/// Text Color. Used to mark invisible characters in the editor.
	///
	/// Example: spaces, tabs, carriage returns, etc.
	editor_invisible           ?ThemeColor
	editor_wrap_guide          ?ThemeColor
	editor_active_wrap_guide   ?ThemeColor
	editor_indent_guide        ?ThemeColor
	editor_indent_guide_active ?ThemeColor
	/// Read-access of a symbol, like reading a variable.
	///
	/// A document highlight is a range inside a text document which deserves
	/// special attention. Usually a document highlight is visualized by changing
	/// the background color of its range.
	editor_document_highlight_read_background ?ThemeColor
	/// Read-access of a symbol, like reading a variable.
	///
	/// A document highlight is a range inside a text document which deserves
	/// special attention. Usually a document highlight is visualized by changing
	/// the background color of its range.
	editor_document_highlight_write_background ?ThemeColor
	/// Highlighted brackets background color.
	///
	/// Matching brackets in the cursor scope are highlighted with this background color.
	editor_document_highlight_bracket_background ?ThemeColor
	/// Filled background color for added diff hunk row highlights in the editor.
	editor_diff_hunk_added_background ?ThemeColor
	/// Hollow background color for added diff hunk row highlights in the editor.
	editor_diff_hunk_added_hollow_background ?ThemeColor
	/// Hollow border color for added diff hunk row highlights in the editor.
	editor_diff_hunk_added_hollow_border ?ThemeColor
	/// Filled background color for deleted diff hunk row highlights in the editor.
	editor_diff_hunk_deleted_background ?ThemeColor
	/// Hollow background color for deleted diff hunk row highlights in the editor.
	editor_diff_hunk_deleted_hollow_background ?ThemeColor
	/// Hollow border color for deleted diff hunk row highlights in the editor.
	editor_diff_hunk_deleted_hollow_border ?ThemeColor
	/// Terminal background color.
	terminal_background ?ThemeColor
	/// Terminal foreground color.
	terminal_foreground ?ThemeColor
	/// Terminal ANSI background color.
	terminal_ansi_background ?ThemeColor
	/// Bright terminal foreground color.
	terminal_bright_foreground ?ThemeColor
	/// Dim terminal foreground color.
	terminal_dim_foreground ?ThemeColor
	/// Black ANSI terminal color.
	terminal_ansi_black ?ThemeColor
	/// Bright black ANSI terminal color.
	terminal_ansi_bright_black ?ThemeColor
	/// Dim black ANSI terminal color.
	terminal_ansi_dim_black ?ThemeColor
	/// Red ANSI terminal color.
	terminal_ansi_red ?ThemeColor
	/// Bright red ANSI terminal color.
	terminal_ansi_bright_red ?ThemeColor
	/// Dim red ANSI terminal color.
	terminal_ansi_dim_red ?ThemeColor
	/// Green ANSI terminal color.
	terminal_ansi_green ?ThemeColor
	/// Bright green ANSI terminal color.
	terminal_ansi_bright_green ?ThemeColor
	/// Dim green ANSI terminal color.
	terminal_ansi_dim_green ?ThemeColor
	/// Yellow ANSI terminal color.
	terminal_ansi_yellow ?ThemeColor
	/// Bright yellow ANSI terminal color.
	terminal_ansi_bright_yellow ?ThemeColor
	/// Dim yellow ANSI terminal color.
	terminal_ansi_dim_yellow ?ThemeColor
	/// Blue ANSI terminal color.
	terminal_ansi_blue ?ThemeColor
	/// Bright blue ANSI terminal color.
	terminal_ansi_bright_blue ?ThemeColor
	/// Dim blue ANSI terminal color.
	terminal_ansi_dim_blue ?ThemeColor
	/// Magenta ANSI terminal color.
	terminal_ansi_magenta ?ThemeColor
	/// Bright magenta ANSI terminal color.
	terminal_ansi_bright_magenta ?ThemeColor
	/// Dim magenta ANSI terminal color.
	terminal_ansi_dim_magenta ?ThemeColor
	/// Cyan ANSI terminal color.
	terminal_ansi_cyan ?ThemeColor
	/// Bright cyan ANSI terminal color.
	terminal_ansi_bright_cyan ?ThemeColor
	/// Dim cyan ANSI terminal color.
	terminal_ansi_dim_cyan ?ThemeColor
	/// White ANSI terminal color.
	terminal_ansi_white ?ThemeColor
	/// Bright white ANSI terminal color.
	terminal_ansi_bright_white ?ThemeColor
	/// Dim white ANSI terminal color.
	terminal_ansi_dim_white ?ThemeColor
	link_text_hover         ?ThemeColor
	/// Added version control color.
	version_control_added ?ThemeColor
	/// Deleted version control color.
	version_control_deleted ?ThemeColor
	/// Modified version control color.
	version_control_modified ?ThemeColor
	/// Renamed version control color.
	version_control_renamed ?ThemeColor
	/// Conflict version control color.
	version_control_conflict ?ThemeColor
	/// Ignored version control color.
	version_control_ignored ?ThemeColor
	/// Color for added words in word diffs.
	version_control_word_added ?ThemeColor
	/// Color for deleted words in word diffs.
	version_control_word_deleted ?ThemeColor
	/// Background color for row highlights of "ours" regions in merge conflicts.
	version_control_conflict_marker_ours ?ThemeColor
	/// Background color for row highlights of "theirs" regions in merge conflicts.
	version_control_conflict_marker_theirs ?ThemeColor
	/// Deprecated in favor of `version_control_conflict_marker_ours`.
	version_control_conflict_ours_background ?ThemeColor
	/// Deprecated in favor of `version_control_conflict_marker_theirs`.
	version_control_conflict_theirs_background ?ThemeColor
	/// Background color for Vim Normal mode indicator.
	vim_normal_background ?ThemeColor
	/// Background color for Vim Insert mode indicator.
	vim_insert_background ?ThemeColor
	/// Background color for Vim Replace mode indicator.
	vim_replace_background ?ThemeColor
	/// Background color for Vim Visual mode indicator.
	vim_visual_background ?ThemeColor
	/// Background color for Vim Visual Line mode indicator.
	vim_visual_line_background ?ThemeColor
	/// Background color for Vim Visual Block mode indicator.
	vim_visual_block_background ?ThemeColor
	/// Background color for Vim yank highlight.
	vim_yank_background ?ThemeColor
	/// Foreground color for Helix jump labels.
	vim_helix_jump_label_foreground ?ThemeColor
	/// Background color for Vim Helix Normal mode indicator.
	vim_helix_normal_background ?ThemeColor
	/// Background color for Vim Helix Select mode indicator.
	vim_helix_select_background ?ThemeColor
	/// Background color for Vim Normal mode indicator.
	vim_normal_foreground ?ThemeColor
	/// Foreground color for Vim Insert mode indicator.
	vim_insert_foreground ?ThemeColor
	/// Foreground color for Vim Replace mode indicator.
	vim_replace_foreground ?ThemeColor
	/// Foreground color for Vim Visual mode indicator.
	vim_visual_foreground ?ThemeColor
	/// Foreground color for Vim Visual Line mode indicator.
	vim_visual_line_foreground ?ThemeColor
	/// Foreground color for Vim Visual Block mode indicator.
	vim_visual_block_foreground ?ThemeColor
	/// Foreground color for Vim Helix Normal mode indicator.
	vim_helix_normal_foreground ?ThemeColor
	/// Foreground color for Vim Helix Select mode indicator.
	vim_helix_select_foreground ?ThemeColor
}

pub struct HighlightStyleContent implements IClone {
pub mut:
	color            ?ThemeColor
	background_color ?ThemeColor
	font_style       ?FontStyleContent
	font_weight      ?FontWeightContent
}

pub struct StatusColorsContent implements IClone {
pub mut:
	/// Indicates some kind of conflict, like a file changed on disk while it was open, or
	/// merge conflicts in a Git repository.
	conflict            ?ThemeColor
	conflict_background ?ThemeColor
	conflict_border     ?ThemeColor
	/// Indicates something new, like a new file added to a Git repository.
	created            ?ThemeColor
	created_background ?ThemeColor
	created_border     ?ThemeColor
	/// Indicates that something no longer exists, like a deleted file.
	deleted            ?ThemeColor
	deleted_background ?ThemeColor
	deleted_border     ?ThemeColor
	/// Indicates a system error, a failed operation or a diagnostic error.
	error            ?ThemeColor
	error_background ?ThemeColor
	error_border     ?ThemeColor
	/// Represents a hidden status, such as a file being hidden in a file tree.
	hidden            ?ThemeColor
	hidden_background ?ThemeColor
	hidden_border     ?ThemeColor
	/// Indicates a hint or some kind of additional information.
	hint            ?ThemeColor
	hint_background ?ThemeColor
	hint_border     ?ThemeColor
	/// Indicates that something is deliberately ignored, such as a file or operation ignored by Git.
	ignored            ?ThemeColor
	ignored_background ?ThemeColor
	ignored_border     ?ThemeColor
	/// Represents informational status updates or messages.
	info            ?ThemeColor
	info_background ?ThemeColor
	info_border     ?ThemeColor
	/// Indicates a changed or altered status, like a file that has been edited.
	modified            ?ThemeColor
	modified_background ?ThemeColor
	modified_border     ?ThemeColor
	/// Indicates something that is predicted, like automatic code completion, or generated code.
	predictive            ?ThemeColor
	predictive_background ?ThemeColor
	predictive_border     ?ThemeColor
	/// Represents a renamed status, such as a file that has been renamed.
	renamed            ?ThemeColor
	renamed_background ?ThemeColor
	renamed_border     ?ThemeColor
	/// Indicates a successful operation or task completion.
	success            ?ThemeColor
	success_background ?ThemeColor
	success_border     ?ThemeColor
	/// Indicates some kind of unreachable status, like a block of code that can never be reached.
	unreachable            ?ThemeColor
	unreachable_background ?ThemeColor
	unreachable_border     ?ThemeColor
	/// Represents a warning status, like an operation that is about to fail.
	warning            ?ThemeColor
	warning_background ?ThemeColor
	warning_border     ?ThemeColor
}
