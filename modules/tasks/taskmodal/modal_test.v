// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module taskmodal

import sync.arc
import modules.tasks.tasktemplate as task

struct NoRelease implements Drop, NativeRelease {}
fn (mut value NoRelease) release(_ u64) {}
fn (mut value NoRelease) drop() {}
fn fixture_handle(id u64) arc.Arc[NativeHandle] { return native_handle(id, NoRelease{}) }
struct WaitCapture implements Drop, NativeRelease {
mut:
	owners []arc.Arc[NativeHandle]
	contexts []arc.Arc[TaskContexts]
	queries []arc.Arc[string]
	candidates []StringCandidate
	handlers []ModalHandler
	releases arc.Atomic[int]
}
fn (mut capture WaitCapture) release(_ u64) { capture.releases.add(1) }
fn (mut capture WaitCapture) drop() {
	release_handles(mut capture.owners)
	for capture.contexts.len > 0 { value := capture.contexts.pop(); drop_owned(value) }
	for capture.queries.len > 0 { value := capture.queries.pop(); drop_owned(value) }
	for capture.candidates.len > 0 { value := capture.candidates.pop(); drop_owned(value) }
	for capture.handlers.len > 0 { value := capture.handlers.pop(); drop_owned(value) }
	capture.releases.drop()
	unsafe { capture.owners.free(); capture.contexts.free(); capture.queries.free(); capture.candidates.free(); capture.handlers.free() }
}
struct MockHost {
mut:
	workspace arc.Arc[NativeHandle] = fixture_handle(1)
	modal_owner_value arc.Arc[NativeHandle] = fixture_handle(2)
	picker arc.Arc[NativeHandle] = fixture_handle(3)
	store arc.Arc[NativeHandle] = fixture_handle(4)
	releases arc.Atomic[int] = arc.new_atomic(0)
	next_id u64 = 20
	inventory bool = true
	prefer_lsp bool
	lsp_available bool = true
	can_apply bool = true
	resolve bool = true
	context_choice ContextChoice
	inventory_results []InventoryPoll
	lsp_results []LspPoll
	fuzzy_results []FuzzyPoll
	candidate_commands []CandidatesCommand
	match_commands []MatchesCommand
	delete_commands []DeleteCommand
	delegates []TasksModalDelegate
	forwarded []ModalForward
	scheduled []Candidate
	omit_history []bool
	deleted []string
	refreshes int
	dismisses int
	missing int
	stops int
	prevents int
	embedded bool
	modifier Modifiers
	last_task bool
	footers []FooterAction
	fuzzy_options []FuzzyOptions
	fuzzy_labels [][]string
	fuzzy_query_weaks []arc.Weak[string]
	lsp_workspace_counts []u64
	resolved_contexts []TaskContext
	icon_path ?string = 'rust.svg'
}
fn (mut host MockHost) lease(capture WaitCapture) arc.Arc[NativeHandle] { host.next_id++; return native_handle(host.next_id, capture) }
fn (mut host MockHost) active_context(_ &TaskContexts) ContextChoice { return host.context_choice }
fn (mut host MockHost) resolve_task(_ &SourceKind, template &task.TaskTemplate, context &TaskContext) ?ResolvedTask {
	if !host.resolve { return none }
	host.resolved_contexts << context.clone()
	return fixture_resolved(template.clone(), template.label.clone(), template.label.clone(), template.command.clone())
}
fn (mut host MockHost) delete_history(_ u64, id &string) { host.deleted << id.clone() }
fn (mut host MockHost) has_inventory(_ u64) bool { return host.inventory }
fn (mut host MockHost) new_picker(delegate TasksModalDelegate, embedded bool) arc.Arc[NativeHandle] { host.delegates << delegate; host.embedded = embedded; return host.picker.clone() }
fn (mut host MockHost) modal_owner() arc.Weak[NativeHandle] { return host.modal_owner_value.downgrade() }
fn (mut host MockHost) subscribe_modal(picker arc.Arc[NativeHandle], handler ModalHandler) arc.Arc[NativeHandle] { return host.lease(WaitCapture{owners: [picker], handlers: [handler], releases: host.releases.clone()}) }
fn (mut host MockHost) forward_modal_event(command ModalForward) { host.forwarded << command }
fn (mut host MockHost) picker_focus(_ u64) arc.Arc[NativeHandle] { return fixture_handle(7) }
fn (mut host MockHost) apply_candidates(command CandidatesCommand) bool { if !host.can_apply { return false }; host.candidate_commands << command; return true }
fn (mut host MockHost) apply_matches(command MatchesCommand) bool { if !host.can_apply { return false }; host.match_commands << command; return true }
fn (mut host MockHost) refresh_picker(_ u64) { host.refreshes++ }
fn (mut host MockHost) begin_used_current(store arc.Arc[NativeHandle], contexts arc.Arc[TaskContexts]) arc.Arc[NativeHandle] { return host.lease(WaitCapture{owners: [store], contexts: [contexts], releases: host.releases.clone()}) }
fn (mut host MockHost) poll_used_current(_ u64) InventoryPoll { if host.inventory_results.len == 0 { return InventoryPoll{} }; return host.inventory_results.pop_left() }
fn (mut host MockHost) begin_lsp(_ &NativeHandle, sources []arc.Arc[NativeHandle], selection []arc.Arc[NativeHandle]) ?LspRequest {
	if !host.lsp_available { return none }
	host.lsp_workspace_counts << host.workspace.strong_count()
	mut owners := sources
	mut anchors := selection
	for anchors.len > 0 { owners << anchors.pop() }
	return LspRequest{prefer_lsp: host.prefer_lsp, wait: host.lease(WaitCapture{owners: owners, releases: host.releases.clone()})}
}
fn (mut host MockHost) poll_lsp(_ u64) LspPoll { if host.lsp_results.len == 0 { return LspPoll{} }; return host.lsp_results.pop_left() }
fn (mut host MockHost) begin_fuzzy(candidates []StringCandidate, query arc.Arc[string], options FuzzyOptions) arc.Arc[NativeHandle] {
	host.fuzzy_options << options
	mut labels := []string{}
	for candidate in candidates { labels << candidate.text.clone() }
	host.fuzzy_labels << labels; host.fuzzy_query_weaks << query.downgrade()
	return host.lease(WaitCapture{queries: [query], candidates: candidates, releases: host.releases.clone()})
}
fn (mut host MockHost) poll_fuzzy(_ u64) FuzzyPoll { if host.fuzzy_results.len == 0 { return FuzzyPoll{} }; return host.fuzzy_results.pop_left() }
fn (mut host MockHost) report_missing_picker() { host.missing++ }
fn (mut host MockHost) schedule_resolved(_ &NativeHandle, candidate Candidate, omit bool) { host.scheduled << candidate; host.omit_history << omit }
fn (mut host MockHost) emit_dismiss() { host.dismisses++ }
fn (mut host MockHost) icon_for_language(name &string) ?string { assert *name == 'rust'; if path := host.icon_path { return path.clone() }; return none }
fn (mut host MockHost) unicode_lowercase(value &string) string { return value.to_lower() }
fn (mut host MockHost) truncate_and_trailoff(value &string, maximum int) string { assert maximum == 30; if value.len <= maximum { return value.clone() }; return value[..maximum] + '…' }
fn (mut host MockHost) current_modifiers() Modifiers { return host.modifier }
fn (mut host MockHost) inventory_status(_ u64) InventoryStatus { return InventoryStatus{available: host.inventory, has_last: host.last_task} }
fn (mut host MockHost) key_binding(_ FooterAction) ?arc.Arc[NativeHandle] { return fixture_handle(9) }
fn (mut host MockHost) dispatch_footer(action FooterAction) { host.footers << action }
fn (mut host MockHost) dispatch_delete(command DeleteCommand) { host.delete_commands << command }
fn (mut host MockHost) stop_propagation() { host.stops++ }
fn (mut host MockHost) prevent_default() { host.prevents++ }
fn (mut host MockHost) flush(mut delegate TasksModalDelegate) {
	for host.candidate_commands.len > 0 { mut command := host.candidate_commands.pop_left(); command.apply(mut delegate, mut host) }
	for host.match_commands.len > 0 { mut command := host.match_commands.pop_left(); command.apply(mut delegate) }
	for host.delete_commands.len > 0 { command := host.delete_commands.pop_left(); command.apply(mut delegate, mut host) }
}
fn fixture_resolved(template task.TaskTemplate, resolved_label string, display string, command string) ResolvedTask {
	return ResolvedTask{value: task.ResolvedTask{id: display.clone(), original_task: template, resolved_label: resolved_label, resolved: task.SpawnInTerminal{label: display, command_label: command}}}
}
fn fixture_candidate(label string, kind SourceType) Candidate {
	return Candidate{source: SourceKind{kind: kind, name: 'Rust'}, task: fixture_resolved(task.TaskTemplate{label: label.clone(), command: label.clone()}, label.clone(), label.clone(), label)}
}
fn fixture_delegate(mut host MockHost, overrides ?TaskOverrides) TasksModalDelegate { return new_delegate(host.store.clone(), arc.new(TaskContexts{}), overrides, host.workspace.downgrade()) }
fn candidate_labels(values &[]Candidate) []string { mut result := []string{}; for index in 0 .. values.len { result << (*values)[index].task.display_label().clone() }; return result }

