module predictionprogress

import sync.arc

pub const margin = 4
pub const max_status_lines = 10
pub const status_tick_interval_ms = u64(300)

// spawn_ticker retains the moved job and calls tick after each interval until
// false. Joining consumes its native handle; detaching leaves the task running.
// Writes and flush mirror stderr's ignored errors and must not re-enter logging.
pub interface RuntimeApi {
	now_ns() u64
	environment_present(name &string) bool
	stderr_is_terminal() bool
	terminal_size() TerminalSize
	write(text &string)
	flush()
	install_logger()
	set_info_log_level()
	spawn_ticker(ticker Ticker, interval_ms u64) u64
	join_ticker(id u64)
	detach_ticker(id u64)
	run_directory() string
}
pub struct Runtime implements Owned, Drop {
mut:
	inner arc.Arc[RuntimeApi] @[required]
}
// Erased native implementations must own every retained capture. Private
// storage keeps the acknowledged native lifetime boundary at this factory.
@[unsafe]
pub fn runtime(api RuntimeApi) Runtime { return Runtime{inner: arc.new(api)} }
pub fn (runtime &Runtime) clone() Runtime { return Runtime{inner: runtime.inner.clone()} }
pub fn (runtime &'a Runtime) api['a]() &'a RuntimeApi { return runtime.inner.get() }
pub fn (mut runtime Runtime) drop() { runtime.inner.drop() }

struct JoinHandle implements Owned, Drop {
	id u64
mut:
	runtime Runtime @[required]
	released bool
}
fn (mut handle JoinHandle) join() {
	if handle.released { return }
	handle.released = true
	handle.runtime.api().join_ticker(handle.id)
	handle.runtime.drop()
}
fn (mut handle JoinHandle) drop() {
	if handle.released { return }
	handle.released = true
	handle.runtime.api().detach_ticker(handle.id)
	handle.runtime.drop()
}

struct InProgressTask implements IClone {
	step Step
	started_at u64
mut:
	substatus string
	has_substatus bool
	info string
	has_info bool
	info_style InfoStyle
}
struct CompletedTask {
	step Step
	example_name string
	duration u64
	info string
	has_info bool
	info_style InfoStyle
}
struct ProgressInner {
mut:
	completed []CompletedTask
	in_progress map[string]InProgressTask
	is_tty bool
	terminal_width int
	max_example_name_len int
	status_lines_displayed int
	total_examples int
	completed_examples int
	failed_examples int
	last_line_is_logging bool
	ticker []JoinHandle
}
pub struct ProgressCore implements Owned, Drop {
mut:
	state StateCell[ProgressInner] @[required]
	runtime Runtime @[required]
	released bool
}
fn (mut core ProgressCore) drop() {
	if core.released { return }
	core.released = true
	core.state.drop()
	core.runtime.drop()
}
pub struct Progress implements Owned, Drop {
mut:
	inner arc.Arc[ProgressCore] @[required]
}
pub fn (progress &Progress) clone() Progress { return Progress{inner: progress.inner.clone()} }
pub fn (progress &Progress) downgrade() arc.Weak[ProgressCore] { return progress.inner.downgrade() }
pub fn (mut progress Progress) drop() { progress.inner.drop() }

struct GlobalData { mut: progress []Progress }
// A native process retains one slot. Isolated owners make the same OnceLock
// identity and initialization rules testable without process-global raw owners.
pub struct GlobalProgress implements Owned, Drop { mut: state StateCell[GlobalData] @[required] }
pub fn new_global() GlobalProgress { return GlobalProgress{state: state_cell(GlobalData{progress: []Progress{cap: 1}})} }
pub fn (mut global GlobalProgress) drop() { global.state.drop() }

pub struct ProgressStats { pub: completed int failed int total int active int displayed int name_width int ticker_started bool logging bool }
pub fn (progress &Progress) stats() ProgressStats {
	core := progress.inner.get()
	core.state.acquire()
	defer { core.state.release() }
	data := &core.state.value
	return ProgressStats{completed: data.completed_examples, failed: data.failed_examples, total: data.total_examples, active: data.in_progress.len, displayed: data.status_lines_displayed, name_width: data.max_example_name_len, ticker_started: data.ticker.len != 0, logging: data.last_line_is_logging}
}
pub struct ExampleProgress implements Owned, Drop {
mut:
	progress Progress @[required]
	example_name string
	released bool
}
pub struct StepProgress implements Owned, Drop {
	step Step
mut:
	progress Progress @[required]
	example_name string
	released bool
}
pub struct Ticker implements Owned, Drop { mut: progress Progress @[required] released bool }
pub fn (mut ticker Ticker) drop() {
	if ticker.released { return }
	ticker.released = true
	ticker.progress.drop()
}
pub fn (ticker &Ticker) tick() bool {
	core := ticker.progress.inner.get()
	core.state.acquire()
	defer { core.state.release() }
	mut data := unsafe { &core.state.value }
	if data.in_progress.len == 0 { return false }
	clear_status_lines(mut data, core.runtime.api())
	print_status_lines(mut data, core.runtime.api())
	return true
}
