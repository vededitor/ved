// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module terminalpathtarget

import sync.arc

struct Observations {
mut:
	resolved         int
	awaited          int
	opened           int
	spawned_hover    int
	spawned_open     int
	detached         int
	logged           int
	cancelled        int
	resolution_drops int
	opening_drops    int
	host_drops       int
	paths            []string
	directories      []string
	window_id        u64
	last_opened      []OpenTarget
	result           []OpenTarget
	open_ok          bool = true
	open_error       bool
}

struct State implements Owned, Drop {
mut:
	data shared Observations
}

fn (mut state State) drop() {
	lock state.data {
		state.data.paths = []string{}
		state.data.directories = []string{}
		state.data.result = []OpenTarget{}
		state.data.last_opened = []OpenTarget{}
	}
}

struct TestHost implements Owned, Drop {
mut:
	state arc.Arc[State] @[required]
}

fn (mut host TestHost) drop() {
	s := host.state.get()
	lock s.data {
		s.data.host_drops++
	}
	host.state.drop()
}

fn (host &TestHost) resolve_open_target(request ResolveRequest) ResolveTask {
	s := host.state.get()
	assert request.matching == .heuristic
	if raw := request.path.native_working_directory {
		assert raw == [u8(255), 0, 9]
	}
	lock s.data {
		s.data.resolved++
		s.data.paths << request.path.maybe_path.clone()
		if directory := request.path.working_directory { s.data.directories << directory.clone() }
	}
	return resolve_task(TestResolution{ state: host.state.clone(), requests: [request] })
}

fn (host &TestHost) open_resolved_target(request OpenRequest) OpenFuture {
	s := host.state.get()
	lock s.data {
		s.data.opened++
		s.data.last_opened = [request.target.clone()]
	}
	return open_future(TestOpening{ state: host.state.clone(), requests: [request] })
}

fn (host &TestHost) spawn_hover(work HoverWork) HoverTask {
	s := host.state.get()
	lock s.data {
		s.data.spawned_hover++
	}
	return hover_task(TestHoverJoin{ state: host.state.clone(), works: [work] })
}

fn (host &TestHost) spawn_open(window &Window, work OpenWork) OpenTask {
	s := host.state.get()
	lock s.data {
		s.data.spawned_open++
		s.data.window_id = window.id
	}
	return open_task(TestOpenJoin{ state: host.state.clone(), works: [work] })
}

fn (host &TestHost) detach_and_log_err(task OpenTask) {
	s := host.state.get()
	lock s.data {
		s.data.detached++
	}
	_ := wait_open(task) or {
		lock s.data {
			s.data.logged++
		}
		return
	}
}

struct TestResolution implements Owned, Drop {
mut:
	state    arc.Arc[State] @[required]
	requests []ResolveRequest
}

fn (mut operation TestResolution) drop() {
	s := operation.state.get()
	lock s.data {
		s.data.resolution_drops++
	}
	operation.requests = []ResolveRequest{}
	operation.state.drop()
}

fn (mut operation TestResolution) await_target() TargetResult {
	s := operation.state.get()
	lock s.data {
		s.data.awaited++
		mut targets := []OpenTarget{}
		for item in s.data.result { targets << item.clone() }
		return TargetResult{ targets: targets }
	}
}

struct TestOpening implements Owned, Drop {
mut:
	state    arc.Arc[State] @[required]
	requests []OpenRequest
}

fn (mut operation TestOpening) drop() {
	s := operation.state.get()
	lock s.data {
		s.data.opening_drops++
	}
	operation.requests = []OpenRequest{}
	operation.state.drop()
}

fn (mut operation TestOpening) await_opened() !bool {
	s := operation.state.get()
	rlock s.data {
		if s.data.open_error { return error('open failed') }
		return s.data.open_ok
	}
}

struct TestHoverJoin implements Owned, Drop {
mut:
	state arc.Arc[State] @[required]
	works []HoverWork
}

fn (mut join TestHoverJoin) drop() {
	if join.works.len > 0 {
		s := join.state.get()
		lock s.data {
			s.data.cancelled++
		}
	}
	join.works = []HoverWork{}
	join.state.drop()
}

fn (mut join TestHoverJoin) await_done() { run_hover(join.works.pop()) }

struct TestOpenJoin implements Owned, Drop {
mut:
	state arc.Arc[State] @[required]
	works []OpenWork
}

fn (mut join TestOpenJoin) drop() {
	if join.works.len > 0 {
		s := join.state.get()
		lock s.data {
			s.data.cancelled++
		}
	}
	join.works = []OpenWork{}
	join.state.drop()
}

