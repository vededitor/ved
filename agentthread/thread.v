// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

import rand
import os

pub struct NewThreadSettings implements IClone {
pub:
	profile_id                                  string
	profile_downgraded_for_restricted_workspace bool
	thinking_enabled                            bool
	thinking_effort                             ?string
	speed                                       ?string
}

pub fn new_thread_settings(cx &ThreadRuntime) NewThreadSettings {
	profile, downgraded := profile_for_restricted_workspace(cx.settings.default_profile, cx)
	selection := cx.settings.default_model or { ModelSelection{} }
	return NewThreadSettings{ profile_id: profile, profile_downgraded_for_restricted_workspace: downgraded, thinking_enabled: selection.enable_thinking, thinking_effort: selection.effort, speed: selection.speed }
}

pub fn (model &ThreadModel) as_model() ?LanguageModel {
	if model.state == .ready { return model.ready.clone() }
	return none
}

pub fn (model &ThreadModel) to_db_model() ?DbLanguageModel {
	return match model.state {
		.ready {
			DbLanguageModel{ provider: model.ready.provider.clone(), model: model.ready.id.clone() }
		}
		.unresolved {
			DbLanguageModel{ provider: model.selection.provider.clone(), model: model.selection.model.clone() }
		}
		.unset { return none }
	}
}

pub fn prompt_capabilities(model ?LanguageModel) PromptCapabilities {
	if m := model { return PromptCapabilities{ image: m.supports_images } }
	return PromptCapabilities{}
}

pub fn new_thread(model ?LanguageModel, mut cx ThreadRuntime) Thread {
	action_log := cx.allocate_id()
	cx.effect(HostEffect{ kind: .notify, target: 'create_action_log', input_channel: action_log })
	return new_thread_internal(model, action_log, mut cx)
}

pub fn new_thread_internal(model ?LanguageModel, action_log u64, mut cx ThreadRuntime) Thread {
	defaults := new_thread_settings(&cx)
	mut selected := ThreadModel{}
	if ready := model {
		selected = ThreadModel{ state: .ready, ready: ready.clone() }
	} else if selection := user_configured_model_selection(&cx) {
		selected = ThreadModel{ state: .unresolved, selection: selection }
	}
	id := rand.uuid_v4()
	generation := cx.allocate_id()
	cx.alive_threads[id] = generation
	cx.strong_leases[id] = 1
	cx.permissions.register_weak_thread(id.clone(), false)
	grants_id := cx.permissions.register_grants(SandboxGrantSnapshot{})
	caps := prompt_capabilities(selected.as_model())
	snapshot_task := if cx.project.snapshot_ready {
		u64(0)
	} else {
		cx.effect(HostEffect{ kind: .snapshot, thread_id: id.clone(), generation: generation })
	}
	return Thread{
		thread_id:                                   id
		generation:                                  generation
		prompt_id:                                   new_prompt_id()
		updated_at:                                  cx.now_ms
		user_store:                                  cx.project.user_store_id
		initial_project_snapshot:                    cx.project.initial_snapshot
		initial_snapshot_ready:                      cx.project.snapshot_ready
		initial_snapshot_task:                       snapshot_task
		context_server_registry:                     cx.project.context_server_registry_id
		profile_id:                                  defaults.profile_id.clone()
		profile_downgraded_for_restricted_workspace: defaults.profile_downgraded_for_restricted_workspace
		project_context_id:                          cx.project.context_id
		templates:                                   cx.project.templates_id
		selected_model:                              selected
		thinking_enabled_value:                      defaults.thinking_enabled
		thinking_effort_value:                       defaults.thinking_effort
		speed_value:                                 defaults.speed
		prompt_capabilities_value:                   caps
		project_id:                                  cx.project.id
		action_log_id:                               action_log
		sandbox_grants_id:                           grants_id
	}
}

