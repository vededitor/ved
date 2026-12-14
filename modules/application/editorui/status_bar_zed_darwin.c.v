// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import math
import os

// Zed 1.31.0's status bar on macOS. The left side has the threads sidebar,
// the Agent panel, project search and diagnostics. The right side has the
// cursor position, the language, edit predictions, the bottom dock's
// Terminal and Debug panels, and the right dock's Outline, Collaboration, Git
// and Project panels. Icons are 14 points, 9 points below the bar's border.
const zed_status_icon_top = 9.0
const zed_status_predict_icon_size = 16.0
const zed_status_label_size = 12.0
const zed_status_label_top = 7.5
const zed_status_message_left = 122.0
// The cursor position and language end this far from the right edge.
const zed_status_language_right = 202.5
const zed_status_label_gap = 16.0
// The Python toolchain's button sits closer to the language's.
const zed_status_toolchain_gap = 12.0

enum StatusButton {
	threads
	agent
	search
	diagnostics
	edit_prediction
	terminal
	debug
	outline
	collaboration
	git
	project
}

struct StatusIcon implements Copy {
	button StatusButton
	icon   editorplatform.UiIcon
	// Left icons are placed from the left edge, right icons from the right.
	x      f64
	right  bool
}

const zed_status_icons = [
	StatusIcon{ .threads, .threads_sidebar_left_closed, 8, false },
	StatusIcon{ .agent, .zed_assistant, 37, false },
	StatusIcon{ .search, .magnifying_glass, 68, false },
	StatusIcon{ .diagnostics, .check, 98, false },
	StatusIcon{ .edit_prediction, .zed_predict, 188, true },
	StatusIcon{ .terminal, .terminal_alt, 157, true },
	StatusIcon{ .debug, .debug, 131, true },
	StatusIcon{ .outline, .list_tree, 100, true },
	StatusIcon{ .collaboration, .user_group, 74, true },
	StatusIcon{ .git, .git_branch, 48, true },
	StatusIcon{ .project, .file_tree, 22, true },
]

// Dividers separate the threads sidebar, the Agent panel and the rest on the
// left, and edit predictions and the two docks on the right.
const zed_status_left_dividers = [28.0, 59.0]
const zed_status_right_dividers = [166.0, 109.0]

// Zed's names for its built-in languages. Without extensions, other files
// are Plain Text.
// zed_predictions_disabled follows the default `disabled_globs` of Zed's
// edit predictions.
fn zed_predictions_disabled(path &string) bool {
	name := os.base(*path)
	if name.starts_with('.env') || name == '.dev.vars' || name == 'secrets.yml' { return true }
	if os.file_ext(name).to_lower() in ['.pem', '.key', '.cert', '.crt'] { return true }
	normalized := path.replace('\\', '/')
	return normalized.ends_with('/zed/settings.json') || normalized.ends_with('/zed/keymap.json')
		|| normalized.ends_with('/.zed/settings.json')
}

// zed_status_language is the active buffer's language. The project search
// tab shows none.
fn (editor &Editor) zed_status_language() string {
	if editor.search_view_active() { return ''.to_owned() }
	return editor.tab_language(editor.active_tab)
}

fn zed_language_name(path &string) string {
	if path.len == 0 { return 'Plain Text' }
	name := os.base(*path)
	for suffix in ['bun.lock', 'devcontainer.json', 'pyrightconfig.json', 'tsconfig.json', 'luaurc', 'swcrc', 'babelrc',
		'eslintrc', 'stylelintrc', 'jshintrc'] {
		if name.ends_with(suffix) { return 'JSONC' }
	}
	if name == 'go.mod' { return 'Go Mod' }
	if name == 'go.work' { return 'Go Work' }
	if name == '.env' || name.starts_with('.env.') || name.ends_with('.env') { return 'Env' }
	return match os.file_ext(*path).to_lower() {
		'.md', '.markdown', '.mdx' { 'Markdown' }
		'.rs' { 'Rust' }
		// Zed's V extension names V files V.
		'.v', '.vsh', '.vv' { 'V' }
		'.json' { 'JSON' }
		'.jsonc' { 'JSONC' }
		'.c', '.h' { 'C' }
		'.cc', '.cpp', '.cxx', '.hpp', '.hh', '.hxx' { 'C++' }
		'.css' { 'CSS' }
		'.go' { 'Go' }
		'.js', '.mjs', '.cjs', '.jsx' { 'JavaScript' }
		'.ts', '.mts', '.cts' { 'TypeScript' }
		'.tsx' { 'TSX' }
		'.py', '.pyi' { 'Python' }
		'.sh', '.bash', '.zsh' { 'Shell Script' }
		'.yaml', '.yml' { 'YAML' }
		'.diff', '.patch' { 'Diff' }
		else { 'Plain Text' }
	}
}