fn test_delegate_defaults_placeholder_and_exact_unicode_whitespace_oneshot() {
	mut host := MockHost{}
	mut delegate := fixture_delegate(mut host, TaskOverrides{reveal_target: .center})
	mut placeholder := delegate.placeholder_text()
	assert *placeholder.get() == 'Find a task, or run a command in the central pane'
	assert name() == 'tasks modal' && delegate.match_count() == 0 && delegate.selected_index() == 0
	placeholder.drop()
	for blank in ['', '\t\n', '\u0085\u00a0\u2007\u202f\u3000'] { delegate.prompt = arc.new(blank.clone()); assert delegate.spawn_oneshot(mut host) == none }
	delegate.prompt = arc.new('  echo hi  '.to_owned())
	value := delegate.spawn_oneshot(mut host) or { panic('oneshot missing') }
	assert value.source.kind == .user_input && value.task.value.original_task.command == '  echo hi  '
	assert value.task.value.original_task.reveal_target == .center
	delegate.prompt = arc.new('\u200b'.to_owned())
	value_nonblank := delegate.spawn_oneshot(mut host) or { panic('zero-width space is not Rust whitespace') }
	assert value_nonblank.task.value.original_task.label == '\u200b'
}

fn test_lsp_merge_sorts_inside_each_group_stably_and_preserves_used_boundary() {
	mut result := []Candidate{}
	groups := [LspGroup{source: SourceKind{kind: .lsp, name: 'first'}, tasks: [located_task(false, fixture_resolved(task.TaskTemplate{}, 'z', 'no-location', '')), located_task(true, fixture_resolved(task.TaskTemplate{}, 'b', 'located-b', '')), located_task(true, fixture_resolved(task.TaskTemplate{}, 'a', 'equal-first', '')), located_task(true, fixture_resolved(task.TaskTemplate{}, 'a', 'equal-second', ''))]}, LspGroup{source: SourceKind{kind: .lsp, name: 'second'}, tasks: [located_task(true, fixture_resolved(task.TaskTemplate{}, 'a', 'second-group', ''))]}]
	merge_candidates([fixture_candidate('history', .worktree)], groups, [fixture_candidate('language', .language), fixture_candidate('worktree', .worktree)], true, mut result)
	assert candidate_labels(&result) == ['history', 'equal-first', 'equal-second', 'located-b', 'no-location', 'second-group', 'worktree']
	assert result[5].source.name == 'second'
}

