module main

import modules.agent.terminaltool
import modules.language.languages.pythonlang
import modules.vim.vimobject

fn main() {
	println(terminaltool.example_summary())
	println(pythonlang.example_summary())
	println(vimobject.example_summary())
}
