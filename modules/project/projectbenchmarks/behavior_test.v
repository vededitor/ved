// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module projectbenchmarks

import modules.project.projectsearchquery as search
import time

struct Fixture {
mut:
	events []SearchEvent
	calls []string
	lines []string
	clock int
	index int
	fail_scan bool
}

fn (mut f Fixture) askpass(socket &string) ! { f.calls << socket.clone() }
fn (mut f Fixture) open_local(trust bool) ! {
	assert !trust
	f.calls << 'local'
}
fn (mut f Fixture) open_remote(target &string, _ BenchmarkRemoteClient) ! {
	f.calls << target.clone()
}
fn (mut f Fixture) begin_worktree(path &string, visible bool) ! {
	assert visible
	f.calls << path.clone()
}
fn (mut f Fixture) join_worktrees(_ bool) ![]Worktree {
	f.calls << 'join'
	return [Worktree{ local: true }, Worktree{ id: 1 }]
}
fn (mut f Fixture) scan_complete(_ Worktree) ! {
	f.calls << 'scan'
	if f.fail_scan { return error('scan failed') }
}
fn (mut f Fixture) wait(duration time.Duration) {
	assert duration == 10 * time.second
	f.calls << 'wait'
}
fn (mut f Fixture) now() time.Duration {
	f.clock++
	return f.clock * time.millisecond
}
fn (mut f Fixture) start_search(query search.SearchQuery) ! {
	assert *query.as_str() == 'cat'
	f.calls << 'search'
}
fn (mut f Fixture) receive() !SearchEvent {
	if f.index == f.events.len { return SearchEvent{kind: .closed} }
	f.index++
	return f.events[f.index - 1]
}
fn (mut f Fixture) write_line(line string) { f.lines << line }
fn (mut f Fixture) drop_project() { f.calls << 'drop' }
fn (mut f Fixture) quit() { f.calls << 'quit' }

fn test_parse_and_compile() {
	argv := ['a', '-q', 'c[a]t', '-r', '--case-sensitive', '--whole-word', '--include-ignored', '--', '-b']
	args := parse_args(&argv)!
	assert args.worktrees == ['a', '-b']
	query := args.search_query()!
	assert query.is_regex() && query.include_ignored() && !query.one_match_per_line
	text := 'Cat cat cats cat'
	assert query.search_str(&text).len == 2
	literal := ['--query=c[a]t']
	plain := parse_args(&literal)!.search_query()!
	assert !plain.is_regex() && plain.search_str(&text).len == 0
	for bad in [['-q'], ['--ssh', '--regex'], ['--unknown'], ['-qcat', '--query=dog'], ['-r', '--regex']] {
		if _ := parse_args(&bad) { assert false }
	}
}

fn test_project_lifetime_and_first_delivery() {
	mut host := Fixture{ events: [
		SearchEvent{kind: .waiting_for_scan}, SearchEvent{kind: .searching},
		SearchEvent{ranges: 2}, SearchEvent{ranges: 3}, SearchEvent{kind: .limit_reached},
		SearchEvent{ranges: 99},
	] }
	argv := ['-qcat', 'one', 'two']
	report := main_benchmark(&argv, mut host)!
	assert host.calls == ['local', 'one', 'two', 'join', 'scan', 'wait', 'search', 'drop', 'quit']
	assert host.index == 5
	assert report.first_match? == time.millisecond
	assert report.elapsed == 2 * time.millisecond
	assert report.matched_files == 2 && report.matched_chunks == 5
	assert host.lines.last().ends_with('Matched 2 files and 5 excerpts')
}

fn test_remote_and_empty_receiver() {
	mut host := Fixture{}
	argv := ['--ssh=dev', '-q', 'cat']
	report := main_benchmark(&argv, mut host)!
	assert report.first_match == none
	assert report.matched_files == 0 && report.matched_chunks == 0
	assert host.calls[0] == 'dev'
	assert host.clock == 2
}

fn test_early_exit_and_cleanup() {
	mut host := Fixture{}
	for bad in [['worktree'], ['-q', '[', '--regex']] {
		if _ := main_benchmark(&bad, mut host) { assert false }
	}
	assert host.calls.len == 0
	socket := ['--askpass', 'test-socket']
	main_benchmark(&socket, mut host)!
	assert host.calls == ['test-socket']
	mut failed := Fixture{fail_scan: true}
	argv := ['-qcat']
	if _ := main_benchmark(&argv, mut failed) { assert false } else { assert err.msg() == 'scan failed' }
	assert failed.calls == ['local', 'join', 'scan', 'drop', 'quit']
}

fn test_local_files() {
	mut host := LocalHost{}
	argv := ['--case-sensitive', '-q', 'pub struct BenchmarkRemoteClient', @VMODROOT + '/modules/project/projectbenchmarks/benchmark.v']
	report := main_benchmark(&argv, mut host)!
	assert report.matched_files == 1 && report.matched_chunks == 1
}
