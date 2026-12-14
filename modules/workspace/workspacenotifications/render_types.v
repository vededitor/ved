// SPDX-License-Identifier: GPL-3.0-or-later
module workspacenotifications

import sync.arc

pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub struct Fallbacks implements Owned, IClone, Drop {
pub mut:
	present bool
	values  []string
}

pub struct TextStyle implements Owned, IClone, Drop {
pub mut:
	font_family string
	fallbacks   Fallbacks
	color       Hsla
	native      []Native
}

pub struct TextRefinement implements Owned, IClone, Drop {
pub mut:
	font_family         []string
	fallbacks           Fallbacks
	background          ?Hsla
	underline_color     ?Hsla
	underline_thickness ?f32
	underline_wavy      bool
}

pub struct ThemeInputs implements Owned, IClone, Drop {
pub mut:
	ui_font_family       string
	ui_fallbacks         Fallbacks
	buffer_font_family   string
	buffer_fallbacks     Fallbacks
	text                 Hsla
	editor_background    Hsla
	selection_background Hsla
	accent               Hsla
	base_style           TextStyle
}

pub struct MarkdownStyle implements Owned, IClone, Drop {
pub mut:
	base                     TextStyle
	selection_background     Hsla
	inline_code              TextRefinement
	link                     TextRefinement
	remaining_fields_default bool = true
}

pub fn markdown_style(input &ThemeInputs) MarkdownStyle {
	background := Hsla{ ...input.editor_background, a: input.editor_background.a * 0.5 }
	return MarkdownStyle{
		base:                 TextStyle{
			...input.base_style
			font_family: input.ui_font_family.clone()
			fallbacks:   if input.ui_fallbacks.present {
				input.ui_fallbacks.clone()
			} else {
				input.base_style.fallbacks.clone()
			}
			color:       input.text
			native:      input.base_style.native.clone()
		}
		selection_background: input.selection_background
		inline_code:          TextRefinement{ background: background, font_family: [input.buffer_font_family.clone()], fallbacks: input.buffer_fallbacks.clone() }
		link:                 TextRefinement{ underline_color: input.accent, underline_thickness: 1 }
	}
}

pub struct RenderEnvironment implements Owned, IClone, Drop {
pub mut:
	window_id       u64
	current_view    u64
	viewport_height f32
	line_height     f32
	reduce_motion   bool
	shift           bool
	theme           ThemeInputs
}

pub enum ButtonKind {
	primary
	secondary
	more_info
}

pub struct ButtonView implements Owned, IClone, Drop {
pub mut:
	kind              ButtonKind
	id                string
	label             string
	style             ?ButtonStyle
	small_label       bool = true
	icon              ?ActionIcon
	icon_color        Color  = .muted
	icon_size         string = 'Small'
	split             bool
	split_transparent bool
	url               []arc.Arc[string]
}

pub struct CloseControl implements Owned, IClone, Drop {
pub mut:
	id       string
	icon     Icon
	suppress bool
	tooltip  string
	action   string
	meta     []string
}

pub struct SecondaryMenu implements Owned, IClone, Drop {
pub mut:
	notification arc.Weak[NotificationEntity]
	host         arc.Arc[Backend]
	entries      []MenuEntry
	window_id    u64
	id           string = 'notification-secondary-menu'
	trigger_id   string = 'notification-secondary-menu-trigger'
	icon         Icon   = .chevron_down
	icon_size    string = 'XSmall'
	icon_color   Color  = .muted
	tooltip      string = 'More Options'
}

pub struct MessageView implements Owned, IClone, Drop {
pub mut:
	notification               arc.Weak[NotificationEntity]
	host                       arc.Arc[Backend]
	window_id                  u64
	entity_id                  u64
	view_id                    u64
	wrapper_id                 string = 'message-notification-wrapper'
	frame_id                   string = 'notification-frame'
	content_id                 string = 'message-notification-content'
	opacity                    f32
	hover_listener             bool
	modifiers_listener         bool
	occlude                    bool = true
	padding                    int  = 3
	gap                        int  = 2
	elevation                  int  = 3
	header_gap                 int  = 4
	title_gap                  f32  = 0.5
	title                      []string
	copy_text                  []string
	copy_id                    string = 'copy-notification-message'
	copy_tooltip               string = 'Copy Message'
	close                      []CloseControl
	header_actions_gap         int = 1
	header_actions_flex_shrink int
	body_gap                   int  = 2
	body_items_start           bool = true
	content_icon               ?Icon
	content_color              ?Color
	icon_wrapper_height        f32
	icon_wrapper_center        bool   = true
	icon_size                  string = 'Small'
	column_flex                int    = 1
	column_min_width           f32
	column_gap                 int    = 2
	primary_secondary_gap      int    = 1
	max_width_token            string = 'max_w_96'
	content                    Content
	scroll                     Native
	content_max_height         f32
	content_scroll_y           bool = true
	custom_vertical_scrollbar  bool = true
	secondary_text             []string
	secondary_small            bool = true
	secondary_muted            bool = true
	suffix_present             bool
	suffix_gap                 int = 1
	buttons                    []ButtonView
	secondary_menu             []SecondaryMenu
	more_info_full_width       bool = true
	more_info_justify_end      bool = true
}

pub struct PromptButton implements Owned, IClone, Drop {
pub mut:
	owner arc.Arc[NotificationEntity]
	index int
	title string
	large bool = true
}

pub struct PromptView implements Owned, IClone, Drop {
pub mut:
	notification           arc.Weak[NotificationEntity]
	host                   arc.Arc[Backend]
	window_id              u64
	empty                  bool
	id                     string = 'language_server_prompt_notification'
	group                  string = 'language_server_prompt_notification'
	occlude                bool   = true
	full_width             bool   = true
	max_height             f32
	elevation              int  = 3
	overflow_y_scroll      bool = true
	scroll                 []Native
	padding                int  = 3
	inner_overflow_hidden  bool = true
	header_justify_between bool = true
	header_gap             int  = 2
	actions_gap            int  = 1
	icon                   Icon
	icon_color             Color
	icon_small             bool = true
	lsp_name               string
	copy_id                string = 'copy-description'
	copy_text              string
	copy_tooltip           string = 'Copy Description'
	close                  []CloseControl
	markdown               []Native
	markdown_style         MarkdownStyle
	markdown_small_text    bool = true
	hide_code_copy         bool = true
	hide_code_wrap         bool = true
	code_block_border      bool
	buttons                []PromptButton
}
