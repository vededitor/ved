// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.agent.editfiletool

fn main() {
	println(editfiletool.example_summary())
	text := '{"path":"backend/src/main.rs","edits":[{"old_text":"old","new_text":"new"}]}'
	input := editfiletool.input_deserialize(&text) or { panic(err) }
	assert input.path == 'backend/src/main.rs'
	assert input.edits.len == 1
	assert editfiletool.supports_input_streaming()
	assert editfiletool.kind() == .edit
}
