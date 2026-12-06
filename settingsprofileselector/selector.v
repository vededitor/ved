// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed settings_profile_selector.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module settingsprofileselector

import sync.arc

pub struct ProfileName {
pub:
	present bool
	value   string
}

pub fn profile_name(value string) ProfileName { return ProfileName{true, value} }

pub fn (n &ProfileName) clone() ProfileName { return ProfileName{n.present, n.value.clone()} }

pub fn display_name(n &ProfileName) string {
	return if n.present { n.value.clone() } else { 'Disabled'.to_owned() }
}

pub struct SettingsStore {
pub:
	configured []string
pub mut:
	active ProfileName
}

pub struct Candidate {
pub:
	id   int
	text string
}

pub struct Match {
pub:
	candidate_id int
	score        f64
	positions    []int
	text         string
}

pub type Matcher = fn (candidates &[]Candidate, query &string, smart_case bool, case_sensitive bool, limit int) ![]Match

pub fn unavailable_matcher(_ &[]Candidate, _ &string, _ bool, _ bool, _ int) ![]Match {
	return error('fuzzy.match_strings adapter is not connected')
}

pub struct SelectorToken {
pub:
	id u64
}

pub struct Delegate {
mut:
	matches               []Match
	profile_names         []ProfileName
	original_profile_name ProfileName
	selected_profile_name ProfileName
	selected              int
	selection_completed   bool
	selector              arc.Weak[SelectorToken]
	dismiss_events        int
}

pub struct Selector {
	handle arc.Arc[SelectorToken]
pub mut:
	delegate Delegate
}

pub struct RenderPlan {
pub:
	vertical          bool = true
	picker_id         u64
	initial_width_rem f32 = 22
}

pub struct MatchView {
pub:
	id        int
	selected  bool
	inset     bool = true
	sparse    bool = true
	label     string
	positions []int
}

pub struct Registration {
pub:
	action                  string = 'zed_actions::settings_profile_selector::Toggle'
	active_or_new_workspace bool   = true
}

pub fn register_actions() Registration { return Registration{} }

pub fn toggle_settings_profile_selector(open bool, store &SettingsStore, selector_id u64) ?Selector {
	if open { return none }
	return new_selector(store, selector_id)
}

pub fn new_selector(store &SettingsStore, id u64) Selector {
	handle := arc.new(SelectorToken{id})
	delegate := new_delegate(handle.downgrade(), store)
	return Selector{handle, delegate}
}

pub fn (s &Selector) focus_handle() u64 { return s.handle.get().id }

pub fn (s &Selector) render() RenderPlan { return RenderPlan{ picker_id: s.handle.get().id } }

pub fn new_delegate(selector arc.Weak[SelectorToken], store &SettingsStore) Delegate {
	mut names := [ProfileName{}]
	for value in store.configured { names << profile_name(value.clone()) }
	mut matches := []Match{}
	for index, n in names { matches << Match{ candidate_id: index, text: display_name(&n) } }
	mut result := Delegate{ matches: matches, profile_names: names, original_profile_name: store.active.clone(), selector: selector }
	if store.active.present { result.select_if_matching(&store.active.value) }
	return result
}

pub fn (mut d Delegate) select_if_matching(n &string) {
	for index, matched in d.matches {
		if matched.text == *n {
			d.selected = index
			return
		}
	}
}

pub fn (d &Delegate) set_selected_profile(mut store SettingsStore) ProfileName {
	if d.selected < 0 || d.selected >= d.matches.len { return ProfileName{} }
	id := d.matches[d.selected].candidate_id
	if id < 0 || id >= d.profile_names.len { return ProfileName{} }
	return update_active_profile_name_global(d.profile_names[id].clone(), mut store)
}

pub fn update_active_profile_name_global(n ProfileName, mut store SettingsStore) ProfileName {
	store.active = n.clone()
	return n
}

pub fn name() string { return 'settings profile selector' }

pub fn (d &Delegate) placeholder_text() string { return 'Select a settings profile...' }

pub fn (d &Delegate) match_count() int { return d.matches.len }

pub fn (d &Delegate) selected_index() int { return d.selected }

pub fn (d &Delegate) dismiss_count() int { return d.dismiss_events }

pub fn (mut d Delegate) set_selected_index(index int, mut store SettingsStore) {
	d.selected = index
	d.selected_profile_name = d.set_selected_profile(mut store)
}

pub struct MatchTask {
	query      string
	candidates []Candidate
	selector   arc.Weak[SelectorToken]
}

pub fn (d &Delegate) update_matches(query string) MatchTask {
	mut candidates := []Candidate{}
	for id, profile in d.profile_names { candidates << Candidate{id, display_name(&profile)} }
	return MatchTask{query, candidates, d.selector.clone()}
}

// An owned task retains the query and candidate snapshot like the async move
// closure. A UI executor calls run once; the weak selector does not retain UI.
pub fn (task MatchTask) run(mut d Delegate, mut store SettingsStore, matcher Matcher) !bool {
	mut matches := []Match{}
	if task.query.len == 0 {
		for index, c in task.candidates {
			matches << Match{ candidate_id: index, text: c.text.clone() }
		}
	} else {
		matches = matcher(&task.candidates, &task.query, false, true, 100)!
	}
	if _ := task.selector.upgrade() {
		d.matches = matches
		last := if d.matches.len > 0 { d.matches.len - 1 } else { 0 }
		if d.selected > last { d.selected = last }
		d.selected_profile_name = d.set_selected_profile(mut store)
		return true
	}
	return false
}

pub fn (mut d Delegate) confirm() {
	d.selection_completed = true
	if _ := d.selector.upgrade() { d.dismiss_events++ }
}

pub fn (mut d Delegate) dismissed(mut store SettingsStore) {
	if !d.selection_completed {
		_ = update_active_profile_name_global(d.original_profile_name.clone(), mut store)
	}
	if _ := d.selector.upgrade() { d.dismiss_events++ }
}

pub fn (d &Delegate) render_match(index int, selected bool) ?MatchView {
	if index < 0 || index >= d.matches.len { return none }
	matched := &d.matches[index]
	id := matched.candidate_id
	if id < 0 || id >= d.profile_names.len { return none }
	return MatchView{ id: index, selected: selected, label: display_name(&d.profile_names[id]), positions: matched.positions.clone() }
}
