module predictionprogress

import sync.arc

struct TestData {
mut:
	now u64
	color bool
	no_color bool
	tty bool
	width u16 = 80
	output []string
	jobs []Ticker
	spawns int
	joins int
	detaches int
	logger_installs int
	info_levels int
	flushes int
}
struct Harness implements Owned, Drop { mut: cell StateCell[TestData] }
fn (mut h Harness) drop() { h.cell.drop() }
fn harness(color bool, no_color bool, tty bool, width u16) arc.Arc[Harness] {
	mut output := []string{cap: 32}
	output.flags.set(.noslices)
	return arc.new(Harness{cell: state_cell(TestData{color: color, no_color: no_color, tty: tty, width: width, output: output, jobs: []Ticker{cap: 1}})})
}
fn (h &Harness) set_time(ns u64) {
	h.cell.acquire(); defer { h.cell.release() }
	mut d := unsafe { &h.cell.value }; d.now = ns
}
fn (h &Harness) text() string {
	h.cell.acquire(); defer { h.cell.release() }
	return h.cell.value.output.join('')
}
fn (h &Harness) tick() bool {
	mut pending := []Ticker{cap: 1}
	h.cell.acquire()
	{
		defer { h.cell.release() }
		mut d := unsafe { &h.cell.value }
		if d.jobs.len == 0 { return false }
		pending << d.jobs.pop()
	}
	mut task := pending.pop()
	active := task.tick()
	if active {
		h.cell.acquire(); defer { h.cell.release() }
		mut d := unsafe { &h.cell.value }; d.jobs << task
	} else { task.drop() }
	return active
}
struct TestRuntime implements Owned, Drop {
mut:
	h arc.Arc[Harness]
	drops arc.Atomic[int]
	released bool
}
fn (mut api TestRuntime) drop() {
	if api.released { return }
	api.released = true; api.drops.add(1); api.h.drop(); api.drops.drop()
}
fn (api &TestRuntime) now_ns() u64 {
	h := api.h.get(); h.cell.acquire(); defer { h.cell.release() }; return h.cell.value.now
}
fn (api &TestRuntime) environment_present(name &string) bool {
	h := api.h.get(); h.cell.acquire(); defer { h.cell.release() }
	return if *name == 'COLOR' { h.cell.value.color } else { h.cell.value.no_color }
}
fn (api &TestRuntime) stderr_is_terminal() bool { return api.h.get().cell.value.tty }
fn (api &TestRuntime) terminal_size() TerminalSize { return TerminalSize{unix: true, success: true, columns: api.h.get().cell.value.width} }
fn (api &TestRuntime) write(text &string) {
	h := api.h.get(); h.cell.acquire(); defer { h.cell.release() }
	mut d := unsafe { &h.cell.value }; d.output << text.clone()
}
fn (api &TestRuntime) flush() {
	h := api.h.get(); h.cell.acquire(); defer { h.cell.release() }
	mut d := unsafe { &h.cell.value }; d.flushes++
}
fn (api &TestRuntime) install_logger() {
	h := api.h.get(); h.cell.acquire(); defer { h.cell.release() }
	mut d := unsafe { &h.cell.value }; d.logger_installs++
}
fn (api &TestRuntime) set_info_log_level() {
	h := api.h.get(); h.cell.acquire(); defer { h.cell.release() }
	mut d := unsafe { &h.cell.value }; d.info_levels++
}
fn (api &TestRuntime) spawn_ticker(task Ticker, interval u64) u64 {
	assert interval == 300
	h := api.h.get(); h.cell.acquire(); defer { h.cell.release() }
	mut d := unsafe { &h.cell.value }; d.jobs << task; d.spawns++; return u64(d.spawns)
}
fn (api &TestRuntime) join_ticker(_ u64) {
	h := api.h.get()
	assert !h.tick(), 'tests join only after the final task completes'
	h.cell.acquire(); defer { h.cell.release() }
	mut d := unsafe { &h.cell.value }; d.joins++
}
fn (api &TestRuntime) detach_ticker(_ u64) {
	h := api.h.get(); h.cell.acquire(); defer { h.cell.release() }
	mut d := unsafe { &h.cell.value }; d.detaches++
}
fn (_ TestRuntime) run_directory() string { return '/tmp/run'.to_owned() }
fn make_test_runtime(h &arc.Arc[Harness], drops &arc.Atomic[int]) Runtime {
	return unsafe { runtime(TestRuntime{h: h.clone(), drops: drops.clone()}) }
}

