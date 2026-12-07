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
	mut paths := []string{}
	mut render_path := ''.to_owned()
	mut index := 1
	for index < os.args.len {
		argument := os.args[index]
		if argument in ['--help', '-h'] {
			help := 'Usage: zed-editor [path ...]\n       zed-editor --render output.png [path ...]\n\n' +
				'Shortcuts: Ctrl+O open file or folder, Ctrl+Shift+E focus or hide the project,\n' +
				'Ctrl+P find file, Ctrl+N new, Ctrl+S save, Ctrl+Shift+S save as,\n' +
				'Ctrl+Z undo, Ctrl+Shift+Z redo, Ctrl+A select all, Ctrl+C/X/V clipboard,\n' +
				'Ctrl+F find, Ctrl+G next match, Ctrl+Shift+G previous, Ctrl+H replace,\n' +
				'Ctrl+W close tab, Ctrl+Q quit. Ctrl-Tab and Ctrl-Shift-Tab switch tabs.\n' +
				'Enter keeps indentation. Tab indents selected lines. Shift+Tab outdents.\n' +
				'Prompt fields accept a path or text; Enter confirms, Esc cancels.'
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
		} else {
			paths << argument.clone()
		}
		index++
	}
	first_is_file := paths.len > 0 && !os.is_dir(paths[0])
	document := if first_is_file {
		editorapp.open_or_new_document(paths[0].clone())!
	} else {
		editorapp.new_untitled()
	}
	window := if render_path.len > 0 {
		editorplatform.headless(1000, 700)!
	} else {
		editorplatform.open('Zed V'.to_owned(), 1000, 700)!
	}
	mut editor := editorui.new_editor(document, window, 1000, 700)!
	first_unopened := if first_is_file { 1 } else { 0 }
	for path_index in first_unopened .. paths.len {
		editor.open_path(paths[path_index].clone())!
	}
	if render_path.len > 0 {
		editor.frame()!
		editor.window.save_png(&render_path)!
		println('Rendered ' + render_path)
		return
	}
	editor.run()!
}
