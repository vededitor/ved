// SPDX-License-Identifier: GPL-3.0-or-later
module themecolors

// ThemeColors is Clone, not Copy, in Rust even though its color fields copy.
pub struct ThemeColors implements Owned, IClone {
pub mut:
	/// Border color. Used for most borders, is usually a high contrast color.
	border Hsla
	/// Border color. Used for deemphasized borders, like a visual divider between two sections
	border_variant Hsla
	/// Border color. Used for focused elements, like keyboard focused list item.
	border_focused Hsla
	/// Border color. Used for selected elements, like an active search filter or selected checkbox.
	border_selected Hsla
	/// Border color. Used for transparent borders. Used for placeholder borders when an element gains a border on state change.
	border_transparent Hsla
	/// Border color. Used for disabled elements, like a disabled input or button.
	border_disabled Hsla
	/// Border color. Used for elevated surfaces, like a context menu, popup, or dialog.
	elevated_surface_background Hsla
	/// Background Color. Used for grounded surfaces like a panel or tab.
	surface_background Hsla
	/// Background Color. Used for the app background and blank panels or windows.
	background Hsla
	/// Background Color. Used for the background of an element that should have a different background than the surface it's on.
	///
	/// Elements might include: Buttons, Inputs, Checkboxes, Radio Buttons...
	///
	/// For an element that should have the same background as the surface it's on, use `ghost_element_background`.
	element_background Hsla
	/// Background Color. Used for the hover state of an element that should have a different background than the surface it's on.
	///
	/// Hover states are triggered by the mouse entering an element, or a finger touching an element on a touch screen.
	element_hover Hsla
	/// Background Color. Used for the active state of an element that should have a different background than the surface it's on.
	///
	/// Active states are triggered by the mouse button being pressed down on an element, or the Return button or other activator being pressed.
	element_active Hsla
	/// Background Color. Used for the selected state of an element that should have a different background than the surface it's on.
	///
	/// Selected states are triggered by the element being selected (or "activated") by the user.
	///
	/// This could include a selected checkbox, a toggleable button that is toggled on, etc.
	element_selected Hsla
	/// Background Color. Used for the background of selections in a UI element.
	element_selection_background Hsla
	/// Background Color. Used for the disabled state of an element that should have a different background than the surface it's on.
	///
	/// Disabled states are shown when a user cannot interact with an element, like a disabled button or input.
	element_disabled Hsla
	/// Background Color. Used for the area that shows where a dragged element will be dropped.
	drop_target_background Hsla
	/// Border Color. Used for the border that shows where a dragged element will be dropped.
	drop_target_border Hsla
	/// Used for the background of a ghost element that should have the same background as the surface it's on.
	///
	/// Elements might include: Buttons, Inputs, Checkboxes, Radio Buttons...
	///
	/// For an element that should have a different background than the surface it's on, use `element_background`.
	ghost_element_background Hsla
	/// Background Color. Used for the hover state of a ghost element that should have the same background as the surface it's on.
	///
	/// Hover states are triggered by the mouse entering an element, or a finger touching an element on a touch screen.
	ghost_element_hover Hsla
	/// Background Color. Used for the active state of a ghost element that should have the same background as the surface it's on.
	///
	/// Active states are triggered by the mouse button being pressed down on an element, or the Return button or other activator being pressed.
	ghost_element_active Hsla
	/// Background Color. Used for the selected state of a ghost element that should have the same background as the surface it's on.
	///
	/// Selected states are triggered by the element being selected (or "activated") by the user.
	///
	/// This could include a selected checkbox, a toggleable button that is toggled on, etc.
	ghost_element_selected Hsla
	/// Background Color. Used for the disabled state of a ghost element that should have the same background as the surface it's on.
	///
	/// Disabled states are shown when a user cannot interact with an element, like a disabled button or input.
	ghost_element_disabled Hsla
	/// Text Color. Default text color used for most text.
	text Hsla
	/// Text Color. Color of muted or deemphasized text. It is a subdued version of the standard text color.
	text_muted Hsla
	/// Text Color. Color of the placeholder text typically shown in input fields to guide the user to enter valid data.
	text_placeholder Hsla
	/// Text Color. Color used for text denoting disabled elements. Typically, the color is faded or grayed out to emphasize the disabled state.
	text_disabled Hsla
	/// Text Color. Color used for emphasis or highlighting certain text, like an active filter or a matched character in a search.
	text_accent Hsla
	/// Fill Color. Used for the default fill color of an icon.
	icon Hsla
	/// Fill Color. Used for the muted or deemphasized fill color of an icon.
	///
	/// This might be used to show an icon in an inactive pane, or to deemphasize a series of icons to give them less visual weight.
	icon_muted Hsla
	/// Fill Color. Used for the disabled fill color of an icon.
	///
	/// Disabled states are shown when a user cannot interact with an element, like a icon button.
	icon_disabled Hsla
	/// Fill Color. Used for the placeholder fill color of an icon.
	///
	/// This might be used to show an icon in an input that disappears when the user enters text.
	icon_placeholder Hsla
	/// Fill Color. Used for the accent fill color of an icon.
	///
	/// This might be used to show when a toggleable icon button is selected.
	icon_accent Hsla
	/// Color used to accent some debugger elements
	/// Is used by breakpoints
	debugger_accent Hsla

	// ===
	// UI Elements
	// ===
	status_bar_background          Hsla
	title_bar_background           Hsla
	title_bar_inactive_background  Hsla
	toolbar_background             Hsla
	tab_bar_background             Hsla
	tab_inactive_background        Hsla
	tab_active_background          Hsla
	search_match_background        Hsla
	search_active_match_background Hsla
	panel_background               Hsla
	panel_focused_border           Hsla
	panel_indent_guide             Hsla
	panel_indent_guide_hover       Hsla
	panel_indent_guide_active      Hsla

	/// The color of the overlay surface on top of panel.
	panel_overlay_background Hsla
	/// The color of the overlay surface on top of panel when hovered over.
	panel_overlay_hover Hsla

