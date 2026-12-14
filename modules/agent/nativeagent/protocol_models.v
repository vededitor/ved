// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

pub fn LanguageModels.new_models(mut cx NativeContext) LanguageModels {
	cx.request(HostRequest{ kind: 'authenticate_language_model_providers' })
	mut models := LanguageModels{ watch_id: cx.allocate_id() }
	models.refresh_list(cx)
	return models
}

pub fn (mut models LanguageModels) refresh_list(cx &NativeContext) {
	mut providers := []ModelProvider{}
	for provider in cx.protocol_host.providers {
		if provider.visible && provider.authenticated { providers << provider.clone() }
	}
	mut groups := []ModelGroup{}
	mut recommended := []AgentModelInfo{}
	mut recommended_models := map[string]bool{}
	for provider in providers {
		for model in provider.recommended_models {
			recommended_models[LanguageModels.model_id(model)] = true
			recommended << LanguageModels.map_language_model_to_info(model, provider)
		}
	}
	if recommended.len > 0 {
		groups << ModelGroup{ name: 'Recommended', models: recommended.clone() }
	}
	mut by_id := map[string]LanguageModel{}
	for provider in providers {
		mut infos := []AgentModelInfo{}
		for model in provider.models {
			info := LanguageModels.map_language_model_to_info(model, provider)
			by_id[info.id] = model.clone()
			infos << info.clone()
		}
		if infos.len > 0 {
			// IndexMap::insert replaces a same-named group in its original slot.
			mut replaced := false
			for i, group in groups {
				if group.name == provider.name {
					groups[i] = ModelGroup{ name: provider.name.clone(), models: infos.clone() }
					replaced = true
					break
				}
			}
			if !replaced {
				groups << ModelGroup{ name: provider.name.clone(), models: infos.clone() }
			}
		}
	}
	models.models = by_id.clone()
	models.model_list = groups.clone()
	models.revision++
}

pub fn (models &LanguageModels) watch() ModelWatch {
	return ModelWatch{ id: models.watch_id, revision: models.revision }
}

pub fn (mut models LanguageModels) notify_model_selection_changed() { models.revision++ }

pub fn (models &LanguageModels) model_from_id(id string) ?LanguageModel {
	if model := models.models[id] { return model.clone() }
	return none
}

pub fn LanguageModels.map_language_model_to_info(model &LanguageModel, provider &ModelProvider) AgentModelInfo {
	return AgentModelInfo{ id: LanguageModels.model_id(model), name: model.name.clone(), icon: provider.icon.clone(), icon_is_path: provider.icon_is_path, is_latest: model.is_latest, cost: protocol_optional_string(model.cost), disabled: model.disabled }
}

pub fn LanguageModels.model_id(model &LanguageModel) string {
	return '${model.provider_id}/${model.id}'
}

fn protocol_optional_string(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}

fn protocol_model_selection(model &LanguageModel, preferred ?LanguageModelSelection, cx &NativeContext) LanguageModelSelection {
	// Adapter for agent_settings::language_model_to_selection: injected registry
	// defaults preserve provider-specific thinking, effort and speed capabilities.
	if override := cx.protocol_host.selection_overrides[LanguageModels.model_id(model)] {
		return override.clone()
	}
	if selection := preferred { return selection.clone() }
	return LanguageModelSelection{ provider: model.provider_id.clone(), model: model.id.clone(), enable_thinking: model.default_thinking, effort: protocol_optional_string(model.default_effort), speed: protocol_optional_string(model.default_speed) }
}

pub fn (selector &NativeAgentModelSelector) list_models(mut cx NativeContext) ![]ModelGroup {
	cx.logs << 'NativeAgentConnection::list_models called'
	agent := selector.connection.agent(cx)!
	list := agent.models.model_list.clone()
	if list.len == 0 { return error('No models available') }
	return list
}

pub fn (selector &NativeAgentModelSelector) select_model(model_id string, mut cx NativeContext) TaskHandle {
	cx.logs << 'Setting model for session ${selector.session_id}: ${model_id}'
	mut agent := selector.connection.agent(cx) or { return cx.failed_task(err.msg()) }
	mut session := agent.sessions[selector.session_id] or { return cx.failed_task('Session not found') }
	model := agent.models.model_from_id(model_id) or { return cx.failed_task('Invalid model ID ${model_id}') }
	mut favorite := ?LanguageModelSelection(none)
	for selection in cx.protocol_host.favorite_models {
		if selection.provider == model.provider_id && selection.model == model.id {
			favorite = selection.clone()
			break
		}
	}
	selection := protocol_model_selection(model, favorite, cx)
	session.thread.model = model.clone()
	session.thread.model_selection = selection.clone()
	session.thread.thinking_enabled = selection.enable_thinking
	session.thread.thinking_effort = protocol_optional_string(selection.clone().effort)
	if speed := selection.clone().speed { session.thread.speed = speed.clone() }
	agent.sessions[selector.session_id] = session.clone()
	if !session.thread.thread_only && !session.thread.is_subagent {
		mut persisted := selection.clone()
		persisted.speed = protocol_optional_string(session.clone().thread.speed)
		cx.protocol_host.default_model = persisted.clone()
		cx.request(HostRequest{
			agent_id:   agent.id
			session_id: selector.session_id.clone()
			kind:       'save_thread_default_model'
			payload:    {
				'model':           model_id.clone()
				'enable_thinking': selection.enable_thinking.str()
				'effort':          selection.effort or { '' }
				'speed':           persisted.speed or { '' }
			}
		})
	}
	return cx.ready_task()
}

