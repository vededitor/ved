module predictionprogress

import os
import sync.arc

/// Returns the global Progress instance, initializing it if necessary.
pub fn (global &GlobalProgress) global(runtime &Runtime) Progress {
	global.state.acquire()
	defer { global.state.release() }
	mut data := unsafe { &global.state.value }
	if data.progress.len == 0 {
		api := runtime.api()
		color_name := 'COLOR'
		no_color_name := 'NO_COLOR'
		is_tty := api.environment_present(&color_name) || (!api.environment_present(&no_color_name) && api.stderr_is_terminal())
		mut completed := []CompletedTask{}
		// This private vector never exposes slices; growth can release old buffers.
		completed.flags.set(.noslices)
		progress := Progress{inner: arc.new(ProgressCore{runtime: runtime.clone(), state: state_cell(ProgressInner{completed: completed, is_tty: is_tty, terminal_width: get_terminal_width(api.terminal_size()), ticker: []JoinHandle{cap: 1}})})}
		api.install_logger()
		api.set_info_log_level()
		data.progress << progress
	}
	return data.progress[0].clone()
}

pub fn (global &GlobalProgress) existing() ?Progress {
	global.state.acquire()
	defer { global.state.release() }
	if global.state.value.progress.len == 0 { return none }
	return global.state.value.progress[0].clone()
}

pub fn (progress &Progress) start_group(example_name &string) ExampleProgress {
	return ExampleProgress{progress: progress.clone(), example_name: example_name.clone()}
}
fn (progress &Progress) increment_completed() {
	core := progress.inner.get()
	core.state.acquire()
	defer { core.state.release() }
	mut data := unsafe { &core.state.value }
	data.completed_examples++
}
pub fn (progress &Progress) set_total_examples(total int) {
	assert total >= 0
	core := progress.inner.get()
	core.state.acquire()
	defer { core.state.release() }
	mut data := unsafe { &core.state.value }
	data.total_examples = total
}
pub fn (progress &Progress) set_max_example_name_len(names &[]string) {
	core := progress.inner.get()
	core.state.acquire()
	defer { core.state.release() }
	mut data := unsafe { &core.state.value }
	maximum := imax(imax(0, data.terminal_width - margin * 2) / 3, 1)
	mut width := 0
	for name in names { width = imax(width, imin(name.len, maximum)) }
	data.max_example_name_len = width
}
pub fn (progress &Progress) increment_failed() {
	core := progress.inner.get()
	core.state.acquire()
	defer { core.state.release() }
	mut data := unsafe { &core.state.value }
	data.failed_examples++
}
/// Prints a message to stderr, clearing and redrawing status lines to avoid corruption.
/// This should be used for any output that needs to appear above the status lines.
pub fn (progress &Progress) log(message &string) {
	core := progress.inner.get()
	core.state.acquire()
	defer { core.state.release() }
	mut data := unsafe { &core.state.value }
	api := core.runtime.api()
	clear_status_lines(mut data, api)
	if !data.last_line_is_logging {
		divider := '─'.repeat(imax(0, data.terminal_width - margin))
		text := '\x1b[2m${divider}\x1b[0m'
		line(api, &text)
		data.last_line_is_logging = true
	}
	maximum := imax(0, data.terminal_width - margin)
	mut begin := 0
	for begin < message.len {
		mut end := begin
		for end < message.len && (*message)[end] != `\n` { end++ }
		mut line_end := end
		if end < message.len && line_end > begin && (*message)[line_end - 1] == `\r` { line_end-- }
		item := &(*message)[begin..line_end]
		truncated := truncate_to_visible_width(item, maximum)
		if truncated.len < item.len { text := '${*truncated}…'; line(api, &text) }
		else { line(api, truncated) }
		begin = end + 1
	}
	print_status_lines(mut data, api)
}

pub fn (progress &Progress) start(step Step, example_name &string) StepProgress {
	core := progress.inner.get()
	core.state.acquire()
	defer { core.state.release() }
	mut data := unsafe { &core.state.value }
	api := core.runtime.api()
	clear_status_lines(mut data, api)
	// Update max_example_name_len if not already set via set_max_example_name_len
	if data.max_example_name_len == 0 {
		maximum := imax(imax(0, data.terminal_width - margin * 2) / 3, 1)
		data.max_example_name_len = imin(example_name.len, maximum)
	}
	data.in_progress[example_name.clone()] = InProgressTask{step: step, started_at: api.now_ns()}
	if data.is_tty && data.ticker.len == 0 {
		id := api.spawn_ticker(Ticker{progress: progress.clone()}, status_tick_interval_ms)
		data.ticker << JoinHandle{id: id, runtime: core.runtime.clone()}
	}
	print_status_lines(mut data, api)
	return StepProgress{progress: progress.clone(), step: step, example_name: example_name.clone()}
}

fn (progress &Progress) finish(step Step, example_name &string) {
	core := progress.inner.get()
	core.state.acquire()
	defer { core.state.release() }
	mut data := unsafe { &core.state.value }
	if *example_name !in data.in_progress { return }
	task := data.in_progress[*example_name].clone()
	data.in_progress.delete(*example_name)
	if task.step == step {
		duration_ns := core.runtime.api().now_ns() - task.started_at
		duration := duration_ns / 1_000_000
		// Skip logging for tasks that complete quickly (under 500ms)
		should_print := duration_ns >= 500_000_000
		data.completed << CompletedTask{step: task.step, example_name: example_name.clone(), duration: duration, info: task.info.clone(), has_info: task.has_info, info_style: task.info_style}
		clear_status_lines(mut data, core.runtime.api())
		if should_print {
			print_logging_closing_divider(mut data, core.runtime.api())
			if data.completed.len > 0 { print_completed(data, &data.completed[data.completed.len - 1], core.runtime.api()) }
		}
		print_status_lines(mut data, core.runtime.api())
	} else { data.in_progress[example_name.clone()] = task }
}

pub fn (progress &Progress) finalize() {
	core := progress.inner.get()
	mut ticker := []JoinHandle{cap: 1}
	core.state.acquire()
	{
		defer { core.state.release() }
		mut data := unsafe { &core.state.value }
		if data.ticker.len > 0 { ticker << data.ticker.pop() }
	}
	for mut handle in ticker { handle.join() }
	core.state.acquire()
	defer { core.state.release() }
	mut data := unsafe { &core.state.value }
	clear_status_lines(mut data, core.runtime.api())
	// Print summary if there were failures
	if data.failed_examples > 0 {
		percentage := if data.total_examples > 0 { f64(data.failed_examples) / f64(data.total_examples) * 100.0 } else { 0.0 }
		run_dir := core.runtime.api().run_directory()
		failed_path := os.join_path(run_dir, 'failed.jsonl')
		text := '\n${data.failed_examples} of ${data.total_examples} examples failed (${percentage:.1f}%)\nFailed examples: ${failed_path}'
		line(core.runtime.api(), &text)
	}
}