pub fn new_subagent(parent &Thread, model_selection ?ModelSelection, mut cx ThreadRuntime) Thread {
	// ActionLog construction/linking is an external object factory represented by
	// an independent action-log identity and a typed host notification.
	action_log := cx.allocate_id()
	cx.effect(HostEffect{ kind: .notify, thread_id: parent.thread_id.clone(), target: 'link_action_log', input_channel: action_log, stream_id: parent.action_log_id })
	mut self := new_thread_internal(parent.model(), action_log, mut cx)
	self.project_id = parent.project_id
	self.project_context_id = parent.project_context_id
	self.context_server_registry = parent.context_server_registry
	self.templates = parent.templates
	self.user_store = parent.user_store
	self.subagent_context = SubagentContext{ parent_thread_id: parent.thread_id.clone(), depth: parent.depth() + 1 }
	cx.permissions.register_weak_thread(self.thread_id.clone(), true)
	self.inherit_parent_settings(parent)
	selection := model_selection or { cx.settings.subagent_model or { return self } }
	self.inherits_parent_model_settings = false
	self.apply_model_selection(&selection, mut cx)
	return self
}

pub fn (mut self Thread) inherit_parent_settings(parent &Thread) {
	self.speed_value = parent.speed_value
	self.thinking_enabled_value = parent.thinking_enabled_value
	self.thinking_effort_value = parent.thinking_effort_value
	self.summarization_model_value = parent.summarization_model_value
	self.profile_id = parent.profile_id.clone()
	self.profile_downgraded_for_restricted_workspace = parent.profile_downgraded_for_restricted_workspace
}

pub fn resolve_model_from_selection(selection &ModelSelection, cx &ThreadRuntime) ?LanguageModel {
	for model in cx.models {
		if model.provider == selection.provider && model.id == selection.model {
			return model.clone()
		}
	}
	return none
}

pub fn user_configured_model_selection(cx &ThreadRuntime) ?ModelSelection {
	if selection := cx.settings.raw_user_default_model { return selection.clone() }
	return none
}

pub fn resolve_profile_model(profile_id string, cx &ThreadRuntime) ?LanguageModel {
	profile := cx.settings.profiles[profile_id] or { return none }
	selection := profile.default_model or { return none }
	return resolve_model_from_selection(&selection, cx)
}

pub fn (mut self Thread) apply_model_selection(selection &ModelSelection, mut cx ThreadRuntime) {
	model := resolve_model_from_selection(selection, &cx) or {
		cx.errors << 'failed to resolve configured subagent model: ${selection.provider}/${selection.model}'
		return
	}
	self.thinking_enabled_value = selection.enable_thinking && model.supports_thinking
	self.thinking_effort_value = selection.effort
	self.speed_value = valid_speed(selection.speed, &model)
	self.prompt_capabilities_value = prompt_capabilities(model.clone())
	self.selected_model = ThreadModel{ state: .ready, ready: model }
}

fn valid_speed(speed ?string, model &LanguageModel) ?string {
	if value := speed {
		if value in model.supported_speeds { return value.clone() }
	}
	return none
}

pub fn (self &Thread) id() string { return self.thread_id.clone() }

pub fn (self &Thread) project_context() u64 { return self.project_context_id }

pub fn (self &Thread) project() u64 { return self.project_id }

pub fn (self &Thread) action_log() u64 { return self.action_log_id }

pub fn (self &Thread) is_empty() bool { return self.messages.len == 0 && self.title_value == none }

pub fn (self &Thread) draft_prompt() ?[]ContentBlock { return self.draft_prompt_value }

pub fn (mut self Thread) set_draft_prompt(prompt ?[]ContentBlock) {
	self.draft_prompt_value = prompt
}

pub fn (self &Thread) ui_scroll_position() ?ScrollPosition { return self.scroll_position }

pub fn (mut self Thread) set_ui_scroll_position(position ?ScrollPosition) {
	self.scroll_position = position
}

pub fn (self &Thread) model() ?LanguageModel { return self.selected_model.as_model() }

pub fn (self &Thread) thread_model() ThreadModel { return self.selected_model.clone() }

