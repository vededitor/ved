// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/zed/src/zed/edit_prediction_registry.rs.
module predictionregistry

import sync.arc

pub enum Provider {
	none
	copilot
	zed
	codestral
	ollama
	open_ai_compatible_api
	mercury
}

pub enum PromptFormat {
	infer
	zeta1
	zeta2
	zeta2_1
	code_llama
	star_coder
	deepseek_coder
	qwen
	code_gemma
	codestral
	glm
	sweep
}

pub enum Model {
	zeta
	fim
	sweep_prompt
	mercury
}

pub enum ConfigKind {
	copilot
	codestral
	zed
}

pub struct Config {
pub:
	kind   ConfigKind
	model  Model
	format PromptFormat
}

pub struct CustomSettings {
pub:
	model         string
	prompt_format PromptFormat
}

pub struct Settings {
pub:
	provider               Provider
	ollama                 ?CustomSettings
	open_ai_compatible_api ?CustomSettings
}

pub type InferFormat = fn (model &string) ?PromptFormat

pub fn unavailable_inference(_ &string) ?PromptFormat { return none }

pub fn edit_prediction_provider_config_for_settings(settings &Settings, infer InferFormat) ?Config {
	match settings.provider {
		.none { return none }
		.copilot { return Config{ kind: .copilot } }
		.zed { return Config{ kind: .zed, model: .zeta } }
		.codestral { return Config{ kind: .codestral } }
		.mercury { return Config{ kind: .zed, model: .mercury } }
		.ollama, .open_ai_compatible_api {
			custom := if settings.provider == .ollama {
				settings.ollama or { return none }
			} else {
				settings.open_ai_compatible_api or { return none }
			}
			mut format := custom.prompt_format
			if format == .infer {
				format = infer(&custom.model) or {
					// todo: notify user that prompt format inference failed
					return none
				}
			}
			if format in [.zeta1, .zeta2, .zeta2_1] { return Config{ kind: .zed, model: .zeta } }
			if format == .sweep { return Config{ kind: .zed, model: .sweep_prompt } }
			return Config{ kind: .zed, model: .fim, format: format }
		}
	}
}

pub fn (config &Config) name() string {
	return match config.kind {
		.copilot { 'Copilot' }
		.codestral { 'Codestral' }
		.zed {
			match config.model {
				.zeta { 'Zeta' }
				.fim { 'FIM' }
				.sweep_prompt { 'Sweep Prompt' }
				.mercury { 'Mercury' }
			}
		}
	}
}

pub enum Trigger {
	editor_created
	user_info_changed
	provider_changed
}

pub enum UserEvent {
	private_user_info_updated
	organization_changed
	other
}

pub struct Client {
pub:
	id             u64
	http_client_id u64
}

pub struct UserStore {
pub:
	id                                   u64
	organization_edit_prediction_enabled ?bool
}

pub struct EditorToken {
pub:
	id u64
}

pub struct Editor {
pub:
	token            arc.Arc[EditorToken]
	full_mode        bool = true
	project_id       ?u64
	singleton_buffer ?u64
pub mut:
	provider     ?Config
	last_trigger Trigger
	changes      int
}

pub struct Registration {
pub:
	observe_editors      bool = true
	observe_settings     bool = true
	observe_user_info    bool = true
	clear_history_action bool = true
}

struct EditorEntry {
	editor arc.Weak[EditorToken]
	window u64
}

pub struct Registry {
	client arc.Arc[Client]
mut:
	user_store      arc.Arc[UserStore]
	editors         map[u64]EditorEntry
	previous_config ?Config
}

pub type LoadKey = fn () !

pub fn unavailable_load_key() ! {
	return error('codestral.load_codestral_api_key adapter is not connected')
}

pub struct Store {
pub:
	load_key LoadKey = unavailable_load_key
pub mut:
	initialized                bool
	history                    []string
	model                      Model
	registered_buffers         []u64
	copilot_registered_buffers []u64
	codestral_key_loads        int
}

pub type StartCopilot = fn (project_id u64) !bool

pub fn unavailable_copilot(_ u64) !bool {
	return error('EditPredictionStore.start_copilot_for_project adapter is not connected')
}

pub type CreateDelegate = fn (kind ConfigKind, model Model, format PromptFormat, project_id ?u64, buffer_id ?u64, client &Client, user &UserStore) !

pub fn unavailable_delegate(_ ConfigKind, _ Model, _ PromptFormat, _ ?u64, _ ?u64, _ &Client, _ &UserStore) ! {
	return error('native edit prediction delegate adapter is not connected')
}

