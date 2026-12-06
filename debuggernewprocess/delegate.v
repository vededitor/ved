module debuggernewprocess

import encoding.utf8
import sync.arc

pub fn new_debug_delegate(identity arc.Arc[Native], panel arc.Weak[Native], task_store arc.Arc[Native]) DebugDelegate {
	return DebugDelegate{ identity: identity, task_store: task_store, debug_panel: panel }
}

fn join_relative(left &string, right &string) string {
	if left.len == 0 { return right.clone() }
	if right.len == 0 { return left.clone() }
	return left.trim_right('/') + '/' + right.trim_left('/')
}

fn final_component(path &string) string {
	parts := path.trim_right('/').split('/')
	return if parts.len == 0 { '' } else { parts.last().clone() }
}

pub fn (delegate &DebugDelegate) get_task_subtitle(kind &[]TaskSource, context &[]ScenarioContext, mut host Host) ![]string {
	if kind.len > 0 {
		source := &(*kind)[0]
		match source.kind {
			.worktree {
				mut panel := delegate.debug_panel.upgrade() or { return [] }
				defer { panel.drop() }
				response := host.invoke(Request{ call: .project_info, entity: panel.get().id })!
				if response.project.len == 0 { return [] }
				project := &response.project[0]
				mut path := source.directory.clone()
				if project.visible_worktrees > 1 && source.worktree_id in project.root_names {
					root := project.root_names[source.worktree_id].clone()
					path = join_relative(&root, &source.directory)
				}
				last := final_component(&path)
				if last == '.zed' {
					path += '/debug.json'
				} else if last == '.vscode' {
					path += '/launch.json'
				}
				if project.windows_paths { path = path.replace('/', '\\') }
				return [path]
			}
			.abs_path { return [source.path.clone()] }
			.lsp { return ['LSP: ${source.language_name}'] }
			.language { return ['Language: ${source.language_name}'] }
			.user_input {}
		}
	}
	if context.len > 0 {
		variables := &(*context)[0].task_context.variables
		if 'ZED_RELATIVE_FILE' in *variables { return ['in ${(*variables)['ZED_RELATIVE_FILE']}'] }
		if 'ZED_DIRNAME' in *variables { return ['in ${(*variables)['ZED_DIRNAME']}/'] }
	}
	return []
}

fn whitespace_words(text &string) []string {
	mut words := []string{}
	mut current := []rune{}
	for character in text.runes() {
		if utf8.is_space(character) {
			if current.len > 0 {
				words << current.string()
				current = []
			}
		} else {
			current << character
		}
	}
	if current.len > 0 { words << current.string() }
	return words
}

pub fn get_scenario_language(languages &arc.Arc[Native], scenario DebugScenario, mut host Host) !Candidate {
	registered := host.invoke(Request{ call: .language_names, entity: languages.get().id })!
	adapter := host.invoke(Request{ call: .adapter_language, text: scenario.adapter.clone() })!
	mut language := adapter.texts.clone()
	if language.len == 0 {
		for word in whitespace_words(&scenario.label) {
			for name in registered.texts {
				if name.to_lower_ascii() == word.to_lower_ascii() {
					language = [name.clone()]
					break
				}
			}
			if language.len > 0 { break }
		}
	}
	return Candidate{ language: language, scenario: scenario }
}

fn resolved_candidates(recent &[]ScenarioRecord, scenarios &[]ScenarioRecord, valid &[]string, languages &arc.Arc[Native], mut host Host) ![]Candidate {
	mut candidates := []Candidate{}
	mut hide_vscode := false
	for record in *scenarios {
		if record.source.len > 0 && record.source[0].kind == .worktree && final_component(&record.source[0].directory) == '.zed' {
			hide_vscode = true
			break
		}
	}
	for record in *recent {
		candidate := get_scenario_language(languages, record.scenario.clone(), mut host)!
		candidates << Candidate{ language: candidate.language.clone(), scenario: candidate.scenario.clone(), context: record.context.clone() }
	}
	for record in *scenarios {
		if record.source.len > 0 && record.source[0].kind == .worktree && hide_vscode && final_component(&record.source[0].directory) == '.vscode' {
			continue
		}
		if record.scenario.adapter !in *valid { continue }
		candidate := get_scenario_language(languages, record.scenario.clone(), mut host)!
		candidates << Candidate{ source: record.source.clone(), language: candidate.language.clone(), scenario: candidate.scenario.clone() }
	}
	return candidates
}

pub fn (mut delegate DebugDelegate) tasks_loaded(contexts arc.Arc[TaskContexts], languages arc.Arc[Native], lsp_tasks []ResolvedTask, current []ResolvedTask, add_language bool, mut host Host) !Work {
	delegate.task_contexts = [contexts.clone()]
	inventory := host.invoke(Request{ call: .inventory, entity: delegate.task_store.get().id })!
	mut operations := []Operation{}
	if inventory.flag {
		operations << host.start(Request{ async_call: .list_scenarios, entity: delegate.task_store.get().id, contexts: [contexts], tasks: lsp_tasks, other_tasks: current, flag: add_language })!
	}
	valid := host.invoke(Request{ call: .enumerate_adapters })!
	return Work{ kind: .scenarios, operation: operations, target: [delegate.identity.downgrade()], languages: [languages], valid_adapters: valid.texts.clone() }
}

