// SPDX-License-Identifier: GPL-3.0-or-later
// Typed settings and the seventeen executable field getter/writer environments.
module predictionsetup

pub const ollama_api_url_placeholder = 'http://localhost:11434'
pub const ollama_model_placeholder = 'qwen2.5-coder:3b-base'
pub const open_ai_compatible_api_url_placeholder = 'http://localhost:8080/v1/completions'
pub const open_ai_compatible_model_placeholder = 'qwen2.5-coder:3b-base'

pub enum PromptFormat {
	infer
	zeta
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

pub struct OllamaModelName implements Owned {
pub:
	value string
}

pub struct DelayMs implements Copy {
pub:
	value u64
}

// Zero or one elements preserve each native Option without creating detached
// copies in the getters. Writes initialize both optional enclosing sections.
pub struct OllamaSettings {
pub mut:
	api_url             []string
	model               []OllamaModelName
	prompt_format       []PromptFormat
	max_output_tokens   []u32
	prediction_debounce []DelayMs
}

pub struct OpenAiCompatibleSettings {
pub mut:
	api_url             []string
	model               []string
	prompt_format       []PromptFormat
	max_output_tokens   []u32
	prediction_debounce []DelayMs
}

pub struct CodestralSettings {
pub mut:
	api_url             []string
	max_tokens          []u32
	model               []string
	prediction_debounce []DelayMs
}

pub struct DebounceSettings {
pub mut:
	prediction_debounce []DelayMs
}

pub struct EditPredictionSettings {
pub mut:
	ollama                 []OllamaSettings
	open_ai_compatible_api []OpenAiCompatibleSettings
	codestral              []CodestralSettings
	mercury                []DebounceSettings
	zed                    []DebounceSettings
	copilot                []DebounceSettings
}

pub struct AllLanguageSettings {
pub mut:
	edit_predictions []EditPredictionSettings
}

pub struct ProjectSettings {
pub mut:
	all_languages AllLanguageSettings
}

@[heap]
pub struct SettingsContent implements Owned {
pub mut:
	project ProjectSettings
}

fn ensure_ollama(mut settings SettingsContent) {
	if settings.project.all_languages.edit_predictions.len == 0 {
		settings.project.all_languages.edit_predictions << EditPredictionSettings{}
	}
	if settings.project.all_languages.edit_predictions[0].ollama.len == 0 {
		settings.project.all_languages.edit_predictions[0].ollama << OllamaSettings{}
	}
}

fn ensure_open_ai_compatible_api(mut settings SettingsContent) {
	if settings.project.all_languages.edit_predictions.len == 0 {
		settings.project.all_languages.edit_predictions << EditPredictionSettings{}
	}
	if settings.project.all_languages.edit_predictions[0].open_ai_compatible_api.len == 0 {
		settings.project.all_languages.edit_predictions[0].open_ai_compatible_api << OpenAiCompatibleSettings{}
	}
}

fn ensure_codestral(mut settings SettingsContent) {
	if settings.project.all_languages.edit_predictions.len == 0 {
		settings.project.all_languages.edit_predictions << EditPredictionSettings{}
	}
	if settings.project.all_languages.edit_predictions[0].codestral.len == 0 {
		settings.project.all_languages.edit_predictions[0].codestral << CodestralSettings{}
	}
}

fn ensure_mercury(mut settings SettingsContent) {
	if settings.project.all_languages.edit_predictions.len == 0 {
		settings.project.all_languages.edit_predictions << EditPredictionSettings{}
	}
	if settings.project.all_languages.edit_predictions[0].mercury.len == 0 {
		settings.project.all_languages.edit_predictions[0].mercury << DebounceSettings{}
	}
}

fn ensure_zed(mut settings SettingsContent) {
	if settings.project.all_languages.edit_predictions.len == 0 {
		settings.project.all_languages.edit_predictions << EditPredictionSettings{}
	}
	if settings.project.all_languages.edit_predictions[0].zed.len == 0 {
		settings.project.all_languages.edit_predictions[0].zed << DebounceSettings{}
	}
}

fn ensure_copilot(mut settings SettingsContent) {
	if settings.project.all_languages.edit_predictions.len == 0 {
		settings.project.all_languages.edit_predictions << EditPredictionSettings{}
	}
	if settings.project.all_languages.edit_predictions[0].copilot.len == 0 {
		settings.project.all_languages.edit_predictions[0].copilot << DebounceSettings{}
	}
}

pub enum TextFieldKey {
	ollama_api_url
	open_ai_compatible_api_api_url
	open_ai_compatible_api_model
	codestral_api_url
	codestral_model
}

pub struct TextField implements Owned {
pub:
	key TextFieldKey
}

pub struct TextReference['a] implements Owned, Drop {
	settings &'a SettingsContent
mut:
	selected []&'a string
}

pub fn (reference &TextReference['a]) value['a]() &'a string {
	return reference.selected[0]
}

pub fn (mut reference TextReference['a]) drop['a]() {
	reference.selected = []&'a string{}
}

pub fn (field &TextField) pick['a](settings &'a SettingsContent) ?TextReference['a] {
	if settings.project.all_languages.edit_predictions.len == 0 { return none }
	match field.key {
		.ollama_api_url {
			if settings.project.all_languages.edit_predictions[0].ollama.len == 0 || settings.project.all_languages.edit_predictions[0].ollama[0].api_url.len == 0 {
				return none
			}
			return TextReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].ollama[0].api_url[0]] }
		}
		.open_ai_compatible_api_api_url {
			if settings.project.all_languages.edit_predictions[0].open_ai_compatible_api.len == 0 || settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].api_url.len == 0 {
				return none
			}
			return TextReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].api_url[0]] }
		}
		.open_ai_compatible_api_model {
			if settings.project.all_languages.edit_predictions[0].open_ai_compatible_api.len == 0 || settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].model.len == 0 {
				return none
			}
			return TextReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].model[0]] }
		}
		.codestral_api_url {
			if settings.project.all_languages.edit_predictions[0].codestral.len == 0 || settings.project.all_languages.edit_predictions[0].codestral[0].api_url.len == 0 {
				return none
			}
			return TextReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].codestral[0].api_url[0]] }
		}
		.codestral_model {
			if settings.project.all_languages.edit_predictions[0].codestral.len == 0 || settings.project.all_languages.edit_predictions[0].codestral[0].model.len == 0 {
				return none
			}
			return TextReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].codestral[0].model[0]] }
		}
	}
}