fn (editor &Editor) zed_status_icon_x(icon StatusIcon) f64 {
	return if icon.right { f64(editor.width) - icon.x } else { icon.x }
}

// zed_status_labels returns the cursor position's and the language's bounds.
fn (mut editor Editor) zed_status_labels(cursor editorapp.Position) !(editorplatform.Rect, editorplatform.Rect) {
	top := f64(editor.height - status_bar_height)
	language := editor.zed_status_language()
	position := editor.zed_position_label(cursor)
	defer {
		drop_owned(language)
		drop_owned(position)
	}
	language_width := editor.window.measure_ui_text(&language, zed_status_label_size)!.width
	position_width := editor.window.measure_ui_text(&position, zed_status_label_size)!.width
	// Zed's layout puts each label on a whole point, its width rounded up.
	language_x := math.round(f64(editor.width) - zed_status_language_right - layout_width(language_width))
	// Without a language, as in the project search tab, nothing follows the position.
	gap := if language.len > 0 { zed_status_label_gap } else { zed_status_label_gap / 2 }
	// A Python toolchain sits between the position and the language.
	toolchain := editor.zed_status_toolchain()
	defer { drop_owned(toolchain) }
	toolchain_room := if toolchain.len > 0 {
		layout_width(editor.window.measure_ui_text(&toolchain, zed_status_label_size)!.width) + zed_status_toolchain_gap
	} else {
		0.0
	}
	position_x := math.round(language_x - gap - toolchain_room - layout_width(position_width))
	return editorplatform.Rect{ x: position_x, y: top, width: position_width, height: status_bar_height },
		editorplatform.Rect{ x: language_x, y: top, width: language_width, height: status_bar_height }
}

// zed_status_toolchain_bounds is the Python toolchain label's bounds, left
// of the language's, or empty without one.
fn (mut editor Editor) zed_status_toolchain_bounds(language editorplatform.Rect) !editorplatform.Rect {
	toolchain := editor.zed_status_toolchain()
	defer { drop_owned(toolchain) }
	if toolchain.len == 0 { return editorplatform.Rect{} }
	width := editor.window.measure_ui_text(&toolchain, zed_status_label_size)!.width
	x := math.round(language.x - zed_status_toolchain_gap - layout_width(width))
	return editorplatform.Rect{ x: x, y: language.y, width: width, height: language.height }
}

fn (editor &Editor) zed_status_message() string {
	document := &editor.tabs[editor.active_tab].document
	disk_status := document.disk_status()
	return if editor.status.len > 0 && editor.project_name_feedback_bounds == none {
		editor.status.clone()
	} else if disk_status != .current {
		disk_status_message(disk_status)
	} else if document.read_only {
		'Read-only'.to_owned()
	} else {
		''.to_owned()
	}
}

