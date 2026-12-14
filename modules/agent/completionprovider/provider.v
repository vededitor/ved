// SPDX-License-Identifier: GPL-3.0-or-later
module completionprovider

import sync.arc

pub fn (provider &PromptCompletionProvider) completions(buffer &Handle, position Anchor, style Style) !CompletionTask {
	c := provider.host.core.get()
	line := c.api.buffer_line_prefix(c.id, buffer, position)!
	if !line.present { return CompletionTask{ immediate: true } }
	modes := provider.source.supported_modes()
	state := parse_prompt(&line.text, line.offset, &modes) or { return CompletionTask{ immediate: true } }
	workspace := provider.workspace.upgrade() or { return CompletionTask{ immediate: true } }
	snapshot := c.api.workspace_snapshot(c.id, &workspace)!
	offsets := state.source_range()
	start := c.api.buffer_anchor_at(c.id, buffer, offsets.start, .before)!
	end := c.api.buffer_anchor_at(c.id, buffer, offsets.end, .after)!
	range := AnchorRange{ start: start, end: end }
	if state.kind == .slash_command {
		search := provider.search_slash_commands(state.slash.command.value.clone())!
		return CompletionTask{ provider: provider.retained(), workspace: workspace, snapshot: snapshot, state: state, range: range, style: style, search: search }
	}
	if state.mention.mode.present && state.mention.mode.value == .diagnostics {
		if state.mention.argument.present { return CompletionTask{ immediate: true } }
		items := provider.completion_for_diagnostics(range, &workspace)!
		if items.len > 0 {
			return CompletionTask{ immediate: true, ready: [CompletionResponse{ completions: items }] }
		}
	}
	search := provider.search_mentions(state.mention.mode, state.mention.argument.value.clone(), arc.new_atomic(false))!
	return CompletionTask{ provider: provider.retained(), workspace: workspace, snapshot: snapshot, state: state, range: range, style: style, search: search }
}

// BEGIN completion_provider adapted L1908
// Right now we don't support completing arguments of slash commands
// END completion_provider adapted
pub fn (provider &PromptCompletionProvider) is_completion_trigger(buffer &Handle, position Anchor) !bool {
	c := provider.host.core.get()
	line := c.api.buffer_line_prefix(c.id, buffer, position)!
	if !line.present { return false }
	modes := provider.source.supported_modes()
	state := parse_prompt(&line.text, line.offset, &modes) or { return false }
	// Slash argument completion is not supported, even though explicit
	// completion requests preserve an already typed argument during replacement.
	if state.kind == .slash_command && state.slash.argument.present { return false }
	range := state.source_range()
	return range.start <= line.offset + line.column && range.end >= line.offset + line.column
}

pub fn (_ &PromptCompletionProvider) sort_completions() bool { return false }

pub fn (_ &PromptCompletionProvider) filter_completions() bool { return false }

// BEGIN completion_provider adapted L1450
// Keep the category section headers visible while the user is
// END completion_provider adapted
// BEGIN completion_provider adapted L1451
// still narrowing the command name (`/c`); only drop them once
// END completion_provider adapted
// BEGIN completion_provider adapted L1452
// they've moved on to typing the command's argument, where
// END completion_provider adapted
// BEGIN completion_provider adapted L1453
// grouping no longer applies.
// END completion_provider adapted
// BEGIN completion_provider adapted L1514
// the slash candidates arrives in fuzzy-match order (best
// END completion_provider adapted
// BEGIN completion_provider adapted L1515
// first). Keep each group's items contiguous so section
// END completion_provider adapted
// BEGIN completion_provider adapted L1516
// headers render once, but order the groups by their
// END completion_provider adapted
// BEGIN completion_provider adapted L1517
// best-scoring member. That way an exact/prefix match (e.g.
// END completion_provider adapted
// BEGIN completion_provider adapted L1518
// `/compa` -> `compact`) floats its whole section to the top
// END completion_provider adapted
// BEGIN completion_provider adapted L1519
// and becomes the default selection, instead of being
// END completion_provider adapted
// BEGIN completion_provider adapted L1520
// buried under a less relevant skill. Within a group, the
// END completion_provider adapted
// BEGIN completion_provider adapted L1521
// fuzzy-match order is preserved (the sort is stable).
// END completion_provider adapted
// BEGIN completion_provider adapted L1883
// Since this does its own filtering (see `filter_completions()` returns false),
// END completion_provider adapted
// BEGIN completion_provider adapted L1884
// there is no benefit to computing whether this set of completions is incomplete.
// END completion_provider adapted
pub fn (mut task CompletionTask) poll() !CompletionPoll {
	if task.finished { return error('completion task already consumed') }
	if task.immediate {
		task.finished = true
		return CompletionPoll{ kind: .ready, responses: task.ready.clone() }
	}
	result := task.search.poll()!
	if result.kind == .pending { return CompletionPoll{} }
	mut items := []Completion{}
	if task.state.kind == .slash_command {
		// Headers remain visible while narrowing /command; only an argument
		// suppresses them. Group by each section's most relevant member while
		// preserving fuzzy order within each group.
		header := !task.state.slash.argument.present
		candidates := group_by_relevance(&result.slash)
		for candidate in candidates { items << task.slash_completion(&candidate, header)! }
	} else {
		headers := !task.state.mention.mode.present && !task.state.mention.argument.present
		c := task.provider.host.core.get()
		// Read current native project/worktree state after the search completes.
		fresh := c.api.workspace_snapshot(c.id, &task.workspace)!
		mut order := []int{}
		if headers {
			for key in 0 .. 3 {
				for i, item in result.matches { if mention_group(&item) == key { order << i } }
			}
		} else {
			for i in 0 .. result.matches.len { order << i }
		}
		for index in order {
			item := &result.matches[index]
			converted := task.match_completion(item, &fresh)!
			if !converted.found { continue }
			mut completion := converted.value.clone()
			if headers {
				key := mention_group(item)
				if key == 0 {
					completion.group = CompletionGroup{ key: 'recent' }
				} else if key == 1 {
					completion.group = CompletionGroup{ key: 'context' }
				}
			}
			items << completion
		}
	}
	task.finished = true
	// Filtering is already performed by this provider, so computing a final
	// is_incomplete flag would not benefit the editor's filtering path.
	return CompletionPoll{ kind: .ready, responses: [CompletionResponse{ completions: items, dynamic_width: true, is_incomplete: true }] }
}

