module main

import modules.application.autoupdate
import modules.agent.greptool
import modules.sandbox.sandboxendtoend
import modules.vim.vimsurround
import modules.agent.writefiletool

// Link every production declaration from the four completed ports and the
// explicitly partial sandbox harness. Native platform adapters are exercised
// by each module's focused lifetime tests; this executable uses pure APIs.
fn main() {
	installed := autoupdate.parse_version('1.2.3'.to_owned()) or { panic(err) }
	fetched := autoupdate.parse_version('1.2.4'.to_owned()) or { panic(err) }
	assert installed.compare(&fetched) < 0
	assert installed.str() == '1.2.3'

	alias := 'b'.to_owned()
	pair := vimsurround.bracket_pair_for_str_vim(&alias)
	assert pair.start == '(' && pair.end == ')'
	assert alias == 'b'

	source := '{"regex":"needle"}'.to_owned()
	query := greptool.decode_input(&source) or { panic(err) }
	assert query.regex == 'needle'
	assert query.page() == 1
	assert query.context_lines == greptool.default_context_lines()

	assert writefiletool.supports_input_streaming()

	path := sandboxendtoend.relative_path('project/source.v'.to_owned()) or { panic(err) }
	assert *path.text() == 'project/source.v'
	assert path.str() == 'project/source.v'

	println('Four complete ports and the explicitly partial harness linked successfully.')
}
