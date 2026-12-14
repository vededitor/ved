// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.storage.zedfs
import modules.agent.edit_prediction.editprediction
import modules.terminal.terminalview

fn main() {
	$if !ownership ? {
		$compile_error('ranks 62, 64 and 66 require V -ownership')
	}
	println(zedfs.example_summary())
	println(editprediction.example_summary())
	println(terminalview.example_summary())
}
