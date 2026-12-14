// SPDX-License-Identifier: GPL-3.0-or-later
// Explicit production behavior from crates/settings_content/src/language.rs.
module languagecontent

import json2
import sync.arc

pub const rest_of_language_servers = '...'

pub fn (mut value AllLanguageSettingsContent) merge_from(other &AllLanguageSettingsContent) {
	if incoming := other.file_types {
		if existing := value.file_types {
			mut merged := existing.clone()
			merged.merge_from(&incoming)
			value.file_types = merged
		} else { value.file_types = incoming.clone() }
	}
	if incoming := other.edit_predictions {
		if existing := value.edit_predictions {
			mut merged := existing.clone()
			merged.merge_from(&incoming)
			value.edit_predictions = merged
		} else { value.edit_predictions = incoming.clone() }
	}
	// A user's global settings override the default global settings and
	// all default language-specific settings.
	value.defaults.merge_from(&other.defaults)
	for key in value.languages.values.keys() {
		mut settings := value.languages.values[key].clone()
		// Borrow-clone the optional owner before replacement; restoring it must
		// not leave a reference into the settings that merge_from will mutate.
		servers := clone_optional_servers(&settings)
		settings.merge_from(&other.defaults)
		settings.language_servers = servers
		value.languages.values[key.clone()] = settings
	}
	// A user's language-specific settings override default language-specific settings.
	for key, incoming in &other.languages.values {
		mut merged := if existing := value.languages.values[key] {
			existing.clone()
		} else {
			mut defaults := value.defaults.clone()
			defaults.language_servers = none
			defaults
		}
		merged.merge_from(incoming)
		value.languages.values[key.clone()] = merged
	}
}

fn clone_optional_servers(source &LanguageSettingsContent) ?[]ConfiguredLanguageServer {
	if servers := source.language_servers { return servers.clone() }
	return none
}

pub fn (provider EditPredictionProvider) display_name() ?string {
	return match provider {
		.zed { 'Zed AI' }
		.copilot { 'GitHub Copilot' }
		.codestral { 'Codestral' }
		.mercury { 'Mercury' }
		.none_ { none }
		.ollama { 'Ollama' }
		.open_ai_compatible_api { 'OpenAI-Compatible API' }
	}
}

pub struct OllamaModelName implements Owned, IClone, Drop {
mut:
	value string
}

pub fn ollama_model_name(value string) OllamaModelName { return OllamaModelName{value: value} }
pub fn (value &'a OllamaModelName) as_ref['a]() &'a string { return &value.value }
pub fn (value OllamaModelName) into_string() string { return value.value }
@[markused]
pub fn (mut value OllamaModelName) drop() { value.value = ''.to_owned() }
pub fn (value &OllamaModelName) to_json() string { return json2.encode(value.value) }
pub fn ollama_model_name_from_json(source &string) !OllamaModelName {
	return ollama_model_name(json2.decode[string](*source, strict: true)!)
}

pub struct SharedName implements Drop {
pub mut:
	text string
}
@[markused]
pub fn (mut value SharedName) drop() { value.text = ''.to_owned() }

pub struct ConfiguredLanguageServer implements IClone, Drop {
	shared_name arc.Arc[SharedName] @[required]
pub:
	disabled bool
}

pub fn new_language_server(name string) ConfiguredLanguageServer {
	return ConfiguredLanguageServer{shared_name: arc.new(SharedName{text: name})}
}
pub fn new_disabled_language_server(name string) ConfiguredLanguageServer {
	return ConfiguredLanguageServer{shared_name: arc.new(SharedName{text: name}), disabled: true}
}
pub fn language_server_from_str(value &string) ConfiguredLanguageServer {
	if value.starts_with('!') { return new_disabled_language_server((*value)[1..]) }
	return new_language_server(value.clone())
}
pub fn (value &ConfiguredLanguageServer) clone() ConfiguredLanguageServer {
	return ConfiguredLanguageServer{shared_name: value.shared_name.clone(), disabled: value.disabled}
}
@[markused]
pub fn (mut value ConfiguredLanguageServer) drop() { value.shared_name.drop() }
pub fn (value &'a ConfiguredLanguageServer) name['a]() &'a string { return &value.shared_name.get().text }
pub fn (value &ConfiguredLanguageServer) weak_name() arc.Weak[SharedName] { return value.shared_name.downgrade() }
pub fn (value &ConfiguredLanguageServer) name_owners() u64 { return value.shared_name.strong_count() }
pub fn (value &ConfiguredLanguageServer) == (other &ConfiguredLanguageServer) bool {
	return value.disabled == other.disabled && value.shared_name.get().text == other.shared_name.get().text
}
pub fn (value &ConfiguredLanguageServer) serialize() string {
	text := if value.disabled { '!' + value.shared_name.get().text } else { value.shared_name.get().text.clone() }
	return json2.encode(text)
}
pub fn deserialize_language_server(source &string) !ConfiguredLanguageServer {
	text := json2.decode[string](*source, strict: true)!
	return language_server_from_str(&text)
}

pub fn inlay_hint_kind_from_name(name &string) ?InlayHintKind {
	return match *name { 'type' { InlayHintKind.type_hint } 'parameter' { InlayHintKind.parameter } else { none } }
}
pub fn (kind InlayHintKind) name() string {
	return match kind { .type_hint { 'type' } .parameter { 'parameter' } }
}

