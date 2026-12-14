// SPDX-License-Identifier: GPL-3.0-or-later
module projectbenchmarks

import encoding.utf8
import os
import modules.project.projectsearchcore
import modules.project.projectsearchquery as search
import time

// Standalone local adapter. Only file discovery uses rg. The timed section
// reads buffers and runs the same query implementation as the project port.
pub struct LocalHost {
mut:
	roots []string
	paths []string
	cursor int
	query search.SearchQuery
	files int
	ranges int
	timer time.StopWatch
}

fn (mut _ LocalHost) askpass(_ &string) ! {
	return error('--askpass requires an SSH host')
}

fn (mut _ LocalHost) open_remote(_ &string, _ BenchmarkRemoteClient) ! {
	return error('--ssh requires a remote project host')
}

fn (mut h LocalHost) open_local(_ bool) ! {
	h.timer = time.new_stopwatch()
}

fn (mut h LocalHost) begin_worktree(path &string, _ bool) ! {
	if !os.exists(path.clone()) { return error('worktree does not exist: ' + *path) }
	h.roots << os.real_path(path.clone())
}

fn (mut h LocalHost) join_worktrees(include_ignored bool) ![]Worktree {
	mut trees := []Worktree{}
	for i, _ in h.roots { trees << Worktree{ id: i, local: true } }
	if trees.len == 0 { return trees }
	mut args := ['--no-config', '--files', '--null', '--hidden', '--glob', '!.git']
	if include_ignored { args << '--no-ignore' }
	args << '--'
	args << h.roots.clone()
	mut process := os.new_process(os.find_abs_path_of_executable('rg')!)
	process.set_args(args)
	process.set_redirect_stdio_merged()
	process.run()
	defer { process.close() }
	output := process.stdout_slurp()
	process.wait()
	if process.code != 0 && !(process.code == 1 && output.len == 0) {
		return error('worktree enumeration failed (rg exit ' + process.code.str() + ')')
	}
	for path in output.split('\x00') {
		if path.len > 0 { h.paths << path.clone() }
	}
	return trees
}

// Enumeration completes synchronously before join_worktrees returns.
fn (mut _ LocalHost) scan_complete(_ Worktree) ! {}
fn (mut _ LocalHost) wait(duration time.Duration) { time.sleep(duration) }
fn (mut h LocalHost) now() time.Duration { return h.timer.elapsed() }

fn (mut h LocalHost) start_search(query search.SearchQuery) ! {
	h.query = query
}

fn (mut h LocalHost) receive() !SearchEvent {
	for h.cursor < h.paths.len {
		path := h.paths[h.cursor].clone()
		h.cursor++
		if !os.is_file(path) { continue }
		text := os.read_file(path)!
		if text.contains_u8(0) || !utf8.validate_str(text) { continue }
		count := h.query.search_str(&text).len
		if count == 0 { continue }
		if h.files > projectsearchcore.max_search_result_files || h.ranges > projectsearchcore.max_search_result_ranges {
			return SearchEvent{ kind: .limit_reached }
		}
		h.files++
		h.ranges += count
		return SearchEvent{ kind: .buffer, ranges: count }
	}
	return SearchEvent{ kind: .closed }
}

fn (mut _ LocalHost) write_line(line string) { println(line) }
fn (mut h LocalHost) drop_project() { h = LocalHost{} }
fn (mut _ LocalHost) quit() {}