fn (mut editor Editor) draw_zed_status_bar(cursor editorapp.Position) ! {
	// The icons are macOS-only.
	$if macos {
		theme := editor.theme
		top := f64(editor.height - status_bar_height)
		width := f64(editor.width)
		editor.window.fill_rect(editorplatform.Rect{ y: top, width: width, height: status_bar_height }, theme.status_background)!
		editor.window.fill_rect(editorplatform.Rect{ y: top, width: width, height: 1 }, theme.border)!
		for icon in zed_status_icons {
			x := editor.zed_status_icon_x(icon)
			color := if icon.button == .project && editor.project.visible && !editor.pane_zoomed { theme.accent } else { theme.foreground }
			if icon.button == .edit_prediction {
				// Zed draws this icon at 16 points, centered on the same row,
				// crossed out for files its default settings keep from edit
				// predictions.
				editor.draw_icon_button_hover(x, top + zed_status_icon_top, tab_bar_icon_size)!
				predict := if zed_predictions_disabled(&editor.document().path) {
					editorplatform.UiIcon.zed_predict_disabled
				} else {
					icon.icon
				}
				editor.window.draw_ui_icon(predict, x, top + zed_status_icon_top - 1, zed_status_predict_icon_size,
					color)!
			} else {
				editor.draw_icon_button(icon.icon, x, top + zed_status_icon_top, tab_bar_icon_size, color, true)!
			}
			if icon.button == .edit_prediction {
				// Zed marks edit predictions without a provider with a muted dot.
				// GPUI's IconWithIndicator gives the dot a two-point border in the
				// bar color, which cuts into the icon.
				editor.window.fill_ellipse(editorplatform.Rect{ x: x + 8, y: top + zed_status_icon_top + 7, width: 10, height: 10 }, theme.status_background)!
				editor.window.fill_ellipse(editorplatform.Rect{ x: x + 10, y: top + zed_status_icon_top + 9, width: 6, height: 6 }, theme.muted)!
			}
		}
		for x in zed_status_left_dividers {
			editor.window.fill_rect(editorplatform.Rect{ x: x, y: top + 8, width: 1, height: 16 }, theme.border)!
		}
		for x in zed_status_right_dividers {
			editor.window.fill_rect(editorplatform.Rect{ x: width - x, y: top + 8, width: 1, height: 16 }, theme.border)!
		}
		position_bounds, language_bounds := editor.zed_status_labels(cursor)!
		position := editor.zed_position_label(cursor)
		language := editor.zed_status_language()
		defer {
			drop_owned(position)
			drop_owned(language)
		}
		editor.window.draw_ui_text(&position, position_bounds.x, top + zed_status_label_top, zed_status_label_size, theme.foreground)!
		editor.window.draw_ui_text(&language, language_bounds.x, top + zed_status_label_top, zed_status_label_size, theme.foreground)!
		toolchain_bounds := editor.zed_status_toolchain_bounds(language_bounds)!
		if toolchain_bounds.width > 0 {
			toolchain := editor.zed_status_toolchain()
			editor.window.draw_ui_text(&toolchain, toolchain_bounds.x, top + zed_status_label_top, zed_status_label_size, theme.foreground)!
			drop_owned(toolchain)
		}
		message := editor.zed_status_message()
		defer { drop_owned(message) }
		progress := editor.project_duplicate_progress()
		defer { drop_owned(progress) }
		text := if progress.len > 0 { progress.clone() } else { message.clone() }
		defer { drop_owned(text) }
		room := position_bounds.x - 16 - zed_status_message_left
		if text.len > 0 && room > 0 {
			editor.window.push_clip(editorplatform.Rect{ x: zed_status_message_left, y: top, width: room, height: status_bar_height })!
			editor.window.draw_ui_text(&text, zed_status_message_left, top + zed_status_label_top, zed_status_label_size, theme.muted)!
			editor.window.pop_clip()!
		}
	}
}

fn (mut editor Editor) press_zed_status_bar(x f64, y f64) !bool {
	top := f64(editor.height - status_bar_height)
	if y < top || y >= top + status_bar_height { return false }
	document := &editor.tabs[editor.active_tab].document
	position_bounds, language_bounds := editor.zed_status_labels(document.position(document.cursor))!
	if x >= position_bounds.x - 6 && x < position_bounds.x + position_bounds.width + 6 {
		editor.run_command(.go_to_line)!
		return true
	}
	if x >= language_bounds.x - 6 && x < language_bounds.x + language_bounds.width + 6 {
		editor.begin_language_selector()
		return true
	}
	toolchain_bounds := editor.zed_status_toolchain_bounds(language_bounds)!
	if toolchain_bounds.width > 0 {
		if x >= toolchain_bounds.x - 6 && x < toolchain_bounds.x + toolchain_bounds.width + 6 {
			editor.report('Toolchain selection is not available yet.')
			return true
		}
	}
	for icon in zed_status_icons {
		left := editor.zed_status_icon_x(icon) - 4
		if x < left || x >= left + 22 { continue }
		match icon.button {
			.project { editor.toggle_project() }
			.search { editor.run_command(.find_project)! }
			.diagnostics { editor.report('No problems.') }
			else { editor.report('This panel is not available yet.') }
		}
		return true
	}
	return false
}