pub fn (selector &NativeAgentModelSelector) mark_thread_only(mut cx NativeContext) {
	mut agent := selector.connection.agent(cx) or { return }
	mut session := agent.sessions[selector.session_id] or { return }
	session.thread.thread_only = true
	agent.sessions[selector.session_id] = session.clone()
	cx.request(HostRequest{ agent_id: agent.id, session_id: selector.session_id.clone(), kind: 'mark_thread_only' })
}

pub fn (selector &NativeAgentModelSelector) selected_model(cx &NativeContext) !AgentModelInfo {
	agent := selector.connection.agent(cx)!
	session := agent.sessions[selector.session_id] or { return error('Session not found') }
	model := session.thread.model or { return error('Model not found') }
	for provider in cx.protocol_host.providers {
		if provider.id == model.provider_id {
			return LanguageModels.map_language_model_to_info(model, provider)
		}
	}
	return error('Provider not found')
}

pub fn (selector &NativeAgentModelSelector) favorite_model_ids(cx &NativeContext) map[string]bool {
	mut ids := map[string]bool{}
	for selection in cx.protocol_host.favorite_models {
		ids['${selection.provider}/${selection.model}'] = true
	}
	return ids
}

pub fn (selector &NativeAgentModelSelector) toggle_favorite_model(model_id string, should_be_favorite bool, mut cx NativeContext) {
	selection := model_id_to_selection(model_id, cx)
	mut favorites := []LanguageModelSelection{}
	mut found := false
	for favorite in cx.protocol_host.favorite_models {
		if favorite.provider == selection.provider && favorite.model == selection.model {
			found = true
			if should_be_favorite { favorites << favorite.clone() }
		} else {
			favorites << favorite.clone()
		}
	}
	if should_be_favorite && !found { favorites << selection.clone() }
	cx.protocol_host.favorite_models = favorites.clone()
	cx.request(HostRequest{
		agent_id: selector.connection.agent_id
		kind:     'update_favorite_model_settings'
		payload:  {
			'model':           model_id.clone()
			'favorite':        should_be_favorite.str()
			'enable_thinking': selection.enable_thinking.str()
			'effort':          selection.effort or { '' }
			'speed':           selection.speed or { '' }
		}
	})
}

pub fn (selector &NativeAgentModelSelector) watch(cx &NativeContext) ?ModelWatch {
	agent := selector.connection.agent(cx) or { return none }
	return agent.models.watch()
}

pub fn (selector &NativeAgentModelSelector) should_render_footer() bool { return true }

pub fn subagent_model_id_to_selection(id string, cx &NativeContext) LanguageModelSelection {
	if !id.contains('/') { return model_id_to_selection(id, cx) }
	provider, model := protocol_split_model_id(id)
	if selection := cx.protocol_host.subagent_model {
		if selection.provider == provider && selection.model == model { return selection.clone() }
	}
	return model_id_to_selection(id, cx)
}

fn protocol_split_model_id(id string) (string, string) {
	if pos := id.index('/') { return id[..pos].clone(), id[pos + 1..].clone() }
	return '', id.clone()
}

pub fn model_id_to_selection(id string, cx &NativeContext) LanguageModelSelection {
	provider_id, model_id := protocol_split_model_id(id)
	for provider in cx.protocol_host.providers {
		if provider.id != provider_id { continue }
		for model in provider.models {
			if model.id != model_id { continue }
			mut preferred := ?LanguageModelSelection(none)
			if selection := cx.protocol_host.default_model {
				if selection.provider == model.provider_id && selection.model == model.id {
					preferred = selection.clone()
				}
			}
			return protocol_model_selection(model, preferred, cx)
		}
	}
	return LanguageModelSelection{ provider: provider_id.clone(), model: model_id.clone() }
}

pub fn available_native_agent(cx &NativeContext) AvailableAgent {
	mut models := []AvailableModel{}
	for provider in cx.protocol_host.providers {
		if !provider.visible || !provider.authenticated { continue }
		for model in provider.models {
			mut is_default := false
			if default_model := cx.protocol_host.registry_default_model {
				is_default = default_model.provider_id == provider.id && default_model.id == model.id
			}
			models << AvailableModel{ id: '${provider.id}/${model.id}', name: model.name.clone(), is_default: is_default }
		}
	}
	return AvailableAgent{ id: zed_agent_id, name: zed_agent_id, is_native: true, models: models.clone() }
}
