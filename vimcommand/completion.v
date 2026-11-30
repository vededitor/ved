// SPDX-License-Identifier: GPL-3.0-or-later
module vimcommand

pub enum InterceptPhase {
	ready
	directory
	fuzzy
}

pub struct CompletionContext implements Owned {
pub:
	workspace      []WeakLease
	worktree_roots []string
	home           string
	separator      string = '/'
	host           Host
	registry       Commands
}

pub struct InterceptTask implements Owned {
pub mut:
	phase  InterceptPhase
	result InterceptResult

	pending       Pending
	directory     string
	separator     string = '/'
	args          string
	display       string
	positions     []int
	command_index int
	registry      Commands
	// The executor context outlives every captured native receiver and payload.
	host Host
}

fn ready_intercept(result InterceptResult) InterceptTask { return InterceptTask{ result: result } }

fn immediate_intercept(value Action, input &string, positions_query &string) InterceptTask {
	return ready_intercept(InterceptResult{ items: [InterceptItem{ text: input.clone(), action: value, positions: generate_positions(input, positions_query) }] })
}

pub fn command_interceptor(input &string, context &CompletionContext) !InterceptTask {
	mut first := 0
	for first < input.len && (*input)[first] == `:` { first++ }
	original := input[first..].clone()
	parsed_range := parse_range(&original)
	range := parsed_range.range
	prefix := original[..original.len - parsed_range.query.len].clone()
	trailing_space := parsed_range.query.ends_with(' ')
	mut query := trim_start(&parsed_range.query)
	mut matching := []MatchParse{}
	if query.starts_with('g') || query.starts_with('v') {
		parsed := parse_matching_lines(&query, range)
		if parsed.values.len > 0 {
			query = trim_text(&parsed.values[0].remaining)
			matching << MatchParse{ remaining: parsed.values[0].remaining.clone(), range: parsed.values[0].range, search: parsed.values[0].search.clone(), invert: parsed.values[0].invert }
		}
	}
	mut initial := []Action{}
	if range != none && query.len == 0 {
		initial << node_action(ActionNode{ kind: .goto_line, range: range })
	} else if query.starts_with('/') || query.starts_with('?') {
		initial << node_action(ActionNode{ kind: .find, text: query[1..].clone(), backwards: query.starts_with('?') })
	} else if query.starts_with('se ') || query.starts_with('set ') {
		return set_interceptor(&query)
	} else if query.starts_with('s') {
		chars := query.runes()
		full := 'substitute'.runes()
		mut at := 0
		for at < chars.len && at < full.len && chars[at] == full[at] { at++ }
		rest := chars[at..].string()
		effective := range or { CommandRange{ start: Position{ kind: .current_line } } }
		replaced := context.host.resolver.replacement(context.host.resolver.context_id, &rest, effective)!
		if replaced.values.len > 0 { initial << replaced.values[0].clone() }
	} else if query.contains('!') {
		shell := parse_shell(&query, range)
		if shell.values.len > 0 { initial << shell.values[0].clone() }
	} else if matching.len > 0 {
		for command in context.registry.values {
			parsed := parse_command(&command, &query, none, &context.host.resolver)!
			if parsed.values.len > 0 {
				initial << parsed.values[0].clone()
				break
			}
		}
	}
	if initial.len > 0 {
		value := initial[0].clone()
		position_query := prefix + query
		if matching.len > 0 {
			wrapped := prepend_action(ActionNode{ kind: .matching_lines, range: matching[0].range, text: matching[0].search.clone(), flag: matching[0].invert }, value)
			return immediate_intercept(wrapped, &original, &position_query)
		}
		return immediate_intercept(value, &original, &position_query)
	}
	for index, command in context.registry.values {
		result := parse_command(&command, &query, range, &context.host.resolver)!
		if result.values.len == 0 { continue }
		parsed := get_parsed_query(&command, &query)
		if parsed.values.len == 0 { continue }
		p := &parsed.values[0]
		display := ':' + prefix + command.prefix + command.suffix + if p.has_bang {
			'!'
		} else {
			''
		}
		space := if p.has_space { ' ' } else { '' }
		text := display + space + p.args
		position_query := prefix + query
		items := InterceptResult{ items: [InterceptItem{ text: text.clone(), action: result.values[0].clone(), positions: generate_positions(&text, &position_query) }] }
		if !command.has_filename || (!trailing_space && !p.has_bang && p.args.len == 0) {
			return ready_intercept(items)
		}
		require_host_owner(&context.host)!
		mut task := InterceptTask{ phase: .directory, result: items, host: context.host.clone(), args: p.args.clone(), display: display.clone(), positions: generate_positions(&display, &position_query), command_index: index, registry: commands(&context.registry), separator: context.separator.clone() }
		generate_filename_completions(mut task, context)!
		return task
	}
	return ready_intercept(InterceptResult{})
}