pub fn delegate_name() string { return 'debug scenario picker' }

pub fn (delegate &DebugDelegate) match_count() int { return delegate.matches.len }

pub fn (delegate &DebugDelegate) selected_index() int { return delegate.selected_index_value }

pub fn (mut delegate DebugDelegate) set_selected_index(index int) {
	delegate.selected_index_value = index
}

pub fn (delegate &DebugDelegate) placeholder_text() string {
	return 'Find a debug task, or debug a command'
}

pub fn (delegate &DebugDelegate) update_matches(query string, mut host Host) !Work {
	mut candidates := []Match{}
	for index, candidate in &delegate.candidates {
		candidates << Match{ candidate_id: index, string_value: candidate.scenario.label.clone() }
	}
	operation := host.start(Request{ async_call: .fuzzy, text: query.clone(), matches: candidates, flag: true, flag2: true, limit: 1000 })!
	return Work{ kind: .matches, operation: [operation], target: [delegate.identity.downgrade()], text: query }
}

pub fn (delegate &DebugDelegate) separators_after_indices() []int {
	return if index := delegate.divider_index { [index] } else { []int{} }
}

pub fn (mut delegate DebugDelegate) apply_matches(matches []Match, query string) {
	delegate.matches = matches
	delegate.prompt = query
	delegate.divider_index = none
	if last := delegate.last_used_candidate_index {
		mut low := 0
		mut high := delegate.matches.len
		for low < high {
			middle := low + (high - low) / 2
			if delegate.matches[middle].candidate_id <= last {
				low = middle + 1
			} else {
				high = middle
			}
		}
		if low != 0 { delegate.divider_index = low - 1 }
	}
	if delegate.matches.len == 0 {
		delegate.selected_index_value = 0
	} else if delegate.selected_index_value >= delegate.matches.len {
		delegate.selected_index_value = delegate.matches.len - 1
	}
}

fn (delegate &DebugDelegate) active_context() ScenarioContext {
	if delegate.task_contexts.len > 0 {
		contexts := delegate.task_contexts[0].get()
		if contexts.active.len > 0 {
			return ScenarioContext{ task_context: contexts.active[0].clone(), worktree_id: contexts.worktree }
		}
	}
	return ScenarioContext{}
}

pub fn (delegate &DebugDelegate) confirm_input(mut host Host, mut cx UiContext) ! {
	text := delegate.prompt.clone()
	context := delegate.active_context()
	parsed := split_command(&text, mut host)
	// TODO: rename using command as label
	task := TaskTemplate{ label: 'one-off', command: parsed.command.clone(), env: parsed.env.clone(), args: parsed.args.clone() }
	if delegate.task_contexts.len == 0 || delegate.task_contexts[0].get().buffer.len == 0 { return }
	buffer := &delegate.task_contexts[0].get().buffer[0]
	settings := host.invoke(Request{ call: .buffer_debuggers, entity: buffer.get().id })!
	mut adapters := settings.texts.clone()
	if adapters.len == 0 {
		language := host.invoke(Request{ call: .language_info, entity: buffer.get().id })!
		if language.language.len > 0 { adapters = language.language[0].debuggers.clone() }
	}
	if adapters.len == 0 { return }
	mut locators := host.invoke(Request{ call: .locators })!
	mut retained := []arc.Arc[Native]{}
	locators.handles.reverse_in_place()
	for locators.handles.len > 0 { retained << locators.handles.pop() }
	cx.detached << Work{ kind: .locate, target: [delegate.identity.downgrade()], panel: [delegate.debug_panel.clone()], retained: retained, template: [task], context: [context], text: adapters[0].clone() }
}

pub fn (mut delegate DebugDelegate) confirm(secondary bool, mut host Host, mut cx UiContext) ! {
	if delegate.selected_index_value < 0 || delegate.selected_index_value >= delegate.matches.len {
		return
	}
	index := delegate.matches[delegate.selected_index_value].candidate_id
	if index < 0 || index >= delegate.candidates.len { return }
	candidate := &delegate.candidates[index]
	context := if candidate.context.len > 0 {
		candidate.context[0].clone()
	} else {
		delegate.active_context()
	}
	if secondary {
		if candidate.source.len == 0 { return }
		worktree := context.worktree_id or { return }
		cx.detached << Work{ kind: .definition, panel: [delegate.debug_panel.clone()], source: candidate.source.clone(), scenario: [candidate.scenario.clone()], worktree: worktree }
	} else {
		host.invoke(Request{ call: .telemetry, scenario: [candidate.scenario.clone()], text: 'ScenarioList' })!
		if mut panel := delegate.debug_panel.upgrade() {
			defer { panel.drop() }
			host.invoke(Request{ call: .start_session, entity: panel.get().id, scenario: [candidate.scenario.clone()], context: [context.task_context.clone()], worktree: context.worktree_id })!
		}
	}
	cx.dismissed++
}

pub fn (mut delegate DebugDelegate) dismissed(mut cx UiContext) { cx.dismissed++ }

fn unicode_trim(text &string) string {
	characters := text.runes()
	mut first := 0
	mut last := characters.len
	for first < last && utf8.is_space(characters[first]) { first++ }
	for last > first && utf8.is_space(characters[last - 1]) { last-- }
	return characters[first..last].string()
}