	pane_focused_border Hsla
	pane_group_border   Hsla
	/// The color of the scrollbar thumb.
	scrollbar_thumb_background Hsla
	/// The color of the scrollbar thumb when hovered over.
	scrollbar_thumb_hover_background Hsla
	/// The color of the scrollbar thumb whilst being actively dragged.
	scrollbar_thumb_active_background Hsla
	/// The border color of the scrollbar thumb.
	scrollbar_thumb_border Hsla
	/// The background color of the scrollbar track.
	scrollbar_track_background Hsla
	/// The border color of the scrollbar track.
	scrollbar_track_border Hsla
	/// The color of the minimap thumb.
	minimap_thumb_background Hsla
	/// The color of the minimap thumb when hovered over.
	minimap_thumb_hover_background Hsla
	/// The color of the minimap thumb whilst being actively dragged.
	minimap_thumb_active_background Hsla
	/// The border color of the minimap thumb.
	minimap_thumb_border Hsla

	/// Background color for Vim Normal mode indicator.
	vim_normal_background Hsla
	/// Background color for Vim Insert mode indicator.
	vim_insert_background Hsla
	/// Background color for Vim Replace mode indicator.
	vim_replace_background Hsla
	/// Background color for Vim Visual mode indicator.
	vim_visual_background Hsla
	/// Background color for Vim Visual Line mode indicator.
	vim_visual_line_background Hsla
	/// Background color for Vim Visual Block mode indicator.
	vim_visual_block_background Hsla
	/// Background color for Vim yank highlight.
	vim_yank_background Hsla
	/// Foreground color for Helix jump labels.
	vim_helix_jump_label_foreground Hsla
	/// Background color for Vim Helix Normal mode indicator.
	vim_helix_normal_background Hsla
	/// Background color for Vim Helix Select mode indicator.
	vim_helix_select_background Hsla
	/// Foreground color for Vim Normal mode indicator.
	vim_normal_foreground Hsla
	/// Foreground color for Vim Insert mode indicator.
	vim_insert_foreground Hsla
	/// Foreground color for Vim Replace mode indicator.
	vim_replace_foreground Hsla
	/// Foreground color for Vim Visual mode indicator.
	vim_visual_foreground Hsla
	/// Foreground color for Vim Visual Line mode indicator.
	vim_visual_line_foreground Hsla
	/// Foreground color for Vim Visual Block mode indicator.
	vim_visual_block_foreground Hsla
	/// Foreground color for Vim Helix Normal mode indicator.
	vim_helix_normal_foreground Hsla
	/// Foreground color for Vim Helix Select mode indicator.
	vim_helix_select_foreground Hsla

	// ===
	// Editor
	// ===
	editor_foreground Hsla
	/// Text color used for CodeLens items in the editor.
	///
	/// Falls back to `text_muted` when not explicitly set.
	editor_code_lens_foreground        ?Hsla
	editor_background                  Hsla
	editor_gutter_background           Hsla
	editor_subheader_background        Hsla
	editor_active_line_background      Hsla
	editor_highlighted_line_background Hsla
	/// Line color of the line a debugger is currently stopped at
	editor_debugger_active_line_background Hsla
	/// Text Color. Used for the text of the line number in the editor gutter.
	editor_line_number Hsla
	/// Text Color. Used for the text of the line number in the editor gutter when the line is highlighted.
	editor_active_line_number Hsla
	/// Text Color. Used for the text of the line number in the editor gutter when the line is hovered over.
	editor_hover_line_number Hsla
	/// Text Color. Used to mark invisible characters in the editor.
	///
	/// Example: spaces, tabs, carriage returns, etc.
	editor_invisible           Hsla
	editor_wrap_guide          Hsla
	editor_active_wrap_guide   Hsla
	editor_indent_guide        Hsla
	editor_indent_guide_active Hsla
	/// Read-access of a symbol, like reading a variable.
	///
	/// A document highlight is a range inside a text document which deserves
	/// special attention. Usually a document highlight is visualized by changing
	/// the background color of its range.
	editor_document_highlight_read_background Hsla
	/// Read-access of a symbol, like reading a variable.
	///
	/// A document highlight is a range inside a text document which deserves
	/// special attention. Usually a document highlight is visualized by changing
	/// the background color of its range.
	editor_document_highlight_write_background Hsla
	/// Highlighted brackets background color.
	///
	/// Matching brackets in the cursor scope are highlighted with this background color.
	editor_document_highlight_bracket_background Hsla
	/// Filled background color for added diff hunk row highlights in the editor.
	editor_diff_hunk_added_background Hsla
	/// Hollow background color for added diff hunk row highlights in the editor.
	editor_diff_hunk_added_hollow_background Hsla
	/// Hollow border color for added diff hunk row highlights in the editor.
	editor_diff_hunk_added_hollow_border Hsla
	/// Filled background color for deleted diff hunk row highlights in the editor.
	editor_diff_hunk_deleted_background Hsla
	/// Hollow background color for deleted diff hunk row highlights in the editor.
	editor_diff_hunk_deleted_hollow_background Hsla
	/// Hollow border color for deleted diff hunk row highlights in the editor.
	editor_diff_hunk_deleted_hollow_border Hsla

	// ===
	// Terminal
	// ===
	/// Terminal layout background color.
	terminal_background Hsla
	/// Terminal foreground color.
	terminal_foreground Hsla
	/// Bright terminal foreground color.
	terminal_bright_foreground Hsla
	/// Dim terminal foreground color.
	terminal_dim_foreground Hsla
	/// Terminal ANSI background color.
	terminal_ansi_background Hsla
	/// Black ANSI terminal color.
	terminal_ansi_black Hsla
	/// Bright black ANSI terminal color.
	terminal_ansi_bright_black Hsla
	/// Dim black ANSI terminal color.
	terminal_ansi_dim_black Hsla
	/// Red ANSI terminal color.
	terminal_ansi_red Hsla
	/// Bright red ANSI terminal color.
	terminal_ansi_bright_red Hsla
	/// Dim red ANSI terminal color.
	terminal_ansi_dim_red Hsla
	/// Green ANSI terminal color.
	terminal_ansi_green Hsla
	/// Bright green ANSI terminal color.
	terminal_ansi_bright_green Hsla
	/// Dim green ANSI terminal color.
	terminal_ansi_dim_green Hsla
	/// Yellow ANSI terminal color.
	terminal_ansi_yellow Hsla
	/// Bright yellow ANSI terminal color.
	terminal_ansi_bright_yellow Hsla
	/// Dim yellow ANSI terminal color.
	terminal_ansi_dim_yellow Hsla
	/// Blue ANSI terminal color.
	terminal_ansi_blue Hsla
	/// Bright blue ANSI terminal color.
	terminal_ansi_bright_blue Hsla
	/// Dim blue ANSI terminal color.
	terminal_ansi_dim_blue Hsla
	/// Magenta ANSI terminal color.
	terminal_ansi_magenta Hsla
	/// Bright magenta ANSI terminal color.
	terminal_ansi_bright_magenta Hsla
	/// Dim magenta ANSI terminal color.
	terminal_ansi_dim_magenta Hsla
	/// Cyan ANSI terminal color.
	terminal_ansi_cyan Hsla
	/// Bright cyan ANSI terminal color.
	terminal_ansi_bright_cyan Hsla
	/// Dim cyan ANSI terminal color.
	terminal_ansi_dim_cyan Hsla
	/// White ANSI terminal color.
	terminal_ansi_white Hsla
	/// Bright white ANSI terminal color.
	terminal_ansi_bright_white Hsla
	/// Dim white ANSI terminal color.
	terminal_ansi_dim_white Hsla

