module bedrockcapabilities

import json2
import strconv

pub const capability_catalog_url = 'https://models.dev/api.json'
pub const global_geography = 'global'
const default_context_window = u64(128000)
const all_geographies = ['us', 'us-gov', 'ca', 'eu', 'au', 'jp', 'in', 'apac', 'global']
const streaming_tool_use_unsupported = ['meta.llama', 'mistral.pixtral-large', 'writer.palmyra',
	'deepseek.r1']
const budget_thinking_only = ['anthropic.claude-opus-4-5']
const reasoning_effort_prefixes = ['openai.', 'xai.']

// Typed copies of the sibling models.rs enums, preserving their values and
// defaults. They can be replaced by shared model types during integration.
pub enum Effort {
	low
	medium
	high
	xhigh
	max
}

pub enum ThinkingKind {
	budget
	adaptive
	reasoning
}

pub struct Thinking implements IClone {
pub:
	kind           ThinkingKind
	efforts        []Effort
	default_effort Effort = .high
	always_on      bool
	supports_none  bool
	budget_tokens  u64 = 4096
}

fn (t &Thinking) is_always_on() bool {
	return match t.kind {
		.budget { false }
		.adaptive { t.always_on }
		.reasoning { !t.supports_none }
	}
}

pub enum ModelRoute {
	automatic
	pinned
}

pub struct ConverseModel implements IClone {
pub mut:
	id string
pub:
	request_id             string
	base_model_id          string
	foundation_model_known bool
	route                  ModelRoute = .automatic
	display_name           string
	max_tokens             u64
	max_output_tokens      ?u64
	default_temperature    ?f32
	supports_temperature   bool
	supports_tool_use      bool
	supports_images        bool
	supports_caching       bool
	thinking               ?Thinking
	thinking_disabled      bool
}

pub struct ReasoningOption implements IClone {
pub:
	kind   string @[json: 'type'; required]
	values []string
}

pub struct Modalities implements IClone {
pub:
	input  []string
	output []string
}

pub struct Limits implements IClone {
pub:
	context u64 @[required]
pub mut:
	output ?u64
}

pub struct ModelCapabilities implements IClone {
pub:
	name              string @[required]
	reasoning         bool
	reasoning_options ?[]ReasoningOption
	tool_call         bool
	temperature       bool = true
	modalities        Modalities
	status            ?string
pub mut:
	limit Limits @[required]
}

struct ProviderCapabilities {
	models map[string]json2.Any @[required]
}

struct CatalogEnvelope {
	bedrock ProviderCapabilities @[json: 'amazon-bedrock'; required]
}

struct CatalogEntry implements IClone {
	id           string
	capabilities ModelCapabilities
}

pub struct CapabilityCatalog implements IClone {
	// Sorted records reproduce BTreeMap lookup and iteration ordering. Borrowed
	// projections remain tied to the catalog rather than a temporary map value.
	models []CatalogEntry
}

pub fn geographies(region &string) []string {
	match *region {
		'ap-southeast-2', 'ap-southeast-4' { return ['au', 'apac'] }
		'ap-northeast-1', 'ap-northeast-3' { return ['jp', 'apac'] }
		'ap-south-1', 'ap-south-2' { return ['in', 'apac'] }
		else {}
	}
	if region.starts_with('us-gov-') { return ['us-gov'] }
	if region.starts_with('us-') || region.starts_with('sa-') { return ['us'] }
	if region.starts_with('ca-') { return ['ca', 'us'] }
	if region.starts_with('eu-') { return ['eu'] }
	if region.starts_with('ap-') || region.starts_with('me-') { return ['apac'] }
	return []string{}
}

pub struct ProfileParts['a] {
pub:
	geography     &'a string
	base_model_id &'a string
}

pub fn split_profile_id['a](id &'a string) ?ProfileParts['a] {
	index := id.index('.') or { return none }
	geography := &id[..index]
	if *geography !in all_geographies { return none }
	return ProfileParts['a]{ geography: geography, base_model_id: &id[index + 1..] }
}

pub fn profile_id['a](request_id &'a string) &'a string {
	if request_id.starts_with('arn:') {
		if slash := request_id.index('/') {
			resource := &request_id[..slash]
			if resource.ends_with(':inference-profile') || resource.ends_with(':foundation-model') {
				return &request_id[slash + 1..]
			}
		}
	}
	return request_id
}

pub fn base_model_id['a](request_id &'a string) &'a string {
	id := profile_id(request_id)
	if parts := split_profile_id(id) { return parts.base_model_id }
	return id
}

fn has_prefix_in(id &string, prefixes &[]string) bool {
	for prefix in prefixes { if id.starts_with(prefix) { return true } }
	return false
}

fn default_true() bool { return true }