fn test_nonempty_empty_lsp_groups_still_suppress_current_language_tasks() {
	mut empty_groups := []Candidate{}
	merge_candidates([]Candidate{}, [LspGroup{source: SourceKind{kind: .lsp}}], [fixture_candidate('language', .language)], true, mut empty_groups)
	assert empty_groups.len == 0
	mut no_groups := []Candidate{}
	merge_candidates([]Candidate{}, []LspGroup{}, [fixture_candidate('language', .language)], true, mut no_groups)
	assert candidate_labels(&no_groups) == ['language']
	mut not_preferred := []Candidate{}
	merge_candidates([]Candidate{}, [LspGroup{source: SourceKind{kind: .lsp}}], [fixture_candidate('language', .language)], false, mut not_preferred)
	assert not_preferred.len == 1
}

fn test_match_completion_stably_groups_history_computes_divider_and_clamps_selection() {
	mut host := MockHost{}
	mut delegate := fixture_delegate(mut host, none)
	delegate.last_used_candidate_index = 1; delegate.selected = 20
	mut command := MatchesCommand{owner: host.picker.clone(), query: arc.new('query'.to_owned()), matches: [StringMatch{candidate_id: 4, text: 'four'}, StringMatch{candidate_id: 1, text: 'one'}, StringMatch{candidate_id: 0, text: 'zero'}, StringMatch{candidate_id: 3, text: 'three'}]}
	command.apply(mut delegate)
	assert delegate.matches.map(it.candidate_id) == [1, 0, 4, 3]
	assert delegate.divider_index == ?int(1) && delegate.selected_index() == 3
	assert delegate.separators_after_indices() == [1] && *delegate.prompt.get() == 'query'
	mut empty := MatchesCommand{owner: host.picker.clone(), query: arc.new(''.to_owned())}
	empty.apply(mut delegate)
	assert delegate.selected_index() == 0 && delegate.divider_index == none
}

