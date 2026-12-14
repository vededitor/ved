module debuggernewprocess

import sync.arc

pub enum WorkKind {
	show
	scenarios
	matches
	convert
	start
	save
	locate
	definition
}

pub struct Work implements Drop {
pub mut:
	kind           WorkKind
	operation      []Operation
	stage          int
	target         []arc.Weak[Native]
	workspace      []arc.Weak[Native]
	modal          []arc.Weak[Native]
	panel          []arc.Weak[Native]
	configure      []arc.Weak[Native]
	cwd            []arc.Weak[Native]
	task_modal     []arc.Weak[Native]
	task_store     []arc.Arc[Native]
	languages      []arc.Arc[Native]
	retained       []arc.Arc[Native]
	contexts       []arc.Arc[TaskContexts]
	context        []ScenarioContext
	lsp_tasks      []ResolvedTask
	used_tasks     []ResolvedTask
	current_tasks  []ResolvedTask
	valid_adapters []string
	scenario       []DebugScenario
	source         []TaskSource
	template       []TaskTemplate
	text           string
	worktree       ?u64
	mode           NewProcessMode
	add_language   bool
	prefer_lsp     bool
	done           bool
	started        bool
}

@[markused]
pub fn (mut work Work) drop() {
	work.operation = []
	work.target = []
	work.workspace = []
	work.modal = []
	work.panel = []
	work.configure = []
	work.cwd = []
	work.task_modal = []
	work.task_store = []
	work.languages = []
	work.retained = []
	work.contexts = []
	work.context = []
	work.lsp_tasks = []
	work.used_tasks = []
	work.current_tasks = []
	work.valid_adapters = []
	work.scenario = []
	work.source = []
	work.template = []
	work.text = ''
	work.done = true
}

pub enum UpdateKind {
	contexts
	scenarios
	matches
	located
	show
}

pub struct Update implements Drop {
pub mut:
	kind          UpdateKind
	target        []arc.Weak[Native]
	modal         []arc.Weak[Native]
	panel         []arc.Weak[Native]
	configure     []arc.Weak[Native]
	cwd           []arc.Weak[Native]
	task_modal    []arc.Weak[Native]
	contexts      []arc.Arc[TaskContexts]
	context       []ScenarioContext
	candidates    []Candidate
	matches       []Match
	scenarios     []DebugScenario
	lsp_tasks     []ResolvedTask
	used_tasks    []ResolvedTask
	current_tasks []ResolvedTask
	text          string
	recent_count  int
	add_language  bool
}

@[markused]
pub fn (mut update Update) drop() {
	update.target = []
	update.modal = []
	update.panel = []
	update.configure = []
	update.cwd = []
	update.task_modal = []
	update.contexts = []
	update.context = []
	update.candidates = []
	update.matches = []
	update.scenarios = []
	update.lsp_tasks = []
	update.used_tasks = []
	update.current_tasks = []
	update.text = ''
}

fn notify_modal(modal &[]arc.Weak[Native], mut cx UiContext, dismiss bool) {
	if modal.len == 0 { return }
	mut owner := (*modal)[0].upgrade() or { return }
	defer { owner.drop() }
	if dismiss { cx.dismissed++ } else { cx.notifications++ }
}

fn (mut update Update) finish_show(mut host Host, mut cx UiContext) ! {
	if update.contexts.len == 0 { return }
	contexts := update.contexts[0].get()
	if contexts.active.len > 0 && contexts.active[0].cwd.len > 0 && update.configure.len > 0 && update.cwd.len > 0 {
		if mut configure := update.configure[0].upgrade() {
			defer { configure.drop() }
			if mut cwd := update.cwd[0].upgrade() {
				defer { cwd.drop() }
				if input_empty(&cwd, mut host)! {
					host.invoke(Request{ call: .set_input_text, entity: cwd.get().id, text: contexts.active[0].cwd[0].clone() })!
				}
			}
		}
	}
	if update.task_modal.len > 0 {
		if mut task_modal := update.task_modal[0].upgrade() {
			defer { task_modal.drop() }
			host.invoke(Request{ call: .tasks_loaded, entity: task_modal.get().id, contexts: update.contexts.clone(), tasks: update.lsp_tasks.clone(), other_tasks: update.used_tasks.clone(), third_tasks: update.current_tasks.clone(), flag: update.add_language })!
		}
	}
	notify_modal(&update.modal, mut cx, false)
}