pub fn (field &TextField) write(mut settings SettingsContent, value ?string) {
	match field.key {
		.ollama_api_url {
			ensure_ollama(mut settings)
			settings.project.all_languages.edit_predictions[0].ollama[0].api_url.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].ollama[0].api_url << item
			}
		}
		.open_ai_compatible_api_api_url {
			ensure_open_ai_compatible_api(mut settings)
			settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].api_url.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].api_url << item
			}
		}
		.open_ai_compatible_api_model {
			ensure_open_ai_compatible_api(mut settings)
			settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].model.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].model << item
			}
		}
		.codestral_api_url {
			ensure_codestral(mut settings)
			settings.project.all_languages.edit_predictions[0].codestral[0].api_url.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].codestral[0].api_url << item
			}
		}
		.codestral_model {
			ensure_codestral(mut settings)
			settings.project.all_languages.edit_predictions[0].codestral[0].model.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].codestral[0].model << item
			}
		}
	}
}

pub enum OllamaModelFieldKey {
	ollama_model
}

pub struct OllamaModelField implements Owned {
pub:
	key OllamaModelFieldKey
}

pub struct OllamaModelReference['a] implements Owned, Drop {
	settings &'a SettingsContent
mut:
	selected []&'a OllamaModelName
}

pub fn (reference &OllamaModelReference['a]) value['a]() &'a OllamaModelName {
	return reference.selected[0]
}