fn test_async_inventory_lsp_and_fuzzy_waits_release_captures_without_mutable_borrow() {
	mut host := MockHost{prefer_lsp: true}
	mut delegate := fixture_delegate(mut host, none)
	host.inventory_results << InventoryPoll{ready: true, used: [fixture_candidate('history', .worktree)], current: [fixture_candidate('current', .language)]}
	host.lsp_results << LspPoll{ready: true, groups: [LspGroup{source: SourceKind{kind: .lsp, name: 'Rust'}, tasks: [located_task(true, fixture_resolved(task.TaskTemplate{}, 'lsp', 'lsp', 'lsp'))]}]}
	host.fuzzy_results << FuzzyPoll{ready: true, matches: [StringMatch{candidate_id: 1, text: 'lsp'}, StringMatch{candidate_id: 0, text: 'history'}]}
	contexts_weak := delegate.task_contexts.downgrade()
	mut work := delegate.update_matches('q'.to_owned(), host.picker.downgrade(), mut host)
	assert work.phase == .inventory && host.store.strong_count() == 3
	assert !work.poll(mut host) && work.phase == .lsp
	assert host.workspace.strong_count() == 1 && host.lsp_workspace_counts == [u64(2)]
	assert host.releases.load() == 1
	assert !work.poll(mut host) && work.phase == .fuzzy
	host.flush(mut delegate)
	assert delegate.last_used_candidate_index == ?int(0)
	assert host.fuzzy_labels == [['history', 'lsp']]
	assert host.fuzzy_options[0].smart_case && host.fuzzy_options[0].penalize_length && host.fuzzy_options[0].limit == 1000
	assert work.poll(mut host) && host.releases.load() == 3
	host.flush(mut delegate)
	assert delegate.matches.map(it.candidate_id) == [0, 1] && delegate.divider_index == ?int(0)
	assert delegate.task_contexts.strong_count() == 1 && host.store.strong_count() == 2
	query_weak := host.fuzzy_query_weaks[0].clone()
	delegate.drop()
	assert contexts_weak.upgrade() == none && query_weak.upgrade() == none
}

