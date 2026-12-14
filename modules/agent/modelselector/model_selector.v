// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/agent_ui/src/model_selector.rs.
module modelselector

import sync.arc

pub enum IconKind {
	none
	path
	named
}

pub struct AgentModelInfo implements IClone {
pub:
	id          string
	name        string
	description ?string
	icon_kind   IconKind
	icon        string
	is_latest   bool
	disabled    ?string
	cost        ?string
}

pub struct ModelGroup implements IClone {
pub:
	name   string
	models []AgentModelInfo
}

// IndexMap order is retained by the group array; duplicate model IDs across
// groups are allowed and favorite rows are deduplicated by ID.
pub struct AgentModelList implements IClone {
pub:
	grouped bool
	models  []AgentModelInfo
	groups  []ModelGroup
}

pub enum EntryKind {
	separator
	model
}

pub struct ModelPickerEntry implements IClone {
pub:
	kind        EntryKind
	title       string
	model       AgentModelInfo
	is_favorite bool
}

pub struct Selector {
pub:
	id u64
}

// The service owns actual GPUI tasks and subscriptions. Dropping this value
// cancels/releases its handle, including when a pending refresh is replaced.
pub type Cancel = fn (u64)

pub struct TaskLease implements Drop {
pub:
	id     u64
	cancel Cancel @[required]
}

pub fn (mut task TaskLease) drop() { task.cancel(task.id) }

pub struct SearchCandidate implements IClone {
pub:
	index           int
	name            string
	name_with_group string
}

// Typed boundary for missing AgentModelSelector, GPUI and model_search modules.
// Requests are scheduled here; completions call refresh/finish_selected_model.
pub interface Host {
mut:
	watch(selector &Selector) ?TaskLease
	list_models(selector &Selector) TaskLease
	selected_model(selector &Selector) TaskLease
	observe_settings(selector &Selector) TaskLease
	favorite_model_ids(selector &Selector) []string
	select_model(selector &Selector, id string)
	mark_thread_only(selector &Selector)
	toggle_favorite_model(selector &Selector, id string, favorite bool)
	should_render_footer(selector &Selector) bool
	search(models []AgentModelInfo, candidates []SearchCandidate, query &string) []AgentModelInfo
	notify()
	refresh_picker()
	set_picker_index(index int, down bool, scroll bool)
	emit_dismiss()
	defer_clear_query()
}

pub struct ModelPickerDelegate {
	selector     arc.Arc[Selector]
	focus_handle u64
mut:
	filtered_entries       []ModelPickerEntry
	models                 ?AgentModelList
	selected_index_value   int
	selected_description   ?Description
	selected_models        []arc.Arc[AgentModelInfo]
	favorites              []string
	watch_task             ?TaskLease
	refresh_models_tasks   []TaskLease
	refresh_selected_tasks []TaskLease
	settings_subscription  TaskLease
	selected_generation    u64
}

pub struct Description implements IClone {
pub:
	index int
	text  string
}

pub struct ModelSelector {
pub mut:
	delegate ModelPickerDelegate
pub:
	show_scrollbar     bool = true
	initial_width_rems f32  = 20
}

pub fn acp_model_selector(selector arc.Arc[Selector], focus_handle u64, mut host Host) ModelSelector {
	return ModelSelector{ delegate: new_delegate(selector, focus_handle, mut host) }
}

pub fn new_delegate(selector arc.Arc[Selector], focus_handle u64, mut host Host) ModelPickerDelegate {
	watch_task := host.watch(selector.get())
	models_task := host.list_models(selector.get())
	selected_task := host.selected_model(selector.get())
	subscription := host.observe_settings(selector.get())
	favorites := host.favorite_model_ids(selector.get())
	return ModelPickerDelegate{
		selector:              selector
		focus_handle:          focus_handle
		watch_task:            watch_task
		refresh_models_tasks:  [models_task, selected_task]
		settings_subscription: subscription
		favorites:             favorites
	}
}

// Completes the concurrently scheduled list_models and selected_model requests.
// A failed request is represented by none, as Rust's Result.ok() does.
pub fn (mut picker ModelPickerDelegate) refresh(models ?AgentModelList, selected ?AgentModelInfo, mut host Host) {
	picker.models = models
	picker.store_selected(selected)
	picker.refresh_models_tasks.clear()
	host.refresh_picker()
}

pub fn (mut picker ModelPickerDelegate) watch_changed(mut host Host) {
	picker.refresh_models_tasks.clear()
	picker.refresh_models_tasks << host.list_models(picker.selector.get())
	picker.refresh_models_tasks << host.selected_model(picker.selector.get())
}

pub fn (mut picker ModelPickerDelegate) settings_changed(mut host Host) {
	// Only refresh if the favorites actually changed to avoid redundant work
	// when other settings are modified (e.g., user editing settings.json)
	new_favorites := host.favorite_model_ids(picker.selector.get())
	mut equal := new_favorites.len == picker.favorites.len
	for id in new_favorites {
		if id !in picker.favorites { equal = false }
	}
	if !equal {
		picker.favorites = new_favorites
		host.refresh_picker()
	}
}

