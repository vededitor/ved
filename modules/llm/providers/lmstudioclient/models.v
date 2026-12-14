// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/lmstudio/src/lmstudio.rs.
module lmstudioclient

import json2

pub const lmstudio_api_url = 'http://localhost:1234/api/v0'

pub struct Model implements IClone, Drop {
pub:
	name string
	max_tokens u64
	tool_calls bool
	supports_images bool
	display_names []string
mut:
	dropped bool
}

// Explicit destruction also ties every returned string reference to this owner
// in the current ownership checker, including results of new_model().
fn (mut model Model) drop() {
	if model.dropped { return }
	model.dropped = true
	for label in model.display_names { unsafe { label.free() } }
	unsafe { model.name.free(); model.display_names.free() }
}

pub fn new_model(name &string, display_name ?&string, max_tokens ?u64, supports_tool_calls bool, supports_images bool) Model {
	mut labels := []string{}
	if label := display_name { labels << label.clone() }
	return Model{name: name.clone(), display_names: labels, max_tokens: max_tokens or { u64(2048) }, tool_calls: supports_tool_calls, supports_images: supports_images}
}
pub fn (model &'a Model) id['a]() &'a string { return &model.name }
pub fn (model &'a Model) display_name['a]() &'a string {
	if model.display_names.len > 0 { return &model.display_names[0] }
	return &model.name
}
pub fn (model &Model) max_token_count() u64 { return model.max_tokens }
pub fn (model &Model) supports_tool_calls() bool { return model.tool_calls }
pub fn (model &Model) to_json() string {
	label := if model.display_names.len > 0 { json2.encode(model.display_names[0].clone()) } else { 'null' }
	return '{"name":${json2.encode(model.name.clone())},"display_name":${label},"max_tokens":${model.max_tokens},"supports_tool_calls":${model.tool_calls},"supports_images":${model.supports_images}}'
}
struct WireModel {
	name string @[required]
	display_name ?string
	max_tokens u64 @[required]
	supports_tool_calls bool @[required]
	supports_images bool @[required]
}
pub fn decode_model(text &string) !Model {
	wire := json2.decode[WireModel](text.clone(), strict: true)!
	mut labels := []string{}
	if label := wire.display_name { labels << label.clone() }
	return Model{name: wire.name.clone(), display_names: labels, max_tokens: wire.max_tokens, tool_calls: wire.supports_tool_calls, supports_images: wire.supports_images}
}

pub struct Capabilities implements IClone { pub: values []string }
pub fn (capabilities &Capabilities) supports_tool_calls() bool { return 'tool_use' in capabilities.values }
pub fn (capabilities &Capabilities) supports_images() bool { return 'vision' in capabilities.values }

pub enum ModelType { llm embeddings vlm }
pub enum ModelState { loaded loading not_loaded }
pub enum CompatibilityType { gguf mlx splash }
pub struct ModelEntry implements IClone {
pub:
	id string
	object string
	model_type ModelType
	publisher string
	arch ?string
	compatibility_type CompatibilityType
	quantization ?string
	state ModelState
	max_context_length ?u64
	loaded_context_length ?u64
	capabilities Capabilities
}
pub struct ListModelsResponse { pub: data []ModelEntry }
struct WireModelEntry {
	id string @[required]
	object string @[required]
	model_type string @[json: 'type'; required]
	publisher string @[required]
	arch ?string
	compatibility_type string @[required]
	quantization ?string
	state string @[required]
	max_context_length ?u64
	loaded_context_length ?u64
	capabilities []string
}
struct WireModels { data []WireModelEntry @[required] }
fn parse_model_entry(wire &WireModelEntry) !ModelEntry {
	kind := match wire.model_type { 'llm' { ModelType.llm } 'embeddings' { ModelType.embeddings } 'vlm' { ModelType.vlm } else { return error('unknown model type ${wire.model_type}') } }
	compatibility := match wire.compatibility_type { 'gguf' { CompatibilityType.gguf } 'mlx' { CompatibilityType.mlx } 'splash' { CompatibilityType.splash } else { return error('unknown compatibility type ${wire.compatibility_type}') } }
	state := match wire.state { 'loaded' { ModelState.loaded } 'loading' { ModelState.loading } 'not-loaded' { ModelState.not_loaded } else { return error('unknown model state ${wire.state}') } }
	return ModelEntry{id: wire.id.clone(), object: wire.object.clone(), model_type: kind, publisher: wire.publisher.clone(), arch: if text := wire.arch { text.clone() } else { none }, compatibility_type: compatibility, quantization: if text := wire.quantization { text.clone() } else { none }, state: state, max_context_length: wire.max_context_length, loaded_context_length: wire.loaded_context_length, capabilities: Capabilities{values: wire.capabilities.clone()}}
}
pub fn decode_models(text &string) !ListModelsResponse {
	wire := json2.decode[WireModels](text.clone(), strict: true)!
	mut entries := []ModelEntry{cap: wire.data.len}
	for entry in wire.data { entries << parse_model_entry(&entry)! }
	return ListModelsResponse{data: entries}
}