fn test_pending_update_cancellation_releases_context_query_and_native_wait() {
	mut host := MockHost{}
	mut delegate := fixture_delegate(mut host, none)
	mut work := delegate.update_matches('cancel'.to_owned(), host.picker.downgrade(), mut host)
	assert !work.poll(mut host)
	assert delegate.task_contexts.strong_count() == 2
	weak := delegate.task_contexts.downgrade()
	delegate.drop()
	work.drop()
	assert weak.upgrade() == none && host.store.strong_count() == 1 && host.releases.load() == 1
}

fn test_cached_candidates_and_missing_inventory_skip_inventory_and_workspace_loss_yields_empty_candidates() {
	mut host := MockHost{inventory: false}
	mut delegate := fixture_delegate(mut host, none)
	mut absent := delegate.update_matches('x', host.picker.downgrade(), mut host)
	assert absent.phase == .fuzzy && host.fuzzy_labels == [[]string{}]
	absent.drop()
	delegate.candidates_loaded = true; delegate.candidates = [fixture_candidate('cached', .worktree)]
	mut cached := delegate.update_matches('x', host.picker.downgrade(), mut host)
	assert cached.phase == .fuzzy && host.fuzzy_labels[1] == ['cached']
	cached.drop()
	delegate.candidates_loaded = false; host.inventory = true
	host.inventory_results << InventoryPoll{ready: true, used: [fixture_candidate('discarded', .worktree)]}
	mut missing := delegate.update_matches('x', host.picker.downgrade(), mut host)
	host.workspace.drop()
	assert !missing.poll(mut host) && missing.phase == .fuzzy
	assert host.fuzzy_labels[2].len == 0
	missing.drop()
}

fn test_confirm_clones_selected_task_applies_override_and_dismisses_after_workspace_loss() {
	mut host := MockHost{}
	mut delegate := fixture_delegate(mut host, TaskOverrides{reveal_target: .center})
	delegate.candidates_loaded = true; delegate.candidates = [fixture_candidate('run', .worktree)]; delegate.matches = [StringMatch{candidate_id: 0, text: 'run'}]
	assert delegate.confirm_completion('ignored') == ?string('run')
	delegate.confirm(true, mut host)
	assert host.scheduled.len == 1 && host.omit_history == [true] && host.dismisses == 1
	assert host.scheduled[0].task.value.resolved.reveal_target == .center
	assert delegate.candidates[0].task.value.resolved.reveal_target == .dock
	host.workspace.drop(); delegate.confirm(false, mut host)
	assert host.scheduled.len == 1 && host.dismisses == 2
	delegate.set_selected_index(4)
	assert delegate.confirm_completion('ignored') == none
	delegate.confirm(false, mut host); assert host.dismisses == 2
	delegate.dismissed(mut host); assert host.dismisses == 3
}

fn test_confirm_input_preserves_command_whitespace_and_context_override() {
	mut host := MockHost{context_choice: ContextChoice{kind: .active_item}}
	mut delegate := fixture_delegate(mut host, TaskOverrides{reveal_target: .center})
	delegate.task_contexts = arc.new(TaskContexts{active_item: [ItemContext{context: TaskContext{task_variables: {'ZED_FILE': 'source.rs'}}}]})
	delegate.prompt = arc.new(' echo hi '.to_owned()); delegate.confirm_input(true, mut host)
	assert host.scheduled.len == 1 && host.dismisses == 1
	assert host.scheduled[0].task.value.original_task.command == ' echo hi '
	assert host.scheduled[0].task.value.resolved.reveal_target == .center
	assert host.resolved_contexts[0].task_variables['ZED_FILE'] == 'source.rs'
	host.resolve = false; delegate.confirm_input(false, mut host); assert host.dismisses == 1
}

