// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import math

struct EditorTheme implements Copy {
	background         editorplatform.Color = editorplatform.Color{ r: 0.075, g: 0.085, b: 0.11 }
	panel              editorplatform.Color = editorplatform.Color{ r: 0.115, g: 0.13, b: 0.165 }
	status_background  editorplatform.Color = editorplatform.Color{ r: 0.115, g: 0.13, b: 0.165 }
	title_background   editorplatform.Color
	inactive_title     editorplatform.Color
	border             editorplatform.Color = editorplatform.Color{ r: 0.075, g: 0.085, b: 0.11 }
	foreground         editorplatform.Color = editorplatform.Color{ r: 0.88, g: 0.9, b: 0.94 }
	buffer_foreground  editorplatform.Color = editorplatform.Color{ r: 0.88, g: 0.9, b: 0.94 }
	muted              editorplatform.Color = editorplatform.Color{ r: 0.53, g: 0.59, b: 0.68 }
	scrollbar          editorplatform.Color = editorplatform.Color{ r: 0.53, g: 0.59, b: 0.68 }
	accent             editorplatform.Color = editorplatform.Color{ r: 0.34, g: 0.76, b: 0.9 }
	selection          editorplatform.Color = editorplatform.Color{ r: 0.19, g: 0.34, b: 0.53 }
	project_hover      editorplatform.Color = editorplatform.Color{ r: 0.17, g: 0.19, b: 0.23 }
	// One's border.variant, under the toolbar.
	border_variant     editorplatform.Color = editorplatform.Color{ r: 0.17, g: 0.19, b: 0.23 }
	// Zed's editor.invisible, for whitespace markers.
	invisible          editorplatform.Color = editorplatform.Color{ r: 0.306, g: 0.353, b: 0.373 }
	// Zed's panel.focused_border, which One leaves to the default blue.
	panel_focused_border editorplatform.Color = editorplatform.Color{ r: 0.157, g: 0.439, b: 0.741 }
	project_sticky     editorplatform.Color
	project_sticky_hover editorplatform.Color
	project_guide      editorplatform.Color
	project_guide_active editorplatform.Color
	git_created        editorplatform.Color = editorplatform.Color{ r: 0.64, g: 0.76, b: 0.51 }
	git_modified       editorplatform.Color = editorplatform.Color{ r: 0.87, g: 0.76, b: 0.52 }
	git_deleted        editorplatform.Color = editorplatform.Color{ r: 0.82, g: 0.45, b: 0.47 }
	git_ignored        editorplatform.Color = editorplatform.Color{ r: 0.53, g: 0.54, b: 0.60 }
	text_selection     editorplatform.Color = editorplatform.Color{ r: 0.19, g: 0.34, b: 0.53 }
	matched            editorplatform.Color = editorplatform.Color{ r: 0.36, g: 0.29, b: 0.12 }
	// Zed's search.active_match_background.
	active_match       editorplatform.Color = editorplatform.Color{ r: 0.36, g: 0.29, b: 0.12 }
	// Zed's editor.document_highlight.read_background, which marks other
	// occurrences of the selected text.
	occurrence         editorplatform.Color = editorplatform.Color{ r: 0.45, g: 0.68, b: 0.91, a: 0.1 }
	// Zed's element.background, behind a filled button.
	element_background editorplatform.Color = editorplatform.Color{ r: 0.18, g: 0.2, b: 0.24 }
	bracket_highlight  editorplatform.Color = editorplatform.Color{ r: 0.23, g: 0.39, b: 0.44 }
	warning_color      editorplatform.Color = editorplatform.Color{ r: 0.93, g: 0.68, b: 0.35 }
	icon_disabled      editorplatform.Color = editorplatform.Color{ r: 0.44, g: 0.45, b: 0.48 }
	text_placeholder   editorplatform.Color = editorplatform.Color{ r: 0.53, g: 0.54, b: 0.6 }
	scrollbar_track_border editorplatform.Color = editorplatform.Color{ r: 0.18, g: 0.2, b: 0.24 }
	error_color        editorplatform.Color = editorplatform.Color{ r: 0.82, g: 0.45, b: 0.47 }
	line_number        editorplatform.Color = editorplatform.Color{ r: 0.53, g: 0.59, b: 0.68 }
	active_line_number editorplatform.Color = editorplatform.Color{ r: 0.53, g: 0.59, b: 0.68 }
	active_line        editorplatform.Color = editorplatform.Color{ a: 0 }
	keyword            u32 = 0xc7a5fa
	comment            u32 = 0x8297a9
	comment_doc        u32 = 0x8297a9
	string_literal     u32 = 0xa9cc93
	number             u32 = 0xe6b37b
	title              u32 = 0xd07277
	function           u32 = 0x73ade9
	type_name          u32 = 0x6eb4bf
	constant           u32 = 0xdfc184
	operator           u32 = 0x6eb4bf
	punctuation        u32 = 0xb2b9c6
	punctuation_special u32 = 0xb1574b
	property           u32 = 0xd07277
	attribute          u32 = 0x74ade8
	string_escape      u32 = 0x878e98
	// Markdown: emphasis, strong, code spans, link text, link URIs, and list
	// and quote markers.
	emphasis           u32 = 0x74ade8
	strong             u32 = 0xbf956a
	text_literal       u32 = 0xa1c181
	link_text          u32 = 0x73ade9
	link_uri           u32 = 0x6eb4bf
	markup_punctuation u32 = 0xd07277
	namespace          u32 = 0xdce0e5
	selector           u32 = 0xdfc184
	diff_plus          u32 = 0x98c379
	diff_minus         u32 = 0xe06c75
	embedded           u32 = 0xdce0e5
	plain              u32 = 0xe0e6ef
}

