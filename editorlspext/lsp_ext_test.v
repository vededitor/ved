// vtest vflags: -ownership
module editorlspext

import sync.arc

struct FakeHost {
mut:
	buffers        map[u64]arc.Arc[Buffer]
	runnables      map[u64][]Runnable
	visited        []u64
	requests       []u64
	request_errors []string
	positions      []Anchor
	clock          u64
	request_cost   u64
	timeouts       int
	context_seen   bool
	fail_buffer    u64
}

fn fake_host() FakeHost {
	mut host := FakeHost{}
	host.buffers[1] = arc.new(Buffer{id: 1, language_name: 'Rust'})
	host.buffers[2] = arc.new(Buffer{id: 2, language_name: 'Rust'})
	host.buffers[3] = arc.new(Buffer{id: 3, language_name: 'C'})
	host.runnables[1] = [Runnable{payload: 'first', location: LocationLink{uri: 'file:///1'}}]
	host.runnables[2] = [Runnable{payload: 'skip'}, Runnable{payload: 'second'}]
	return host
}

fn (_ &FakeHost) anchor_to_buffer_anchor(anchor Anchor) ?Anchor {
	if anchor.buffer_id == 0 { return none }
	return anchor
}
fn (host &FakeHost) buffer_for_id(id u64) ?arc.Arc[Buffer] {
	if buffer := host.buffers[id] { return buffer.clone() }
	return none
}
fn (mut host FakeHost) language_at(buffer &Buffer, anchor Anchor) ?arc.Arc[Language] {
	host.visited << buffer.id
	// The language at one buffer's first selection fails the filter; a second
	// selection in that same buffer must still be skipped by the seen set.
	name := if buffer.id == 1 && anchor.offset == 0 { 'C' } else { 'Rust' }
	return arc.new(Language{name: name})
}
fn (_ &FakeHost) language_server_id(_ &Buffer, name &string) ?u64 {
	if *name == 'rust-analyzer' { return 77 }
	return none
}
fn (_ &FakeHost) worktree_root(_ &Buffer) ?string { return '/project'.to_owned() }
fn (_ &FakeHost) buffer_environment(_ &Buffer, _ u64) ?map[string]string { return none }
fn (host &FakeHost) now_millis() u64 { return host.clock }
fn (_ &FakeHost) source_id_base(kind &TaskSourceKind) string { return '${kind.server_id}:${kind.language_name}' }
fn (mut host FakeHost) request_runnables(buffer arc.Arc[Buffer], _ u64, position ?Anchor, _ u64) ![]Runnable {
	id := buffer.get().id
	host.requests << id
	if anchor := position { host.positions << anchor }
	host.clock += host.request_cost
	if id == host.fail_buffer { return error('server unavailable') }
	if items := host.runnables[id] { return items.clone() }
	return []Runnable{}
}
fn (mut host FakeHost) resolve_task(payload &string, id_base &string, context &TaskContext) ?ResolvedTask {
	host.context_seen = context.cwd == ?string('/project') && context.project_env.len == 0
	if *payload == 'skip' { return none }
	return ResolvedTask{id: '${*id_base}:${*payload}', command: payload.clone()}
}
fn (mut host FakeHost) log_timeout() { host.timeouts++ }
fn (mut host FakeHost) log_request_error(message string) { host.request_errors << message }

fn test_selection_deduplication_filter_and_retained_entities() {
	mut host := fake_host()
	editor := EditorSelection{project_available: true, heads: [Anchor{1, 0}, Anchor{1, 10}, Anchor{2, 99}]}
	result := find_specific_language_server_in_selection(&editor, mut host, fn (language &Language) bool {
		return language.name == 'Rust'
	}, 'rust-analyzer')?
	assert result.position == Anchor{2, 99}
	assert result.language.get().name == 'Rust'
	assert result.server_id == 77 && result.buffer.get().id == 2
	assert host.visited == [u64(1), 2]
	assert result.buffer.strong_count() == 2
	missing := EditorSelection{heads: [Anchor{2, 0}]}
	assert find_specific_language_server_in_selection(&missing, mut host, fn (_ &Language) bool { return true }, 'rust-analyzer') == none
}

fn test_task_grouping_context_fallback_and_resolution_filter() {
	mut host := fake_host()
	sources := [TaskSource{server_name: 'rust-analyzer', buffer_ids: [u64(1), 2, 99]}, TaskSource{server_name: 'absent', buffer_ids: [u64(3)]}]
	groups := lsp_tasks(&sources, ?Anchor(none), mut host)
	assert groups.len == 1 && groups[0].source.server_id == 77
	assert groups[0].tasks.len == 2
	assert groups[0].tasks[0].task.id == '77:Rust:first'
	assert groups[0].tasks[0].location?.uri == 'file:///1'
	assert groups[0].tasks[1].task.command == 'second'
	assert host.context_seen
	assert host.requests == [u64(1), 2]
}

fn test_request_errors_continue_and_position_filters_sources() {
	mut host := fake_host()
	host.fail_buffer = 1
	sources := [TaskSource{server_name: 'rust-analyzer', buffer_ids: [u64(1), 2]}]
	groups := lsp_tasks(&sources, ?Anchor(none), mut host)
	assert groups.len == 1 && groups[0].tasks.len == 1
	assert host.request_errors == ['server unavailable']
	mut positioned := fake_host()
	filtered := lsp_tasks(&sources, ?Anchor(Anchor{2, 31}), mut positioned)
	assert filtered.len == 1 && positioned.requests == [u64(2)]
	assert positioned.positions == [Anchor{2, 31}]
}

fn test_timeout_discards_partial_results_and_missing_host_compiles() {
	mut host := fake_host()
	host.request_cost = 100
	sources := [TaskSource{server_name: 'rust-analyzer', buffer_ids: [u64(1), 2]}]
	assert lsp_tasks(&sources, ?Anchor(none), mut host).len == 0
	assert host.timeouts == 1 && host.requests == [u64(1), 2]
	assert placeholder_tasks(&sources).len == 0
	editor := EditorSelection{project_available: true, heads: [Anchor{1, 0}]}
	assert placeholder_find(&editor, 'missing') == none
}
