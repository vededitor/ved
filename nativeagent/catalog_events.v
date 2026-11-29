// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

pub fn (mut agent NativeAgent) handle_project_event(project Project, event ProjectEvent, mut cx NativeContext) {
	if project.id !in agent.projects { return }
	match event.kind {
		.worktree_paths_changed {
			// Only visible worktrees affect these paths. Temporary invisible
			// worktrees created by opening an outside file are absent here.
			agent.request_project_refresh(project.id, mut cx)
		}
		.worktree_updated_entries {
			for path in event.updated_paths {
				if path in rules_file_rel_paths || relative_path_has_prefix(path, agents_dir_name) {
					agent.request_project_refresh(project.id, mut cx)
					break
				}
			}
		}
		.global_skills_changed { agent.request_project_refresh(project.id, mut cx) }
		.other {}
	}
}

pub fn (mut agent NativeAgent) handle_trusted_worktrees_changed(mut cx NativeContext) {
	mut project_ids := []u64{}
	for project_id, state in agent.projects {
		if 'trusted_worktrees' in state.subscriptions { project_ids << project_id }
	}
	for project_id in project_ids { agent.request_project_refresh(project_id, mut cx) }
}

pub fn (mut agent NativeAgent) handle_models_updated_event(event LanguageModelEvent, mut cx NativeContext) {
	agent.models.refresh_list(cx)
	for session_id, original in agent.sessions {
		mut session := original.clone()
		mut default_model := ?LanguageModel(none)
		if model := cx.protocol_host.registry_default_model { default_model = model.clone() }
		cx.catalog_host.thread_model_requests << CatalogThreadModelRequest{ operation: .ensure_model, thread_id: session.thread.id.clone(), model: default_model }
		// Preserve the external Thread::ensure_model snapshot effects: a ready
		// model is retained, an unresolved selection is retried, and only an
		// unset model receives the registry default.
		if session.thread.model == none {
			selection_snapshot := session.thread.clone()
			if selection := selection_snapshot.model_selection {
				for _, model in agent.models.models {
					if model.provider_id == selection.provider && model.id == selection.model {
						session.thread.model = model.clone()
						break
					}
				}
			} else if model := cx.protocol_host.registry_default_model {
				session.thread.model = model.clone()
			}
		}
		if event.kind == .provider_state_changed {
			cx.catalog_host.thread_model_requests << CatalogThreadModelRequest{ operation: .refresh_model, thread_id: session.thread.id.clone(), provider_id: event.provider_id.clone() }
			model_snapshot := session.thread.clone()
			if current := model_snapshot.model {
				if current.provider_id == event.provider_id {
					for _, model in agent.models.models {
						if model.provider_id == current.provider_id && model.id == current.id {
							session.thread.model = model.clone()
							break
						}
					}
				}
			}
		}
		if model := cx.protocol_host.registry_thread_summary_model {
			if session.thread.summarization_model == none || event.kind == .thread_summary_model_changed {
				session.thread.summarization_model = model.clone()
				cx.catalog_host.thread_model_requests << CatalogThreadModelRequest{ operation: .set_summarization_model, thread_id: session.thread.id.clone(), model: model.clone() }
			}
		}
		agent.sessions[session_id] = session.clone()
	}
}

fn current_context_server_registry(registry ContextServerRegistry, cx &NativeContext) ContextServerRegistry {
	for _, current in cx.catalog_host.registries {
		if current.id == registry.id { return current.clone() }
	}
	return registry.clone()
}

pub fn (mut agent NativeAgent) handle_context_server_store_updated(store_id u64, mut cx NativeContext) {
	for project_id, state in agent.projects {
		registry := current_context_server_registry(state.context_server_registry.clone(), cx)
		if registry.server_store_id == store_id {
			agent.update_available_commands_for_project(project_id, mut cx)
			return
		}
	}
}

pub fn (mut agent NativeAgent) handle_context_server_registry_event(registry_id u64, event ContextServerRegistryEvent, mut cx NativeContext) {
	if event == .tools_changed { return }
	for project_id, state in agent.projects {
		if state.context_server_registry.id == registry_id {
			agent.update_available_commands_for_project(project_id, mut cx)
			return
		}
	}
}