fn test_labels_colors_terminal_width_and_duration_boundaries() {
	assert Step.load_project.label() == 'Load' && Step.qa.label() == 'QA'
	assert Step.repair.color_code() == '\x1b[95m' && Step.predict.color_code() == '\x1b[32m'
	assert get_terminal_width(TerminalSize{unix: true, success: true, columns: 123}) == 123
	assert get_terminal_width(TerminalSize{unix: true, success: true}) == 80
	assert get_terminal_width(TerminalSize{unix: true, success: false, columns: 123}) == 80
	assert get_terminal_width_non_unix() == 80
	assert format_duration(0) == '0ms'
	assert format_duration(999) == '999ms'
	assert format_duration(1000) == '1.0s'
	assert format_duration(59999) == '60.0s'
	assert format_duration(60000) == '1.0m'
}
fn test_ansi_unicode_borrowed_views_and_byte_width_cow() {
	text := '\x1b[31mé🙂x\x1b[0m tail'.to_owned()
	assert strip_ansi_len(&text) == 8
	assert *truncate_to_visible_width(&text, 2) == '\x1b[31mé🙂'
	assert *truncate_to_visible_width(&text, 3) == '\x1b[31mé🙂x\x1b[0m'
	assert *truncate_to_visible_width(&text, 0) == '\x1b[31m'
	value := 'example'.to_owned()
	borrowed := truncate_with_ellipsis(&value, 7)
	assert borrowed.view() == &value
	owned := truncate_with_ellipsis(&value, 4)
	assert *owned.view() == 'exa…'
	zero := truncate_with_ellipsis(&value, 0)
	assert *zero.view() == '…'
	assert value == 'example'
}

fn test_once_initialization_and_last_owner_cleanup() {
	drops := arc.new_atomic(0)
	h := harness(false, false, false, 80)
	{
		r := make_test_runtime(&h, &drops)
		g := new_global()
		p := g.global(&r)
		q := g.global(&r)
		p.set_total_examples(7)
		assert q.stats().total == 7
		assert h.get().cell.value.logger_installs == 1
		assert h.get().cell.value.info_levels == 1
		weak := p.downgrade()
		drop_owned(q)
		drop_owned(p)
		mut promoted := weak.upgrade() or { panic('global must retain Progress') }
		promoted.drop()
		drop_owned(g)
		assert weak.upgrade() == none
		assert drops.load() == 0
	}
	assert drops.load() == 1
}

fn test_scope_completion_fast_threshold_and_info() {
	drops := arc.new_atomic(0)
	h := harness(false, false, false, 80)
	r := make_test_runtime(&h, &drops)
	g := new_global()
	p := g.global(&r)
	name := 'sample'.to_owned()
	p.set_total_examples(2)
	h.get().set_time(999_999)
	{
		example := p.start_group(&name)
		step := example.start(.predict)
		step.set_info('first'.to_owned(), .warning)
		h.get().set_time(500_999_998)
	}
	assert p.stats().completed == 1 && p.stats().active == 0
	assert h.get().text() == ''
	h.get().set_time(800_999_999)
	{
		example := p.start_group(&name)
		step := example.start(.score)
		step.set_info('score 1'.to_owned(), .warning)
		h.get().set_time(1_300_999_999)
	}
	assert p.stats().completed == 2 && p.stats().active == 0
	assert h.get().text() == '       Score sample | score 1 500ms\n'
	p.finalize()
	assert h.get().cell.value.spawns == 0
}

fn test_replaced_task_wrong_step_and_updates() {
	drops := arc.new_atomic(0)
	h := harness(false, false, false, 80)
	r := make_test_runtime(&h, &drops)
	g := new_global()
	p := g.global(&r)
	name := 'same'.to_owned()
	old := p.start(.context, &name)
	newer := p.start(.predict, &name)
	old.set_substatus('old handle still updates by name'.to_owned())
	assert p.inner.get().state.value.in_progress[name].has_substatus
	newer.clear_substatus()
	assert !p.inner.get().state.value.in_progress[name].has_substatus
	drop_owned(old)
	assert p.stats().active == 1
	newer.set_info('kept'.to_owned(), .normal)
	h.get().set_time(600_000_000)
	drop_owned(newer)
	assert p.stats().active == 0
	assert h.get().text().contains('same | kept 600ms')
	p.finish(.predict, &name)
	assert p.inner.get().state.value.completed.len == 1
}

