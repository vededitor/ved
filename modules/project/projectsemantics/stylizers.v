// SPDX-License-Identifier: GPL-3.0-or-later
module projectsemantics

// Complete rule projections are shared with the already translated editor-side
// renderer; styling remains outside this source's token-to-rule selection.
import modules.editor.semantictokens as styling

pub type SemanticTokenRule = styling.Rule

pub struct SemanticTokenRules implements Owned, IClone {
pub:
	rules []styling.Rule
}

pub enum SemanticTokensMode {
	off
	combined
	full
}

pub struct Legend implements Owned, IClone {
pub:
	token_types     []string
	token_modifiers []string
}

pub enum ProviderKind {
	options
	registration_options
}

pub struct Provider implements Owned, IClone {
pub:
	kind   ProviderKind
	legend Legend
}

pub fn semantic_tokens_provider_legend['a](provider &'a Provider) &'a Legend {
	match provider.kind {
		.options, .registration_options { return &provider.legend }
	}
}

struct RulesForType implements Owned, IClone {
	index  u32
	values []styling.Rule
}

struct Modifier implements IClone {
	name string
	mask u32
}

pub struct SemanticTokenStylizer implements Owned, IClone {
	server              u64
	rules_by_token_type []RulesForType
	token_type_names    []string
	modifier_mask       []Modifier
}

pub fn new_stylizer(server_id u64, legend &Legend, language_rules &[]SemanticTokenRules, global_rules &SemanticTokenRules, default_rules &SemanticTokenRules) SemanticTokenStylizer {
	mut modifiers := []Modifier{cap: legend.token_modifiers.len}
	for i, name in &legend.token_modifiers {
		// HashMap::collect replaces the value for a duplicate modifier name.
		mut existing := -1
		for j in 0 .. modifiers.len {
			if modifiers[j].name == *name { existing = j; break }
		}
		entry := Modifier{ name: name.clone(), mask: u32(1) << u32(i) }
		if existing < 0 { modifiers << entry } else { modifiers[existing] = entry }
	}
	mut all_rules := []styling.Rule{}
	for rule in &global_rules.rules { all_rules << rule.clone() }
	for language in language_rules {
		for rule in &language.rules { all_rules << rule.clone() }
	}
	for rule in &default_rules.rules { all_rules << rule.clone() }
	mut by_type := []RulesForType{cap: legend.token_types.len}
	for i, name in &legend.token_types {
		mut matching := []styling.Rule{}
		mut j := all_rules.len - 1
		for j >= 0 {
			if !all_rules[j].token_type.present || all_rules[j].token_type.value == *name {
				matching << all_rules[j].clone()
			}
			j--
		}
		by_type << RulesForType{ index: u32(i), values: matching }
	}
	return SemanticTokenStylizer{ server: server_id, rules_by_token_type: by_type, token_type_names: legend.token_types.clone(), modifier_mask: modifiers }
}

pub fn (value &SemanticTokenStylizer) server_id() u64 { return value.server }

pub fn (value &'a SemanticTokenStylizer) token_type_name['a](token_type TokenType) ?&'a string {
	if int(token_type.value) >= value.token_type_names.len { return none }
	return &value.token_type_names[int(token_type.value)]
}

pub fn (value &SemanticTokenStylizer) has_modifier(bits u32, modifier &string) bool {
	for entry in &value.modifier_mask {
		if entry.name == *modifier { return bits & entry.mask != 0 }
	}
	return false
}

pub fn (value &SemanticTokenStylizer) token_modifiers(bits u32) ?string {
	mut names := []string{}
	for entry in &value.modifier_mask { if bits & entry.mask != 0 { names << entry.name.clone() } }
	if names.len == 0 { return none }
	return names.join(', ')
}

pub fn (value &'a SemanticTokenStylizer) rules_for_token['a](token_type TokenType) ?&'a []styling.Rule {
	for i in 0 .. value.rules_by_token_type.len {
		if value.rules_by_token_type[i].index == token_type.value {
			return &value.rules_by_token_type[i].values
		}
	}
	return none
}

struct CachedStylizer implements Owned, IClone {
	server_id u64
	language  ?string
	legend    Legend
	stylizer  SemanticTokenStylizer
}

pub struct SemanticTokenConfig implements Owned {
mut:
	stylizers   []CachedStylizer
	rules       SemanticTokenRules
	global_mode SemanticTokensMode
}

pub fn new_config(rules SemanticTokenRules, global_mode SemanticTokensMode) SemanticTokenConfig {
	return SemanticTokenConfig{ rules: rules, global_mode: global_mode }
}

pub fn (mut value SemanticTokenConfig) remove_server_data(server_id u64) {
	mut i := value.stylizers.len - 1
	for i >= 0 {
		if value.stylizers[i].server_id == server_id { value.stylizers.delete(i) }
		i--
	}
}

