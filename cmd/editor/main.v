// SPDX-License-Identifier: GPL-3.0-or-later
// The interactive executable is deliberately separate from the repository's
// console demonstration of independently translated modules.
module main

import modules.application.editorapp
import modules.application.editorhost
import modules.platform.native.editorplatform
import modules.application.editorui
import os

fn main() {
	start() or {
		eprintln('Zed V: ' + err.msg())
		exit(1)
	}
}

fn start() ! {
	$if !ownership ? {
		$compile_error('Build Zed V with -ownership; see scripts/build_editor.sh')
	}
	mut paths := []string{}
	mut render_path := ''.to_owned()
	mut render_scale := 1.0
	mut index := 1
	for index < os.args.len {
		argument := os.args[index]
		if argument in ['--help', '-h'] {
			help := 'Usage: zed-editor [path ...]\n       zed-editor --render output.png [--render-scale 2] [path ...]\n\n' +
				'Shortcuts: Ctrl+O open file or folder, Ctrl+Shift+E focus or hide the project,\n' +
				'Ctrl+Shift+P opens the Command Palette.\n' +
				'Ctrl+Shift+F10 opens the editor context menu.\n' +
				'Ctrl+P find file, Ctrl+N new, Ctrl+S save, Ctrl+Shift+S save as,\n' +
				'Ctrl+Z undo, Ctrl+Shift+Z redo, Ctrl+A select all, Ctrl+C/X/V clipboard,\n' +
				'Ctrl+Alt+V pastes above the current or first selected line.\n' +
				'Ctrl+F find, Ctrl+G next match, Ctrl+Shift+G previous, Ctrl+H replace,\n' +
				'Ctrl+E uses the selected text or current word for Find.\n' +
				'Ctrl+Alt+G finds the next occurrence of the selection. Add Shift to go back.\n' +
				'In search prompts, Ctrl+Shift+W toggles Whole Word and Ctrl+Shift+C toggles Match Case.\n' +
				'Ctrl+Shift+F find in the project.\n' +
				'Ctrl+L goes to a line, line:column, first-last range, or relative offset. Open a file at a position with path:line[:column].\n' +
				'Open a file and select lines with path:first-last.\n' +
				'Local file:// URLs can also open existing files and folders.\n' +
				'Add #L7 to jump to a line or #L7-L9 to select a range.\n' +
				'Ctrl+Alt+[ goes back and Ctrl+Alt+] goes forward through caret history.\n' +
				'Ctrl+Up/Down moves by paragraph. Add Shift to select.\n' +
				'Ctrl+Alt+Left/Right moves by subword. Add Shift to select.\n' +
				'Ctrl+Shift+L changes line endings (LF or CRLF).\n' +
				'Ctrl+Alt+Z toggles soft wrap in the current tab.\n' +
				'Ctrl+Shift+\\ jumps to the matching bracket.\n' +
				'Ctrl+Shift+R reloads the current file from disk.\n' +
				'Ctrl+W close tab, Ctrl+Q quit. Ctrl-Tab and Ctrl-Shift-Tab switch tabs.\n' +
				'Ctrl+Alt+P switches to the last active tab.\n' +
				'Ctrl+1 through Ctrl+8 select tabs by position. Ctrl+9 selects the last tab.\n' +
				'Ctrl+Shift+T reopens a closed file tab.\n' +
				'Enter keeps indentation. Tab indents selected lines. Shift+Tab outdents.\n' +
				'Ctrl+] indents the current or selected lines, and Ctrl+[ outdents them.\n' +
				'Ctrl+Enter inserts a line below. Ctrl+Shift+Enter inserts one above.\n' +
				'Alt+Up/Down moves lines. Alt+Shift+Up/Down duplicates lines.\n' +
				'Ctrl+Shift+K deletes lines. Ctrl+J joins lines.\n' +
				'Ctrl+Shift+J joins lines without inserting a space.\n' +
				'Ctrl+I selects whole lines. Repeat to extend the selection.\n' +
				'Ctrl+/ toggles line comments.\n' +
				'Ctrl+Plus and Ctrl+Minus change the editor font size. Ctrl+0 resets it.\n' +
				'Prompt fields accept a path or text; Enter confirms, Esc cancels.'
			alt_key := $if macos { 'Option' } $else { 'Alt' }
			println(help.replace_each(['Ctrl+', editorplatform.shortcut_modifier() + '+', 'Alt+', alt_key + '+']))
			$if macos {
				println('Cmd+O uses the macOS Open panel. Use Open or Create by Path in the Command Palette to type a path.')
				println('Use the physical Ctrl+G shortcut to open Go to Line.')
			}
			word_key := $if macos { 'Option' } $else { 'Ctrl' }
			println('${word_key}+Left/Right moves by word. Add Shift to select.\n' +
				'${word_key}+Backspace/Delete deletes by word.')
			return
		}
		if argument == '--version' {
			release := $env('ZED_EDITOR_VERSION')
			version := if release == '' { '0.1.0' } else { release }
			println('zed-editor ${version} (V ownership mode)')
			return
		}
		if argument == '--render' {
			index++
			if index >= os.args.len { return error('--render requires a PNG output path.') }
			render_path = os.args[index].clone()
		} else if argument == '--render-scale' {
			index++
			if index >= os.args.len { return error('--render-scale requires a backing scale from 1 to 4.') }
			render_scale = os.args[index].f64()
			if render_scale < 1 || render_scale > 4 { return error('--render-scale requires a backing scale from 1 to 4.') }
		} else if argument.starts_with('-') {
			return error('Unknown option: ' + argument)
		} else {
			paths << argument.clone()
		}
		index++
	}
	// Like Zed, folders only choose the project: the first file starts the
	// window, so a folder and a file open one tab, not an extra Untitled one.
	mut first_file := -1
	mut first := editorapp.OpenTarget{}
	for path_index, argument_path in paths {
		target := editorapp.resolve_open_target(&argument_path)!
		if !target.directory {
			first_file = path_index
			first = target
			break
		}
	}
	first_is_file := first_file >= 0
	document := if first_is_file {
		if first.allows_new_file() {
			editorapp.open_or_new_document(first.path.clone())!
		} else {
			editorapp.open_document(first.path.clone())!
		}
	} else {
		editorapp.new_untitled()
	}
	// UI2 owns the interactive window. --render keeps an offscreen raster.
	mut window := if render_path.len > 0 {
		editorplatform.headless(1000, 700)!
	} else {
		editorplatform.hosted(1000, 700, editorhost.services())!
	}
	if render_scale != 1 { window.set_scale(render_scale)! }
	mut editor := editorui.new_editor(document, window, 1000, 700)!
	if location := first.location { editor.open_at_location(location) }
	for path_index in 0 .. paths.len {
		if path_index != first_file { editor.open_path(paths[path_index].clone())! }
	}
	// Opening a folder focuses its project panel. As in Zed, a file argument
	// keeps the keyboard in the document.
	if first_is_file { editor.focus_document() }
	if render_path.len > 0 {
		editor.frame()!
		editor.window.save_png(&render_path)!
		println('Rendered ' + render_path)
		return
	}
	editorhost.run(editor)!
}
