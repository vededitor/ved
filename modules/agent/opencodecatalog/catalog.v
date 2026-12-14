// Zed crates/opencode/src/catalog.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1165.
// Model discovery shared by OpenCode clients.
//
// Applications own fetching and caching; this module applies the catalog's
// subscription, capability, and transport rules consistently.
module opencodecatalog

import json2
import log
import modules.llm.providers.opencodeprovider as provider
import modules.llm.providers.openaiclient as wire

pub const model_catalog_url = 'https://models.opencode.ai/api.json'
struct CatalogProvider { npm ?string; models map[string]json2.Any @[required] }
struct CatalogModel {
	id string @[required]
	name string @[required]
	reasoning bool
	reasoning_options ?[]ReasoningOption
	tool_call bool
	interleaved json2.Any
	modalities ModelModalities
	limit ModelLimits @[required]
	provider ?ModelTransport
	cost ?ModelCost
	status ?string
}
struct ModelCost { input ?f64; output ?f64 }
struct ModelModalities { input []string; output []string }
struct ModelLimits { context u64 @[required]; output ?u64 }
struct ModelTransport { npm ?string }
struct ReasoningOption { kind string @[json: 'type'; required]; values []string }

// Parses compatible models, optionally restricted to a live endpoint's model IDs.
//
// Deprecated models and zero-cost Zen models are excluded. An intentionally
// filtered empty catalog is valid; unusable metadata is an error.
pub fn parse_model_catalog(catalog &string, subscription provider.Subscription, available_models ?&[]string) ![]provider.DiscoveredModel {
	key := if subscription == .zen { 'opencode' } else { 'opencode-go' }
	root := json2.decode[map[string]json2.Any](catalog.clone())!
	if key !in root { return error('OpenCode catalog is missing ${key}') }
	p := json2.decode[CatalogProvider](json2.encode(root[key]))!
	mut ids := []string{}
	if selected := available_models { ids = selected.clone() }
	else { ids = p.models.keys(); ids.sort() }
	mut compatible_candidate_count := ids.len
	mut models := []provider.DiscoveredModel{}
	for id in ids {
		if id !in p.models { continue }
		m := json2.decode[CatalogModel](json2.encode(p.models[id])) or {
			log.warn('Invalid OpenCode metadata for ${id}: ${err}')
			continue
		}
		mut deprecated := false
		if status := m.status { deprecated = status == 'deprecated' }
		mut free := false
		if cost := m.cost {
			if input := cost.input {
				if output := cost.output { free = input == 0.0 && output == 0.0 }
			}
		}
		if deprecated || (subscription == .zen && free) { compatible_candidate_count--; continue }
		if m.id != id || !m.tool_call || 'text' !in m.modalities.output || m.limit.context == 0 { continue }
		mut transport := ''.to_owned()
		if npm := p.npm { transport = npm.clone() }
		if model_provider := m.provider {
			if npm := model_provider.npm { transport = npm.clone() }
		}
		protocol := match transport {
			'@ai-sdk/anthropic' { provider.ApiProtocol.anthropic }
			'@ai-sdk/openai' { provider.ApiProtocol.open_ai_responses }
			'@ai-sdk/openai-compatible' { provider.ApiProtocol.open_ai_chat }
			'@ai-sdk/google' { provider.ApiProtocol.google }
			else { continue }
		}
		mut levels := []wire.ReasoningEffort{}
		if m.reasoning {
			if options := m.reasoning_options {
				for opt in options {
					if opt.kind != 'effort' { continue }
					for value in opt.values {
						if effort := normalize_reasoning_effort(&value) { levels << effort }
					}
					break
				}
			}
		}
		supports_images := 'image' in m.modalities.input
		supports_thinking := m.reasoning
		interleaved := match m.interleaved {
			bool { m.interleaved }
			map[string]json2.Any { true }
			else { false }
		}
		models << provider.DiscoveredModel{
			model: provider.Model{
				name: m.id.clone()
				display_name: provider.some_text(m.name.clone())
				max_tokens: m.limit.context
				max_output_tokens: m.limit.output
				protocol: protocol
				reasoning_effort_levels: if levels.len > 0 { ?[]wire.ReasoningEffort(levels) } else { none }
				interleaved_reasoning: interleaved
			}
			supports_images: supports_images
			supports_thinking: supports_thinking
		}
	}
	if compatible_candidate_count > 0 && models.len == 0 { return error('OpenCode model metadata did not contain any compatible models') }
	return models
}
pub fn normalize_reasoning_effort(effort &string) ?wire.ReasoningEffort {
	return match effort.trim_space().to_lower() {
		'none' { wire.ReasoningEffort.none }
		'minimal' { wire.ReasoningEffort.minimal }
		'low' { wire.ReasoningEffort.low }
		'medium' { wire.ReasoningEffort.medium }
		'high' { wire.ReasoningEffort.high }
		'xhigh' { wire.ReasoningEffort.xhigh }
		'max' { wire.ReasoningEffort.max }
		else { none }
	}
}