// Retain the model allocation: current upstream V does not reject all raw
// references escaping an owning array field, even with named lifetimes.
pub struct ModelView {
	owner arc.Arc[AgentModelInfo]
}

pub fn (view &'a ModelView) get['a]() &'a AgentModelInfo { return view.owner.get() }

pub fn (picker &ModelPickerDelegate) active_model() ?ModelView {
	if picker.selected_models.len > 0 {
		return ModelView{ owner: picker.selected_models[0].clone() }
	}
	return none
}

pub fn (mut picker ModelPickerDelegate) refresh_selected_model(mut host Host) u64 {
	// Replacing the task drops a refresh that is still waiting, so an older
	// one can't land after a newer one.
	picker.refresh_selected_tasks.clear()
	picker.selected_generation++
	picker.refresh_selected_tasks << host.selected_model(picker.selector.get())
	return picker.selected_generation
}

pub fn (mut picker ModelPickerDelegate) finish_selected_model(generation u64, selected ?AgentModelInfo, mut host Host) {
	if generation != picker.selected_generation { return }
	old_id := if model := picker.active_model() { model.get().id.clone() } else { '' }
	had_selected := picker.selected_models.len > 0
	picker.store_selected(selected)
	new_id := if model := picker.active_model() { model.get().id.clone() } else { '' }
	changed := had_selected != (picker.selected_models.len > 0) || old_id != new_id
	picker.refresh_selected_tasks.clear()
	// The highlighted row is what Enter picks, so it has to follow the
	// model, and be in view when the picker opens again.
	if changed {
		if index := picker.selected_model_index() {
			picker.set_selected_index(index, mut host)
			host.set_picker_index(index, false, true)
		}
	}
	host.notify()
}

pub fn (picker &ModelPickerDelegate) selected_model_index() ?int {
	selected := picker.active_model() or { return none }
	for i, entry in picker.filtered_entries {
		if entry.kind == .model && entry.model.id == selected.get().id { return i }
	}
	return none
}

pub fn (picker &ModelPickerDelegate) favorites_count() int { return picker.favorites.len }

fn (models &AgentModelList) all_models() []AgentModelInfo {
	if !models.grouped { return models.models.clone() }
	mut result := []AgentModelInfo{}
	for group in models.groups {
		for model in group.models { result << model.clone() }
	}
	return result
}

pub fn (mut picker ModelPickerDelegate) cycle_favorite_models(mut host Host) {
	if picker.favorites.len == 0 { return }
	models := picker.models_snapshot() or { return }
	mut favorite_models := []AgentModelInfo{}
	mut seen := []string{}
	for model in models.all_models() {
		if model.id in picker.favorites && model.id !in seen {
			seen << model.id.clone()
			favorite_models << model.clone()
		}
	}
	if favorite_models.len == 0 { return }
	mut current := -1
	if selected := picker.active_model() {
		for i, model in favorite_models {
			if model.id == selected.get().id {
				current = i
				break
			}
		}
	}
	next_index := if current == -1 { 0 } else { (current + 1) % favorite_models.len }
	next_model := favorite_models[next_index].clone()
	host.select_model(picker.selector.get(), next_model.id.clone())
	picker.store_selected(next_model)
	// Keep the picker selection aligned with the newly-selected model
	if new_index := picker.selected_model_index() {
		picker.set_selected_index(new_index, mut host)
	} else {
		host.notify()
	}
}

pub fn name() string { return 'model selector' }

pub fn (picker &ModelPickerDelegate) match_count() int { return picker.filtered_entries.len }

pub fn (picker &ModelPickerDelegate) selected_index() int { return picker.selected_index_value }

pub fn (mut picker ModelPickerDelegate) set_selected_index(index int, mut host Host) {
	picker.selected_index_value = int_min(index, int_max(picker.filtered_entries.len - 1, 0))
	host.notify()
}

pub fn (picker &ModelPickerDelegate) can_select(index int) bool {
	return index >= 0 && index < picker.filtered_entries.len && picker.filtered_entries[index].kind == .model
}

pub fn placeholder_text() string { return 'Select a model…' }

pub fn (mut picker ModelPickerDelegate) update_matches(query string, mut host Host) {
	task := picker.begin_update_matches(query)
	completion := task.run(mut host)
	picker.complete_update_matches(completion, mut host)
}

pub fn (mut picker ModelPickerDelegate) confirm(secondary bool, mut host Host) {
	if !picker.can_select(picker.selected_index_value) { return }
	model := picker.filtered_entries[picker.selected_index_value].model.clone()
	if model.disabled != none { return }
	if secondary { host.mark_thread_only(picker.selector.get()) }
	host.select_model(picker.selector.get(), model.id.clone())
	picker.store_selected(model)
	picker.set_selected_index(picker.selected_index_value, mut host)
	host.emit_dismiss()
}

pub fn (mut picker ModelPickerDelegate) dismissed(mut host Host) { host.defer_clear_query() }