fn (mut join TestOpenJoin) await_result() !TargetResult { return run_open(join.works.pop()) }

fn fixture() arc.Arc[State] { return arc.new(State{ data: Observations{} }) }

fn set_result(state &arc.Arc[State], targets []OpenTarget) {
	s := state.get()
	lock s.data {
		s.data.result = targets
	}
}

fn fixture_target(kind TargetKind) OpenTarget {
	return OpenTarget{
		kind:             kind
		display_path:     '/work/雪.rs'
		project_path:     '雪.rs'
		worktree_id:      42
		is_directory:     true
		native_path:      [
			u8(255),
			0,
			8,
		]
		entry_payload:    [u8(42), 12]
		position_payload: [u8(7), 9, 17, 19]
		line:             u32(7)
		column:           u32(9)
	}
}

fn mark_hover(view &TerminalView) {
	result := TargetResult{ targets: [fixture_target(.path)] }
	view.set_hover(&result, &HoveredWord{ text: 'before' })
}

fn test_hover_resolves_before_spawn_and_preserves_word_and_path_variants() {
	for kind in [TargetKind.path, .worktree] {
		state := fixture()
		set_result(&state, [fixture_target(kind)])
		view := new_terminal()
		workspace := arc.new(Workspace{ id: 1 })
		weak := workspace.downgrade()
		context := new_context(&view, TestHost{ state: state.clone() })
		path := PathLikeTarget{ maybe_path: '雪.rs:7:9', working_directory: '/work', native_working_directory: [
			u8(255),
			0,
			9,
		] }
		word := HoveredWord{ text: '雪.rs:7:9', id: 91, start_line: 2, start_column: 3, end_line: 2, end_column: 11 }
		task := hover_path_like_target(&weak, word, &path, &context)
		s := state.get()
		rlock s.data {
			assert s.data.resolved == 1 && s.data.awaited == 0 && s.data.spawned_hover == 1
		}
		wait_hover(task)
		hover := view.get().hover()
		assert hover.len == 1 && hover[0].tooltip == '/work/雪.rs'
		assert hover[0].hovered_word.text == '雪.rs:7:9' && hover[0].hovered_word.id == 91
		assert hover[0].hovered_word.start_column == 3 && hover[0].hovered_word.end_column == 11
		assert view.get().notifications() == 1
		rlock s.data {
			assert s.data.paths == ['雪.rs:7:9'] && s.data.directories == ['/work']
			assert s.data.resolution_drops == 1
		}
	}
}

fn test_no_hover_resolution_clears_previous_hover_and_notifies() {
	state := fixture()
	view := new_terminal()
	mark_hover(view.get())
	workspace := arc.new(Workspace{})
	weak := workspace.downgrade()
	context := new_context(&view, TestHost{ state: state.clone() })
	wait_hover(hover_path_like_target(&weak, HoveredWord{}, &PathLikeTarget{}, &context))
	assert !view.get().has_hover() && view.get().notifications() == 2
}

fn test_hover_ignores_closed_view_without_retaining_a_strong_owner() {
	state := fixture()
	set_result(&state, [fixture_target(.path)])
	mut view := new_terminal()
	view_weak := view.downgrade()
	workspace := arc.new(Workspace{})
	weak := workspace.downgrade()
	context := new_context(&view, TestHost{ state: state.clone() })
	task := hover_path_like_target(&weak, HoveredWord{}, &PathLikeTarget{}, &context)
	view.drop()
	if mut unexpected := view_weak.upgrade() {
		unexpected.drop()
		assert false, 'view stayed alive'
	}
	wait_hover(task)
	s := state.get()
	rlock s.data {
		assert s.data.awaited == 1 && s.data.resolution_drops == 1
	}
}

fn test_open_without_hover_is_ready_and_does_not_resolve_or_spawn() {
	state := fixture()
	view := new_terminal()
	workspace := arc.new(Workspace{})
	weak := workspace.downgrade()
	context := new_context(&view, TestHost{ state: state.clone() })
	result := wait_open(possibly_open_target(&weak, view.get(), &PathLikeTarget{}, &Window{}, &context)) or { panic(err) }
	assert !result.found()
	s := state.get()
	rlock s.data {
		assert s.data.resolved == 0 && s.data.spawned_open == 0 && s.data.opened == 0
	}
}