pub fn (mut self Thread) ensure_model(default_model ?LanguageModel, mut cx ThreadRuntime) {
	if self.selected_model.state == .ready { return }
	resolved := if self.selected_model.state == .unresolved {
		resolve_model_from_selection(&self.selected_model.selection, &cx)
	} else {
		default_model
	}
	if model := resolved { self.set_model(model, mut cx) }
}

fn (self &Thread) notify(mut cx ThreadRuntime) {
	cx.effect(HostEffect{ kind: .notify, thread_id: self.thread_id.clone() })
}

fn (self &Thread) propagate(target string, text string, model ?LanguageModel, mut cx ThreadRuntime) {
	for id in self.running_subagents {
		if id !in cx.alive_threads { continue }
		cx.effect(HostEffect{
			kind:           .propagate_settings
			thread_id:      id.clone()
			target:         target.clone()
			text:           text.clone()
			model:          model or { LanguageModel{} }
			optional_value: if target == 'thinking_effort' {
				self.thinking_effort_value
			} else if target == 'speed' {
				self.speed_value
			} else {
				?string(none)
			}
			generation:     cx.alive_threads[id]
		})
	}
}

pub fn (mut self Thread) set_model(model LanguageModel, mut cx ThreadRuntime) {
	old_usage := self.latest_token_usage()
	self.selected_model = ThreadModel{ state: .ready, ready: model.clone() }
	self.prompt_capabilities_value = prompt_capabilities(model.clone())
	new_usage := self.latest_token_usage()
	if old_usage != new_usage {
		cx.effect(HostEffect{ kind: .token_usage_updated, thread_id: self.thread_id.clone(), usage: new_usage })
	}
	cx.effect(HostEffect{ kind: .model_changed, thread_id: self.thread_id.clone() })
	self.propagate('model', '', model, mut cx)
	self.notify(mut cx)
}

pub fn (mut self Thread) refresh_model(provider_id string, mut cx ThreadRuntime) {
	current := self.model() or { return }
	if current.provider != provider_id { return }
	for model in cx.models {
		if model.provider == provider_id && model.id == current.id {
			if model != current { self.set_model(model.clone(), mut cx) }
			return
		}
	}
}

pub fn (self &Thread) summarization_model() ?LanguageModel { return self.summarization_model_value }

pub fn (mut self Thread) set_summarization_model(model ?LanguageModel, mut cx ThreadRuntime) {
	self.summarization_model_value = model
	self.propagate('summarization_model', if self.summarization_model_value == none {
		'none'
	} else {
		''
	}, self.summarization_model_value, mut cx)
	self.notify(mut cx)
}

pub fn (self &Thread) thinking_enabled() bool { return self.thinking_enabled_value }

pub fn (mut self Thread) set_thinking_enabled(enabled bool, mut cx ThreadRuntime) {
	self.thinking_enabled_value = enabled
	self.propagate('thinking_enabled', enabled.str(), none, mut cx)
	self.notify(mut cx)
}

pub fn (self &Thread) thinking_effort() ?string { return self.thinking_effort_value }

pub fn (mut self Thread) set_thinking_effort(effort ?string, mut cx ThreadRuntime) {
	self.thinking_effort_value = effort
	self.propagate('thinking_effort', effort or { '' }, none, mut cx)
	self.notify(mut cx)
}

pub fn (self &Thread) speed() ?string { return self.speed_value }

pub fn (mut self Thread) set_speed(speed ?string, mut cx ThreadRuntime) {
	self.speed_value = speed
	self.propagate('speed', speed or { '' }, none, mut cx)
	self.notify(mut cx)
}

