// SPDX-License-Identifier: GPL-3.0-or-later
module main

import os
import modules.text.ropebenchmark

// Run the standard size pairs by default. Pass "append many" explicitly for
// the two long-running stress cases, or a case name prefix to select a subset.
fn main() {
	filter := if os.args.len > 1 { os.args[1].clone() } else { ''.to_owned() }
	iterations := if os.args.len > 2 { os.args[2].int() } else { 1 }
	if iterations <= 0 || os.args.len > 3 {
		eprintln('usage: ropebenchmark [case-prefix [positive-iterations]]')
		exit(1)
	}
	simple := os.getenv('SIMPLE_TEXT') != ''
	mut matched := false
	for benchmark in ropebenchmark.rope_benchmarks() {
		name := benchmark.name()
		if filter == '' && name.starts_with('append many/') { continue }
		if !name.starts_with(filter) { continue }
		matched = true
		result := benchmark.measure(iterations, simple)
		ns := f64(result.elapsed_ns) / iterations
		rate := if ns > 0 { benchmark.size * 1.0e9 / ns / 1048576.0 } else { 0.0 }
		println('${name} ${ns:.0f} ns/iter ${rate:.2f} MiB/s checksum=${result.checksum}')
	}
	if !matched {
		eprintln('No rope benchmark matched "${filter}"')
		exit(1)
	}
}
