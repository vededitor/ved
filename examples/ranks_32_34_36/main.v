// SPDX-License-Identifier: GPL-3.0-or-later
module main

import bedrock
import zetaprompt
import blockmap

fn main() {
	$if !ownership ? {
		$compile_error('Build this example with V -ownership; see scripts/build_ranks_32_34_36.sh')
	}
	println(bedrock.example_summary())
	println(zetaprompt.example_summary())
	println(blockmap.example_summary())
}