	/// Represents a link text hover color.
	link_text_hover Hsla

	/// Represents an added entry or hunk in vcs, like git.
	version_control_added Hsla
	/// Represents a deleted entry in version control systems.
	version_control_deleted Hsla
	/// Represents a modified entry in version control systems.
	version_control_modified Hsla
	/// Represents a renamed entry in version control systems.
	version_control_renamed Hsla
	/// Represents a conflicting entry in version control systems.
	version_control_conflict Hsla
	/// Represents an ignored entry in version control systems.
	version_control_ignored Hsla
	/// Represents an added word in a word diff.
	version_control_word_added Hsla
	/// Represents a deleted word in a word diff.
	version_control_word_deleted Hsla
	/// Represents the "ours" region of a merge conflict.
	version_control_conflict_marker_ours Hsla
	/// Represents the "theirs" region of a merge conflict.
	version_control_conflict_marker_theirs Hsla
}

pub enum ThemeColorField {
	border
	border_variant
	border_focused
	border_selected
	border_transparent
	border_disabled
	elevated_surface_background
	surface_background
	background
	element_background
	element_hover
	element_active
	element_selected
	element_disabled
	drop_target_background
	drop_target_border
	ghost_element_background
	ghost_element_hover
	ghost_element_active
	ghost_element_selected
	ghost_element_disabled
	text
	text_muted
	text_placeholder
	text_disabled
	text_accent
	icon
	icon_muted
	icon_disabled
	icon_placeholder
	icon_accent
	status_bar_background
	title_bar_background
	title_bar_inactive_background
	toolbar_background
	tab_bar_background
	tab_inactive_background
	tab_active_background
	search_match_background
	search_active_match_background
	panel_background
	panel_focused_border
	panel_indent_guide
	panel_indent_guide_hover
	panel_indent_guide_active
	panel_overlay_background
	panel_overlay_hover
	pane_focused_border
	pane_group_border
	scrollbar_thumb_background
	scrollbar_thumb_hover_background
	scrollbar_thumb_active_background
	scrollbar_thumb_border
	scrollbar_track_background
	scrollbar_track_border
	minimap_thumb_background
	minimap_thumb_hover_background
	minimap_thumb_active_background
	minimap_thumb_border
	editor_foreground
	editor_code_lens_foreground
	editor_background
	editor_gutter_background
	editor_subheader_background
	editor_active_line_background
	editor_highlighted_line_background
	editor_line_number
	editor_active_line_number
	editor_invisible
	editor_wrap_guide
	editor_active_wrap_guide
	editor_indent_guide
	editor_indent_guide_active
	editor_document_highlight_read_background
	editor_document_highlight_write_background
	editor_document_highlight_bracket_background
	terminal_background
	terminal_foreground
	terminal_bright_foreground
	terminal_dim_foreground
	terminal_ansi_background
	terminal_ansi_black
	terminal_ansi_bright_black
	terminal_ansi_dim_black
	terminal_ansi_red
	terminal_ansi_bright_red
	terminal_ansi_dim_red
	terminal_ansi_green
	terminal_ansi_bright_green
	terminal_ansi_dim_green
	terminal_ansi_yellow
	terminal_ansi_bright_yellow
	terminal_ansi_dim_yellow
	terminal_ansi_blue
	terminal_ansi_bright_blue
	terminal_ansi_dim_blue
	terminal_ansi_magenta
	terminal_ansi_bright_magenta
	terminal_ansi_dim_magenta
	terminal_ansi_cyan
	terminal_ansi_bright_cyan
	terminal_ansi_dim_cyan
	terminal_ansi_white
	terminal_ansi_bright_white
	terminal_ansi_dim_white
	link_text_hover
	version_control_added
	version_control_deleted
	version_control_modified
	version_control_renamed
	version_control_conflict
	version_control_ignored
}

