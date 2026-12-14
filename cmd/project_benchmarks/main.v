// SPDX-License-Identifier: GPL-3.0-or-later
module main

import os
import modules.project.projectbenchmarks

fn main() {
	args := os.args[1..].clone()
	if args == ['--help'] || args == ['-h'] {
		println('Usage: project_benchmarks -q QUERY [-r|--regex] [--whole-word] [--case-sensitive] [--include-ignored] [--] WORKTREE...')
		return
	}
	mut host := projectbenchmarks.LocalHost{}
	projectbenchmarks.main_benchmark(&args, mut host) or {
		eprintln(err.msg())
		exit(1)
	}
}