pub fn (mut self Thread) apply_propagation(effect &HostEffect, mut cx ThreadRuntime) ! {
	if effect.thread_id != self.thread_id || !cx.thread_alive(self.thread_id, effect.generation) {
		return error('propagation target was released')
	}
	match effect.target {
		'model' {
			if self.inherits_parent_model_settings { self.set_model(effect.model.clone(), mut cx) }
		}
		'thinking_enabled' {
			if self.inherits_parent_model_settings {
				self.set_thinking_enabled(effect.text == 'true', mut cx)
			}
		}
		'thinking_effort' {
			if self.inherits_parent_model_settings {
				self.set_thinking_effort(effect.optional_value, mut cx)
			}
		}
		'speed' {
			if self.inherits_parent_model_settings { self.set_speed(effect.optional_value, mut cx) }
		}
		'summarization_model' {
			self.set_summarization_model(if effect.text == 'none' {
				?LanguageModel(none)
			} else {
				?LanguageModel(effect.model.clone())
			}, mut cx)
		}
		'profile' { self.set_profile(effect.text.clone(), mut cx) }
		else { return error('unknown propagated setting ${effect.target}') }
	}
}

pub fn (self &Thread) is_thread_only() bool { return self.thread_only }

pub fn (mut self Thread) mark_thread_only(mut cx ThreadRuntime) {
	self.thread_only = true
	self.notify(mut cx)
}

pub fn profile_for_restricted_workspace(profile_id string, cx &ThreadRuntime) (string, bool) {
	chosen := cx.settings.profiles[profile_id] or { Profile{} }
	minimal := cx.settings.profiles['minimal'] or { Profile{} }
	if profile_id in ['write', 'ask'] && cx.project.restricted && chosen.unmodified_default && minimal.unmodified_default {
		return 'minimal', true
	}
	return profile_id.clone(), false
}

pub fn (self &Thread) profile() string { return self.profile_id.clone() }

pub fn (self &Thread) profile_was_downgraded() bool {
	return self.profile_downgraded_for_restricted_workspace
}

pub fn (mut self Thread) set_profile(profile_id string, mut cx ThreadRuntime) {
	self.profile_downgraded_for_restricted_workspace = false
	if self.profile_id == profile_id { return }
	self.profile_id = profile_id.clone()
	if model := resolve_profile_model(profile_id, &cx) { self.set_model(model, mut cx) }
	self.propagate('profile', self.profile_id.clone(), none, mut cx)
}

pub fn (self &Thread) model_to_reset_to(cx &ThreadRuntime) ?LanguageModel {
	if !self.thread_only { return none }
	return cx.authenticated_default_model
}

pub fn (self &Thread) can_reset_to_defaults(cx &ThreadRuntime) bool {
	return self.model_to_reset_to(cx) != none
}

pub fn (mut self Thread) reset_to_defaults(mut cx ThreadRuntime) {
	model := self.model_to_reset_to(&cx) or { return }
	defaults := new_thread_settings(&cx)
	self.set_profile(defaults.profile_id.clone(), mut cx)
	self.profile_downgraded_for_restricted_workspace = defaults.profile_downgraded_for_restricted_workspace
	self.set_thinking_enabled(defaults.thinking_enabled, mut cx)
	self.set_thinking_effort(defaults.thinking_effort, mut cx)
	self.set_speed(defaults.speed, mut cx)
	self.set_model(model, mut cx)
	self.thread_only = false
	self.notify(mut cx)
}

pub enum SettingsPatchKind {
	default_model
	default_profile
	model_options
}

pub struct SettingsPatch implements IClone {
pub:
	kind       SettingsPatchKind
	model      ModelSelection
	profile_id string
	options    ModelOptionsUpdate
}

pub fn (self &Thread) write_default(update SettingsPatch, mut cx ThreadRuntime) {
	if self.thread_only || self.is_subagent() { return }
	cx.effect(HostEffect{ kind: .write_settings, thread_id: self.thread_id.clone(), settings_patch: update })
}

pub fn (self &Thread) save_default_model(mut cx ThreadRuntime) {
	model := self.model() or { return }
	selection := ModelSelection{ provider: model.provider.clone(), model: model.id.clone(), enable_thinking: self.thinking_enabled_value, effort: self.thinking_effort_value, speed: self.speed_value }
	self.write_default(SettingsPatch{ kind: .default_model, model: selection }, mut cx)
}

pub fn (self &Thread) save_default_profile(mut cx ThreadRuntime) {
	self.write_default(SettingsPatch{ kind: .default_profile, profile_id: self.profile_id.clone() }, mut cx)
}

