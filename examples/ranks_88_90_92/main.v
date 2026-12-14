module main

import modules.project.debuggersession
import modules.editor.editorgit
import modules.editor.semantictokens

fn main() {
	println(debuggersession.example_summary())
	println(editorgit.example_summary())
	println(semantictokens.example_summary())
}