pub fn (mut reference OllamaModelReference['a]) drop['a]() {
	reference.selected = []&'a OllamaModelName{}
}

pub fn (field &OllamaModelField) pick['a](settings &'a SettingsContent) ?OllamaModelReference['a] {
	if settings.project.all_languages.edit_predictions.len == 0 { return none }
	match field.key {
		.ollama_model {
			if settings.project.all_languages.edit_predictions[0].ollama.len == 0 || settings.project.all_languages.edit_predictions[0].ollama[0].model.len == 0 {
				return none
			}
			return OllamaModelReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].ollama[0].model[0]] }
		}
	}
}

pub fn (field &OllamaModelField) write(mut settings SettingsContent, value ?OllamaModelName) {
	match field.key {
		.ollama_model {
			ensure_ollama(mut settings)
			settings.project.all_languages.edit_predictions[0].ollama[0].model.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].ollama[0].model << item
			}
		}
	}
}

pub enum PromptFieldKey {
	ollama_prompt_format
	open_ai_compatible_api_prompt_format
}

pub struct PromptField implements Owned {
pub:
	key PromptFieldKey
}

pub struct PromptReference['a] implements Owned, Drop {
	settings &'a SettingsContent
mut:
	selected []&'a PromptFormat
}

pub fn (reference &PromptReference['a]) value['a]() &'a PromptFormat {
	return reference.selected[0]
}

pub fn (mut reference PromptReference['a]) drop['a]() {
	reference.selected = []&'a PromptFormat{}
}

pub fn (field &PromptField) pick['a](settings &'a SettingsContent) ?PromptReference['a] {
	if settings.project.all_languages.edit_predictions.len == 0 { return none }
	match field.key {
		.ollama_prompt_format {
			if settings.project.all_languages.edit_predictions[0].ollama.len == 0 || settings.project.all_languages.edit_predictions[0].ollama[0].prompt_format.len == 0 {
				return none
			}
			return PromptReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].ollama[0].prompt_format[0]] }
		}
		.open_ai_compatible_api_prompt_format {
			if settings.project.all_languages.edit_predictions[0].open_ai_compatible_api.len == 0 || settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].prompt_format.len == 0 {
				return none
			}
			return PromptReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].prompt_format[0]] }
		}
	}
}

pub fn (field &PromptField) write(mut settings SettingsContent, value ?PromptFormat) {
	match field.key {
		.ollama_prompt_format {
			ensure_ollama(mut settings)
			settings.project.all_languages.edit_predictions[0].ollama[0].prompt_format.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].ollama[0].prompt_format << item
			}
		}
		.open_ai_compatible_api_prompt_format {
			ensure_open_ai_compatible_api(mut settings)
			settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].prompt_format.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].prompt_format << item
			}
		}
	}
}

pub enum TokenFieldKey {
	ollama_max_output_tokens
	open_ai_compatible_api_max_output_tokens
	codestral_max_tokens
}

pub struct TokenField implements Owned {
pub:
	key TokenFieldKey
}

pub struct TokenReference['a] implements Owned, Drop {
	settings &'a SettingsContent
mut:
	selected []&'a u32
}

pub fn (reference &TokenReference['a]) value['a]() &'a u32 {
	return reference.selected[0]
}

pub fn (mut reference TokenReference['a]) drop['a]() {
	reference.selected = []&'a u32{}
}

pub fn (field &TokenField) pick['a](settings &'a SettingsContent) ?TokenReference['a] {
	if settings.project.all_languages.edit_predictions.len == 0 { return none }
	match field.key {
		.ollama_max_output_tokens {
			if settings.project.all_languages.edit_predictions[0].ollama.len == 0 || settings.project.all_languages.edit_predictions[0].ollama[0].max_output_tokens.len == 0 {
				return none
			}
			return TokenReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].ollama[0].max_output_tokens[0]] }
		}
		.open_ai_compatible_api_max_output_tokens {
			if settings.project.all_languages.edit_predictions[0].open_ai_compatible_api.len == 0 || settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].max_output_tokens.len == 0 {
				return none
			}
			return TokenReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].max_output_tokens[0]] }
		}
		.codestral_max_tokens {
			if settings.project.all_languages.edit_predictions[0].codestral.len == 0 || settings.project.all_languages.edit_predictions[0].codestral[0].max_tokens.len == 0 {
				return none
			}
			return TokenReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].codestral[0].max_tokens[0]] }
		}
	}
}

