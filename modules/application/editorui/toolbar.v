// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.platform.native.editorplatform
import math
import os

// Zed 1.31.0's editor toolbar on macOS: breadcrumbs in the buffer font, and
// the quick action bar's 14-point icons 23 points apart, the last ending 12
// points before the pane's right edge.
const toolbar_breadcrumb_left = 12.0
const toolbar_breadcrumb_size = 14.0
const toolbar_breadcrumb_top = 12.5
const toolbar_icon_pitch = 23.0
const toolbar_icon_right = 26.0
const toolbar_icon_top = 15.0
const breadcrumb_separator_top = 12.5

enum ToolbarButton {
	markdown_preview
	search
	inline_assist
	selections
	settings
}

fn (editor &Editor) toolbar_top() f64 {
	return tab_bar_height
}

fn (editor &Editor) is_markdown() bool {
	extension := os.file_ext(editor.document().path).to_lower()
	return extension in ['.md', '.markdown', '.mdx']
}

// toolbar_buttons are the quick action bar's buttons from the right: the
// Selections button shows while Zed's Selection Menu setting is on, and
// Markdown preview for Markdown files.
fn (editor &Editor) toolbar_buttons() []ToolbarButton {
	mut buttons := [ToolbarButton.settings]
	if !editor.selection_menu_hidden { buttons << .selections }
	buttons << [ToolbarButton.inline_assist, .search]
	if editor.is_markdown() { buttons << .markdown_preview }
	return buttons
}

// toolbar_button returns the button in `slot`, counting from the right.
fn (editor &Editor) toolbar_button(slot int) ?ToolbarButton {
	buttons := editor.toolbar_buttons()
	defer { drop_owned(buttons) }
	if slot < 0 || slot >= buttons.len { return none }
	return buttons[slot]
}

// toolbar_slot is a button's slot, counting from the right.
fn (editor &Editor) toolbar_slot(button ToolbarButton) int {
	buttons := editor.toolbar_buttons()
	defer { drop_owned(buttons) }
	return buttons.index(button)
}

// The buttons' icons are macOS-only.
$if macos {
	fn toolbar_button_icon(button ToolbarButton) editorplatform.UiIcon {
		return match button {
			.settings { .filter }
			.selections { .cursor_i_beam }
			.inline_assist { .zed_assistant }
			.search { .magnifying_glass }
			.markdown_preview { .eye }
		}
	}
}

fn (editor &Editor) toolbar_icon_x(slot int) f64 {
	return f64(editor.editor_right()) - toolbar_icon_right - slot * toolbar_icon_pitch
}

fn (editor &Editor) toolbar_button_at(x f64, y f64) ?ToolbarButton {
	top := editor.toolbar_top()
	// The buttons are on the breadcrumbs' row, above any search bar.
	if y < top || y >= base_text_view_top - 1 { return none }
	for slot in 0 .. 5 {
		left := editor.toolbar_icon_x(slot) - 4
		if x >= left && x < left + 22 { return editor.toolbar_button(slot) }
	}
	return none
}

fn (mut editor Editor) click_toolbar(button ToolbarButton) ! {
	match button {
		.search {
			editor.focus_document()
			editor.run_command(.find_text)!
		}
		.markdown_preview { editor.report('Markdown preview is not available yet.') }
		.inline_assist { editor.report('Inline assist is not available.') }
		.selections {
			$if macos {
				editor.open_toolbar_menu(.selections)
			} $else {
				editor.report('The selection menu is not available yet.')
			}
		}
		.settings {
			$if macos {
				editor.open_toolbar_menu(.settings)
			} $else {
				editor.report('Editor settings are not available yet.')
			}
		}
	}
}

fn (editor &Editor) breadcrumb() string {
	document := editor.document()
	if document.path.len == 0 { return document_title(document) }
	if relative := editor.project.tree.relative_path(&document.path) { return relative }
	return os.file_name(document.path)
}

