// SPDX-License-Identifier: Apache-2.0
module main

import appkitfieldexample as field

fn main() {
	$if macos {
		run_native() or {
			eprintln(err)
			exit(1)
		}
	} $else {
		field.main_other()
	}
}