pub fn (field &TokenField) write(mut settings SettingsContent, value ?u32) {
	match field.key {
		.ollama_max_output_tokens {
			ensure_ollama(mut settings)
			settings.project.all_languages.edit_predictions[0].ollama[0].max_output_tokens.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].ollama[0].max_output_tokens << item
			}
		}
		.open_ai_compatible_api_max_output_tokens {
			ensure_open_ai_compatible_api(mut settings)
			settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].max_output_tokens.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].max_output_tokens << item
			}
		}
		.codestral_max_tokens {
			ensure_codestral(mut settings)
			settings.project.all_languages.edit_predictions[0].codestral[0].max_tokens.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].codestral[0].max_tokens << item
			}
		}
	}
}

pub enum DebounceFieldKey {
	ollama_prediction_debounce
	open_ai_compatible_api_prediction_debounce
	codestral_prediction_debounce
	mercury_prediction_debounce
	zed_prediction_debounce
	copilot_prediction_debounce
}

pub struct DebounceField implements Owned {
pub:
	key DebounceFieldKey
}

pub struct DebounceReference['a] implements Owned, Drop {
	settings &'a SettingsContent
mut:
	selected []&'a DelayMs
}

pub fn (reference &DebounceReference['a]) value['a]() &'a DelayMs {
	return reference.selected[0]
}

pub fn (mut reference DebounceReference['a]) drop['a]() {
	reference.selected = []&'a DelayMs{}
}

pub fn (field &DebounceField) pick['a](settings &'a SettingsContent) ?DebounceReference['a] {
	if settings.project.all_languages.edit_predictions.len == 0 { return none }
	match field.key {
		.ollama_prediction_debounce {
			if settings.project.all_languages.edit_predictions[0].ollama.len == 0 || settings.project.all_languages.edit_predictions[0].ollama[0].prediction_debounce.len == 0 {
				return none
			}
			return DebounceReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].ollama[0].prediction_debounce[0]] }
		}
		.open_ai_compatible_api_prediction_debounce {
			if settings.project.all_languages.edit_predictions[0].open_ai_compatible_api.len == 0 || settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].prediction_debounce.len == 0 {
				return none
			}
			return DebounceReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].prediction_debounce[0]] }
		}
		.codestral_prediction_debounce {
			if settings.project.all_languages.edit_predictions[0].codestral.len == 0 || settings.project.all_languages.edit_predictions[0].codestral[0].prediction_debounce.len == 0 {
				return none
			}
			return DebounceReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].codestral[0].prediction_debounce[0]] }
		}
		.mercury_prediction_debounce {
			if settings.project.all_languages.edit_predictions[0].mercury.len == 0 || settings.project.all_languages.edit_predictions[0].mercury[0].prediction_debounce.len == 0 {
				return none
			}
			return DebounceReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].mercury[0].prediction_debounce[0]] }
		}
		.zed_prediction_debounce {
			if settings.project.all_languages.edit_predictions[0].zed.len == 0 || settings.project.all_languages.edit_predictions[0].zed[0].prediction_debounce.len == 0 {
				return none
			}
			return DebounceReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].zed[0].prediction_debounce[0]] }
		}
		.copilot_prediction_debounce {
			if settings.project.all_languages.edit_predictions[0].copilot.len == 0 || settings.project.all_languages.edit_predictions[0].copilot[0].prediction_debounce.len == 0 {
				return none
			}
			return DebounceReference['a]{ settings: settings, selected: [&settings.project.all_languages.edit_predictions[0].copilot[0].prediction_debounce[0]] }
		}
	}
}

