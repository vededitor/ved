// SPDX-License-Identifier: GPL-3.0-or-later
module main

import x11client
import editfiletool
import terminalelement

fn main() {
	$if !ownership ? {
		$compile_error('This example requires V -ownership')
	}
	println(x11client.example_summary())
	println(editfiletool.example_summary())
	println(terminalelement.example_summary())
}