fn rgba(value u32) editorplatform.Color {
	return editorplatform.Color{
		r: f64((value >> 24) & 255) / 255
		g: f64((value >> 16) & 255) / 255
		b: f64((value >> 8) & 255) / 255
		a: f64(value & 255) / 255
	}
}

// One Light and One Dark values from Zed v1.31.0, assets/themes/one/one.json.
fn macos_editor_theme(dark bool) EditorTheme {
	if dark {
		return EditorTheme{
			background: rgba(0x282c33ff)
			panel: rgba(0x2f343eff)
			status_background: rgba(0x3b414dff)
			title_background: rgba(0x3b414dff)
			inactive_title: rgba(0x2e343eff)
			element_background: rgba(0x2e343eff)
			border: rgba(0x464b57ff)
			foreground: rgba(0xdce0e5ff)
			buffer_foreground: rgba(0xacb2beff)
			muted: rgba(0xa9afbcff)
			scrollbar: rgba(0xc8ccd44c)
			accent: rgba(0x74ade8ff)
			selection: rgba(0x454a56ff)
			project_hover: rgba(0x363c46ff)
			border_variant: rgba(0x363c46ff)
			panel_focused_border: rgba(0x2870bdff)
			invisible: rgba(0x4e5a5fff)
			project_sticky: rgba(0x191918ff)
			project_sticky_hover: rgba(0x2a2a28ff)
			project_guide: rgba(0xfefef31b)
			project_guide_active: rgba(0xfffaed2d)
			git_created: rgba(0xa1c181ff)
			git_modified: rgba(0xdec184ff)
			git_deleted: rgba(0xd07277ff)
			git_ignored: rgba(0x878a98ff)
			text_selection: rgba(0x74ade83d)
			matched: rgba(0x74ade866)
			active_match: rgba(0xe8af7466)
			occurrence: rgba(0x74ade81a)
			bracket_highlight: rgba(0x74ade81a)
			warning_color: rgba(0xdec184ff)
			icon_disabled: rgba(0x878a98ff)
			text_placeholder: rgba(0x878a98ff)
			scrollbar_track_border: rgba(0x2e333cff)
			error_color: rgba(0xd07277ff)
			line_number: rgba(0x4e5a5fff)
			active_line_number: rgba(0xd0d4daff)
			active_line: rgba(0x2f343ebf)
			keyword: 0xb477cf
			comment: 0x5d636f
			comment_doc: 0x878e98
			string_literal: 0xa1c181
			number: 0xbf956a
			title: 0xd07277
			function: 0x73ade9
			type_name: 0x6eb4bf
			constant: 0xdfc184
			operator: 0x6eb4bf
			punctuation: 0xb2b9c6
			punctuation_special: 0xb1574b
			property: 0xd07277
			attribute: 0x74ade8
			string_escape: 0x878e98
			emphasis: 0x74ade8
			strong: 0xbf956a
			text_literal: 0xa1c181
			link_text: 0x73ade9
			link_uri: 0x6eb4bf
			markup_punctuation: 0xd07277
			namespace: 0xdce0e5
			selector: 0xdfc184
			diff_plus: 0x98c379
			diff_minus: 0xe06c75
			embedded: 0xdce0e5
			plain: 0xacb2be
		}
	}
	return EditorTheme{
		background: rgba(0xfafafaff)
		panel: rgba(0xebebecff)
		status_background: rgba(0xdcdcddff)
		title_background: rgba(0xdcdcddff)
		inactive_title: rgba(0xebebecff)
		element_background: rgba(0xebebecff)
		border: rgba(0xc9c9caff)
		foreground: rgba(0x242529ff)
		buffer_foreground: rgba(0x242529ff)
		muted: rgba(0x58585aff)
		scrollbar: rgba(0x383a414c)
		accent: rgba(0x5c78e2ff)
		selection: rgba(0xcacacaff)
		project_hover: rgba(0xdfdfe0ff)
		border_variant: rgba(0xdfdfe0ff)
		panel_focused_border: rgba(0x0588f0ff)
		invisible: rgba(0xb4b4bbff)
		project_sticky: rgba(0xf9f9f8ff)
		project_sticky_hover: rgba(0xe9e8e6ff)
		project_guide: rgba(0x1f180021)
		project_guide_active: rgba(0x19130029)
		git_created: rgba(0x669f59ff)
		git_modified: rgba(0xa48819ff)
		git_deleted: rgba(0xd36151ff)
		git_ignored: rgba(0x7e8086ff)
		text_selection: rgba(0x5c78e23d)
		matched: rgba(0x5c79e266)
		active_match: rgba(0xd0a92366)
		occurrence: rgba(0x5c78e225)
		bracket_highlight: rgba(0x5c78e225)
		warning_color: rgba(0xa48819ff)
		icon_disabled: rgba(0x7e8086ff)
		text_placeholder: rgba(0x7e8086ff)
		scrollbar_track_border: rgba(0xeeeeeeff)
		error_color: rgba(0xd36151ff)
		line_number: rgba(0xb4b4bbff)
		active_line_number: rgba(0x44454bff)
		active_line: rgba(0xebebecbf)
		keyword: 0xa449ab
		comment: 0xa2a3a7
		comment_doc: 0x7c7e86
		string_literal: 0x649f57
		number: 0xad6e25
		title: 0xd3604f
		function: 0x5b79e3
		type_name: 0x3882b7
		constant: 0xc18401
		operator: 0x3882b7
		punctuation: 0x4d4f52
		punctuation_special: 0xb92b46
		property: 0xd3604f
		attribute: 0x5c78e2
		string_escape: 0x7c7e86
		emphasis: 0x5c78e2
		strong: 0xad6e25
		text_literal: 0x649f57
		link_text: 0x5b79e3
		link_uri: 0x3882b7
		markup_punctuation: 0xd3604f
		namespace: 0x242529
		selector: 0x669f59
		diff_plus: 0x50a14f
		diff_minus: 0xe45649
		embedded: 0x242529
		plain: 0x242529
	}
}

