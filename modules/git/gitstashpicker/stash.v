// SPDX-License-Identifier: GPL-3.0-or-later
module gitstashpicker

import sync.arc
import modules.search.fuzzymatcher

$if !ownership ? {
	$compile_error('gitstashpicker requires V -ownership')
}

/// Drop the selected stash entry.
pub struct DropStashItem {}

/// Show the diff view of the selected stash entry.
pub struct ShowStashItem {}

pub struct StashEntry implements Owned, IClone {
pub:
	index     int
	oid       string
	message   string
	branch    ?string
	timestamp i64
}

pub struct StashEntryMatch implements Owned, IClone {
pub:
	entry     StashEntry
	positions []int
}

pub struct Repository {
pub:
	id u64
}

pub struct Workspace {
pub:
	id u64
}

pub struct ListToken {
pub:
	id u64
}

pub struct PickerToken {
pub:
	id u64
}

pub struct FocusToken {
pub:
	id u64
}

pub struct Modifiers implements Copy {
pub:
	shift    bool
	control  bool
	alt      bool
	platform bool
}

pub enum RepositoryEvent {
	stash_entries_changed
	other
}

pub enum SubscriptionKind {
	repository
	picker_dismiss
}

pub struct Subscription implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

pub fn (mut subscription Subscription) drop() { subscription.release(subscription.id) }

pub struct EventBinding implements Owned {
	owner arc.Weak[ListToken]
	lease arc.Weak[Subscription]
pub:
	kind SubscriptionKind
}

pub struct CachedStash implements Owned, IClone {
pub:
	repository_id u64
	entries       []StashEntry
}

pub struct OpenStash implements Owned {
pub:
	oid         string
	stash_index int
	repository  arc.Weak[Repository]
	workspace   arc.Weak[Workspace]
}

pub struct PromptError implements Owned {
pub:
	title  string
	detail string
}

pub enum Operation {
	drop
	pop
	apply
}

pub struct OperationResult implements Owned {
pub:
	outer_error ?string
	inner_error ?string
}

pub struct OperationTask implements Owned {
	repository arc.Arc[Repository]
pub:
	operation   Operation
	stash_index int
}

pub struct Runtime {
pub:
	now_utc              i64
	date_style           string                   = 'Relative'
	format_date          fn (i64, &string) string = unavailable_format
	format_timestamp     fn (i64, &string) string = unavailable_format
	release_subscription fn (u64)                 = no_release
pub mut:
	cached               []CachedStash
	initial_loads        []InitialLoad
	match_tasks          []MatchTask
	operation_tasks      []OperationTask
	bindings             []EventBinding
	open_stashes         []OpenStash
	errors               []PromptError
	logs                 []string
	dismiss_events       []u64
	dispatched_actions   []string
	modal_toggles        int
	notifications        int
	picker_refreshes     int
	propagation_stops    int
	next_subscription_id u64 = 1
}

fn unavailable_format(_ i64, _ &string) string { return '<git timestamp formatter unavailable>' }

fn (runtime &Runtime) entries(repository_id u64) []StashEntry {
	for i in 0 .. runtime.cached.len {
		if runtime.cached[i].repository_id == repository_id {
			return runtime.cached[i].entries.clone()
		}
	}
	return []
}

pub struct StashListDelegate implements Owned {
	owner     arc.Weak[PickerToken]
	repo      ?arc.Arc[Repository]
	workspace arc.Weak[Workspace]
	focus     arc.Arc[FocusToken]
pub mut:
	matches              []StashEntryMatch
	all_stash_entries    ?[]StashEntry
	selected_index_value int
	last_query           string
	modifiers            Modifiers
	show_footer          bool
}

pub struct StashList implements Owned {
	owner  arc.Arc[ListToken]
	picker arc.Arc[PickerToken]
	focus  arc.Arc[FocusToken]
mut:
	subscriptions []arc.Arc[Subscription]
pub:
	width_rems     f32
	embedded       bool
	show_scrollbar bool = true
pub mut:
	delegate StashListDelegate
}

pub fn new_delegate(repo ?arc.Arc[Repository], workspace arc.Weak[Workspace], owner arc.Weak[PickerToken], focus arc.Arc[FocusToken]) StashListDelegate {
	return StashListDelegate{ repo: repo, workspace: workspace, owner: owner, focus: focus }
}

pub fn open(repo ?arc.Arc[Repository], workspace arc.Weak[Workspace], owner arc.Arc[ListToken], picker arc.Arc[PickerToken], focus arc.Arc[FocusToken], mut runtime Runtime) StashList {
	runtime.modal_toggles++
	return new_list(repo, workspace, 34, owner, picker, focus, mut runtime)
}