pub fn (field &DebounceField) write(mut settings SettingsContent, value ?DelayMs) {
	match field.key {
		.ollama_prediction_debounce {
			ensure_ollama(mut settings)
			settings.project.all_languages.edit_predictions[0].ollama[0].prediction_debounce.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].ollama[0].prediction_debounce << item
			}
		}
		.open_ai_compatible_api_prediction_debounce {
			ensure_open_ai_compatible_api(mut settings)
			settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].prediction_debounce.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].open_ai_compatible_api[0].prediction_debounce << item
			}
		}
		.codestral_prediction_debounce {
			ensure_codestral(mut settings)
			settings.project.all_languages.edit_predictions[0].codestral[0].prediction_debounce.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].codestral[0].prediction_debounce << item
			}
		}
		.mercury_prediction_debounce {
			ensure_mercury(mut settings)
			settings.project.all_languages.edit_predictions[0].mercury[0].prediction_debounce.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].mercury[0].prediction_debounce << item
			}
		}
		.zed_prediction_debounce {
			ensure_zed(mut settings)
			settings.project.all_languages.edit_predictions[0].zed[0].prediction_debounce.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].zed[0].prediction_debounce << item
			}
		}
		.copilot_prediction_debounce {
			ensure_copilot(mut settings)
			settings.project.all_languages.edit_predictions[0].copilot[0].prediction_debounce.clear()
			if item := value {
				settings.project.all_languages.edit_predictions[0].copilot[0].prediction_debounce << item
			}
		}
	}
}

pub type SettingField = TextField | OllamaModelField | PromptField | TokenField | DebounceField

pub enum SettingsFile {
	user
}

pub struct SettingsFieldMetadata implements Owned {
pub:
	placeholder string
}

pub struct SettingItem implements Owned {
pub:
	title                 string
	description           string
	field                 SettingField
	organization_override bool
	json_path             string
	metadata              []SettingsFieldMetadata
	files                 []SettingsFile
}

pub struct IndexedSettingItem implements Owned {
pub:
	index int
	item  SettingItem
}

pub fn ollama_settings() []SettingItem {
	return [
		SettingItem{
			title:       'API URL'
			description: 'The base URL of your Ollama server.'
			field:       TextField{ key: .ollama_api_url }
			json_path:   'edit_predictions.ollama.api_url'
			files:       [.user]
			metadata:    [SettingsFieldMetadata{ placeholder: ollama_api_url_placeholder }]
		},
		SettingItem{
			title:       'Model'
			description: 'The Ollama model to use for edit predictions.'
			field:       OllamaModelField{ key: .ollama_model }
			json_path:   'edit_predictions.ollama.model'
			files:       [.user]
			metadata:    [SettingsFieldMetadata{ placeholder: ollama_model_placeholder }]
		},
		SettingItem{
			title:       'Prompt Format'
			description: 'The prompt format to use when requesting predictions. Set to Infer to have the format inferred based on the model name.'
			field:       PromptField{ key: .ollama_prompt_format }
			json_path:   'edit_predictions.ollama.prompt_format'
			files:       [.user]
		},
		SettingItem{
			title:       'Max Output Tokens'
			description: 'The maximum number of tokens to generate.'
			field:       TokenField{ key: .ollama_max_output_tokens }
			json_path:   'edit_predictions.ollama.max_output_tokens'
			files:       [.user]
		},
		SettingItem{
			title:       'Prediction Debounce'
			description: 'Delay in milliseconds before automatically requesting a prediction after typing stops. Set to 0 to request predictions immediately.'
			field:       DebounceField{ key: .ollama_prediction_debounce }
			json_path:   'edit_predictions.ollama.prediction_debounce'
			files:       [.user]
		},
	]
}

