// SPDX-License-Identifier: GPL-3.0-or-later
module main

import buffersearch
import vimmotion
import openaicompletion

fn main() {
	$if !ownership ? {
		$compile_error('Build this example with V -ownership; see scripts/build_ranks_44_46_48.sh')
	}
	println(buffersearch.example_summary())
	println(vimmotion.example_summary())
	println(openaicompletion.example_summary())
}
