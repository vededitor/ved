// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.foundation.utilpaths
import modules.vim.vimcommand
import modules.platform.linux.wayland.waylandclient

fn main() {
	$if !ownership ? {
		$compile_error('ranks 68, 70 and 72 require V -ownership')
	}
	println(utilpaths.example_summary())
	println(vimcommand.example_summary())
	println(waylandclient.example_summary())
}
