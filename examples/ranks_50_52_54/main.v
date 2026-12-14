module main

import modules.vim.vimhelix
import modules.platform.macos.macoswindow
import modules.agent.threadmetadatastore

fn main() {
	$if !ownership ? {
		$compile_error('ranks 50, 52 and 54 require V -ownership')
	}
	println(vimhelix.example_summary())
	println(macoswindow.example_summary())
	println(threadmetadatastore.example_summary())
}