fn (editor &Editor) project_label_color(path &string, highlighted bool) editorplatform.Color {
	return match editor.project.tree.git_status(path) {
		// Zed mutes every label except the selected one.
		.clean { $if macos { if highlighted { editor.theme.foreground } else { editor.theme.muted } } $else { if highlighted { editor.theme.accent } else { editor.theme.foreground } } }
		.ignored { editor.theme.git_ignored }
		.created { editor.theme.git_created }
		.modified, .conflict { editor.theme.git_modified }
		.deleted { editor.theme.git_deleted }
	}
}

fn (theme &EditorTheme) syntax_color(kind editorapp.SyntaxKind) u32 {
	return match kind {
		.keyword { theme.keyword }
		.comment { theme.comment }
		.comment_doc { theme.comment_doc }
		.string_literal { theme.string_literal }
		.number { theme.number }
		.title { theme.title }
		.function { theme.function }
		.type_name { theme.type_name }
		.constant { theme.constant }
		.operator { theme.operator }
		.punctuation { theme.punctuation }
		.punctuation_special { theme.punctuation_special }
		.property { theme.property }
		.attribute { theme.attribute }
		.string_escape { theme.string_escape }
		.emphasis { theme.emphasis }
		.strong { theme.strong }
		.text_literal { theme.text_literal }
		.link_text { theme.link_text }
		.link_uri { theme.link_uri }
		.markup_punctuation { theme.markup_punctuation }
		.namespace { theme.namespace }
		.selector { theme.selector }
		.diff_plus { theme.diff_plus }
		.diff_minus { theme.diff_minus }
		.embedded { theme.embedded }
		.plain { theme.plain }
	}
}

fn editor_row_height(size f64, metrics editorplatform.Metrics) f64 {
	$if macos {
		// Zed's comfortable buffer line height, rounded to whole points like its rows.
		return math.round(size * 1.618)
	} $else {
		return metrics.height + 4
	}
}