fn (mut editor Editor) draw_toolbar() ! {
	// The icons are macOS-only.
	$if macos {
		left := editor.editor_left()
		top := editor.toolbar_top()
		crumb := editor.breadcrumb()
		defer { drop_owned(crumb) }
		// The breadcrumbs end 8 points before the quick action bar, whose
		// buttons are 22 points wide around their icons.
		buttons := editor.toolbar_buttons().len
		crumb_right := editor.toolbar_icon_x(buttons - 1) - 4 - 8
		editor.window.push_clip(editorplatform.Rect{ x: left, y: top, width: fmax(1, crumb_right - left), height: editor.text_view_top() - 1 - top })!
		editor.window.draw_text(&crumb, left + toolbar_breadcrumb_left, top + toolbar_breadcrumb_top, toolbar_breadcrumb_size, editor.theme.muted)!
		editor.draw_breadcrumb_symbols(&crumb, left + toolbar_breadcrumb_left, top)!
		editor.window.pop_clip()!
		if editor.search_bar_shown() { editor.draw_search_bar()! }
		for slot in 0 .. 5 {
			button := editor.toolbar_button(slot) or { continue }
			icon := toolbar_button_icon(button)
			// The search button uses the accent color while the search bar is
			// open, and the selections button while its menu is.
			if (icon == .magnifying_glass && editor.search_bar_shown())
				|| (icon == .cursor_i_beam && editor.prompt == .selections_menu)
				|| (icon == .filter && editor.prompt == .editor_controls_menu) {
				editor.draw_icon_button(icon, editor.toolbar_icon_x(slot), top + toolbar_icon_top, tab_bar_icon_size,
					editor.theme.accent, true)!
				continue
			}
			editor.draw_icon_button(icon, editor.toolbar_icon_x(slot), top + toolbar_icon_top, tab_bar_icon_size,
				editor.theme.foreground, true)!
		}
	}
}

// Zed's breadcrumb segments sit 4 points apart (gap_1), with a `›` label in
// the placeholder color between them.
const breadcrumb_gap = 4.0
const breadcrumb_separator = '›'

// breadcrumb_symbols_ready reports whether the breadcrumbs show the outline
// items around the cursor yet, for tests.
pub fn (editor &Editor) breadcrumb_symbols_ready() bool { return editor.tabs[editor.active_tab].symbols_ready }

// draw_breadcrumb_symbols follows the file path with the outline items
// around the cursor, as Zed's breadcrumbs do, each in the muted buffer font
// with its syntax colors.
fn (mut editor Editor) draw_breadcrumb_symbols(crumb &string, x f64, top f64) ! {
	active := editor.active_tab
	if !editor.tabs[active].symbols_ready { return }
	cursor := editor.tabs[active].document.cursor
	symbols := editor.tabs[active].highlights.symbols_containing(&editor.tabs[active].document, cursor)
	defer { drop_owned(symbols) }
	if symbols.len == 0 { return }
	mut left := x + layout_width(editor.window.measure_text(crumb, toolbar_breadcrumb_size)!.width)
	separator_width := layout_width(editor.window.measure_ui_text(&breadcrumb_separator, toolbar_breadcrumb_size)!.width)
	for symbol in symbols {
		left += breadcrumb_gap
		editor.window.draw_ui_text(&breadcrumb_separator, left, top + breadcrumb_separator_top, toolbar_breadcrumb_size,
			editor.theme.text_placeholder)!
		left += separator_width + breadcrumb_gap
		colors := symbol.highlights.map(editorplatform.TextColor{
			start:  it.start
			end:    it.end
			// Zed's `variable` is the editor's foreground in One.
			rgb:    if it.kind == .plain { color_rgb(editor.theme.buffer_foreground) } else { editor.theme.syntax_color(it.kind) }
			bold:   it.kind == .strong
			italic: it.kind == .link_text
		})
		editor.window.draw_colored_text(&symbol.text, left, top + toolbar_breadcrumb_top, toolbar_breadcrumb_size,
			editor.theme.muted, &colors)!
		drop_owned(colors)
		left += layout_width(editor.window.measure_text(&symbol.text, toolbar_breadcrumb_size)!.width)
	}
}

// layout_width is a text's width in GPUI's layout, rounded up to whole
// points. Exact widths, such as ten 8.4-point cells, stay as they are
// despite floating-point noise.
fn layout_width(width f64) f64 {
	return math.ceil(width - 0.001)
}