pub fn parse_model_capabilities(value &json2.Any) !ModelCapabilities {
	encoded := json2.encode(*value)
	mut model := json2.decode[ModelCapabilities](encoded)!
	if model.limit.context == 0 { return error('context window must be non-zero') }
	// Some entries repeat the context window as the output limit.
	if output := model.limit.output {
		if output == 0 || output >= model.limit.context || output > u64(2147483647) {
			model.limit.output = none
		}
	}
	return model
}

pub fn (model &'a ModelCapabilities) options['a]() &'a []ReasoningOption {
	// An absent option has the same empty iteration behavior; callers use
	// effort_values and has_reasoning_option rather than retaining a temporary.
	if options := model.reasoning_options { return &options }
	return &[]ReasoningOption{}
}

pub fn (model &ModelCapabilities) has_reasoning_option(kind &string) bool {
	if options := model.reasoning_options {
		for option in options { if option.kind == *kind { return true } }
	}
	return false
}

pub fn (model &ModelCapabilities) effort_values() []string {
	mut values := []string{}
	if options := model.reasoning_options {
		for option in options {
			if option.kind == 'effort' {
				for value in option.values { values << value.clone() }
			}
		}
	}
	return values
}

fn effort_from_value(value &string) ?Effort {
	return match *value {
		'low' { Effort.low }
		'medium' { Effort.medium }
		'high' { Effort.high }
		'xhigh' { Effort.xhigh }
		'max' { Effort.max }
		else { none }
	}
}

pub struct EffortSelection {
pub:
	values         []Effort
	default_effort Effort
}

pub fn (model &ModelCapabilities) efforts(default_effort Effort) ?EffortSelection {
	mut values := []Effort{}
	for value in model.effort_values() {
		if effort := effort_from_value(&value) { values << effort }
	}
	if values.len == 0 { return none }
	selected := if default_effort in values { default_effort } else { values[0] }
	return EffortSelection{ values: values, default_effort: selected }
}

pub fn (model &ModelCapabilities) thinking(id &string) ?Thinking {
	if !model.reasoning { return none }
	if id.starts_with('anthropic.') {
		for special in budget_thinking_only {
			if id.starts_with(special) {
				suffix := &id[special.len..]
				if suffix.len == 0 || suffix.starts_with('-') || suffix.starts_with(':') {
					return Thinking{ kind: .budget }
				}
			}
		}
		if selected := model.efforts(.high) {
			toggle := 'toggle'
			return Thinking{ kind: .adaptive, efforts: selected.values.clone(), default_effort: selected.default_effort, always_on: !model.has_reasoning_option(&toggle) }
		}
		budget := 'budget_tokens'
		if model.has_reasoning_option(&budget) { return Thinking{ kind: .budget } }
		return none
	}
	if has_prefix_in(id, &reasoning_effort_prefixes) {
		selected := model.efforts(.medium) or { return none }
		values := model.effort_values()
		return Thinking{ kind: .reasoning, efforts: selected.values.clone(), default_effort: selected.default_effort, supports_none: 'none' in values }
	}
	return none
}

pub fn (model &ModelCapabilities) can_converse() bool {
	if status := model.status {
		if status == 'deprecated' { return false }
	}
	return 'text' in model.modalities.output
}

pub fn parse(catalog &string) !CapabilityCatalog {
	envelope := json2.decode[CatalogEnvelope](*catalog) or { return error('parsing the model capability catalog: ${err}') }
	return from_provider(&envelope.bedrock)
}

pub fn parse_with_cache(catalog &string) !(CapabilityCatalog, string) {
	envelope := json2.decode[CatalogEnvelope](*catalog) or { return error('parsing the model capability catalog: ${err}') }
	capabilities := from_provider(&envelope.bedrock)!
	cache := json2.encode(envelope)
	return capabilities, cache
}

fn from_provider(provider &ProviderCapabilities) !CapabilityCatalog {
	mut ids := provider.models.keys()
	ids.sort()
	mut models := []CatalogEntry{}
	for id in ids {
		value := provider.models[id] or { continue }
		capabilities := parse_model_capabilities(&value) or {
			eprintln('Skipping Bedrock model ${id} in the catalog: ${err}')
			continue
		}
		models << CatalogEntry{ id: id.clone(), capabilities: capabilities }
	}
	// An empty section is an error so that it never overwrites a usable cache.
	if models.len == 0 {
		return error('the amazon-bedrock capability catalog contains no usable models')
	}
	return CapabilityCatalog{ models: models }
}

pub fn (catalog &CapabilityCatalog) is_empty() bool { return catalog.models.len == 0 }