fn test_color_precedence_and_ticker_join_outside_lock() {
	for combination in [[true, true, false], [false, true, true], [false, false, true]] {
		drops := arc.new_atomic(0)
		h := harness(combination[0], combination[1], combination[2], 80)
		r := make_test_runtime(&h, &drops)
		g := new_global()
		p := g.global(&r)
		name := 'ticker'.to_owned()
		step := p.start(.load_project, &name)
		expected := combination[0] || (!combination[1] && combination[2])
		assert p.stats().ticker_started == expected
		if expected { assert h.get().tick() }
		drop_owned(step)
		p.finalize()
		assert !p.stats().ticker_started && p.stats().displayed == 0
		assert h.get().cell.value.joins == if expected { 1 } else { 0 }
		assert h.get().cell.value.detaches == 0
		drop_owned(p)
		drop_owned(g)
		drop_owned(r)
		assert drops.load() == 1
	}
}

fn test_ticker_finished_handle_is_retained_until_finalize() {
	drops := arc.new_atomic(0)
	h := harness(true, false, false, 80)
	r := make_test_runtime(&h, &drops)
	g := new_global()
	p := g.global(&r)
	name := 'one'.to_owned()
	first := p.start(.context, &name)
	drop_owned(first)
	assert !h.get().tick()
	assert p.stats().ticker_started
	second := p.start(.predict, &name)
	assert h.get().cell.value.spawns == 1
	drop_owned(second)
	p.finalize()
	third := p.start(.score, &name)
	assert h.get().cell.value.spawns == 2
	drop_owned(third)
	p.finalize()
	assert h.get().cell.value.joins == 2
}

fn test_status_sorts_limits_substatus_and_warning_color() {
	drops := arc.new_atomic(0)
	h := harness(true, false, false, 80)
	r := make_test_runtime(&h, &drops)
	g := new_global()
	p := g.global(&r)
	p.set_total_examples(13)
	p.increment_failed()
	names := ['maximum_name'.to_owned(), 'alpha'.to_owned(), 'beta'.to_owned()]
	p.set_max_example_name_len(&names)
	mut tasks := []StepProgress{cap: 12}
	for i in 0 .. 12 {
		name := 'task${11 - i:02}'
		tasks << p.start(.predict, &name)
	}
	assert p.stats().active == 12 && p.stats().displayed == 12
	assert h.get().text().contains('+2 more')
	assert h.get().text().contains('1 failed')
	assert h.get().text().contains('0/12/13')
	before := h.get().text().len
	assert h.get().tick()
	after := h.get().text()
	redraw := after[before..]
	assert redraw.index('task00') or { -1 } < redraw.index('task09') or { -1 }
	assert !redraw.contains('task10') && !redraw.contains('task11')
	tasks[11].set_substatus('abcdefghijklmnopqrstuvwxyz0123456789'.to_owned())
	assert h.get().text().contains('abcdefghijklmnopqrstuvwxyz012…')
	tasks[11].clear_substatus()
	tasks[11].set_info('warning text'.to_owned(), .warning)
	h.get().set_time(500_000_000)
	for mut task in tasks { task.drop() }
	assert h.get().text().contains('\x1b[33mwarning text\x1b[0m')
	p.finalize()
	assert p.stats().active == 0 && p.stats().displayed == 0
}

fn test_logger_filter_lines_summary_and_name_width() {
	drops := arc.new_atomic(0)
	h := harness(false, false, false, 12)
	r := make_test_runtime(&h, &drops)
	g := new_global()
	logger := ProgressLogger{}
	args := 'hello'.to_owned()
	logger.log(&g, &r, .debug, &args)
	assert h.get().text() == ''
	logger.log(&g, &r, .warn, &args)
	assert h.get().text() == '\x1b[1m\x1b[33m        Warn\x1b[0m hello\n'
	p := g.global(&r)
	names := ['long example'.to_owned(), 'x'.to_owned()]
	p.set_max_example_name_len(&names)
	assert p.stats().name_width == 1
	message := 'abcdefghi\r\n\nlast\n'.to_owned()
	p.log(&message)
	assert h.get().text().contains('abcdefgh…\n\nlast\n')
	assert p.stats().logging
	logger.flush(&r)
	assert h.get().cell.value.flushes == 1
	p.set_total_examples(4)
	p.increment_failed()
	p.finalize()
	assert h.get().text().contains('1 of 4 examples failed (25.0%)\nFailed examples: /tmp/run/failed.jsonl')
	p.set_total_examples(0)
	p.finalize()
	assert h.get().text().contains('1 of 0 examples failed (0.0%)')
}
