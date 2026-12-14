// SPDX-License-Identifier: Apache-2.0
module main

fn main() {
	$if macos {
		run_native() or {
			eprintln(err)
			exit(1)
		}
	} $else {
		eprintln('This focus-visible example host requires macOS.')
	}
}