pub fn (self &Thread) save_model_options(update ModelOptionsUpdate, mut cx ThreadRuntime) {
	model := self.model() or { return }
	self.write_default(SettingsPatch{ kind: .model_options, model: ModelSelection{ provider: model.provider.clone(), model: model.id.clone() }, options: update }, mut cx)
}

// Apply each captured closure to the current settings at dispatch time. Multiple
// writes from save_as_defaults compose; stale full-file snapshots never replace
// another pending write's model/profile edits.
pub fn apply_settings_patch(mut settings AgentSettings, patch &SettingsPatch) {
	match patch.kind {
		.default_model { settings.default_model = patch.model.clone() }
		.default_profile { settings.default_profile = patch.profile_id.clone() }
		.model_options {
			if mut selection := settings.default_model {
				if selection.provider == patch.model.provider && selection.model == patch.model.model {
					apply_model_options(mut selection, &patch.options)
					settings.default_model = selection
				}
			}
			for mut selection in settings.favorite_models {
				if selection.provider == patch.model.provider && selection.model == patch.model.model {
					apply_model_options(mut selection, &patch.options)
				}
			}
		}
	}
}

pub struct ModelOptionsUpdate implements IClone {
pub:
	thinking_enabled    ?bool
	thinking_effort     ?string
	set_thinking_effort bool
	speed               ?string
	set_speed           bool
}

fn apply_model_options(mut selection ModelSelection, update &ModelOptionsUpdate) {
	if value := update.thinking_enabled { selection.enable_thinking = value }
	if update.set_thinking_effort { selection.effort = update.thinking_effort }
	if update.set_speed { selection.speed = update.speed }
}

pub fn (mut self Thread) save_as_defaults(mut cx ThreadRuntime) {
	if !self.thread_only { return }
	self.thread_only = false
	self.save_default_model(mut cx)
	self.save_model_options(ModelOptionsUpdate{ thinking_enabled: self.thinking_enabled_value, thinking_effort: self.thinking_effort_value, set_thinking_effort: true, speed: self.speed_value, set_speed: true }, mut cx)
	if !self.profile_downgraded_for_restricted_workspace { self.save_default_profile(mut cx) }
	self.notify(mut cx)
}

pub fn (self &Thread) last_message() ?Message {
	if self.messages.len == 0 { return none }
	return self.messages.last().clone()
}

pub fn (self &Thread) last_user_message() ?UserMessage {
	mut ix := self.messages.len
	for ix > 0 {
		ix--
		if self.messages[ix].kind == .user { return self.messages[ix].user.clone() }
	}
	return none
}

pub fn (self &Thread) last_user_message_id() ?string {
	user := self.last_user_message() or { return none }
	return user.id.clone()
}

pub fn (self &Thread) has_user_message(id string) bool {
	for message in self.messages {
		if message.kind == .user && message.user.id == id { return true }
	}
	return false
}

pub fn (mut self Thread) upsert_user_message(id string, content []UserMessageContent, mut cx ThreadRuntime) {
	message := Message{ kind: .user, user: UserMessage{ id: id.clone(), content: content } }
	for ix, existing in self.messages {
		if existing.kind == .user && existing.user.id == id {
			self.messages[ix] = message
			self.retained_history_revision++
			self.notify(mut cx)
			return
		}
	}
	self.messages << message
	self.notify(mut cx)
}

pub fn (mut self Thread) advance_prompt_id() { self.prompt_id = new_prompt_id() }

pub fn (mut self Thread) clear_summary(mut cx ThreadRuntime) {
	if pending := self.summary_task_snapshot() {
		if task := cx.title_task(pending.id) {
			if !task.done { cx.cancel_title_task(pending.id) }
		}
	}
	self.summary_value = none
	self.pending_summary_generation = none
}

pub fn (mut self Thread) prepare_local_turn(mut cx ThreadRuntime) {
	self.flush_pending_message(mut cx)
	self.advance_prompt_id()
}