fn test_render_match_preserves_tooltip_newlines_tags_highlights_and_history_slots() {
	mut host := MockHost{}
	mut delegate := fixture_delegate(mut host, none)
	delegate.candidates_loaded = true; delegate.divider_index = 0
	delegate.candidates = [Candidate{source: SourceKind{kind: .lsp, name: 'Rust'}, task: fixture_resolved(task.TaskTemplate{label: 'original', tags: ['unit', 'slow']}, 'resolved', 'shown', 'command')}]
	delegate.matches = [StringMatch{candidate_id: 0, text: 'shown', positions: [0, 2]}]
	row := delegate.render_match(0, true, host.picker.downgrade(), mut host) or { panic('row missing') }
	assert row.id == 'tasks-modal-0' && row.inset && row.sparse && row.selected
	assert row.text == 'shown' && row.highlight_positions == [0, 2] && row.default_text_color
	assert row.tooltip == ?string('resolved\ncommand\n\n#unit\n#slow')
	assert row.tags == '#unit #slow' && row.history_icon && row.history_muted && row.history_small
	assert row.icons.len == 1 && row.icons[0].path == ?string('rust.svg')
	assert row.icons[0].bolt_indicator && row.icons[0].indicator_border_transparent
	assert row.delete_on_hover.len == 1 && row.delete_on_hover[0].icon_xsmall && row.delete_on_hover[0].button_size_none
}

fn test_tags_alone_keep_the_leading_blank_tooltip_line_and_missing_icons_stay_missing() {
	mut host := MockHost{icon_path: none}
	mut delegate := fixture_delegate(mut host, none); delegate.candidates_loaded = true
	delegate.candidates = [Candidate{source: SourceKind{kind: .language, name: 'Rust'}, task: fixture_resolved(task.TaskTemplate{label: 'same', tags: ['tag']}, 'same', 'same', 'same')}]
	delegate.matches = [StringMatch{candidate_id: 0, text: 'same'}]
	row := delegate.render_match(0, false, host.picker.downgrade(), mut host) or { panic('row missing') }
	assert row.tooltip == ?string('\n\n#tag') && row.icons.len == 0 && !row.history_icon
	assert row.history_placeholder_vertical && row.history_placeholder_flex_none && row.history_placeholder_small_rems
	assert row.delete_on_hover.len == 0
	assert delegate.render_match(1, false, host.picker.downgrade(), mut host) == none
}

fn test_delete_user_input_decrements_history_boundary_even_when_not_a_recent_match() {
	mut host := MockHost{}
	mut delegate := fixture_delegate(mut host, none)
	delegate.candidates_loaded = true; delegate.last_used_candidate_index = 2
	delegate.candidates = [fixture_candidate('manual', .user_input), fixture_candidate('next', .worktree)]
	delegate.matches = [StringMatch{candidate_id: 0, text: 'manual'}]
	row := delegate.render_match(0, false, host.picker.downgrade(), mut host) or { panic('row missing') }
	assert row.icons[0].name == 'Terminal' && row.delete_on_hover.len == 1
	assert row.delete_on_hover[0].handler.invoke(mut host)
	host.flush(mut delegate)
	assert candidate_labels(&delegate.candidates) == ['next']
	assert host.deleted == ['manual'] && delegate.last_used_candidate_index == ?int(1)
	assert host.stops == 1 && host.prevents == 1 && host.refreshes == 1
	host.inventory = false; delegate.delete_previously_used(0, mut host)
	assert delegate.candidates.len == 0 && host.deleted.len == 1
}