pub fn create_embedded(repo ?arc.Arc[Repository], workspace arc.Weak[Workspace], width f32, show_footer bool, owner arc.Arc[ListToken], picker arc.Arc[PickerToken], focus arc.Arc[FocusToken], mut runtime Runtime) StashList {
	return new_embedded(repo, workspace, width, show_footer, owner, picker, focus, mut runtime)
}

pub fn new_list(repo ?arc.Arc[Repository], workspace arc.Weak[Workspace], width f32, owner arc.Arc[ListToken], picker arc.Arc[PickerToken], focus arc.Arc[FocusToken], mut runtime Runtime) StashList {
	mut list := new_inner(repo, workspace, width, false, owner, picker, focus, mut runtime)
	list.subscribe(.picker_dismiss, mut runtime)
	return list
}

pub fn new_inner(repo ?arc.Arc[Repository], workspace arc.Weak[Workspace], width f32, embedded bool, owner arc.Arc[ListToken], picker arc.Arc[PickerToken], focus arc.Arc[FocusToken], mut runtime Runtime) StashList {
	mut list := StashList{
		width_rems: width
		embedded:   embedded
		owner:      owner
		picker:     picker.clone()
		focus:      focus.clone()
		delegate:   new_delegate(repo, workspace, picker.downgrade(), focus)
	}
	list.delegate.show_footer = !embedded
	mut initial_entries := []StashEntry{}
	if repository := list.delegate.cloned_repo() {
		initial_entries = cached_entries(repository, &runtime)
		list.subscribe(.repository, mut runtime)
	}
	runtime.initial_loads << InitialLoad{ owner: picker.downgrade(), entries: initial_entries }
	return list
}

pub fn new_embedded(repo ?arc.Arc[Repository], workspace arc.Weak[Workspace], width f32, show_footer bool, owner arc.Arc[ListToken], picker arc.Arc[PickerToken], focus arc.Arc[FocusToken], mut runtime Runtime) StashList {
	mut list := new_inner(repo, workspace, width, true, owner, picker, focus, mut runtime)
	list.delegate.show_footer = show_footer
	list.subscribe(.picker_dismiss, mut runtime)
	return list
}

fn (mut list StashList) subscribe(kind SubscriptionKind, mut runtime Runtime) {
	lease := arc.new(Subscription{ id: runtime.next_subscription_id, release: runtime.release_subscription })
	runtime.next_subscription_id++
	runtime.bindings << EventBinding{ owner: list.owner.downgrade(), lease: lease.downgrade(), kind: kind }
	list.subscriptions << lease
}

fn (delegate &StashListDelegate) cloned_repo() ?arc.Arc[Repository] {
	if delegate.repo != none { return delegate.repo.clone() }
	return none
}

fn cached_entries(repository arc.Arc[Repository], runtime &Runtime) []StashEntry {
	return runtime.entries(repository.get().id)
}

pub struct InitialLoad implements Owned {
	owner   arc.Weak[PickerToken]
	entries []StashEntry
}

fn picker_matches(owner arc.Arc[PickerToken], expected &arc.Arc[PickerToken]) bool {
	return arc.ptr_eq(&owner, expected)
}

fn list_matches(owner arc.Arc[ListToken], expected &arc.Arc[ListToken]) bool {
	return arc.ptr_eq(&owner, expected)
}

fn subscription_alive(lease arc.Arc[Subscription]) bool { return lease.get().id > 0 }

pub fn (task InitialLoad) complete(mut list StashList, mut runtime Runtime) bool {
	result := apply_initial_load(&task, mut list, mut runtime)
	drop_owned(task)
	return result
}

fn apply_initial_load(task &InitialLoad, mut list StashList, mut runtime Runtime) bool {
	owner := task.owner.upgrade() or {
		runtime.logs << 'stash list dropped during initial load'
		return false
	}
	if !picker_matches(owner, &list.picker) { return false }
	list.delegate.all_stash_entries = task.entries.clone()
	list.refresh(mut runtime)
	return true
}

pub fn (binding &EventBinding) dispatch(event RepositoryEvent, mut list StashList, mut runtime Runtime) bool {
	lease := binding.lease.upgrade() or { return false }
	if !subscription_alive(lease) { return false }
	owner := binding.owner.upgrade() or { return false }
	if !list_matches(owner, &list.owner) { return false }
	if binding.kind == .picker_dismiss {
		runtime.dismiss_events << list.owner.get().id
		return true
	}
	if event != .stash_entries_changed { return true }
	if repository := list.delegate.cloned_repo() {
		list.delegate.all_stash_entries = cached_entries(repository, &runtime)
	} else {
		list.delegate.all_stash_entries = none
	}
	list.refresh(mut runtime)
	return true
}