pub fn (agent &NativeAgent) publish_skill_index(mut cx NativeContext) {
	mut global_skills := []Skill{}
	mut remote_global_skills := map[u64][]Skill{}
	mut project_groups := []ProjectSkillGroup{}
	mut seen_global := false
	mut has_local_project := false
	for project_id, state in agent.projects {
		remote := current_project(state.project.clone(), cx).remote_global_skills
		if !remote { has_local_project = true }
		mut project_remote_skills := []Skill{}
		for skill in state.skills {
			match skill.source.kind {
				.built_in {}
				.global {
					if remote {
						project_remote_skills << skill.clone()
					} else if !seen_global {
						global_skills << skill.clone()
					}
				}
				.project_local {
					mut found := false
					for index in 0 .. project_groups.len {
						if project_groups[index].worktree_id == skill.source.worktree_id {
							project_groups[index].skills << skill.clone()
							found = true
							break
						}
					}
					if !found {
						project_groups << ProjectSkillGroup{ worktree_id: skill.source.worktree_id, worktree_root_name: skill.source.worktree_root_name.clone(), skills: [skill.clone()] }
					}
				}
			}
		}
		if global_skills.len > 0 { seen_global = true }
		if remote { remote_global_skills[project_id] = project_remote_skills.clone() }
	}
	// A workspace containing only remote projects leaves this machine's
	// global skills intact for agents belonging to local workspaces.
	if has_local_project || agent.projects.len == 0 {
		cx.catalog_host.skill_index.global_skills = global_skills.clone()
	}
	for project_id, skills in remote_global_skills {
		cx.catalog_host.skill_index.remote_global_skills[project_id] = skills.clone()
	}
	cx.catalog_host.skill_index.project_skills = project_groups.clone()
	cx.catalog_host.skill_index_initialized = true
}

pub fn (mut agent NativeAgent) update_available_commands_for_project(project_id u64, mut cx NativeContext) {
	commands := agent.build_available_commands_for_project(project_id, cx)
	for session_id, original in agent.sessions {
		if original.project_id != project_id || !original.acp_thread.live { continue }
		mut session := original.clone()
		session.acp_thread.available_commands = commands.clone()
		cx.notify(session.acp_thread.entity_id)
		agent.sessions[session_id] = session.clone()
	}
}

pub fn (agent &NativeAgent) build_available_commands_for_project(project_id u64, cx &NativeContext) []AvailableCommand {
	if state := agent.projects[project_id] {
		return build_available_commands_for_project(state.clone(), cx)
	}
	return []AvailableCommand{}
}

pub fn build_available_commands_for_project(project_state ?ProjectState, cx &NativeContext) []AvailableCommand {
	state := project_state or { return []AvailableCommand{} }
	mut commands := [AvailableCommand{ name: compact_command_name, description: 'Summarize the conversation so far to free up context', category: 'native' }]
	registry := current_context_server_registry(state.context_server_registry.clone(), cx)
	mut prompt_names := []string{}
	for prompt in registry.prompts { prompt_names << prompt.name.clone() }
	// Reserve compact so a same-named MCP prompt remains reachable under
	// /<server>.compact while unqualified /compact stays the native command.
	ambiguous := ambiguous_mcp_prompt_names([compact_command_name], prompt_names.clone())
	for prompt in registry.prompts {
		name := if prompt.name in ambiguous {
			prompt.server_id + '.' + prompt.name
		} else {
			prompt.name.clone()
		}
		description := prompt.description or { '' }
		mut command := AvailableCommand{ name: name.clone(), description: description.clone(), category: 'mcp' }
		if arguments := prompt.arguments {
			if arguments.len == 1 {
				command.input_hint = '<${arguments[0].name}>'
			} else if arguments.len > 1 {
				// More than one MCP argument is not supported by this command UI.
				continue
			}
		}
		commands << command.clone()
	}
	return commands
}
