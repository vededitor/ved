// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.terminal.terminalpanel
import modules.gpui.randomizedelementtree
import modules.project.remoteservers

fn main() {
	$if !ownership ? {
		$compile_error('This example requires V -ownership')
	}
	println(terminalpanel.example_summary())
	println(randomizedelementtree.example_summary())
	println(remoteservers.example_summary())
}
