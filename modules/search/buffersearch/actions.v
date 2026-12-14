// SPDX-License-Identifier: GPL-3.0-or-later
module buffersearch

pub enum Action {
	focus_search
	toggle_case_sensitive
	toggle_whole_word
	toggle_regex
	toggle_selection
	toggle_replace
	replace_next
	replace_all
	select_next_match
	select_previous_match
	select_all_matches
	cancel
	dismiss
	deploy
	deploy_replace
	use_selection_for_find
	tab
	backtab
	toggle_fold_all
	toggle_soft_wrap
	previous_history_query
	next_history_query
	toggle_outline
	copy_path
	copy_relative_path
	focus_editor
}

pub enum RegistrationState {
	deployed
	dismissed
	with_results_or_external_query
}

pub struct Registration {
pub:
	action Action
	state  RegistrationState
}

pub struct Registry implements Owned {
pub mut:
	observe_new_workspaces bool
	workspace_actions      map[u64][]Registration
}

pub fn init(mut registry Registry) { registry.observe_new_workspaces = true }

pub fn (mut registry Registry) workspace_created(id u64) {
	port_registry_workspace_created(mut registry, id)
}

fn port_registry_workspace_created(mut registry Registry, id u64) {
	if registry.observe_new_workspaces { registry.workspace_actions[id] = register() }
}

pub fn register() []Registration {
	mut result := []Registration{}
	for action in [Action.focus_search, .toggle_case_sensitive, .toggle_whole_word, .toggle_regex,
		.toggle_selection, .toggle_replace, .replace_next, .replace_all, .cancel, .dismiss] {
		result << Registration{ action: action, state: .deployed }
	}
	for action in [Action.select_next_match, .select_previous_match, .select_all_matches] {
		result << Registration{ action: action, state: .with_results_or_external_query }
	}
	// Register deployment in both states: an already-deployed bar must still
	// gain focus when the action is triggered in its buffer.
	for action in [Action.deploy, .deploy_replace, .use_selection_for_find] {
		result << Registration{ action: action, state: .deployed }
		result << Registration{ action: action, state: .dismissed }
	}
	return result
}

// Registrar-specific pane lookup is an external boundary. Once its wrapper
// resolves this bar, all source-local action guards execute here.
pub fn dispatch_registered(mut bar BufferSearchBar, action Action, deployment &Deploy, item_contains_focus bool) {
	options := supported_options(bar)
	match action {
		.focus_search {
			focus_direct(mut bar, bar.query_editor.handle.id)
			select_query(mut bar)
		}
		.toggle_case_sensitive {
			if options.case { toggle_case_sensitive(mut bar) }
		}
		.toggle_whole_word {
			if options.word { toggle_whole_word(mut bar) }
		}
		.toggle_regex {
			if options.regex { toggle_regex(mut bar) }
		}
		.toggle_selection {
			if options.selection { toggle_selection(mut bar) } else { propagate(mut bar) }
		}
		.toggle_replace {
			if options.replacement { toggle_replace(mut bar) } else { propagate(mut bar) }
		}
		.replace_next {
			if options.replacement && bar.replace_enabled && item_contains_focus {
				replace_next(mut bar)
			} else {
				propagate(mut bar)
			}
		}
		.replace_all {
			if options.replacement && bar.replace_enabled && item_contains_focus {
				replace_all(mut bar)
			} else {
				propagate(mut bar)
			}
		}
		.select_next_match, .select_previous_match, .select_all_matches {
			if options.find_in_results {
				propagate(mut bar)
			} else {
				dispatch_action(mut bar, action, deployment)
			}
		}
		.deploy_replace {
			if options.find_in_results {
				propagate(mut bar)
			} else {
				deploy(mut bar, &Deploy{ replace_enabled: true }, none)
			}
		}
		else { dispatch_action(mut bar, action, deployment) }
	}
}

pub fn dispatch_action(mut bar BufferSearchBar, action Action, deployment &Deploy) {
	match action {
		.focus_search {
			focus_direct(mut bar, bar.query_editor.handle.id)
			select_query(mut bar)
		}
		.toggle_case_sensitive { toggle_case_sensitive(mut bar) }
		.toggle_whole_word { toggle_whole_word(mut bar) }
		.toggle_regex { toggle_regex(mut bar) }
		.toggle_selection { toggle_selection(mut bar) }
		.toggle_replace { toggle_replace(mut bar) }
		.replace_next { replace_next(mut bar) }
		.replace_all { replace_all(mut bar) }
		.select_next_match { select_next_match(mut bar) }
		.select_previous_match { select_prev_match(mut bar) }
		.select_all_matches { select_all_matches(mut bar) }
		.cancel, .dismiss { dismiss(mut bar) }
		.deploy { deploy(mut bar, deployment, none) }
		.deploy_replace { deploy(mut bar, &Deploy{ replace_enabled: true }, none) }
		.use_selection_for_find { use_selection_for_find(mut bar) }
		.tab { tab(mut bar) }
		.backtab { backtab(mut bar) }
		.toggle_fold_all { toggle_fold_all(mut bar) }
		.toggle_soft_wrap { toggle_soft_wrap(mut bar) }
		.previous_history_query { previous_history_query(mut bar) }
		.next_history_query { next_history_query(mut bar) }
		.focus_editor { focus_editor(mut bar) }
		.toggle_outline, .copy_path, .copy_relative_path {
			mut item_owners_1 := active_item(bar)
			for item_owners_1.len > 0 {
				mut item := item_owners_1.pop()

				kind := match action {
					.toggle_outline { EffectKind.toggle_outline }
					.copy_path { .copy_path }
					else { .copy_relative_path }
				}
				emit(mut bar, Effect{ kind: kind, item_id: item.handle.id })
			}
		}
	}
}