fn join_path(prefix &string, relative &string, separator &string) string {
	if prefix.len == 0 { return relative.clone() }
	if relative.len == 0 { return prefix.clone() }
	return *prefix + if prefix.ends_with(*separator) { '' } else { separator.clone() } + *relative
}

pub fn generate_filename_completions(mut task InterceptTask, context &CompletionContext) ! {
	if context.workspace.len == 0 {
		task.pending = Pending{ ready: [NativeReply{}] }
		return
	}
	workspace := upgrade_lease(&context.workspace[0])
	if workspace.values.len == 0 {
		task.pending = Pending{ ready: [NativeReply{}] }
		return
	}
	root := if context.worktree_roots.len > 0 {
		context.worktree_roots[0].clone()
	} else {
		context.home.clone()
	}
	validated := relative_path(&task.host, &task.args, &context.separator)!
	if !validated.accepted {
		task.pending = Pending{ ready: [NativeReply{}] }
		return
	}
	if task.args.ends_with(context.separator) {
		task.directory = validated.text.clone()
	} else {
		if split := validated.text.last_index(context.separator) {
			task.directory = validated.text[..split].clone()
		} else {
			task.directory = ''.to_owned()
		}
	}
	path := join_path(&root, &task.directory, &context.separator)
	started := task.host.request(task.host.context_id, NativeRequest{ kind: .list_directory, target: workspace.values[0].id, text: path, leases: [workspace.values[0].clone()] })!
	task.pending = pending_from_reply(started)!
}

pub fn poll_interceptor(mut task InterceptTask) !bool {
	if task.phase == .ready { return true }
	reply := pending_poll(mut task.pending, &task.host)!
	if reply.state == .pending { return false }
	if task.phase == .directory {
		mut candidates := []string{}
		if reply.state == .ready {
			for entry in reply.directories {
				validated := relative_path(&task.host, &entry.path, &task.separator)!
				relative := if validated.accepted { validated.text.clone() } else { ''.to_owned() }
				mut path := join_path(&task.directory, &relative, &task.separator)
				if entry.is_dir { path += task.separator }
				candidates << path
			}
		}
		fuzzy := task.host.request(task.host.context_id, NativeRequest{ kind: .fuzzy_matches, paths: candidates, text: task.args.clone(), flag: false, second_flag: true, count: 100 })!
		task.pending = pending_from_reply(fuzzy)!
		task.phase = .fuzzy
		return false
	}
	if reply.state == .ready {
		for matched in reply.matches {
			mut positions := task.positions.clone()
			offset := task.display.len + 1
			for position in matched.positions { positions << position + offset }
			text := task.display + ' ' + matched.text
			without_colon := text[1..].clone()
			parsed := parse_range(&without_colon)
			if task.command_index < 0 || task.command_index >= task.registry.values.len { continue }
			actions := parse_command(&task.registry.values[task.command_index], &parsed.query, parsed.range, &task.host.resolver)!
			if actions.values.len == 0 { continue }
			task.result.items << InterceptItem{ text: text, positions: positions, action: actions.values[0].clone() }
		}
	}
	task.result.exclusive = true
	task.phase = .ready
	task.pending.receivers.clear()
	task.pending.ready.clear()
	return true
}

pub fn example_summary() string {
	query := '12,+3write! notes.txt'
	range := parse_range(&query)
	return 'vimcommand: 79 commands; parsed range ${range.range != none}; ownership enabled'
}

fn set_interceptor(query &string) InterceptTask {
	space := query.index(' ') or { 0 }
	options := query[space + 1..].clone()
	result := option_possible_commands(&options)
	mut items := []InterceptItem{}
	for item in result.items {
		items << InterceptItem{ text: item.text.clone(), action: item.action.clone(), positions: generate_positions(&item.text, query) }
	}
	return ready_intercept(InterceptResult{ items: items })
}

pub fn consume_intercept_task(task InterceptTask) { _ = task.phase }