pub struct Services {
pub:
	start_copilot   StartCopilot   = unavailable_copilot
	create_delegate CreateDelegate = unavailable_delegate
}

pub fn initialize(client arc.Arc[Client], user_store arc.Arc[UserStore], settings &Settings, infer InferFormat, mut store Store) Registry {
	store.initialized = true
	return Registry{ client: client, user_store: user_store, previous_config: edit_prediction_provider_config_for_settings(settings, infer) }
}

pub fn (registry &Registry) registration() Registration { return Registration{} }

pub fn (mut registry Registry) observe_editor(mut editor Editor, window ?u64, settings &Settings, infer InferFormat, mut store Store, services &Services) !bool {
	if !editor.full_mode { return false }
	window_id := window or { return false }
	registry.editors[editor.token.get().id] = EditorEntry{editor.token.downgrade(), window_id}
	config := edit_prediction_provider_config_for_settings(settings, infer)
	assign_edit_prediction_provider(mut editor, config, .editor_created, registry.client.get(), registry.user_store.get(), mut store, services)!
	return true
}

pub fn (mut registry Registry) editor_released(id u64) { registry.editors.delete(id) }

pub fn (registry &Registry) editor_count() int { return registry.editors.len }

pub fn clear_edit_prediction_store_edit_history(mut store Store) {
	if store.initialized { store.history.clear() }
}

pub type AssignEditor = fn (editor_id u64, window_id u64, config ?Config, trigger Trigger, client &Client, user &UserStore) !
pub type Telemetry = fn (previous ?Config, next ?Config)

pub fn unavailable_assign(_ u64, _ u64, _ ?Config, _ Trigger, _ &Client, _ &UserStore) ! {
	return error('window/entity update adapter is not connected')
}

pub fn no_telemetry(_ ?Config, _ ?Config) {}

pub fn (registry &Registry) assign_edit_prediction_providers(config ?Config, trigger Trigger, mut store Store, assign AssignEditor) {
	if value := config {
		if value.kind == .codestral {
			store.codestral_key_loads++
			store.load_key() or {}
		}
	}
	for _, entry in registry.editors {
		if editor := entry.editor.upgrade() {
			assign(editor.get().id, entry.window, config, trigger, registry.client.get(), registry.user_store.get()) or { continue }
		}
	}
}

pub fn (mut registry Registry) user_event(user_store arc.Arc[UserStore], event UserEvent, settings &Settings, infer InferFormat, mut store Store, assign AssignEditor) {
	registry.user_store = user_store
	if event in [.private_user_info_updated, .organization_changed] {
		registry.assign_edit_prediction_providers(edit_prediction_provider_config_for_settings(settings, infer), .user_info_changed, mut store, assign)
	}
}

pub fn (mut registry Registry) settings_changed(settings &Settings, infer InferFormat, mut store Store, assign AssignEditor, telemetry Telemetry) bool {
	next := edit_prediction_provider_config_for_settings(settings, infer)
	if next == registry.previous_config { return false }
	telemetry(registry.previous_config, next)
	registry.previous_config = next
	registry.assign_edit_prediction_providers(next, .provider_changed, mut store, assign)
	return true
}

pub fn assign_edit_prediction_provider(mut editor Editor, config ?Config, trigger Trigger, client &Client, user &UserStore, mut store Store, services &Services) ! {
	// TODO: Do we really want to collect data only for singleton buffers?
	singleton := editor.singleton_buffer
	provider := config or {
		set_provider(mut editor, none, trigger)
		return
	}
	match provider.kind {
		.copilot {
			store.initialized = true
			project := editor.project_id or { return }
			if services.start_copilot(project)! {
				if buffer := singleton { store.copilot_registered_buffers << buffer }
				services.create_delegate(.copilot, provider.model, provider.format, editor.project_id, singleton, client, user)!
				set_provider(mut editor, provider, trigger)
			}
		}
		.codestral {
			services.create_delegate(.codestral, provider.model, provider.format, editor.project_id, singleton, client, user)!
			set_provider(mut editor, provider, trigger)
		}
		.zed {
			store.initialized = true
			if enabled := user.organization_edit_prediction_enabled {
				if !enabled {
					set_provider(mut editor, none, trigger)
					return
				}
			}
			if _ := editor.project_id {
				store.model = provider.model
				if buffer := singleton { store.registered_buffers << buffer }
				services.create_delegate(.zed, provider.model, provider.format, editor.project_id, singleton, client, user)!
				set_provider(mut editor, provider, trigger)
			}
		}
	}
}

fn set_provider(mut editor Editor, provider ?Config, trigger Trigger) {
	editor.provider = provider
	editor.last_trigger = trigger
	editor.changes++
}