fn (mut list StashList) refresh(mut runtime Runtime) {
	runtime.picker_refreshes++
	runtime.match_tasks << list.delegate.update_matches(list.delegate.last_query.clone())
}

pub fn (list &StashList) focus_handle() arc.Arc[FocusToken] { return list.focus.clone() }

pub fn (mut list StashList) handle_drop_stash(mut runtime Runtime) {
	list.delegate.drop_stash_at(list.delegate.selected_index(), mut runtime)
	runtime.notifications++
}

pub fn (mut list StashList) handle_show_stash(mut runtime Runtime) {
	list.delegate.show_stash_at(list.delegate.selected_index(), mut runtime)
	runtime.dismiss_events << list.owner.get().id
}

pub fn (mut list StashList) handle_modifiers_changed(modifiers Modifiers) {
	list.delegate.modifiers = modifiers
}

pub struct ListView implements Owned {
	picker arc.Arc[PickerToken]
	owner  arc.Weak[ListToken]
pub:
	width_rems  f32
	key_context string   = 'StashList'
	layout      string   = 'v_flex'
	actions     []string = ['DropStashItem', 'ShowStashItem', 'modifiers_changed']
}

pub fn (list &StashList) render() ListView {
	return ListView{ picker: list.picker.clone(), owner: list.owner.downgrade(), width_rems: list.width_rems }
}

pub fn format_message(index int, message &string) string {
	return '#' + index.str() + ': ' + *message
}

pub fn (delegate &StashListDelegate) drop_stash_at(index int, mut runtime Runtime) {
	if index < 0 || index >= delegate.matches.len { return }
	repository := delegate.cloned_repo() or { return }
	runtime.operation_tasks << OperationTask{ repository: repository, operation: .drop, stash_index: delegate.matches[index].entry.index }
}

pub fn (delegate &StashListDelegate) show_stash_at(index int, mut runtime Runtime) {
	if index < 0 || index >= delegate.matches.len { return }
	repository := delegate.cloned_repo() or { return }
	open_stash(repository, &delegate.matches[index].entry, delegate.workspace.clone(), mut runtime)
}

fn open_stash(repository arc.Arc[Repository], entry &StashEntry, workspace arc.Weak[Workspace], mut runtime Runtime) {
	runtime.open_stashes << OpenStash{ oid: entry.oid.clone(), stash_index: entry.index, repository: repository.downgrade(), workspace: workspace }
}

pub fn (delegate &StashListDelegate) pop_stash(index int, mut runtime Runtime) {
	repository := delegate.cloned_repo() or { return }
	runtime.operation_tasks << OperationTask{ repository: repository, operation: .pop, stash_index: index }
	delegate.dismissed(mut runtime)
}

pub fn (delegate &StashListDelegate) apply_stash(index int, mut runtime Runtime) {
	repository := delegate.cloned_repo() or { return }
	runtime.operation_tasks << OperationTask{ repository: repository, operation: .apply, stash_index: index }
	delegate.dismissed(mut runtime)
}

pub fn (task OperationTask) complete(result OperationResult, mut runtime Runtime) {
	complete_operation(&task, &result, mut runtime)
	drop_owned(result)
	drop_owned(task)
}

fn complete_operation(task &OperationTask, result &OperationResult, mut runtime Runtime) {
	title := match task.operation {
		.drop { 'Failed to drop stash' }
		.pop { 'Failed to pop stash' }
		.apply { 'Failed to apply stash' }
	}
	if message := result.outer_error {
		runtime.errors << PromptError{ title: title, detail: message.clone() }
		return
	}
	if task.operation == .drop {
		if message := result.inner_error {
			runtime.errors << PromptError{ title: title, detail: message.clone() }
		}
	}
}

pub fn name() string { return 'stash picker' }

pub fn (delegate &StashListDelegate) placeholder_text() string { return 'Select a stash…' }

pub fn (delegate &StashListDelegate) match_count() int { return delegate.matches.len }

pub fn (delegate &StashListDelegate) selected_index() int { return delegate.selected_index_value }

pub fn (mut delegate StashListDelegate) set_selected_index(index int) {
	delegate.selected_index_value = index
}

pub struct MatchTask implements Owned {
	active  bool
	owner   arc.Weak[PickerToken]
	query   string
	entries []StashEntry
}