pub fn open_ai_compatible_settings() []SettingItem {
	return [
		SettingItem{
			title:       'API URL'
			description: "The URL of your OpenAI-compatible server's completions API."
			field:       TextField{ key: .open_ai_compatible_api_api_url }
			json_path:   'edit_predictions.open_ai_compatible_api.api_url'
			files:       [.user]
			metadata:    [SettingsFieldMetadata{ placeholder: open_ai_compatible_api_url_placeholder }]
		},
		SettingItem{
			title:       'Model'
			description: 'The model string to pass to the OpenAI-compatible server.'
			field:       TextField{ key: .open_ai_compatible_api_model }
			json_path:   'edit_predictions.open_ai_compatible_api.model'
			files:       [.user]
			metadata:    [SettingsFieldMetadata{ placeholder: open_ai_compatible_model_placeholder }]
		},
		SettingItem{
			title:       'Prompt Format'
			description: 'The prompt format to use when requesting predictions. Set to Infer to have the format inferred based on the model name.'
			field:       PromptField{ key: .open_ai_compatible_api_prompt_format }
			json_path:   'edit_predictions.open_ai_compatible_api.prompt_format'
			files:       [.user]
		},
		SettingItem{
			title:       'Max Output Tokens'
			description: 'The maximum number of tokens to generate.'
			field:       TokenField{ key: .open_ai_compatible_api_max_output_tokens }
			json_path:   'edit_predictions.open_ai_compatible_api.max_output_tokens'
			files:       [.user]
		},
		SettingItem{
			title:       'Prediction Debounce'
			description: 'Delay in milliseconds before automatically requesting a prediction after typing stops. Set to 0 to request predictions immediately.'
			field:       DebounceField{ key: .open_ai_compatible_api_prediction_debounce }
			json_path:   'edit_predictions.open_ai_compatible_api.prediction_debounce'
			files:       [.user]
		},
	]
}

pub fn codestral_settings() []SettingItem {
	return [
		SettingItem{
			title:       'API URL'
			description: 'The API URL to use for Codestral.'
			field:       TextField{ key: .codestral_api_url }
			json_path:   'edit_predictions.codestral.api_url'
			files:       [.user]
			metadata:    [SettingsFieldMetadata{ placeholder: codestral_api_url }]
		},
		SettingItem{
			title:       'Max Tokens'
			description: 'The maximum number of tokens to generate.'
			field:       TokenField{ key: .codestral_max_tokens }
			json_path:   'edit_predictions.codestral.max_tokens'
			files:       [.user]
		},
		SettingItem{
			title:       'Model'
			description: 'The Codestral model id to use.'
			field:       TextField{ key: .codestral_model }
			json_path:   'edit_predictions.codestral.model'
			files:       [.user]
			metadata:    [SettingsFieldMetadata{ placeholder: 'codestral-latest' }]
		},
		SettingItem{
			title:       'Prediction Debounce'
			description: 'Delay in milliseconds before automatically requesting a prediction after typing stops. Set to 0 to request predictions immediately.'
			field:       DebounceField{ key: .codestral_prediction_debounce }
			json_path:   'edit_predictions.codestral.prediction_debounce'
			files:       [.user]
		},
	]
}

pub fn mercury_settings() []SettingItem {
	return [
		SettingItem{
			title:       'Prediction Debounce'
			description: 'Delay in milliseconds before automatically requesting a prediction after typing stops. Set to 0 to request predictions immediately.'
			field:       DebounceField{ key: .mercury_prediction_debounce }
			json_path:   'edit_predictions.mercury.prediction_debounce'
			files:       [.user]
		},
	]
}

pub fn zed_settings() []SettingItem {
	return [
		SettingItem{
			title:       'Prediction Debounce'
			description: 'Delay in milliseconds before automatically requesting a prediction after typing stops. Set to 0 to request predictions immediately.'
			field:       DebounceField{ key: .zed_prediction_debounce }
			json_path:   'edit_predictions.zed.prediction_debounce'
			files:       [.user]
		},
	]
}

pub fn copilot_settings() []SettingItem {
	return [
		SettingItem{
			title:       'Prediction Debounce'
			description: 'Delay in milliseconds before automatically requesting a prediction after typing stops. Set to 0 to request predictions immediately.'
			field:       DebounceField{ key: .copilot_prediction_debounce }
			json_path:   'edit_predictions.copilot.prediction_debounce'
			files:       [.user]
		},
	]
}
