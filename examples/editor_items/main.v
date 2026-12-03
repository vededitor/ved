module main

import editoritems

fn main() {
	assert editoritems.entry_label_color(true) == .default_color
	assert editoritems.entry_git_aware_label_color(editoritems.GitSummary{ conflict: 1 }, false, true) == .conflict
	println('editoritems: ownership-enabled module compiled')
}
