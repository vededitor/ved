module main

import modules.project.recentprojects

fn main() {
	text := '/home/me/zed'.to_owned()
	highlights := recentprojects.highlights_for_path(&text, .unix, &[9, 10], 0)
	assert highlights.name.text == 'zed'
	assert highlights.name.highlight_positions == [0, 1]
	println('recentprojects: native adapters are explicit; path highlight example passed')
}
