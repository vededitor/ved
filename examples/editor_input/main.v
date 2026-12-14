module main

import modules.editor.editorinput

fn main() {
	s := editorinput.Snapshot{ text: 'a😀b' }
	assert s.utf16_offset(5) == 3
	println('editorinput ownership compile')
}