pub struct MatchView implements IClone {
pub:
	entry            ModelPickerEntry
	index            int
	header_separator bool
	selected         bool
	focused          bool
}

pub fn (picker &ModelPickerDelegate) render_match(index int, focused bool) ?MatchView {
	if index < 0 || index >= picker.filtered_entries.len { return none }
	entry := picker.filtered_entries[index].clone()
	is_selected := if selected := picker.active_model() {
		entry.model == *selected.get()
	} else {
		false
	}
	return MatchView{ entry: entry, index: index, header_separator: index > 1, selected: is_selected, focused: focused }
}

pub fn (mut picker ModelPickerDelegate) hover_match(index int, hovered bool, mut host Host) {
	if !picker.can_select(index) { return }
	if description := picker.description_at(index) {
		if hovered {
			picker.selected_description = Description{ index: index, text: description.clone() }
		} else if selected := picker.documentation_aside() {
			if selected.index == index { picker.selected_description = none }
		}
		host.notify()
	}
}

// Owned callback capture keeps the selector alive after render_match returns.
pub struct FavoriteAction {
	selector arc.Arc[Selector]
	model_id string
	favorite bool
}

pub fn (picker &ModelPickerDelegate) favorite_action(index int) ?FavoriteAction {
	if !picker.can_select(index) { return none }
	entry := &picker.filtered_entries[index]
	return FavoriteAction{ selector: picker.selector.clone(), model_id: entry.model.id.clone(), favorite: !entry.is_favorite }
}

pub fn (action &FavoriteAction) invoke(mut host Host) {
	host.toggle_favorite_model(action.selector.get(), action.model_id.clone(), action.favorite)
}

pub fn (picker &ModelPickerDelegate) documentation_aside() ?Description {
	if value := picker.selected_description { return value.clone() }
	return none
}

pub fn (picker &ModelPickerDelegate) documentation_aside_index() ?int {
	if value := picker.selected_description { return value.index }
	return none
}

pub struct Footer {
pub:
	focus_handle u64
	action       string = 'agent::OpenSettings'
}

pub fn (picker &ModelPickerDelegate) render_footer(mut host Host) ?Footer {
	if !host.should_render_footer(picker.selector.get()) { return none }
	return Footer{ focus_handle: picker.focus_handle }
}

pub fn info_list_to_picker_entries(model_list AgentModelList, favorites &[]string) []ModelPickerEntry {
	mut entries := []ModelPickerEntry{}
	mut favorite_models := []AgentModelInfo{}
	mut seen := []string{}
	for model in model_list.all_models() {
		if model.id in favorites && model.id !in seen {
			seen << model.id.clone()
			favorite_models << model.clone()
		}
	}
	has_favorites := favorite_models.len > 0
	if has_favorites {
		entries << ModelPickerEntry{ kind: .separator, title: 'Favorite' }
		for model in favorite_models {
			entries << ModelPickerEntry{ kind: .model, model: model.clone(), is_favorite: true }
		}
	}
	if model_list.grouped {
		for group in model_list.groups {
			entries << ModelPickerEntry{ kind: .separator, title: group.name.clone() }
			for model in group.models {
				entries << ModelPickerEntry{ kind: .model, model: model.clone(), is_favorite: model.id in favorites }
			}
		}
	} else {
		if has_favorites { entries << ModelPickerEntry{ kind: .separator, title: 'All' } }
		for model in model_list.models {
			entries << ModelPickerEntry{ kind: .model, model: model.clone(), is_favorite: model.id in favorites }
		}
	}
	return entries.clone()
}

pub fn fuzzy_search_list(models []AgentModelInfo, group_name ?string, query &string, mut host Host) []AgentModelInfo {
	mut candidates := []SearchCandidate{}
	group := group_name or { '' }
	for i, model in models {
		candidates << SearchCandidate{ index: i, name: model.name.clone(), name_with_group: '${model.name} ${group}' }
	}
	return host.search(models, candidates, query)
}

pub fn fuzzy_search(model_list AgentModelList, query string, mut host Host) AgentModelList {
	if !model_list.grouped {
		return AgentModelList{ models: fuzzy_search_list(model_list.models.clone(), none, &query, mut host) }
	}
	mut groups := []ModelGroup{}
	for group in model_list.groups {
		results := fuzzy_search_list(group.models.clone(), group.name.clone(), &query, mut host)
		if results.len > 0 { groups << ModelGroup{ name: group.name.clone(), models: results } }
	}
	return AgentModelList{ grouped: true, groups: groups }
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }

fn (mut picker ModelPickerDelegate) store_selected(model ?AgentModelInfo) {
	picker.selected_models.clear()
	if value := model { picker.selected_models << arc.new(value) }
}

fn (picker &ModelPickerDelegate) models_snapshot() ?AgentModelList {
	if models := picker.models { return models.clone() }
	return none
}

fn (picker &ModelPickerDelegate) description_at(index int) ?string {
	if description := picker.filtered_entries[index].model.description {
		return description.clone()
	}
	return none
}