pub fn (delegate &StashListDelegate) update_matches(query string) MatchTask {
	if delegate.all_stash_entries != none {
		return MatchTask{ active: true, owner: delegate.owner.clone(), query: query, entries: delegate.all_stash_entries.clone() }
	}
	return MatchTask{ owner: delegate.owner.clone(), query: query }
}

struct FuzzyMatch implements Owned {
	candidate_id int
	score        f64
	positions    []int
}

fn build_match(candidate &fuzzymatcher.StringCandidate, score f64, positions &[]int) FuzzyMatch {
	return FuzzyMatch{ candidate_id: candidate.id, score: score, positions: positions.clone() }
}

pub fn (task MatchTask) complete(mut list StashList, mut runtime Runtime) bool {
	result := complete_matches(&task, mut list, mut runtime)
	drop_owned(task)
	return result
}

fn complete_matches(task &MatchTask, mut list StashList, mut runtime Runtime) bool {
	if !task.active { return true }
	mut matches := []StashEntryMatch{}
	if task.query.len == 0 {
		for i in 0 .. task.entries.len {
			matches << StashEntryMatch{ entry: task.entries[i].clone() }
		}
	} else {
		mut candidates := []fuzzymatcher.StringCandidate{}
		for i in 0 .. task.entries.len {
			candidates << fuzzymatcher.string_candidate(i, format_message(task.entries[i].index, &task.entries[i].message))
		}
		mut matcher := fuzzymatcher.from_query(&task.query, false, true)
		cancel := arc.new_atomic(false)
		mut found := []FuzzyMatch{}
		matcher.match_candidates[fuzzymatcher.StringCandidate, FuzzyMatch](&[]rune{}, &[]rune{}, &candidates, mut found, &cancel, build_match)
		found.sort_with_compare(fn (a &FuzzyMatch, b &FuzzyMatch) int {
			if a.score > b.score { return -1 }
			if a.score < b.score { return 1 }
			return if a.candidate_id > b.candidate_id {
				-1
			} else if a.candidate_id < b.candidate_id {
				1
			} else {
				0
			}
		})
		count := if found.len > 10000 { 10000 } else { found.len }
		for i in 0 .. count {
			matches << StashEntryMatch{ entry: task.entries[found[i].candidate_id].clone(), positions: found[i].positions.clone() }
		}
		drop_owned(found)
		drop_owned(candidates)
	}
	owner := task.owner.upgrade() or {
		runtime.logs << 'stash picker dropped during matching'
		drop_owned(matches)
		return false
	}
	if !picker_matches(owner, &list.picker) {
		drop_owned(matches)
		return false
	}
	list.delegate.matches = matches
	if list.delegate.matches.len == 0 {
		list.delegate.selected_index_value = 0
	} else if list.delegate.selected_index_value >= list.delegate.matches.len {
		list.delegate.selected_index_value = list.delegate.matches.len - 1
	}
	list.delegate.last_query = task.query.clone()
	return true
}

pub fn (delegate &StashListDelegate) confirm(secondary bool, mut runtime Runtime) {
	index := delegate.selected_index()
	if index < 0 || index >= delegate.matches.len { return }
	stash_index := delegate.matches[index].entry.index
	if secondary {
		delegate.pop_stash(stash_index, mut runtime)
	} else {
		delegate.apply_stash(stash_index, mut runtime)
	}
}

pub fn (delegate &StashListDelegate) dismissed(mut runtime Runtime) {
	if owner := delegate.owner.upgrade() { emit_picker_dismiss(owner, mut runtime) }
}

fn emit_picker_dismiss(owner arc.Arc[PickerToken], mut runtime Runtime) {
	runtime.dismiss_events << owner.get().id
}

pub struct ButtonView implements Owned {
pub:
	id             string
	icon           string
	label          string
	tooltip        string
	action         string
	index          int
	icon_size      string = 'Small'
	key_binding_px f32    = 12
	focus          arc.Arc[FocusToken]
}

pub struct MatchView implements Owned {
	owner arc.Weak[PickerToken]
pub:
	id           string
	selected     bool
	label        string
	positions    []int
	branch       string
	date         string
	tooltip_date string
	tooltip_id   string
	buttons      []ButtonView
	styles       []string = ['ListItem', 'inset:true', 'spacing:Sparse', 'h_flex.min_w_0.w_full.gap_2p5',
		'BoxOpen.Small.Muted', 'v_flex.min_w_0.w_full', 'label:truncate', 'branch:h_flex.gap_1p5.w_full',
		'branch:truncate.Muted.Small', 'separator:•.alpha(0.5).Muted.Small', 'date:Muted.Small',
		'tooltip:v_flex', 'tooltip-date:Small.Muted', 'end:h_flex.gap_0p5', 'show_end_slot_on_hover']
}