pub const color_fields = [
	ThemeColorField.border,
	ThemeColorField.border_variant,
	ThemeColorField.border_focused,
	ThemeColorField.border_selected,
	ThemeColorField.border_transparent,
	ThemeColorField.border_disabled,
	ThemeColorField.elevated_surface_background,
	ThemeColorField.surface_background,
	ThemeColorField.background,
	ThemeColorField.element_background,
	ThemeColorField.element_hover,
	ThemeColorField.element_active,
	ThemeColorField.element_selected,
	ThemeColorField.element_disabled,
	ThemeColorField.drop_target_background,
	ThemeColorField.drop_target_border,
	ThemeColorField.ghost_element_background,
	ThemeColorField.ghost_element_hover,
	ThemeColorField.ghost_element_active,
	ThemeColorField.ghost_element_selected,
	ThemeColorField.ghost_element_disabled,
	ThemeColorField.text,
	ThemeColorField.text_muted,
	ThemeColorField.text_placeholder,
	ThemeColorField.text_disabled,
	ThemeColorField.text_accent,
	ThemeColorField.icon,
	ThemeColorField.icon_muted,
	ThemeColorField.icon_disabled,
	ThemeColorField.icon_placeholder,
	ThemeColorField.icon_accent,
	ThemeColorField.status_bar_background,
	ThemeColorField.title_bar_background,
	ThemeColorField.title_bar_inactive_background,
	ThemeColorField.toolbar_background,
	ThemeColorField.tab_bar_background,
	ThemeColorField.tab_inactive_background,
	ThemeColorField.tab_active_background,
	ThemeColorField.search_match_background,
	ThemeColorField.search_active_match_background,
	ThemeColorField.panel_background,
	ThemeColorField.panel_focused_border,
	ThemeColorField.panel_indent_guide,
	ThemeColorField.panel_indent_guide_hover,
	ThemeColorField.panel_indent_guide_active,
	ThemeColorField.panel_overlay_background,
	ThemeColorField.panel_overlay_hover,
	ThemeColorField.pane_focused_border,
	ThemeColorField.pane_group_border,
	ThemeColorField.scrollbar_thumb_background,
	ThemeColorField.scrollbar_thumb_hover_background,
	ThemeColorField.scrollbar_thumb_active_background,
	ThemeColorField.scrollbar_thumb_border,
	ThemeColorField.scrollbar_track_background,
	ThemeColorField.scrollbar_track_border,
	ThemeColorField.minimap_thumb_background,
	ThemeColorField.minimap_thumb_hover_background,
	ThemeColorField.minimap_thumb_active_background,
	ThemeColorField.minimap_thumb_border,
	ThemeColorField.editor_foreground,
	ThemeColorField.editor_code_lens_foreground,
	ThemeColorField.editor_background,
	ThemeColorField.editor_gutter_background,
	ThemeColorField.editor_subheader_background,
	ThemeColorField.editor_active_line_background,
	ThemeColorField.editor_highlighted_line_background,
	ThemeColorField.editor_line_number,
	ThemeColorField.editor_active_line_number,
	ThemeColorField.editor_invisible,
	ThemeColorField.editor_wrap_guide,
	ThemeColorField.editor_active_wrap_guide,
	ThemeColorField.editor_indent_guide,
	ThemeColorField.editor_indent_guide_active,
	ThemeColorField.editor_document_highlight_read_background,
	ThemeColorField.editor_document_highlight_write_background,
	ThemeColorField.editor_document_highlight_bracket_background,
	ThemeColorField.terminal_background,
	ThemeColorField.terminal_foreground,
	ThemeColorField.terminal_bright_foreground,
	ThemeColorField.terminal_dim_foreground,
	ThemeColorField.terminal_ansi_background,
	ThemeColorField.terminal_ansi_black,
	ThemeColorField.terminal_ansi_bright_black,
	ThemeColorField.terminal_ansi_dim_black,
	ThemeColorField.terminal_ansi_red,
	ThemeColorField.terminal_ansi_bright_red,
	ThemeColorField.terminal_ansi_dim_red,
	ThemeColorField.terminal_ansi_green,
	ThemeColorField.terminal_ansi_bright_green,
	ThemeColorField.terminal_ansi_dim_green,
	ThemeColorField.terminal_ansi_yellow,
	ThemeColorField.terminal_ansi_bright_yellow,
	ThemeColorField.terminal_ansi_dim_yellow,
	ThemeColorField.terminal_ansi_blue,
	ThemeColorField.terminal_ansi_bright_blue,
	ThemeColorField.terminal_ansi_dim_blue,
	ThemeColorField.terminal_ansi_magenta,
	ThemeColorField.terminal_ansi_bright_magenta,
	ThemeColorField.terminal_ansi_dim_magenta,
	ThemeColorField.terminal_ansi_cyan,
	ThemeColorField.terminal_ansi_bright_cyan,
	ThemeColorField.terminal_ansi_dim_cyan,
	ThemeColorField.terminal_ansi_white,
	ThemeColorField.terminal_ansi_bright_white,
	ThemeColorField.terminal_ansi_dim_white,
	ThemeColorField.link_text_hover,
	ThemeColorField.version_control_added,
	ThemeColorField.version_control_deleted,
	ThemeColorField.version_control_modified,
	ThemeColorField.version_control_renamed,
	ThemeColorField.version_control_conflict,
	ThemeColorField.version_control_ignored,
]!