pub fn (mut update Update) apply_delegate(mut delegate DebugDelegate, mut host Host, mut cx UiContext) !bool {
	if update.target.len == 0 { return true }
	mut target := update.target[0].upgrade() or {
		if update.kind == .show { update.finish_show(mut host, mut cx)! }
		if update.kind == .matches { cx.logs << 'debug picker was released' }
		return true
	}
	defer { target.drop() }
	if target.get().id != delegate.identity.get().id { return false }
	match update.kind {
		.contexts { delegate.task_contexts = update.contexts.clone() }
		.scenarios, .show {
			if update.recent_count > 0 {
				delegate.last_used_candidate_index = update.recent_count - 1
			}
			delegate.candidates = update.candidates.clone()
			if update.kind == .show {
				host.invoke(Request{ call: .refresh_picker, entity: delegate.identity.get().id })!
				update.finish_show(mut host, mut cx)!
			}
		}
		.matches { delegate.apply_matches(update.matches.clone(), update.text.clone()) }
		.located {
			if update.scenarios.len == 0 { return true }
			host.invoke(Request{ call: .telemetry, scenario: update.scenarios.clone(), text: 'ScenarioList' })!
			if update.panel.len > 0 {
				if mut panel := update.panel[0].upgrade() {
					defer { panel.drop() }
					context := if update.context.len > 0 {
						update.context[0].clone()
					} else {
						ScenarioContext{}
					}
					host.invoke(Request{ call: .start_session, entity: panel.get().id, scenario: update.scenarios.clone(), context: [context.task_context.clone()], worktree: context.worktree_id })!
				}
			}
			cx.dismissed++
		}
	}
	return true
}

pub fn (mut delegate DebugDelegate) apply_updates(mut host Host, mut cx UiContext) ! {
	mut retained := []Update{}
	cx.updates.reverse_in_place()
	for cx.updates.len > 0 {
		mut update := cx.updates.pop()
		if !update.apply_delegate(mut delegate, mut host, mut cx)! { retained << update }
	}
	cx.updates = retained
}

pub fn (mut modal NewProcessModal) apply_updates(mut host Host, mut cx UiContext) ! {
	modal.debug_picker.apply_updates(mut host, mut cx)!
}

struct OrderedTask {
	task     ResolvedTask
	position int
}

fn ordered_lsp_tasks(groups &[]LspGroup) []ResolvedTask {
	mut ordered := []ResolvedTask{}
	for group in *groups {
		mut tasks := []OrderedTask{}
		for index, task in group.tasks {
			tasks << OrderedTask{ task: task.clone(), position: index }
		}
		tasks.sort_with_compare(fn (left &OrderedTask, right &OrderedTask) int {
			if left.task.location != none && right.task.location == none { return -1 }
			if left.task.location == none && right.task.location != none { return 1 }
			order := compare_strings(&left.task.label, &right.task.label)
			return if order == 0 { left.position - right.position } else { order }
		})
		for item in tasks {
			ordered << ResolvedTask{ source: group.source.clone(), label: item.task.label.clone(), payload: item.task.payload.clone(), location: item.task.location }
		}
	}
	return ordered
}

fn (work &Work) show_update(candidates []Candidate, recent_count int) Update {
	return Update{ kind: .show, target: work.target.clone(), modal: work.modal.clone(), configure: work.configure.clone(), cwd: work.cwd.clone(), task_modal: work.task_modal.clone(), contexts: work.contexts.clone(), candidates: candidates, lsp_tasks: work.lsp_tasks.clone(), used_tasks: work.used_tasks.clone(), current_tasks: work.current_tasks.clone(), add_language: work.add_language, recent_count: recent_count }
}