pub enum FormatterKind { auto none_ prettier external code_action language_server }
pub struct Formatter implements IClone {
pub:
	kind FormatterKind
	command string
	arguments ?[]string
	action string
	language_server LanguageServerFormatterSpecifier
}

pub struct FormatterList implements IClone, Drop {
pub:
	is_single bool
pub mut:
	values []Formatter
}
pub fn default_formatter_list() FormatterList {
	return FormatterList{is_single: true, values: [Formatter{}]}
}
pub fn (value &'a FormatterList) as_ref['a]() &'a []Formatter { return &value.values }
@[markused]
pub fn (mut value FormatterList) drop() { value.values = []Formatter{} }
pub fn (mut value FormatterList) merge_from(other &FormatterList) { value = other.clone() }
pub fn (mut value Formatter) merge_from(other &Formatter) { value = other.clone() }
pub fn (mut value OllamaModelName) merge_from(other &OllamaModelName) { value = other.clone() }

pub enum LanguageServerSpecifierKind { current specific }
pub struct LanguageServerFormatterSpecifier implements Owned, IClone {
pub:
	kind LanguageServerSpecifierKind
	name string
}
pub struct LanguageServerVariantContent implements Owned, IClone {
pub:
	is_specific bool
	name ?string
}
pub fn specifier_from_variant(value LanguageServerVariantContent) LanguageServerFormatterSpecifier {
	if value.is_specific {
		if name := value.name { return LanguageServerFormatterSpecifier{kind: .specific, name: name} }
	}
	return LanguageServerFormatterSpecifier{}
}
pub fn (value LanguageServerFormatterSpecifier) into_variant() LanguageServerVariantContent {
	if value.kind == .specific { return LanguageServerVariantContent{is_specific: true, name: value.name} }
	return LanguageServerVariantContent{}
}
pub fn (mut value LanguageServerFormatterSpecifier) merge_from(other &LanguageServerFormatterSpecifier) { value = other.clone() }

pub struct LanguageToSettingsMap implements IClone {
pub mut:
	values map[string]LanguageSettingsContent
}
pub fn (mut value LanguageToSettingsMap) merge_from(other &LanguageToSettingsMap) {
	for key, incoming in &other.values {
		if previous := value.values[key] {
			mut merged := previous.clone()
			merged.merge_from(incoming)
			value.values[key.clone()] = merged
		} else { value.values[key.clone()] = incoming.clone() }
	}
}

pub struct FileTypeEntry implements IClone, Drop {
	name arc.Arc[SharedName] @[required]
mut:
	patterns ExtendingSet
}
pub fn (value &FileTypeEntry) clone() FileTypeEntry {
	return FileTypeEntry{name: value.name.clone(), patterns: value.patterns.clone()}
}
@[markused]
pub fn (mut value FileTypeEntry) drop() { value.name.drop(); value.patterns = ExtendingSet{} }

pub struct FileTypeMap implements Owned, IClone, Drop {
mut:
	entries []FileTypeEntry
}
pub fn (value &FileTypeMap) clone() FileTypeMap {
	mut entries := []FileTypeEntry{}
	for index in 0 .. value.entries.len { entries << value.entries[index].clone() }
	return FileTypeMap{entries: entries}
}
@[markused]
pub fn (mut value FileTypeMap) drop() { value.entries = []FileTypeEntry{} }
pub fn (mut value FileTypeMap) insert(name string, patterns ExtendingSet) {
	for index in 0 .. value.entries.len {
		if value.entries[index].name.get().text == name { value.entries[index].patterns = patterns; return }
	}
	value.entries << FileTypeEntry{name: arc.new(SharedName{text: name}), patterns: patterns}
}
pub fn (mut value FileTypeMap) merge_from(other &FileTypeMap) {
	for index in 0 .. other.entries.len {
		incoming := &other.entries[index]
		mut found := false
		for destination in 0 .. value.entries.len {
			if value.entries[destination].name.get().text == incoming.name.get().text {
				value.entries[destination].patterns.merge_from(&incoming.patterns)
				found = true
				break
			}
		}
		if !found { value.entries << incoming.clone() }
	}
}
pub fn (value &FileTypeMap) == (other &FileTypeMap) bool {
	if value.entries.len != other.entries.len { return false }
	for index in 0 .. value.entries.len {
		mut found := false
		for other_index in 0 .. other.entries.len {
			if value.entries[index].name.get().text == other.entries[other_index].name.get().text {
				if value.entries[index].patterns != other.entries[other_index].patterns { return false }
				found = true
				break
			}
		}
		if !found { return false }
	}
	return true
}
// V's borrowed slice iterator retains the map owner for the complete traversal.
// Each entry exposes the same borrowed Arc name and pattern set as Rust's pair.
pub fn (value &'a FileTypeMap) into_iter['a]() &'a []FileTypeEntry { return &value.entries }

pub fn (value &'a FileTypeEntry) patterns_ref['a]() &'a ExtendingSet { return &value.patterns }
pub fn (value &'a FileTypeEntry) name_ref['a]() &'a arc.Arc[SharedName] { return &value.name }

pub fn file_type_map() FileTypeMap { return FileTypeMap{entries: []FileTypeEntry{cap: 1}} }
