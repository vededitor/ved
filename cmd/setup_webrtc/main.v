// SPDX-License-Identifier: GPL-3.0-or-later
module main

import os
import tooling.xtaskwebrtc

fn main() {
	args := os.args[1..].clone()
	if args == ['--help'] || args == ['-h'] {
		println('Usage: setup_webrtc [--force] [--triple TRIPLE] [--no-cargo-config]')
		println('Run inside a Cargo workspace. Updates .gitignore and, by default, ~/.cargo/config.toml.')
		return
	}
	options := xtaskwebrtc.parse_args(&args) or {
		eprintln(err.msg())
		exit(2)
	}
	xtaskwebrtc.run_setup_webrtc(options) or {
		eprintln(err.msg())
		exit(1)
	}
}