fn mention_group(item &Match) int {
	if item.kind == .recent_thread || (item.kind == .file && item.file.is_recent) { return 0 }
	if item.kind == .entry || item.kind == .branch_diff { return 1 }
	return 2
}

// BEGIN completion_provider adapted L1622
// Local commands aren't part of the prompt;
// END completion_provider adapted
// BEGIN completion_provider adapted L1623
// confirming one clears the typed text
// END completion_provider adapted
// BEGIN completion_provider adapted L1624
// rather than leaving `/keyword` behind.
// END completion_provider adapted
fn (task &CompletionTask) slash_completion(candidate &SlashCompletionCandidate, headers bool) !Completion {
	provider := &task.provider
	c := provider.host.core.get()
	range := task.range
	argument := &task.state.slash.argument
	match candidate.kind {
		.skill {
			mut value := provider.completion_for_skill(&candidate.skill, range, &task.workspace, task.style)!
			if headers {
				value.group = CompletionGroup{ key: 'skills', label: some_text('Skills') }
			}
			return value
		}
		.command {
			command := &candidate.command
			name := if command.source.present {
				'${command.source.value}:${command.name}'
			} else {
				command.name.clone()
			}
			text := if argument.present { '/${name} ${argument.value}' } else { '/${name} ' }
			mut icon := OptionalText{}
			if command.category == .native && command.name == 'compact' {
				icon = some_text(c.api.icon_path(c.id, 'compact')!)
			}
			confirm := new_confirm(Confirmation{ kind: .command, source: provider.source.clone(), missing_argument: command.requires_argument && !argument.present })
			mut result := Completion{ replace_range: range, new_text: text, label: build_slash_command_label(command, task.style.highlight_id), documentation: command.documentation.clone(), icon_path: icon, confirm: confirm }
			if headers { result.group = command.group() }
			return result
		}
		.local_command {
			command := candidate.local_command
			// A local action clears the typed slash text instead of inserting a
			// command into the prompt; the deferred callback invokes ThreadView.
			mut result := Completion{ replace_range: range, label: plain_label(command.label()), documentation: Documentation{ text: command.description() }, icon_path: some_text(c.api.icon_path(c.id, command.icon())!), confirm: new_confirm(Confirmation{ kind: .local_command, source: provider.source.clone(), local_command: command }) }
			if headers {
				result.group = CompletionGroup{ key: 'local-commands', label: some_text('Actions') }
			}
			return result
		}
	}
}

// BEGIN completion_provider adapted L1767
// If path is empty, this means we're matching with the root directory itself
// END completion_provider adapted
// BEGIN completion_provider adapted L1768
// so we use the path_prefix as the name
// END completion_provider adapted
fn (task &CompletionTask) match_completion(item &Match, snapshot &WorkspaceSnapshot) !CompletionResult {
	provider := &task.provider
	workspace := &task.workspace
	range := task.range
	match item.kind {
		.file {
			mat := &item.file.mat
			mut prefix := mat.path_prefix.clone()
			// Empty paths match the worktree root, whose actual root name wins
			// over the prefix used by the fuzzy candidate set.
			if mat.path.len == 0 {
				for wt in snapshot.worktrees {
					if wt.id == mat.worktree_id {
						prefix = wt.root_name.clone()
						break
					}
				}
			}
			path := ProjectPath{ worktree_id: mat.worktree_id, path: mat.path.clone() }
			return provider.completion_for_path(&path, &prefix, item.file.is_recent, mat.is_dir, range, workspace, &snapshot.project, task.style, snapshot.path_style)
		}
		.symbol {
			return provider.completion_for_symbol(&item.symbol.symbol, range, workspace, &snapshot.project, task.style)
		}
		.thread, .recent_thread {
			return CompletionResult{ found: true, value: provider.completion_for_thread(item.session.session_id.clone(), some_text(item.session.title.clone()), range, item.kind == .recent_thread, workspace)! }
		}
		.skill {
			return CompletionResult{ found: true, value: provider.completion_for_skill(&item.skill, range, workspace, task.style)! }
		}
		.fetch { return provider.completion_for_fetch(range, &item.fetch, workspace) }
		.entry { return provider.completion_for_entry(item.entry.entry, range, workspace) }
		.branch_diff {
			return CompletionResult{ found: true, value: provider.build_branch_diff_completion(&item.branch_diff.base_ref, range, workspace)! }
		}
	}
}