pub fn (mut value SemanticTokenConfig) update_rules(new_rules SemanticTokenRules) bool {
	if new_rules != value.rules {
		value.rules = new_rules
		value.stylizers.clear()
		return true
	}
	return false
}

// Clears all cached stylizers, including language-specific extension rules.
pub fn (mut value SemanticTokenConfig) clear_stylizers() { value.stylizers.clear() }

pub fn (mut value SemanticTokenConfig) update_global_mode(new_mode SemanticTokensMode) bool {
	if new_mode != value.global_mode {
		value.global_mode = new_mode
		return true
	}
	return false
}

pub fn (value &SemanticTokenConfig) cached_stylizers() int { return value.stylizers.len }

pub struct Registration implements Owned, IClone {
pub:
	selector []NativeOwner
	provider []Provider
}

pub struct Capabilities implements Owned, IClone {
pub:
	provider []Provider
}

// A snapshot of imported LspStore capability fields. Presence of initial
// capabilities is distinct from absence of a semantic-tokens provider.
pub struct LegendSources implements Owned, IClone {
pub:
	local                bool
	local_running        bool
	local_registrations  []Registration
	local_initial        []Capabilities
	remote_initial       []Capabilities
	remote_registrations []Registration
	current              []Capabilities
}

pub fn (store &LspStore) semantic_tokens_legend(server_id u64, language &[]string) ?Legend {
	sources := store.services.get().api.legend_sources(server_id)
	result := legend_from_sources(store, &sources, server_id, language)
	drop_owned(sources)
	return result
}

fn legend_from_sources(store &LspStore, sources &LegendSources, server_id u64, language &[]string) ?Legend {
	if sources.local && language.len > 0 && sources.local_running {
		language_name := language[0].clone()
		mut context := store.services.get().api.local_selector_context(server_id, &language_name)
		defer { context.drop() }
		mut i := sources.local_registrations.len - 1
		for i >= 0 {
			registration := &sources.local_registrations[i]
			if store.services.get().api.selector_matches(&registration.selector, &context) && registration.provider.len > 0 {
				return semantic_tokens_provider_legend(&registration.provider[0]).clone()
			}
			i--
		}
		if sources.local_initial.len > 0 && sources.local_initial[0].provider.len > 0 {
			return semantic_tokens_provider_legend(&sources.local_initial[0].provider[0]).clone()
		}
	}
	if sources.remote_initial.len > 0 {
		contexts := store.services.get().api.remote_selector_context(server_id, language)
		defer { drop_owned(contexts) }
		mut i := sources.remote_registrations.len - 1
		for i >= 0 {
			registration := &sources.remote_registrations[i]
			mut matches := false
			if contexts.len > 0 {
				matches = store.services.get().api.selector_matches(&registration.selector, &contexts[0])
			} else if registration.selector.len == 0 {
				matches = true
			} else {
				return none
			}
			if matches && registration.provider.len > 0 {
				return semantic_tokens_provider_legend(&registration.provider[0]).clone()
			}
			i--
		}
		if sources.remote_initial[0].provider.len == 0 { return none }
		return semantic_tokens_provider_legend(&sources.remote_initial[0].provider[0]).clone()
	}
	if sources.current.len == 0 || sources.current[0].provider.len == 0 { return none }
	return semantic_tokens_provider_legend(&sources.current[0].provider[0]).clone()
}

pub fn (mut store LspStore) get_or_create_token_stylizer(server_id u64, language &[]string) ?&SemanticTokenStylizer {
	legend := store.semantic_tokens_legend(server_id, language) or { return none }
	key_language := if language.len > 0 { ?string(language[0].clone()) } else { none }
	mut index := -1
	for i in 0 .. store.config.stylizers.len {
		if store.config.stylizers[i].server_id == server_id && store.config.stylizers[i].language == key_language {
			index = i
			break
		}
	}
	up_to_date := index >= 0 && store.config.stylizers[index].legend == legend
	if !up_to_date {
		language_rules := if language.len > 0 {
			language_name := language[0].clone()
			store.services.get().api.language_rules(&language_name)
		} else {
			[]SemanticTokenRules{}
		}
		global_rules := store.services.get().api.global_rules()
		default_rules := store.services.get().api.default_rules()
		stylizer := new_stylizer(server_id, &legend, &language_rules, &global_rules, &default_rules)
		cached := CachedStylizer{ server_id: server_id, language: key_language, legend: legend, stylizer: stylizer }
		if index < 0 {
			index = store.config.stylizers.len
			store.config.stylizers << cached
		} else {
			store.config.stylizers[index] = cached
		}
	}
	return cached_stylizer_at(&store.config.stylizers, index)
}

fn cached_stylizer_at['a](values &'a []CachedStylizer, index int) &'a SemanticTokenStylizer {
	return &values[index].stylizer
}
