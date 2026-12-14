// SPDX-License-Identifier: GPL-3.0-or-later
module findpathtool

import modules.project.lsplogstore as native
import sync.arc
import modules.foundation.utilpaths

fn release(_ u64) {}

struct Receiver {
	input Input
	fail bool
mut:
	delay bool
}

fn (mut receiver Receiver) poll_input() !InputPoll {
	if receiver.fail { return error('input closed') }
	if receiver.delay {
		receiver.delay = false
		return InputPoll{}
	}
	return InputPoll{state: .ready, values: [receiver.input.clone()]}
}

fn compile_pattern(_ &utilpaths.NativeLease, pattern &string, escape bool) !arc.Arc[utilpaths.NativeLease] {
	if *pattern == '[' { return error('unclosed class') }
	id := match *pattern {
		'*' { u64(1) }
		'root/**/car*' { u64(2) }
		'**/car*' { u64(3) }
		'**/*.rs' {
			assert !escape
			u64(4)
		}
		else { u64(5) }
	}
	return arc.new(utilpaths.NativeLease{id: id})
}

fn combine_patterns(_ &utilpaths.NativeLease, globs &[]utilpaths.CompiledGlob) !arc.Arc[utilpaths.NativeLease] {
	assert globs.len == 1
	return globs[0].owner.clone()
}

fn matches(_ &utilpaths.NativeLease, set &utilpaths.NativeLease, path &utilpaths.Path) bool {
	return match set.id {
		1 { true }
		2 { path.raw.starts_with('root/') && path.raw.contains('/car') }
		3 { path.raw.contains('/car') }
		4 { path.raw == r'win\src\lib.rs' }
		else { false }
	}
}

struct Fixture {
	trees []Snapshot
	style utilpaths.PathStyle
mut:
	waiting bool
	cancelled bool
	fail bool
	starts int
	updates int
	paths []string
	title string
	links []ResourceLink
}

fn (mut host Fixture) path_style(project &native.Entity) utilpaths.PathStyle {
	assert project.id() == 1
	return host.style
}

fn (mut host Fixture) glob_service() utilpaths.GlobService {
	return utilpaths.GlobService{
		owner: arc.new(utilpaths.NativeLease{})
		hooks: utilpaths.GlobHooks{compile: compile_pattern, combine: combine_patterns, matches: matches}
	}
}

fn (mut host Fixture) snapshots(_ &native.Entity) []Snapshot {
	host.starts++
	return host.trees.clone()
}

fn (mut host Fixture) background_spawn(job SearchJob) native.Entity {
	host.paths = job.execute()
	return native.new_entity(3, release)
}

fn (mut host Fixture) poll_search(request &native.Entity) !SearchPoll {
	assert request.id() == 3
	if host.fail { return error('background failed') }
	if host.waiting { return SearchPoll{} }
	return SearchPoll{state: .ready, paths: host.paths.clone()}
}

fn (mut host Fixture) cancelled_by_user(stream &native.Entity) bool {
	assert stream.id() == 2
	return host.cancelled
}

fn (mut host Fixture) file_uri(absolute &string) string {
	return 'file://' + absolute.replace(' ', '%20')
}

fn (mut host Fixture) update_fields(stream &native.Entity, title string, links []ResourceLink) {
	assert stream.id() == 2
	host.updates++
	host.title = title
	host.links = links
}

fn start_task(receiver Receiver) Task {
	return run(arc.new(new(native.new_entity(1, release))), receiver, native.new_entity(2, release))
}

fn expect_poll(mut task Task, mut host Fixture, expected PollState) {
	actual := task.poll(mut host)
	if actual != expected { panic('expected ${expected}, got ${actual}') }
}

fn content(task &Task) string {
	value := task.output() or { panic('pending') }
	return model_content(value)
}

fn test_upstream_rooted_and_recursive_patterns() {
	tool := new(native.new_entity(1, release))
	assert name == 'find_path' && kind() == .search
	assert tool.initial_title(none) == 'Find paths'
	assert tool.initial_title(Input{glob: '*.rs'}) == 'Find paths matching “`*.rs`”'
	for glob in ['root/**/car*', '**/car*'] {
		mut host := Fixture{trees: [Snapshot{root_name: 'root', entries: [
			Entry{'apple/banana/carrot', '/root/apple/banana/carrot'},
			Entry{'apple/bandana/carbonara', '/root/apple/bandana/carbonara'},
			Entry{'apple/endive', '/root/apple/endive'},
		]}]}
		mut task := start_task(Receiver{input: Input{glob: glob.clone()}})
		expect_poll(mut task, mut host, .ready)
		assert content(&task) == 'Found 2 total matches.\n/root/apple/banana/carrot\n/root/apple/bandana/carbonara'
		assert host.title == '2 matches' && host.links.len == 2
		assert host.links[1].uri == 'file:///root/apple/bandana/carbonara'
		expect_poll(mut task, mut host, .ready)
		assert host.updates == 1
	}
}

