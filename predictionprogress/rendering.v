module predictionprogress

fn line(api &RuntimeApi, text &string) {
	out := '${*text}\n'
	api.write(&out)
}

fn clear_status_lines(mut inner ProgressInner, api &RuntimeApi) {
	if inner.is_tty && inner.status_lines_displayed > 0 {
		// Move up and clear each line we previously displayed
		clear := '\x1b[A\x1b[K'
		for _ in 0 .. inner.status_lines_displayed { api.write(&clear) }
		inner.status_lines_displayed = 0
	}
}

fn print_logging_closing_divider(mut inner ProgressInner, api &RuntimeApi) {
	if inner.last_line_is_logging {
		divider := '─'.repeat(imax(0, inner.terminal_width - margin))
		text := '\x1b[2m${divider}\x1b[0m'
		line(api, &text)
		inner.last_line_is_logging = false
	}
}

fn print_completed(inner &ProgressInner, task &CompletedTask, api &RuntimeApi) {
	duration := format_duration(task.duration)
	name := truncate_with_ellipsis(&task.example_name, inner.max_example_name_len)
	step_label := task.step.label()
	label := right(&step_label, 12)
	formatted_name := left(name.view(), inner.max_example_name_len)
	if inner.is_tty {
		mut info := ''
		if task.has_info {
			info = if task.info_style == .warning { '\x1b[33m${task.info}\x1b[0m' } else { task.info.clone() }
		}
		prefix := '\x1b[1m${task.step.color_code()}${label}\x1b[0m ${formatted_name} \x1b[2m│\x1b[0m ${info}'
		duration_margin := '${duration} '
		padding := ' '.repeat(imax(0, imax(0, inner.terminal_width - margin) - duration_margin.len - strip_ansi_len(&prefix)))
		text := '${prefix}${padding}\x1b[2m${duration_margin}\x1b[0m'
		line(api, &text)
	} else {
		info := if task.has_info { ' | ${task.info}' } else { '' }
		text := '${label} ${formatted_name}${info} ${duration}'
		line(api, &text)
	}
}

fn print_status_lines(mut inner ProgressInner, api &RuntimeApi) {
	if !inner.is_tty || inner.in_progress.len == 0 {
		inner.status_lines_displayed = 0
		return
	}
	// Build the done/in-progress/total label
	failed_label := if inner.failed_examples > 0 { ' ${inner.failed_examples} failed ' } else { '' }
	range_label := ' ${inner.completed_examples}/${inner.in_progress.len}/${inner.total_examples} '
	// Print a divider line with failed count on left, range label on right
	middle_len := imax(0, imax(0, inner.terminal_width - margin * 2) - strip_ansi_len(&failed_label) - range_label.len)
	left_divider := '─'.repeat(margin)
	middle_divider := '─'.repeat(middle_len)
	right_divider := '─'.repeat(margin)
	divider := '\x1b[2m${left_divider}\x1b[0m${failed_label}\x1b[2m${middle_divider}\x1b[0m${range_label}\x1b[2m${right_divider}\x1b[0m'
	line(api, &divider)
	mut names := []string{cap: inner.in_progress.len}
	for name, _ in inner.in_progress { names << name.clone() }
	names.sort()
	mut lines_printed := 0
	for name in names[..imin(max_status_lines, names.len)] {
		task := inner.in_progress[name] or { panic('progress task disappeared while locked') }
		elapsed := format_duration((api.now_ns() - task.started_at) / 1_000_000)
		substatus := substatus_text(&task)
		truncated_name := truncate_with_ellipsis(&name, inner.max_example_name_len)
		formatted_name := left(truncated_name.view(), inner.max_example_name_len)
		step_label := task.step.label()
	label := right(&step_label, 12)
		prefix := '\x1b[1m${task.step.color_code()}${label}\x1b[0m ${formatted_name} \x1b[2m│\x1b[0m ${substatus}'
		duration_margin := '${elapsed} '
		padding := ' '.repeat(imax(0, imax(0, inner.terminal_width - margin) - duration_margin.len - strip_ansi_len(&prefix)))
		text := '${prefix}${padding}\x1b[2m${duration_margin}\x1b[0m'
		line(api, &text)
		lines_printed++
	}
	// Show "+N more" on its own line if there are more tasks
	if names.len > max_status_lines {
		remaining := names.len - max_status_lines
		text := '             +${remaining} more'
		line(api, &text)
		lines_printed++
	}
	inner.status_lines_displayed = lines_printed + 1 // +1 for the divider line
	api.flush()
}

pub struct ProgressLogger {}
pub fn (_ ProgressLogger) enabled(level LogLevel) bool { return int(level) <= int(LogLevel.info) }
pub fn (logger ProgressLogger) log(global &GlobalProgress, runtime &Runtime, level LogLevel, args &string) {
	if !logger.enabled(level) { return }
	color := match level { .error { '\x1b[31m' } .warn { '\x1b[33m' } .info { '\x1b[32m' } .debug { '\x1b[34m' } .trace { '\x1b[35m' } }
	label := match level { .error { 'Error' } .warn { 'Warn' } .info { 'Info' } .debug { 'Debug' } .trace { 'Trace' } }
	padded := right(&label, 12)
	message := '\x1b[1m${color}${padded}\x1b[0m ${*args}'
	if progress := global.existing() { progress.log(&message) }
	else { line(runtime.api(), &message) }
}
pub fn (_ ProgressLogger) flush(runtime &Runtime) { runtime.api().flush() }

fn substatus_text(task &InProgressTask) string {
	if !task.has_substatus { return '' }
	shortened := truncate_with_ellipsis(&task.substatus, 30)
	return shortened.view().clone()
}