// ThemeColorsRefinement is the field-wise optional value generated by Refineable.
pub struct ThemeColorsRefinement implements Owned, IClone {
pub mut:
	border                                       ?Hsla
	border_variant                               ?Hsla
	border_focused                               ?Hsla
	border_selected                              ?Hsla
	border_transparent                           ?Hsla
	border_disabled                              ?Hsla
	elevated_surface_background                  ?Hsla
	surface_background                           ?Hsla
	background                                   ?Hsla
	element_background                           ?Hsla
	element_hover                                ?Hsla
	element_active                               ?Hsla
	element_selected                             ?Hsla
	element_selection_background                 ?Hsla
	element_disabled                             ?Hsla
	drop_target_background                       ?Hsla
	drop_target_border                           ?Hsla
	ghost_element_background                     ?Hsla
	ghost_element_hover                          ?Hsla
	ghost_element_active                         ?Hsla
	ghost_element_selected                       ?Hsla
	ghost_element_disabled                       ?Hsla
	text                                         ?Hsla
	text_muted                                   ?Hsla
	text_placeholder                             ?Hsla
	text_disabled                                ?Hsla
	text_accent                                  ?Hsla
	icon                                         ?Hsla
	icon_muted                                   ?Hsla
	icon_disabled                                ?Hsla
	icon_placeholder                             ?Hsla
	icon_accent                                  ?Hsla
	debugger_accent                              ?Hsla
	status_bar_background                        ?Hsla
	title_bar_background                         ?Hsla
	title_bar_inactive_background                ?Hsla
	toolbar_background                           ?Hsla
	tab_bar_background                           ?Hsla
	tab_inactive_background                      ?Hsla
	tab_active_background                        ?Hsla
	search_match_background                      ?Hsla
	search_active_match_background               ?Hsla
	panel_background                             ?Hsla
	panel_focused_border                         ?Hsla
	panel_indent_guide                           ?Hsla
	panel_indent_guide_hover                     ?Hsla
	panel_indent_guide_active                    ?Hsla
	panel_overlay_background                     ?Hsla
	panel_overlay_hover                          ?Hsla
	pane_focused_border                          ?Hsla
	pane_group_border                            ?Hsla
	scrollbar_thumb_background                   ?Hsla
	scrollbar_thumb_hover_background             ?Hsla
	scrollbar_thumb_active_background            ?Hsla
	scrollbar_thumb_border                       ?Hsla
	scrollbar_track_background                   ?Hsla
	scrollbar_track_border                       ?Hsla
	minimap_thumb_background                     ?Hsla
	minimap_thumb_hover_background               ?Hsla
	minimap_thumb_active_background              ?Hsla
	minimap_thumb_border                         ?Hsla
	vim_normal_background                        ?Hsla
	vim_insert_background                        ?Hsla
	vim_replace_background                       ?Hsla
	vim_visual_background                        ?Hsla
	vim_visual_line_background                   ?Hsla
	vim_visual_block_background                  ?Hsla
	vim_yank_background                          ?Hsla
	vim_helix_jump_label_foreground              ?Hsla
	vim_helix_normal_background                  ?Hsla
	vim_helix_select_background                  ?Hsla
	vim_normal_foreground                        ?Hsla
	vim_insert_foreground                        ?Hsla
	vim_replace_foreground                       ?Hsla
	vim_visual_foreground                        ?Hsla
	vim_visual_line_foreground                   ?Hsla
	vim_visual_block_foreground                  ?Hsla
	vim_helix_normal_foreground                  ?Hsla
	vim_helix_select_foreground                  ?Hsla
	editor_foreground                            ?Hsla
	editor_code_lens_foreground                  ?Hsla
	editor_background                            ?Hsla
	editor_gutter_background                     ?Hsla
	editor_subheader_background                  ?Hsla
	editor_active_line_background                ?Hsla
	editor_highlighted_line_background           ?Hsla
	editor_debugger_active_line_background       ?Hsla
	editor_line_number                           ?Hsla
	editor_active_line_number                    ?Hsla
	editor_hover_line_number                     ?Hsla
	editor_invisible                             ?Hsla
	editor_wrap_guide                            ?Hsla
	editor_active_wrap_guide                     ?Hsla
	editor_indent_guide                          ?Hsla
	editor_indent_guide_active                   ?Hsla
	editor_document_highlight_read_background    ?Hsla
	editor_document_highlight_write_background   ?Hsla
	editor_document_highlight_bracket_background ?Hsla
	editor_diff_hunk_added_background            ?Hsla
	editor_diff_hunk_added_hollow_background     ?Hsla
	editor_diff_hunk_added_hollow_border         ?Hsla
	editor_diff_hunk_deleted_background          ?Hsla
	editor_diff_hunk_deleted_hollow_background   ?Hsla
	editor_diff_hunk_deleted_hollow_border       ?Hsla
	terminal_background                          ?Hsla
	terminal_foreground                          ?Hsla
	terminal_bright_foreground                   ?Hsla
	terminal_dim_foreground                      ?Hsla
	terminal_ansi_background                     ?Hsla
	terminal_ansi_black                          ?Hsla
	terminal_ansi_bright_black                   ?Hsla
	terminal_ansi_dim_black                      ?Hsla
	terminal_ansi_red                            ?Hsla
	terminal_ansi_bright_red                     ?Hsla
	terminal_ansi_dim_red                        ?Hsla
	terminal_ansi_green                          ?Hsla
	terminal_ansi_bright_green                   ?Hsla
	terminal_ansi_dim_green                      ?Hsla
	terminal_ansi_yellow                         ?Hsla
	terminal_ansi_bright_yellow                  ?Hsla
	terminal_ansi_dim_yellow                     ?Hsla
	terminal_ansi_blue                           ?Hsla
	terminal_ansi_bright_blue                    ?Hsla
	terminal_ansi_dim_blue                       ?Hsla
	terminal_ansi_magenta                        ?Hsla
	terminal_ansi_bright_magenta                 ?Hsla
	terminal_ansi_dim_magenta                    ?Hsla
	terminal_ansi_cyan                           ?Hsla
	terminal_ansi_bright_cyan                    ?Hsla
	terminal_ansi_dim_cyan                       ?Hsla
	terminal_ansi_white                          ?Hsla
	terminal_ansi_bright_white                   ?Hsla
	terminal_ansi_dim_white                      ?Hsla
	link_text_hover                              ?Hsla
	version_control_added                        ?Hsla
	version_control_deleted                      ?Hsla
	version_control_modified                     ?Hsla
	version_control_renamed                      ?Hsla
	version_control_conflict                     ?Hsla
	version_control_ignored                      ?Hsla
	version_control_word_added                   ?Hsla
	version_control_word_deleted                 ?Hsla
	version_control_conflict_marker_ours         ?Hsla
	version_control_conflict_marker_theirs       ?Hsla
}