fn test_empty_glob_multiple_worktrees_and_clamped_offsets() {
	mut entries := []Entry{}
	for i in 0 .. 50 { entries << Entry{'file${i}', '/z/file${i}'} }
	mut host := Fixture{trees: [Snapshot{'z', entries}, Snapshot{'a', [Entry{'a b', '/a/a b'}]}]}
	mut first := start_task(Receiver{})
	expect_poll(mut first, mut host, .ready)
	assert host.title == '50 matches' && host.links.len == 50
	assert content(&first).starts_with('Found 51 total matches.\nShowing results 1-50')
	assert content(&first).ends_with('/z/file49')
	mut last := start_task(Receiver{input: Input{offset: 50}})
	expect_poll(mut last, mut host, .ready)
	assert host.title == '1 match' && host.links[0].uri == 'file:///a/a%20b'
	assert content(&last) == "Found 51 total matches.\nShowing results 51-51 (provide 'offset' parameter for more results):\n/a/a b"
	mut beyond := start_task(Receiver{input: Input{offset: ~u64(0)}})
	expect_poll(mut beyond, mut host, .ready)
	assert host.links.len == 0 && host.title == 'No matches'
	assert content(&beyond) == 'No matches found'
}

fn test_windows_match_and_absolute_output() {
	mut host := Fixture{style: .windows, trees: [Snapshot{'win', [Entry{'src/lib.rs', r'C:\win\src\lib.rs'}]}]}
	mut task := start_task(Receiver{input: Input{glob: '**/*.rs'}})
	expect_poll(mut task, mut host, .ready)
	assert host.links[0].name == r'C:\win\src\lib.rs'
}

fn test_pending_and_cancellation_release_request_without_publishing() {
	mut host := Fixture{waiting: true}
	mut task := start_task(Receiver{delay: true})
	expect_poll(mut task, mut host, .pending)
	assert host.starts == 0
	expect_poll(mut task, mut host, .pending)
	assert host.starts == 1
	host.cancelled = true
	expect_poll(mut task, mut host, .ready)
	assert task.request.len == 0 && task.stream.len == 0
	assert content(&task) == 'Path search cancelled by user'
	assert host.updates == 0 && host.starts == 1
}

fn test_input_glob_and_search_errors() {
	mut host := Fixture{}
	mut closed := start_task(Receiver{fail: true})
	expect_poll(mut closed, mut host, .ready)
	assert content(&closed) == 'input closed'
	mut invalid := start_task(Receiver{input: Input{glob: '['}})
	expect_poll(mut invalid, mut host, .ready)
	assert content(&invalid) == 'Invalid glob: unclosed class'
	assert host.starts == 0
	host.fail = true
	mut failed := start_task(Receiver{})
	expect_poll(mut failed, mut host, .ready)
	assert content(&failed) == 'background failed'
	assert host.starts == 1 && host.updates == 0
}

fn test_pending_search_resumes_without_restarting_or_reordering_worktrees() {
	mut host := Fixture{
		waiting: true
		trees: [
			Snapshot{'z', [Entry{'carrot', '/z/carrot'}]},
			Snapshot{'a', [Entry{'carrot', '/a/carrot'}]},
		]
	}
	mut task := start_task(Receiver{input: Input{glob: '**/car*'}})
	expect_poll(mut task, mut host, .pending)
	request := task.request[0].downgrade()
	assert host.updates == 0
	host.waiting = false
	expect_poll(mut task, mut host, .ready)
	assert host.starts == 1 && host.updates == 1
	assert content(&task) == 'Found 2 total matches.\n/z/carrot\n/a/carrot'
	assert request.upgrade() == none
	task.cancel()
	assert content(&task).starts_with('Found 2')
}

fn test_single_full_page_has_no_pagination_hint() {
	mut entries := []Entry{}
	for i in 0 .. 50 { entries << Entry{'f${i}', '/repo/f${i}'} }
	mut host := Fixture{trees: [Snapshot{'repo', entries}]}
	mut task := start_task(Receiver{})
	expect_poll(mut task, mut host, .ready)
	assert host.links.len == 50
	assert content(&task).starts_with('Found 50 total matches.\n/repo/f0')
}