pub fn (mut work Work) poll(mut host Host, mut cx UiContext) !bool {
	if work.done { return true }
	if work.kind == .start && !work.started {
		mut modal := work.modal[0].upgrade() or {
			work.drop()
			return true
		}
		modal.drop()
		work.started = true
	}
	mut response := Reply{}
	defer { response.drop() }
	if work.operation.len > 0 {
		response = host.poll(&work.operation[0]) or {
			work.operation[0].completed = true
			work.operation = []
			if work.kind == .convert || work.kind == .start || (work.kind == .save && work.stage == 0) {
				Reply{}
			} else {
				return err
			}
		}
		if response.pending { return false }
		if work.operation.len > 0 {
			work.operation[0].completed = true
			work.operation = []
		}
	}
	match work.kind {
		.convert {
			work.scenario = response.converted.clone()
			work.done = true
			return true
		}
		.matches {
			cx.updates << Update{ kind: .matches, target: work.target.clone(), matches: response.matches.clone(), text: work.text.clone() }
		}
		.scenarios {
			mut picker := work.target[0].upgrade() or {
				work.drop()
				return true
			}
			defer { picker.drop() }
			if work.languages.len == 0 { return error('missing language registry owner') }
			candidates := resolved_candidates(&response.recent, &response.scenarios, &work.valid_adapters, &work.languages[0], mut host)!
			cx.updates << Update{ kind: .scenarios, target: work.target.clone(), candidates: candidates, recent_count: response.recent.len }
		}
		.start {
			if response.converted.len == 0 {
				return error('debug config not found in mode: ${work.mode}')
			}
			mut panel := work.panel[0].upgrade() or { return error('debug panel was released') }
			defer { panel.drop() }
			host.invoke(Request{ call: .telemetry, scenario: response.converted.clone(), text: 'Custom' })!
			context := &work.context[0]
			host.invoke(Request{ call: .start_session, entity: panel.get().id, scenario: response.converted.clone(), context: [context.task_context.clone()], worktree: context.worktree_id })!
			notify_modal(&work.modal, mut cx, true)
		}
		.save {
			if work.stage == 0 {
				if response.converted.len == 0 { return error('no scenario to save') }
				if work.contexts.len == 0 { return error('no task contexts') }
				worktree := work.contexts[0].get().worktree or { return error('no active worktree') }
				mut modal := work.modal[0].upgrade() or { return error('modal was released') }
				defer { modal.drop() }
				mut panel := work.panel[0].upgrade() or { return error('debug panel was released') }
				defer { panel.drop() }
				operation := host.start(Request{ async_call: .save_scenario, entity: panel.get().id, scenario: response.converted.clone(), worktree: worktree })!
				work.operation = [operation]
				work.stage = 1
				return false
			}
			notify_modal(&work.modal, mut cx, true)
		}
		.definition {
			if work.stage == 0 {
				mut panel := work.panel[0].upgrade() or {
					work.drop()
					return true
				}
				defer { panel.drop() }
				operation := host.start(Request{ async_call: .go_definition, entity: panel.get().id, source: work.source.clone(), scenario: work.scenario.clone(), worktree: work.worktree })!
				work.operation = [operation]
				work.stage = 1
				return false
			}
		}
		.locate {
			if response.converted.len > 0 {
				cx.updates << Update{ kind: .located, target: work.target.clone(), panel: work.panel.clone(), scenarios: response.converted.clone(), context: work.context.clone() }
			} else if work.stage < work.retained.len {
				// TODO: use a more informative label than "one-off"
				operation := host.start(Request{ async_call: .locate_scenario, entity: work.retained[work.stage].get().id, template: work.template.clone(), text: work.text.clone(), other: 'one-off', retained: [work.retained[work.stage].clone()] })!
				work.operation = [operation]
				work.stage++
				return false
			}
		}
		.show {
			if work.stage == 0 {
				if response.contexts.len == 0 {
					return error('task context future returned no context')
				}
				work.contexts = [response.contexts.pop()]
				mut workspace := work.workspace[0].upgrade() or {
					work.drop()
					return true
				}
				defer { workspace.drop() }
				// Get LSP tasks and filter out based on language vs lsp preference
				contexts := work.contexts[0].get()
				work.prefer_lsp = host.invoke(Request{ call: .prefer_lsp, entity: workspace.get().id })!.flag
				operation := host.start(Request{ async_call: .lsp_tasks, entity: workspace.get().id, texts: contexts.lsp_sources.clone(), selection: contexts.latest_selection })!
				work.operation = [operation]
				work.stage = 1
				return false
			}
			if work.stage == 1 {
				work.add_language = !work.prefer_lsp || response.lsp_groups.len == 0
				work.lsp_tasks = ordered_lsp_tasks(&response.lsp_groups)
				inventory := host.invoke(Request{ call: .inventory, entity: work.task_store[0].get().id })!
				if !inventory.flag {
					work.drop()
					return true
				}
				operation := host.start(Request{ async_call: .inventory_tasks, entity: work.task_store[0].get().id, contexts: work.contexts.clone() })!
				work.operation = [operation]
				work.stage = 2
				return false
			}
			if work.stage == 2 {
				work.used_tasks = response.tasks.clone()
				work.current_tasks = response.other_tasks.clone()
				mut picker := work.target[0].upgrade() or {
					mut update := work.show_update([], 0)
					update.finish_show(mut host, mut cx)!
					work.drop()
					return true
				}
				defer { picker.drop() }
				cx.updates << Update{ kind: .contexts, target: work.target.clone(), contexts: work.contexts.clone() }
				valid := host.invoke(Request{ call: .enumerate_adapters })!
				work.valid_adapters = valid.texts.clone()
				operation := host.start(Request{ async_call: .list_scenarios, entity: work.task_store[0].get().id, contexts: work.contexts.clone(), tasks: work.lsp_tasks.clone(), other_tasks: work.current_tasks.clone(), flag: work.add_language })!
				work.operation = [operation]
				work.stage = 3
				return false
			}
			candidates := resolved_candidates(&response.recent, &response.scenarios, &work.valid_adapters, &work.languages[0], mut host)!
			cx.updates << work.show_update(candidates, response.recent.len)
		}
	}
	work.drop()
	return true
}

pub fn poll_detached(mut host Host, mut cx UiContext) {
	mut pending := []Work{}
	cx.detached.reverse_in_place()
	for cx.detached.len > 0 {
		mut work := cx.detached.pop()
		completed := work.poll(mut host, mut cx) or {
			if work.kind == .save {
				cx.prompts << 'Failed to edit debug.json: ${err.msg()}'
			} else if work.kind in [WorkKind.start, .matches] {
				cx.logs << err.msg()
			}
			work.drop()
			true
		}
		if !completed { pending << work }
	}
	cx.detached = pending
}