pub fn (mut colors ThemeColors) refine(refinement &ThemeColorsRefinement) {
	if value := refinement.border { colors.border = value }
	if value := refinement.border_variant { colors.border_variant = value }
	if value := refinement.border_focused { colors.border_focused = value }
	if value := refinement.border_selected { colors.border_selected = value }
	if value := refinement.border_transparent { colors.border_transparent = value }
	if value := refinement.border_disabled { colors.border_disabled = value }
	if value := refinement.elevated_surface_background {
		colors.elevated_surface_background = value
	}
	if value := refinement.surface_background { colors.surface_background = value }
	if value := refinement.background { colors.background = value }
	if value := refinement.element_background { colors.element_background = value }
	if value := refinement.element_hover { colors.element_hover = value }
	if value := refinement.element_active { colors.element_active = value }
	if value := refinement.element_selected { colors.element_selected = value }
	if value := refinement.element_selection_background {
		colors.element_selection_background = value
	}
	if value := refinement.element_disabled { colors.element_disabled = value }
	if value := refinement.drop_target_background { colors.drop_target_background = value }
	if value := refinement.drop_target_border { colors.drop_target_border = value }
	if value := refinement.ghost_element_background { colors.ghost_element_background = value }
	if value := refinement.ghost_element_hover { colors.ghost_element_hover = value }
	if value := refinement.ghost_element_active { colors.ghost_element_active = value }
	if value := refinement.ghost_element_selected { colors.ghost_element_selected = value }
	if value := refinement.ghost_element_disabled { colors.ghost_element_disabled = value }
	if value := refinement.text { colors.text = value }
	if value := refinement.text_muted { colors.text_muted = value }
	if value := refinement.text_placeholder { colors.text_placeholder = value }
	if value := refinement.text_disabled { colors.text_disabled = value }
	if value := refinement.text_accent { colors.text_accent = value }
	if value := refinement.icon { colors.icon = value }
	if value := refinement.icon_muted { colors.icon_muted = value }
	if value := refinement.icon_disabled { colors.icon_disabled = value }
	if value := refinement.icon_placeholder { colors.icon_placeholder = value }
	if value := refinement.icon_accent { colors.icon_accent = value }
	if value := refinement.debugger_accent { colors.debugger_accent = value }
	if value := refinement.status_bar_background { colors.status_bar_background = value }
	if value := refinement.title_bar_background { colors.title_bar_background = value }
	if value := refinement.title_bar_inactive_background {
		colors.title_bar_inactive_background = value
	}
	if value := refinement.toolbar_background { colors.toolbar_background = value }
	if value := refinement.tab_bar_background { colors.tab_bar_background = value }
	if value := refinement.tab_inactive_background { colors.tab_inactive_background = value }
	if value := refinement.tab_active_background { colors.tab_active_background = value }
	if value := refinement.search_match_background { colors.search_match_background = value }
	if value := refinement.search_active_match_background {
		colors.search_active_match_background = value
	}
	if value := refinement.panel_background { colors.panel_background = value }
	if value := refinement.panel_focused_border { colors.panel_focused_border = value }
	if value := refinement.panel_indent_guide { colors.panel_indent_guide = value }
	if value := refinement.panel_indent_guide_hover { colors.panel_indent_guide_hover = value }
	if value := refinement.panel_indent_guide_active { colors.panel_indent_guide_active = value }
	if value := refinement.panel_overlay_background { colors.panel_overlay_background = value }
	if value := refinement.panel_overlay_hover { colors.panel_overlay_hover = value }
	if value := refinement.pane_focused_border { colors.pane_focused_border = value }
	if value := refinement.pane_group_border { colors.pane_group_border = value }
	if value := refinement.scrollbar_thumb_background { colors.scrollbar_thumb_background = value }
	if value := refinement.scrollbar_thumb_hover_background {
		colors.scrollbar_thumb_hover_background = value
	}
	if value := refinement.scrollbar_thumb_active_background {
		colors.scrollbar_thumb_active_background = value
	}
	if value := refinement.scrollbar_thumb_border { colors.scrollbar_thumb_border = value }
	if value := refinement.scrollbar_track_background { colors.scrollbar_track_background = value }
	if value := refinement.scrollbar_track_border { colors.scrollbar_track_border = value }
	if value := refinement.minimap_thumb_background { colors.minimap_thumb_background = value }
	if value := refinement.minimap_thumb_hover_background {
		colors.minimap_thumb_hover_background = value
	}
	if value := refinement.minimap_thumb_active_background {
		colors.minimap_thumb_active_background = value
	}
	if value := refinement.minimap_thumb_border { colors.minimap_thumb_border = value }
	if value := refinement.vim_normal_background { colors.vim_normal_background = value }
	if value := refinement.vim_insert_background { colors.vim_insert_background = value }
	if value := refinement.vim_replace_background { colors.vim_replace_background = value }
	if value := refinement.vim_visual_background { colors.vim_visual_background = value }
	if value := refinement.vim_visual_line_background { colors.vim_visual_line_background = value }
	if value := refinement.vim_visual_block_background {
		colors.vim_visual_block_background = value
	}
	if value := refinement.vim_yank_background { colors.vim_yank_background = value }
	if value := refinement.vim_helix_jump_label_foreground {
		colors.vim_helix_jump_label_foreground = value
	}
	if value := refinement.vim_helix_normal_background {
		colors.vim_helix_normal_background = value
	}
	if value := refinement.vim_helix_select_background {
		colors.vim_helix_select_background = value
	}
	if value := refinement.vim_normal_foreground { colors.vim_normal_foreground = value }
	if value := refinement.vim_insert_foreground { colors.vim_insert_foreground = value }
	if value := refinement.vim_replace_foreground { colors.vim_replace_foreground = value }
	if value := refinement.vim_visual_foreground { colors.vim_visual_foreground = value }
	if value := refinement.vim_visual_line_foreground { colors.vim_visual_line_foreground = value }
	if value := refinement.vim_visual_block_foreground {
		colors.vim_visual_block_foreground = value
	}
	if value := refinement.vim_helix_normal_foreground {
		colors.vim_helix_normal_foreground = value
	}
	if value := refinement.vim_helix_select_foreground {
		colors.vim_helix_select_foreground = value
	}
	if value := refinement.editor_foreground { colors.editor_foreground = value }
	if value := refinement.editor_code_lens_foreground {
		colors.editor_code_lens_foreground = value
	}
	if value := refinement.editor_background { colors.editor_background = value }
	if value := refinement.editor_gutter_background { colors.editor_gutter_background = value }
	if value := refinement.editor_subheader_background {
		colors.editor_subheader_background = value
	}
	if value := refinement.editor_active_line_background {
		colors.editor_active_line_background = value
	}
	if value := refinement.editor_highlighted_line_background {
		colors.editor_highlighted_line_background = value
	}
	if value := refinement.editor_debugger_active_line_background {
		colors.editor_debugger_active_line_background = value
	}
	if value := refinement.editor_line_number { colors.editor_line_number = value }
	if value := refinement.editor_active_line_number { colors.editor_active_line_number = value }
	if value := refinement.editor_hover_line_number { colors.editor_hover_line_number = value }
	if value := refinement.editor_invisible { colors.editor_invisible = value }
	if value := refinement.editor_wrap_guide { colors.editor_wrap_guide = value }
	if value := refinement.editor_active_wrap_guide { colors.editor_active_wrap_guide = value }
	if value := refinement.editor_indent_guide { colors.editor_indent_guide = value }
	if value := refinement.editor_indent_guide_active { colors.editor_indent_guide_active = value }
	if value := refinement.editor_document_highlight_read_background {
		colors.editor_document_highlight_read_background = value
	}
	if value := refinement.editor_document_highlight_write_background {
		colors.editor_document_highlight_write_background = value
	}
	if value := refinement.editor_document_highlight_bracket_background {
		colors.editor_document_highlight_bracket_background = value
	}
	if value := refinement.editor_diff_hunk_added_background {
		colors.editor_diff_hunk_added_background = value
	}
	if value := refinement.editor_diff_hunk_added_hollow_background {
		colors.editor_diff_hunk_added_hollow_background = value
	}
	if value := refinement.editor_diff_hunk_added_hollow_border {
		colors.editor_diff_hunk_added_hollow_border = value
	}
	if value := refinement.editor_diff_hunk_deleted_background {
		colors.editor_diff_hunk_deleted_background = value
	}
	if value := refinement.editor_diff_hunk_deleted_hollow_background {
		colors.editor_diff_hunk_deleted_hollow_background = value
	}
	if value := refinement.editor_diff_hunk_deleted_hollow_border {
		colors.editor_diff_hunk_deleted_hollow_border = value
	}
	if value := refinement.terminal_background { colors.terminal_background = value }
	if value := refinement.terminal_foreground { colors.terminal_foreground = value }
	if value := refinement.terminal_bright_foreground { colors.terminal_bright_foreground = value }
	if value := refinement.terminal_dim_foreground { colors.terminal_dim_foreground = value }
	if value := refinement.terminal_ansi_background { colors.terminal_ansi_background = value }
	if value := refinement.terminal_ansi_black { colors.terminal_ansi_black = value }
	if value := refinement.terminal_ansi_bright_black { colors.terminal_ansi_bright_black = value }
	if value := refinement.terminal_ansi_dim_black { colors.terminal_ansi_dim_black = value }
	if value := refinement.terminal_ansi_red { colors.terminal_ansi_red = value }
	if value := refinement.terminal_ansi_bright_red { colors.terminal_ansi_bright_red = value }
	if value := refinement.terminal_ansi_dim_red { colors.terminal_ansi_dim_red = value }
	if value := refinement.terminal_ansi_green { colors.terminal_ansi_green = value }
	if value := refinement.terminal_ansi_bright_green { colors.terminal_ansi_bright_green = value }
	if value := refinement.terminal_ansi_dim_green { colors.terminal_ansi_dim_green = value }
	if value := refinement.terminal_ansi_yellow { colors.terminal_ansi_yellow = value }
	if value := refinement.terminal_ansi_bright_yellow {
		colors.terminal_ansi_bright_yellow = value
	}
	if value := refinement.terminal_ansi_dim_yellow { colors.terminal_ansi_dim_yellow = value }
	if value := refinement.terminal_ansi_blue { colors.terminal_ansi_blue = value }
	if value := refinement.terminal_ansi_bright_blue { colors.terminal_ansi_bright_blue = value }
	if value := refinement.terminal_ansi_dim_blue { colors.terminal_ansi_dim_blue = value }
	if value := refinement.terminal_ansi_magenta { colors.terminal_ansi_magenta = value }
	if value := refinement.terminal_ansi_bright_magenta {
		colors.terminal_ansi_bright_magenta = value
	}
	if value := refinement.terminal_ansi_dim_magenta { colors.terminal_ansi_dim_magenta = value }
	if value := refinement.terminal_ansi_cyan { colors.terminal_ansi_cyan = value }
	if value := refinement.terminal_ansi_bright_cyan { colors.terminal_ansi_bright_cyan = value }
	if value := refinement.terminal_ansi_dim_cyan { colors.terminal_ansi_dim_cyan = value }
	if value := refinement.terminal_ansi_white { colors.terminal_ansi_white = value }
	if value := refinement.terminal_ansi_bright_white { colors.terminal_ansi_bright_white = value }
	if value := refinement.terminal_ansi_dim_white { colors.terminal_ansi_dim_white = value }
	if value := refinement.link_text_hover { colors.link_text_hover = value }
	if value := refinement.version_control_added { colors.version_control_added = value }
	if value := refinement.version_control_deleted { colors.version_control_deleted = value }
	if value := refinement.version_control_modified { colors.version_control_modified = value }
	if value := refinement.version_control_renamed { colors.version_control_renamed = value }
	if value := refinement.version_control_conflict { colors.version_control_conflict = value }
	if value := refinement.version_control_ignored { colors.version_control_ignored = value }
	if value := refinement.version_control_word_added { colors.version_control_word_added = value }
	if value := refinement.version_control_word_deleted {
		colors.version_control_word_deleted = value
	}
	if value := refinement.version_control_conflict_marker_ours {
		colors.version_control_conflict_marker_ours = value
	}
	if value := refinement.version_control_conflict_marker_theirs {
		colors.version_control_conflict_marker_theirs = value
	}
}

