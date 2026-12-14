// SPDX-License-Identifier: GPL-3.0-or-later
module predictionrepair

import sync.arc
import modules.agent.edit_prediction.editpredictionspec
import modules.agent.edit_prediction.predictionscore

pub const keep_previous = 'KEEP_PREVIOUS'
pub enum BatchProvider { anthropic openai }
pub enum PredictionProvider { other repair }
pub struct RepairArgs implements Owned, IClone { pub: no_batch bool confidence_threshold u8 = 2 backend BatchProvider wait bool }
pub struct Qa implements IClone { pub: reasoning ?string reverts_edits ?bool confidence ?u8 }
pub struct QaEntry implements IClone { pub: value ?Qa }
pub struct ActualCursor implements IClone { pub: path string row u32 column u32 offset u64 editable_region_offset ?u64 }
pub struct ExamplePrediction implements IClone {
pub:
	actual_patch ?string
	actual_output string
	actual_cursor ?ActualCursor
	error ?string
	provider PredictionProvider
	cumulative_logprob ?f64
	avg_logprob ?f64
}
pub struct PromptInputs implements IClone { pub: serialized string }
pub struct ExamplePrompt implements IClone { pub: input string serialized string }
pub struct Example implements IClone {
pub mut:
	spec editpredictionspec.ExampleSpec
	prompt_inputs ?PromptInputs
	prompt ?ExamplePrompt
	predictions []ExamplePrediction
	score []predictionscore.PredictionScore
	qa []QaEntry
	// Uninspected sibling fields remain attached to the host's native example.
	native_fields string
}
pub fn new_example() Example { return Example{spec: editpredictionspec.new_spec()} }

pub enum Role { user assistant other }
pub enum PartKind { text other }
pub struct ContentPart implements IClone { pub: kind PartKind text string native_payload string }
pub enum ContentKind { plain multipart }
pub struct MessageContent implements IClone { pub: kind ContentKind plain string parts []ContentPart }
pub struct RequestMessage implements IClone {
pub:
	role Role
	text string
	output_config ?string
	cache_control ?string
	tool_calls []string
	reasoning_content ?string
	reasoning_details ?string
}
pub struct GenerationRequest implements IClone {
pub:
	model string
	max_tokens u64 = 16384
	messages []RequestMessage
	seed ?u64
	cache_only bool
}
pub struct ResponseMessage implements IClone { pub: role Role content ?MessageContent }
pub struct GenerationResponse implements IClone {
pub:
	anthropic_content []ContentPart
	openai_choices []ResponseMessage
}
pub struct GenerationResult implements IClone { pub: response ?GenerationResponse }
pub struct ParseResult implements IClone { pub: patch string cursor ?ActualCursor }

pub enum ResourceKind { client progress_group progress_step }
pub struct NativeResource implements Drop {
pub:
	id u64
	kind ResourceKind
	release fn (u64, ResourceKind) @[required]
}
pub fn (mut resource NativeResource) drop() { resource.release(resource.id, resource.kind) }

pub interface Host {
	prompt_asset(name &string) string
	parse_teacher(example &Example, output &string) !ParseResult
mut:
	run_parse_output(mut example Example) !
	create_client(backend BatchProvider, plain bool, cache_db &string) !NativeResource
	generate(client &NativeResource, backend BatchProvider, request GenerationRequest) !GenerationResult
	start_group(name &string) NativeResource
	start_repair(group &NativeResource) NativeResource
	set_substatus(progress &NativeResource, status &string)
	sync_client_batches(client &NativeResource, backend BatchProvider) !
	pending_client_batches(client &NativeResource, backend BatchProvider) !u64
	sleep_seconds(seconds u64)
	stderr(text &string)
}

struct ClientSlot {
	backend BatchProvider
	plain bool
	resource arc.Arc[NativeResource]
}

// One Runtime owns the four process-wide OnceLock equivalents. Its exclusive
// mutable borrow serializes initialization; clones passed to operations retain
// clients for the complete operation. The host shares this runtime at the
// application boundary rather than constructing a new cache per example.
pub struct Runtime {
pub:
	cache_db string
mut:
	clients []ClientSlot
}

fn (mut runtime Runtime) client(backend BatchProvider, plain bool, mut host Host) arc.Arc[NativeResource] {
	return client_for(mut runtime, backend, plain, mut host)
}

fn client_for(mut runtime Runtime, backend BatchProvider, plain bool, mut host Host) arc.Arc[NativeResource] {
	for index in 0 .. runtime.clients.len {
		if runtime.clients[index].backend == backend && runtime.clients[index].plain == plain {
			return runtime.clients[index].resource.clone()
		}
	}
	created := host.create_client(backend, plain, &runtime.cache_db) or {
		provider := if backend == .anthropic { 'Anthropic' } else { 'OpenAI' }
		panic('Failed to create ${provider} client: ${err}')
	}
	resource := arc.new(created)
	runtime.clients << ClientSlot{backend, plain, resource.clone()}
	return resource
}
