// SPDX-License-Identifier: GPL-3.0-or-later
module main

import utilpaths
import vimcommand
import waylandclient

fn main() {
	$if !ownership ? {
		$compile_error('ranks 68, 70 and 72 require V -ownership')
	}
	println(utilpaths.example_summary())
	println(vimcommand.example_summary())
	println(waylandclient.example_summary())
}
