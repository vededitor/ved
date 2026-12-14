// SPDX-License-Identifier: GPL-3.0-or-later
module modelselector

// Owned async capture, corresponding to cx.spawn_in's async move block.
// A native executor moves this request to its worker and moves the result back
// to the UI; dropping either value cancels the corresponding pending payload.
pub struct MatchesTask {
	models    AgentModelList
	query     string
	favorites []string
}

pub struct MatchesCompletion {
	entries []ModelPickerEntry
}

pub fn (picker &ModelPickerDelegate) begin_update_matches(query string) MatchesTask {
	return MatchesTask{
		models:    picker.models_snapshot() or { AgentModelList{} }
		query:     query
		favorites: picker.favorites.clone()
	}
}

pub fn (task MatchesTask) run(mut host Host) MatchesCompletion {
	models := fuzzy_search(task.models.clone(), task.query.clone(), mut host)
	return MatchesCompletion{ entries: info_list_to_picker_entries(models, &task.favorites) }
}

pub fn (mut picker ModelPickerDelegate) complete_update_matches(completion MatchesCompletion, mut host Host) {
	picker.filtered_entries = completion.entries.clone()
	index := picker.selected_model_index() or { 0 }
	picker.set_selected_index(index, mut host)
	host.set_picker_index(index, true, true)
	host.notify()
}