pub fn (delegate &StashListDelegate) render_match(index int, selected bool, runtime &Runtime) ?MatchView {
	assert index >= 0 && index < delegate.matches.len
	entry := &delegate.matches[index].entry
	timestamp := if entry.timestamp >= i64(-377705116800) && entry.timestamp <= i64(253402300799) {
		entry.timestamp
	} else {
		runtime.now_utc
	}
	branch := if value := entry.branch { value.clone() } else { '' }
	format := 'EnhancedAbsolute'
	return MatchView{
		owner:        delegate.owner.clone()
		id:           'stash-' + index.str()
		selected:     selected
		label:        format_message(entry.index, &entry.message)
		positions:    delegate.matches[index].positions.clone()
		branch:       branch
		date:         runtime.format_date(timestamp, &runtime.date_style)
		tooltip_date: runtime.format_timestamp(timestamp, &format)
		tooltip_id:   'stash-tooltip-' + index.str()
		buttons:      [
			ButtonView{ id: 'view-stash', icon: 'Eye', tooltip: 'View Stash', action: 'ShowStashItem', index: index, focus: delegate.focus.clone() },
			ButtonView{ id: 'pop-stash', icon: 'MaximizeAlt', tooltip: 'Pop Stash', action: 'SecondaryConfirm', index: index, focus: delegate.focus.clone() },
			ButtonView{ id: 'drop-stash', icon: 'Trash', tooltip: 'Drop Stash', action: 'DropStashItem', index: index, focus: delegate.focus.clone() },
		]
	}
}

pub fn (delegate &StashListDelegate) no_matches_text() ?string { return 'No stashes found' }

pub struct FooterView implements Owned {
	owner arc.Weak[PickerToken]
pub:
	buttons []ButtonView
	styles  []string = ['h_flex', 'w_full', 'p_1p5', 'gap_0p5', 'justify_end', 'flex_wrap', 'border_t_1',
		'border_variant']
}

pub fn (delegate &StashListDelegate) render_footer() ?FooterView {
	if !delegate.show_footer || delegate.matches.len == 0 { return none }
	return FooterView{
		owner:   delegate.owner.clone()
		buttons: [
			ButtonView{ id: 'drop-stash', label: 'Drop', action: 'DropStashItem', focus: delegate.focus.clone() },
			ButtonView{ id: 'view-stash', label: 'View', action: 'ShowStashItem', focus: delegate.focus.clone() },
			ButtonView{ id: 'pop-stash', label: 'Pop', action: 'SecondaryConfirm', focus: delegate.focus.clone() },
			ButtonView{ id: 'apply-stash', label: 'Apply', action: 'Confirm', focus: delegate.focus.clone() },
		]
	}
}

pub fn (view &MatchView) click(button int, mut list StashList, mut runtime Runtime) bool {
	owner := view.owner.upgrade() or { return false }
	if !picker_matches(owner, &list.picker) || button < 0 || button >= view.buttons.len {
		return false
	}
	action := view.buttons[button].action
	match action {
		'ShowStashItem' { list.delegate.show_stash_at(view.buttons[button].index, mut runtime) }
		'DropStashItem' { list.delegate.drop_stash_at(view.buttons[button].index, mut runtime) }
		'SecondaryConfirm' {
			runtime.dispatched_actions << 'SecondaryConfirm'
			list.delegate.confirm(true, mut runtime)
		}
		else {}
	}
	return true
}

pub fn (view &FooterView) click(button int, mut list StashList, mut runtime Runtime) bool {
	owner := view.owner.upgrade() or { return false }
	if !picker_matches(owner, &list.picker) || button < 0 || button >= view.buttons.len {
		return false
	}
	match view.buttons[button].action {
		'DropStashItem' {
			runtime.dispatched_actions << 'DropStashItem'
			list.handle_drop_stash(mut runtime)
		}
		'ShowStashItem' {
			runtime.propagation_stops++
			list.delegate.show_stash_at(list.delegate.selected_index(), mut runtime)
		}
		'SecondaryConfirm' {
			runtime.dispatched_actions << 'SecondaryConfirm'
			list.delegate.confirm(true, mut runtime)
		}
		'Confirm' {
			runtime.dispatched_actions << 'Confirm'
			list.delegate.confirm(false, mut runtime)
		}
		else {}
	}
	return true
}
