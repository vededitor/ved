module main

import modules.editor.editoritems
import modules.project.recentprojects
import modules.editor.editorinput

fn main() {
	assert editoritems.entry_label_color(true) == .default_color
	assert editoritems.entry_git_aware_label_color(editoritems.GitSummary{ conflict: 1 },
		false, true) == .conflict
	println('Editor items: active and conflicting tab label decisions passed')

	path := '/home/me/zed'.to_owned()
	highlights := recentprojects.highlights_for_path(&path, .unix, &[9, 10], 0)
	assert highlights.name.text == 'zed'
	assert highlights.name.highlight_positions == [0, 1]
	println('Recent projects: borrowed path and filename highlights passed')

	snapshot := editorinput.Snapshot{ text: 'a😀b' }
	assert snapshot.utf16_offset(5) == 3
	println('Editor input: UTF-8 to UTF-16 position conversion passed')
}
