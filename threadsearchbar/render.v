// SPDX-License-Identifier: GPL-3.0-or-later
module threadsearchbar

pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}

pub struct Font implements Owned, IClone {
pub:
	family    string
	features  []string
	fallbacks []string
	weight    f32
}

pub struct Theme implements Owned {
pub:
	border            Hsla
	editor_background Hsla
	panel_background  Hsla
	text              Hsla
	error             Hsla
	ui_font           Font
	local_player      Entity @[required]
	syntax            Entity @[required]
	platform_os       string
}

pub struct TextStyle implements Owned {
pub:
	color                Hsla
	font_family          string
	font_features        []string
	font_fallbacks       []string
	font_size_rems       f32 = 0.875
	font_weight          f32
	line_height_relative f32 = 1.3
}

pub struct EditorStyle implements Owned {
pub:
	background   Hsla
	local_player Entity @[required]
	text         TextStyle
	syntax       ?Entity
}

pub enum Icon {
	none
	chevron_left
	chevron_right
	close
}

pub enum NodeKind {
	horizontal
	vertical
	div
	label
	query_input
	search_option
	nav_button
}

pub enum SearchOption {
	case_sensitive
	whole_word
	regex
}

pub struct Layout implements Copy {
pub:
	full_width         bool
	gap                f32
	min_height         int
	min_width          int
	min_width_rems     f32
	flex_one           bool
	flex_none          bool
	padding            f32
	padding_horizontal f32
	margin_left        f32
	border             int
	border_bottom      int
	border_color       Hsla
	background         Hsla
	rounded_medium     bool
}

pub struct Node implements Owned {
pub:
	kind                 NodeKind
	id                   string
	text                 string
	layout               Layout
	focus                ?Entity
	editor               ?Entity
	editor_style         ?EditorStyle
	key_context          string
	platform_os          string
	actions              []Action
	search_option        SearchOption
	options              Options
	search_source_buffer bool
	icon                 Icon
	square               bool
	disabled             bool
	tooltip              string
	action               Action
	small                bool
	muted                bool
	error                bool
	children             []Node
}

pub fn (mut bar ThreadSearchBar) dispatch(action Action, mut host Host) {
	match action {
		.dismiss { bar.dismiss(mut host) }
		.next_match { bar.select_next_match(mut host) }
		.previous_match { bar.select_prev_match(mut host) }
		.case_sensitive { bar.toggle_case_sensitive(mut host) }
		.whole_word { bar.toggle_whole_word(mut host) }
		.regex { bar.toggle_regex(mut host) }
		.focus_search { bar.focus_search(mut host) }
	}
}

pub fn (bar &ThreadSearchBar) render(mut host Host) Node {
	focus := bar.focus_handle()
	theme := host.theme()
	has_matches := bar.matches.len > 0
	query_empty := host.query_text(&bar.query_editor).len == 0
	in_error_state := bar.query_error || (!query_empty && !has_matches)
	counter := bar.active_match_text(mut host) or { '' }
	query_input := render_query_input(&bar.query_editor, in_error_state, &theme)
	option_row := Node{
		kind:     .horizontal
		layout:   Layout{ flex_none: true, gap: 1 }
		children: [
			Node{ kind: .search_option, search_option: .case_sensitive, options: bar.options, search_source_buffer: true, focus: focus.clone() },
			Node{ kind: .search_option, search_option: .whole_word, options: bar.options, search_source_buffer: true, focus: focus.clone() },
			Node{ kind: .search_option, search_option: .regex, options: bar.options, search_source_buffer: true, focus: focus.clone() },
		]
	}
	input := Node{
		kind:     .horizontal
		layout:   Layout{ min_height: 8, min_width: 32, flex_one: true, padding_horizontal: 1.5, border: 1, border_color: theme.border, background: theme.editor_background, rounded_medium: true }
		children: [
			Node{ kind: .div, layout: Layout{ padding_horizontal: 1, flex_one: true }, children: [query_input] },
			option_row,
		]
	}
	navigation := Node{
		kind:     .horizontal
		layout:   Layout{ flex_none: true, gap: 1 }
		children: [
			nav_button('thread-search-prev', .chevron_left, !has_matches, 'Previous Match', .previous_match, focus.clone()),
			nav_button('thread-search-next', .chevron_right, !has_matches, 'Next Match', .next_match, focus.clone()),
			Node{ kind: .div, layout: Layout{ margin_left: 1, min_width_rems: 2.5 }, children: [Node{ kind: .label, text: counter, small: true, muted: !has_matches }] },
			nav_button('thread-search-dismiss', .close, false, 'Close Search', .dismiss, focus.clone()),
		]
	}
	bar_row := Node{
		kind:        .horizontal
		focus:       focus
		key_context: 'AcpThreadSearchBar'
		platform_os: theme.platform_os.clone()
		actions:     [
			.dismiss,
			.next_match,
			.previous_match,
			.case_sensitive,
			.whole_word,
			.regex,
			.focus_search,
		]
		layout:      Layout{ full_width: true, gap: 2 }
		children:    [input, navigation]
	}
	mut children := [bar_row]
	if message := bar.error_message() {
		children << Node{ kind: .label, text: message, small: true, error: true }
	}
	border := Hsla{ h: theme.border.h, s: theme.border.s, l: theme.border.l, a: theme.border.a * 0.6 }
	return Node{ kind: .vertical, layout: Layout{ full_width: true, padding: 1.5, background: theme.panel_background, border_bottom: 1, border_color: border }, children: children }
}

pub fn render_query_input(editor &Entity, has_error bool, theme &Theme) Node {
	color := if has_error { theme.error } else { theme.text }
	style := EditorStyle{
		background:   theme.editor_background
		local_player: theme.local_player.clone()
		text:         TextStyle{ color: color, font_family: theme.ui_font.family.clone(), font_features: theme.ui_font.features.clone(), font_fallbacks: theme.ui_font.fallbacks.clone(), font_weight: theme.ui_font.weight, font_size_rems: 0.875, line_height_relative: 1.3 }
		syntax:       if has_error {
			none
		} else {
			?Entity(theme.syntax.clone())
		}
	}
	return Node{ kind: .query_input, editor: editor.clone(), editor_style: style }
}

pub fn nav_button(id string, icon Icon, disabled bool, tooltip string, action Action, focus Entity) Node {
	return Node{ kind: .nav_button, id: id, icon: icon, square: true, disabled: disabled, tooltip: tooltip, action: action, focus: focus }
}

pub fn click_nav(button &Node, mut host Host) {
	if button.disabled { return }
	if mut focus := button.focus_owner() {
		if !host.is_focused(&focus) { host.focus(&focus) }
		focus.owner.drop()
	}
	host.dispatch_action(button.action)
}

pub fn (node &Node) focus_owner() ?Entity {
	value := node.focus or { return none }
	return value
}

pub fn (bar &ThreadSearchBar) error_message() ?string {
	value := bar.query_error_message or { return none }
	return value
}
