// SPDX-License-Identifier: GPL-3.0-or-later
module main

import languagebuffer
import lspcommand
import editorsplit

fn main() {
	$if !ownership ? {
		$compile_error('Build this example with V -ownership; see scripts/build_ranks_38_40_42.sh')
	}
	println(languagebuffer.example_summary())
	println(lspcommand.example_summary())
	println(editorsplit.example_summary())
}