pub fn (catalog &'a CapabilityCatalog) capabilities['a](base_id &string, request_id &string) ?&'a ModelCapabilities {
	request := profile_id(request_id)
	for index in 0 .. catalog.models.len {
		if catalog.models[index].id == *request { return &catalog.models[index].capabilities }
	}
	for index in 0 .. catalog.models.len {
		if catalog.models[index].id == *base_id { return &catalog.models[index].capabilities }
	}
	for index in 0 .. catalog.models.len {
		if parts := split_profile_id(&catalog.models[index].id) {
			if *parts.base_model_id == *base_id { return &catalog.models[index].capabilities }
		}
	}
	return none
}

pub fn (catalog &CapabilityCatalog) describe(base_id &string, request_id &string) ConverseModel {
	capabilities := catalog.capabilities(base_id, request_id)
	return from_capabilities(base_id, request_id, capabilities)
}

pub fn (catalog &CapabilityCatalog) model_for_request_id(request_id &string) ?ConverseModel {
	base_id := base_model_id(request_id)
	capabilities := catalog.capabilities(base_id, request_id) or { return none }
	mut model := from_capabilities(base_id, request_id, capabilities)
	model.id = request_id.clone()
	return model
}

pub fn (catalog &CapabilityCatalog) models_for_region(region &string, allow_global bool) []ConverseModel {
	mut base_ids := []string{}
	for entry in catalog.models {
		if !entry.capabilities.can_converse() { continue }
		if parts := split_profile_id(&entry.id) {
			if *parts.base_model_id !in base_ids { base_ids << parts.base_model_id.clone() }
		}
	}
	base_ids.sort()
	mut results := []ConverseModel{}
	for base_id in base_ids {
		mut geographic := ''
		mut global := ''
		for geography in geographies(region) {
			for entry in catalog.models {
				if !entry.capabilities.can_converse() { continue }
				if parts := split_profile_id(&entry.id) {
					if *parts.base_model_id == base_id && *parts.geography == geography {
						geographic = entry.id.clone()
						break
					}
				}
			}
			if geographic != '' { break }
		}
		if !region.starts_with('us-gov-') {
			for entry in catalog.models {
				if !entry.capabilities.can_converse() { continue }
				if parts := split_profile_id(&entry.id) {
					if *parts.base_model_id == base_id && *parts.geography == 'global' {
						global = entry.id.clone()
						break
					}
				}
			}
		}
		chosen := if allow_global && global != '' {
			global.clone()
		} else if geographic != '' {
			geographic.clone()
		} else {
			global.clone()
		}
		if chosen != '' { results << catalog.describe(&base_id, &chosen) }
	}
	return results
}

pub fn from_capabilities(base_id &string, request_id &string, capabilities ?&ModelCapabilities) ConverseModel {
	mut display_name := base_id.clone()
	mut max_tokens := default_context_window
	mut max_output_tokens := ?u64(none)
	mut supports_temperature := false
	mut supports_tool_use := true
	mut supports_images := false
	mut thinking := ?Thinking(none)
	mut known := false
	if caps := capabilities {
		known = true
		display_name = caps.name.clone()
		max_tokens = caps.limit.context
		max_output_tokens = caps.limit.output
		supports_temperature = caps.temperature
		supports_tool_use = caps.tool_call
		supports_images = 'image' in caps.modalities.input
		if mode := caps.thinking(base_id) {
			supports_temperature = supports_temperature && !mode.is_always_on()
			thinking = mode
		}
	}
	// Newly listed streaming text models can precede the public catalog. Without
	// tools the agent cannot act; if the model rejects tools, Bedrock explains why.
	supports_tool_use = supports_tool_use && !has_prefix_in(base_id, &streaming_tool_use_unsupported)
	// Claude 4 and later name the family before the version. The catalog omits cache points.
	mut supports_caching := false
	prefix := 'anthropic.claude-'
	if base_id.starts_with(prefix) {
		rest := &base_id[prefix.len..]
		if index := rest.index('-') {
			family := rest[..index]
			version := rest[index + 1..].split_any('-:')[0]
			major := strconv.parse_uint(version, 10, 32) or { 0 }
			mut alphabetic := family.len > 0
			for letter in family.bytes() {
				if !(letter >= `a` && letter <= `z`) && !(letter >= `A` && letter <= `Z`) {
					alphabetic = false
				}
			}
			supports_caching = alphabetic && family != 'instant' && major >= 4
		}
	}
	return ConverseModel{ id: base_id.clone(), request_id: request_id.clone(), base_model_id: base_id.clone(), foundation_model_known: known, display_name: display_name, max_tokens: max_tokens, max_output_tokens: max_output_tokens, supports_temperature: supports_temperature, supports_tool_use: supports_tool_use, supports_images: supports_images, supports_caching: supports_caching, thinking: thinking }
}