fn test_open_resolves_again_and_returns_the_complete_new_target() {
	state := fixture()
	set_result(&state, [fixture_target(.worktree)])
	view := new_terminal()
	mark_hover(view.get())
	workspace := arc.new(Workspace{})
	weak := workspace.downgrade()
	context := new_context(&view, TestHost{ state: state.clone() })
	path := PathLikeTarget{ maybe_path: 'another.rs', working_directory: '/other', native_working_directory: [
		u8(255),
		0,
		9,
	] }
	task := possibly_open_target(&weak, view.get(), &path, &Window{ id: 81 }, &context)
	s := state.get()
	rlock s.data {
		assert s.data.resolved == 0 && s.data.spawned_open == 1
	}
	result := wait_open(task) or { panic(err) }
	assert result.found()
	borrow := result.target() or { panic(err) }
	assert borrow.kind == .worktree && borrow.worktree_id == 42
	assert borrow.is_directory && borrow.native_path == [u8(255), 0, 8]
	assert borrow.entry_payload == [u8(42), 12] && borrow.position_payload == [u8(7), 9, 17, 19]
	assert borrow.line == ?u32(7) && borrow.column == ?u32(9)
	rlock s.data {
		assert s.data.paths == ['another.rs'] && s.data.window_id == 81
		assert s.data.opened == 1 && s.data.opening_drops == 1 && s.data.resolution_drops == 1
		assert s.data.last_opened[0].native_path == borrow.native_path
		assert s.data.last_opened[0].entry_payload == borrow.entry_payload
	}
}

fn test_open_missing_resolution_skips_editor_and_false_open_discards_target() {
	for found in [false, true] {
		state := fixture()
		if found { set_result(&state, [fixture_target(.path)]) }
		s := state.get()
		lock s.data {
			s.data.open_ok = false
		}
		view := new_terminal()
		mark_hover(view.get())
		workspace := arc.new(Workspace{})
		weak := workspace.downgrade()
		context := new_context(&view, TestHost{ state: state.clone() })
		result := wait_open(possibly_open_target(&weak, view.get(), &PathLikeTarget{}, &Window{}, &context)) or { panic(err) }
		assert !result.found()
		rlock s.data {
			assert s.data.opened == if found { 1 } else { 0 }
		}
	}
}

fn test_open_propagates_editor_error_and_detached_wrapper_logs_it() {
	state := fixture()
	set_result(&state, [fixture_target(.path)])
	s := state.get()
	lock s.data {
		s.data.open_error = true
	}
	view := new_terminal()
	mark_hover(view.get())
	workspace := arc.new(Workspace{})
	weak := workspace.downgrade()
	context := new_context(&view, TestHost{ state: state.clone() })
	if _ := wait_open(possibly_open_target(&weak, view.get(), &PathLikeTarget{}, &Window{}, &context)) {
		assert false, 'open failure must propagate'
	} else {
		assert err.msg() == 'open failed'
	}
	open_path_like_target(&weak, view.get(), &PathLikeTarget{}, &Window{}, &context)
	rlock s.data {
		assert s.data.detached == 1 && s.data.logged == 1
		assert s.data.opening_drops == 2
	}
}

fn test_open_propagates_closed_terminal_before_starting_resolution() {
	state := fixture()
	mut view := new_terminal()
	mark_hover(view.get())
	workspace := arc.new(Workspace{})
	weak := workspace.downgrade()
	context := new_context(&view, TestHost{ state: state.clone() })
	task := possibly_open_target(&weak, view.get(), &PathLikeTarget{}, &Window{}, &context)
	view.drop()
	if _ := wait_open(task) {
		assert false, 'closed view must fail'
	} else {
		assert err.msg() == 'terminal entity was released'
	}
	s := state.get()
	rlock s.data {
		assert s.data.resolved == 0
	}
}

fn leave_pending_tasks(state &arc.Arc[State]) {
	view := new_terminal()
	mark_hover(view.get())
	workspace := arc.new(Workspace{})
	weak := workspace.downgrade()
	context := new_context(&view, TestHost{ state: state.clone() })
	hover_task_owner := hover_path_like_target(&weak, HoveredWord{ text: 'owned'.to_owned() }, &PathLikeTarget{ maybe_path: 'input'.to_owned() }, &context)
	open_task_owner := possibly_open_target(&weak, view.get(), &PathLikeTarget{ maybe_path: 'other'.to_owned() }, &Window{}, &context)
	assert hover_task_owner.joins.len == 1 && open_task_owner.joins.len == 1
}

fn test_scope_exit_cancels_tasks_releases_captures_and_host_exactly_once() {
	state := fixture()
	leave_pending_tasks(&state)
	assert state.strong_count() == 1
	s := state.get()
	rlock s.data {
		assert s.data.cancelled == 2 && s.data.awaited == 0 && s.data.resolution_drops == 1 && s.data.host_drops == 1
	}
}
