// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.platform.macos.gpuiapplebuild
import os

fn main() {
	$if macos || ios {
		build := gpuiapplebuild.Build{
			manifest: os.getenv('CARGO_MANIFEST_DIR')
			out: os.getenv('OUT_DIR')
		}
		build.run(os.getenv_opt('CARGO_FEATURE_RUNTIME_SHADERS') != none) or {
			println('cargo::error=${err.msg()}')
			exit(1)
		}
	}
}
