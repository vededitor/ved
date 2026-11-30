// SPDX-License-Identifier: GPL-3.0-or-later
module terminalview

pub fn example_summary() string {
	viewport := viewport_line_for_point(Point{ line: -3, column: 8 }, 8) or { 0 }
	query := 'a.b'
	literal := escape_regex(&query)
	rerun := terminal_rerun_override('build')
	return 'terminalview: viewport line ${viewport}; literal ${literal}; rerun ${rerun.task_id[0]} in existing terminal'
}