pub fn (mut self Thread) push_acp_user_block(id string, blocks []ContentBlock, mut cx ThreadRuntime) ! {
	mut content := []UserMessageContent{}
	for block in blocks { content << user_message_content_from_content_block(&block)! }
	self.upsert_user_message(id, content, mut cx)
}

pub fn (mut self Thread) push_acp_agent_block(block &ContentBlock, mut cx ThreadRuntime) ! {
	validate_content_block(block)!
	text := match block.kind {
		'text' { block.text.clone() }
		'image' { '[image]' }
		'audio' { '[audio]' }
		else { block.uri.clone() }
	}
	self.messages << Message{ kind: .agent, agent: AgentMessage{ content: [AgentMessageContent{ kind: .text, text: text }] } }
	self.notify(mut cx)
}

pub fn (mut self Thread) set_end_turn_at_next_boundary(value bool) {
	self.end_turn_at_next_boundary_value = value
}

pub fn (self &Thread) end_turn_at_next_boundary() bool {
	return self.end_turn_at_next_boundary_value
}

pub fn (self &Thread) is_streaming_message() bool { return self.pending_message_value != none }

pub fn (self &Thread) is_turn_complete() bool { return self.running_turn == none }

pub fn (self &Thread) is_subagent() bool { return self.subagent_context != none }

pub fn (self &Thread) parent_thread_id() ?string {
	if ctx := self.subagent_context { return ctx.parent_thread_id.clone() }
	return none
}

pub fn (self &Thread) depth() u8 {
	if ctx := self.subagent_context { return ctx.depth }
	return 0
}

pub fn (self &Thread) subagent_outcomes() []SubagentOutcome {
	if ctx := self.subagent_context { return ctx.outcomes.clone() }
	return []SubagentOutcome{}
}

pub fn (mut self Thread) record_subagent_outcome(outcome SubagentOutcome, mut cx ThreadRuntime) {
	mut ctx := self.subagent_context or { return }
	if ctx.outcomes.len > 0 && ctx.outcomes.last().entry_count == outcome.entry_count {
		ctx.outcomes[ctx.outcomes.len - 1] = outcome
	} else {
		ctx.outcomes << outcome
	}
	self.subagent_context = ctx
	self.notify(mut cx)
}

pub fn (mut self Thread) register_running_subagent(id string) { self.running_subagents << id }

pub fn (mut self Thread) unregister_running_subagent(id string, cx &ThreadRuntime) {
	self.running_subagents = self.running_subagents.filter(it != id && it in cx.alive_threads)
}

pub fn (self &Thread) subagent_partial_output() string {
	return subagent_partial_output_from_messages(self.messages, self.pending_message_value)
}

pub fn (self &Thread) to_markdown() string {
	mut out := messages_to_markdown(self.messages)
	if pending := self.pending_message_value { out += '\n## Assistant\n\n' + pending.to_markdown() }
	return out
}

pub fn (mut self Thread) sandboxed_terminal_temp_dir(mut cx ThreadRuntime) !string {
	if path := self.sandboxed_terminal_temp_dir_snapshot() {
		os.mkdir_all(path) or { return error('failed to recreate sandboxed terminal temp directory ${path}: ${err}') }
		return path.clone()
	}
	path := os.join_path(os.temp_dir(), 'zed-agent-terminal-' + rand.uuid_v4())
	os.mkdir(path, mode: 0o700) or { return error('failed to create sandboxed terminal temp directory: ${err}') }
	self.sandboxed_terminal_temp_dir_value = path.clone()
	self.notify(mut cx)
	return path
}

pub fn (self &Thread) sandboxed_terminal_temp_dir_snapshot() ?string {
	return self.sandboxed_terminal_temp_dir_value
}

pub fn (cx &ThreadRuntime) default_model_snapshot() ?LanguageModel {
	if model := cx.default_model { return model.clone() }
	return none
}

pub fn (self &Thread) running_turn_snapshot() ?RunningTurn {
	if turn := self.running_turn { return turn.clone() }
	return none
}