fn test_footer_all_source_branches_include_whitespace_only_prompt_and_original_button_ids() {
	mut host := MockHost{last_task: true}
	mut delegate := fixture_delegate(mut host, none)
	delegate.prompt = arc.new(' '.to_owned())
	footer := delegate.render_footer(mut host) or { panic('footer missing') }
	assert footer.left[0].id == 'edit-current-task' && footer.left[0].label == 'Rerun Last Task'
	assert footer.right.id == 'spawn-onehshot' && footer.right.label == 'Spawn Oneshot'
	assert footer.w_full && footer.p_1p5 && footer.justify_between && footer.border_t_1 && footer.border_variant
	footer.right.invoke(mut host); footer.left[0].invoke(mut host)
	assert host.footers[0].kind == .confirm_input && host.footers[1].kind == .rerun
	assert delegate.spawn_oneshot(mut host) == none
	host.modifier = Modifiers{secondary: true}
	secondary := delegate.render_footer(mut host) or { panic('footer missing') }
	assert secondary.right.label == 'Spawn Oneshot Without History' && secondary.right.action.secondary
	delegate.prompt = arc.new(''.to_owned()); delegate.matches = [StringMatch{candidate_id: 0}]; delegate.divider_index = 0
	recent_secondary := delegate.render_footer(mut host) or { panic('footer missing') }
	assert recent_secondary.right.label == 'Rerun Without History' && recent_secondary.right.action.kind == .secondary_confirm
	delegate.divider_index = none
	current_secondary := delegate.render_footer(mut host) or { panic('footer missing') }; assert current_secondary.right.label == 'Spawn Without History'
	host.modifier = Modifiers{}
	ordinary := delegate.render_footer(mut host) or { panic('footer missing') }; assert ordinary.right.label == 'Spawn' && ordinary.right.action.kind == .confirm
	delegate.divider_index = 0
	recent := delegate.render_footer(mut host) or { panic('footer missing') }; assert recent.right.label == 'Rerun'
	host.inventory = false; assert delegate.render_footer(mut host) == none
}

fn test_modal_construction_tasks_loaded_forwarding_render_and_subscription_cleanup() {
	mut host := MockHost{}
	mut modal := new_modal(host.store.clone(), arc.new(TaskContexts{}), none, false, host.workspace.downgrade(), mut host)
	assert host.embedded && host.delegates.len == 1
	assert host.picker.strong_count() == 4
	render := modal.render()
	assert render.key_context == 'TasksModal' && render.vertical && render.picker.get().id == 3
	mut focus := modal.focus_handle(mut host); assert focus.get().id == 7; focus.drop()
	modal.tasks_loaded(arc.new(TaskContexts{}), [fixture_candidate('lsp', .lsp)], [fixture_candidate('used', .worktree)], [fixture_candidate('language', .language), fixture_candidate('current', .worktree)], false, mut host)
	mut delegate := host.delegates.pop(); host.flush(mut delegate)
	assert candidate_labels(&delegate.candidates) == ['used', 'lsp', 'current']
	assert delegate.last_used_candidate_index == ?int(0) && host.refreshes == 1
	mut handler := ModalHandler{target: host.modal_owner_value.downgrade(), kind: .attach}
	assert handler.invoke([fixture_handle(10)], mut host)
	assert host.forwarded[0].kind == .attach && host.forwarded[0].debug_config[0].get().id == 10
	for host.forwarded.len > 0 { command := host.forwarded.pop(); drop_owned(command) }
	host.modal_owner_value.drop(); assert !handler.invoke([]arc.Arc[NativeHandle]{}, mut host)
	handler.drop(); modal.drop()
	assert host.releases.load() == 2 && host.picker.strong_count() == 2
}

fn test_expired_picker_during_fuzzy_completion_is_reported_and_releases_query() {
	mut host := MockHost{inventory: false}
	mut delegate := fixture_delegate(mut host, none)
	mut work := delegate.update_matches('gone'.to_owned(), host.picker.downgrade(), mut host)
	weak := host.fuzzy_query_weaks[0].clone()
	host.picker.drop(); host.fuzzy_results << FuzzyPoll{ready: true}
	assert work.poll(mut host) && host.missing == 1
	assert weak.upgrade() == none && host.releases.load() == 1
}
