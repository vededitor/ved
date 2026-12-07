// SPDX-License-Identifier: GPL-3.0-or-later
// The interactive executable is deliberately separate from the repository's
// console demonstration of independently translated modules.
module main

import editorapp
import editorplatform
import editorui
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
	mut path := ''.to_owned()
	mut render_path := ''.to_owned()
	mut index := 1
	for index < os.args.len {
		argument := os.args[index]
		if argument in ['--help', '-h'] {
			help := 'Usage: zed-editor [file]\n       zed-editor --render output.png [file]\n\n' +
				'Shortcuts: Ctrl+O open, Ctrl+N new, Ctrl+S save, Ctrl+Shift+S save as,\n' +
				'Ctrl+Z undo, Ctrl+Shift+Z redo, Ctrl+A select all, Ctrl+C/X/V clipboard,\n' +
				'Ctrl+F find, Ctrl+G next match, Ctrl+Shift+G previous, Ctrl+H replace,\n' +
				'Ctrl+Q quit. Prompt fields accept a path or text; Enter confirms, Esc cancels.'
			println(help.replace('Ctrl+', editorplatform.shortcut_modifier() + '+'))
			return
		}
		if argument == '--version' {
			println('zed-editor 0.1.0 (V ownership mode)')
			return
		}
		if argument == '--render' {
			index++
			if index >= os.args.len { return error('--render requires a PNG output path.') }
			render_path = os.args[index].clone()
		} else if argument.starts_with('-') {
			return error('Unknown option: ' + argument)
		} else if path.len == 0 {
			path = argument.clone()
		} else {
			return error('This editor opens one document per process.')
		}
		index++
	}
	mut document := if path.len > 0 && os.exists(path) {
		editorapp.open_document(path.clone())!
	} else {
		editorapp.new_untitled()
	}
	if path.len > 0 && !os.exists(path) { document.path = os.abs_path(path) }
	if render_path.len > 0 {
		window := editorplatform.headless(1000, 700)!
		mut editor := editorui.new_editor(document, window, 1000, 700)!
		editor.frame()!
		editor.window.save_png(&render_path)!
		println('Rendered ' + render_path)
		return
	}
	window := editorplatform.open('Zed V'.to_owned(), 1000, 700)!
	mut editor := editorui.new_editor(document, window, 1000, 700)!
	editor.run()!
}
