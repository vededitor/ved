// SPDX-License-Identifier: GPL-3.0-or-later
module main

import zedfs
import editprediction
import terminalview

fn main() {
	$if !ownership ? {
		$compile_error('ranks 62, 64 and 66 require V -ownership')
	}
	println(zedfs.example_summary())
	println(editprediction.example_summary())
	println(terminalview.example_summary())
}