pub fn (colors &ThemeColors) panel_background_for_overlay() Hsla {
	if colors.background.a >= 1.0 || colors.panel_background.a >= 1.0 {
		return colors.background.blend(colors.panel_background)
	}
	return colors.panel_overlay_background
}

pub fn (colors &ThemeColors) color(field ThemeColorField) Hsla {
	return match field {
		.border { colors.border }
		.border_variant { colors.border_variant }
		.border_focused { colors.border_focused }
		.border_selected { colors.border_selected }
		.border_transparent { colors.border_transparent }
		.border_disabled { colors.border_disabled }
		.elevated_surface_background { colors.elevated_surface_background }
		.surface_background { colors.surface_background }
		.background { colors.background }
		.element_background { colors.element_background }
		.element_hover { colors.element_hover }
		.element_active { colors.element_active }
		.element_selected { colors.element_selected }
		.element_disabled { colors.element_disabled }
		.drop_target_background { colors.drop_target_background }
		.drop_target_border { colors.drop_target_border }
		.ghost_element_background { colors.ghost_element_background }
		.ghost_element_hover { colors.ghost_element_hover }
		.ghost_element_active { colors.ghost_element_active }
		.ghost_element_selected { colors.ghost_element_selected }
		.ghost_element_disabled { colors.ghost_element_disabled }
		.text { colors.text }
		.text_muted { colors.text_muted }
		.text_placeholder { colors.text_placeholder }
		.text_disabled { colors.text_disabled }
		.text_accent { colors.text_accent }
		.icon { colors.icon }
		.icon_muted { colors.icon_muted }
		.icon_disabled { colors.icon_disabled }
		.icon_placeholder { colors.icon_placeholder }
		.icon_accent { colors.icon_accent }
		.status_bar_background { colors.status_bar_background }
		.title_bar_background { colors.title_bar_background }
		.title_bar_inactive_background { colors.title_bar_inactive_background }
		.toolbar_background { colors.toolbar_background }
		.tab_bar_background { colors.tab_bar_background }
		.tab_inactive_background { colors.tab_inactive_background }
		.tab_active_background { colors.tab_active_background }
		.search_match_background { colors.search_match_background }
		.search_active_match_background { colors.search_active_match_background }
		.panel_background { colors.panel_background }
		.panel_focused_border { colors.panel_focused_border }
		.panel_indent_guide { colors.panel_indent_guide }
		.panel_indent_guide_hover { colors.panel_indent_guide_hover }
		.panel_indent_guide_active { colors.panel_indent_guide_active }
		.panel_overlay_background { colors.panel_overlay_background }
		.panel_overlay_hover { colors.panel_overlay_hover }
		.pane_focused_border { colors.pane_focused_border }
		.pane_group_border { colors.pane_group_border }
		.scrollbar_thumb_background { colors.scrollbar_thumb_background }
		.scrollbar_thumb_hover_background { colors.scrollbar_thumb_hover_background }
		.scrollbar_thumb_active_background { colors.scrollbar_thumb_active_background }
		.scrollbar_thumb_border { colors.scrollbar_thumb_border }
		.scrollbar_track_background { colors.scrollbar_track_background }
		.scrollbar_track_border { colors.scrollbar_track_border }
		.minimap_thumb_background { colors.minimap_thumb_background }
		.minimap_thumb_hover_background { colors.minimap_thumb_hover_background }
		.minimap_thumb_active_background { colors.minimap_thumb_active_background }
		.minimap_thumb_border { colors.minimap_thumb_border }
		.editor_foreground { colors.editor_foreground }
		.editor_code_lens_foreground { colors.editor_code_lens_foreground or { colors.text_muted } }
		.editor_background { colors.editor_background }
		.editor_gutter_background { colors.editor_gutter_background }
		.editor_subheader_background { colors.editor_subheader_background }
		.editor_active_line_background { colors.editor_active_line_background }
		.editor_highlighted_line_background { colors.editor_highlighted_line_background }
		.editor_line_number { colors.editor_line_number }
		.editor_active_line_number { colors.editor_active_line_number }
		.editor_invisible { colors.editor_invisible }
		.editor_wrap_guide { colors.editor_wrap_guide }
		.editor_active_wrap_guide { colors.editor_active_wrap_guide }
		.editor_indent_guide { colors.editor_indent_guide }
		.editor_indent_guide_active { colors.editor_indent_guide_active }
		.editor_document_highlight_read_background {
			colors.editor_document_highlight_read_background
		}
		.editor_document_highlight_write_background {
			colors.editor_document_highlight_write_background
		}
		.editor_document_highlight_bracket_background {
			colors.editor_document_highlight_bracket_background
		}
		.terminal_background { colors.terminal_background }
		.terminal_foreground { colors.terminal_foreground }
		.terminal_bright_foreground { colors.terminal_bright_foreground }
		.terminal_dim_foreground { colors.terminal_dim_foreground }
		.terminal_ansi_background { colors.terminal_ansi_background }
		.terminal_ansi_black { colors.terminal_ansi_black }
		.terminal_ansi_bright_black { colors.terminal_ansi_bright_black }
		.terminal_ansi_dim_black { colors.terminal_ansi_dim_black }
		.terminal_ansi_red { colors.terminal_ansi_red }
		.terminal_ansi_bright_red { colors.terminal_ansi_bright_red }
		.terminal_ansi_dim_red { colors.terminal_ansi_dim_red }
		.terminal_ansi_green { colors.terminal_ansi_green }
		.terminal_ansi_bright_green { colors.terminal_ansi_bright_green }
		.terminal_ansi_dim_green { colors.terminal_ansi_dim_green }
		.terminal_ansi_yellow { colors.terminal_ansi_yellow }
		.terminal_ansi_bright_yellow { colors.terminal_ansi_bright_yellow }
		.terminal_ansi_dim_yellow { colors.terminal_ansi_dim_yellow }
		.terminal_ansi_blue { colors.terminal_ansi_blue }
		.terminal_ansi_bright_blue { colors.terminal_ansi_bright_blue }
		.terminal_ansi_dim_blue { colors.terminal_ansi_dim_blue }
		.terminal_ansi_magenta { colors.terminal_ansi_magenta }
		.terminal_ansi_bright_magenta { colors.terminal_ansi_bright_magenta }
		.terminal_ansi_dim_magenta { colors.terminal_ansi_dim_magenta }
		.terminal_ansi_cyan { colors.terminal_ansi_cyan }
		.terminal_ansi_bright_cyan { colors.terminal_ansi_bright_cyan }
		.terminal_ansi_dim_cyan { colors.terminal_ansi_dim_cyan }
		.terminal_ansi_white { colors.terminal_ansi_white }
		.terminal_ansi_bright_white { colors.terminal_ansi_bright_white }
		.terminal_ansi_dim_white { colors.terminal_ansi_dim_white }
		.link_text_hover { colors.link_text_hover }
		.version_control_added { colors.version_control_added }
		.version_control_deleted { colors.version_control_deleted }
		.version_control_modified { colors.version_control_modified }
		.version_control_renamed { colors.version_control_renamed }
		.version_control_conflict { colors.version_control_conflict }
		.version_control_ignored { colors.version_control_ignored }
	}
}

pub struct ThemeColorValue {
pub:
	field ThemeColorField
	color Hsla
}

// The iterator borrows its palette, preserving Rust's `impl Iterator + '_`.
pub struct ThemeColorIterator['a] {
	colors &'a ThemeColors
mut:
	index int
}

pub fn (colors &'a ThemeColors) iter['a]() ThemeColorIterator['a] {
	return ThemeColorIterator['a]{ colors: colors }
}

pub fn (mut iterator ThemeColorIterator['a]) next['a]() ?ThemeColorValue {
	if iterator.index >= color_fields.len { return none }
	field := color_fields[iterator.index]
	iterator.index++
	return ThemeColorValue{ field: field, color: iterator.colors.color(field) }
}

pub fn (colors &ThemeColors) to_vec() []ThemeColorValue {
	mut values := []ThemeColorValue{cap: color_fields.len}
	mut iterator := colors.iter()
	for {
		item := iterator.next() or { break }
		values << item
	}
	return values
}

pub struct NamedColor {
pub:
	color Hsla
	name  string
}

pub fn all_theme_colors(cx &App) []NamedColor {
	theme := cx.colors()
	mut values := []NamedColor{cap: color_fields.len}
	for field in color_fields {
		values << NamedColor{ color: theme.color(field), name: field.str() }
	}
	return values
}
