module fakelanguagemodel

import json2
import sync
import sync.arc

pub struct LanguageModel implements IClone {
pub:
	id string
	provider_id string
	provider_name string
	telemetry_id string = 'fake'
pub mut:
	name string
	max_token_count int = 1_000_000
	supports_disabling_thinking bool = true
	capabilities map[string]bool
}

// Complete sibling requests/events are retained as typed JSON values, with
// structural equality and independent cloning rather than truncated fields.
pub struct LanguageModelRequest {
pub:
	payload json2.Any
}

pub fn (request &LanguageModelRequest) clone() LanguageModelRequest {
	return LanguageModelRequest{payload: json2.decode[json2.Any](json2.encode(request.payload)) or { panic(err) }}
}

fn (request &LanguageModelRequest) equals(other &LanguageModelRequest) bool {
	return request.payload == other.payload
}

pub struct CompletionEvent implements IClone {
pub:
	kind string
	text string
	payload string
}

pub struct CompletionResult implements IClone {
pub:
	event ?CompletionEvent
	error_message ?string
}

struct NativeMutex implements Drop {
mut:
	value sync.Mutex
	initialized bool
}
fn (mut mutex NativeMutex) drop() { if mutex.initialized { mutex.value.destroy(); mutex.initialized = false } }

struct EventState {
mut:
	mutex NativeMutex
	events []CompletionResult
	sender_closed bool
	receiver_closed bool
}

struct EventSink implements Drop {
	state arc.Arc[EventState]
mut:
	dropped bool
}

pub struct CompletionStream implements Drop {
	state arc.Arc[EventState]
mut:
	dropped bool
}

pub enum StreamStatus { pending event closed }
pub struct StreamPoll {
pub:
	status StreamStatus
	result ?CompletionResult
}

fn event_channel() (EventSink, CompletionStream) {
	state := arc.new(EventState{})
	{
		mut inner := unsafe { state.get() }
		inner.mutex.value.init()
		inner.mutex.initialized = true
	}
	return EventSink{state: state.clone()}, CompletionStream{state: state}
}

fn (sink &EventSink) send(event CompletionResult) {
	mut state := unsafe { sink.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	assert !state.receiver_closed, 'completion receiver was dropped'
	state.events << event
}

fn (sink &EventSink) is_closed() bool {
	mut state := unsafe { sink.state.get() }
	state.mutex.value.lock()
	closed := state.receiver_closed
	state.mutex.value.unlock()
	return closed
}

fn (mut sink EventSink) drop() {
	if sink.dropped { return }
	sink.dropped = true
	{
		mut state := unsafe { sink.state.get() }
		state.mutex.value.lock()
		state.sender_closed = true
		state.mutex.value.unlock()
	}
	sink.state.drop()
}

pub fn (mut stream CompletionStream) drop() {
	if stream.dropped { return }
	stream.dropped = true
	{
		mut state := unsafe { stream.state.get() }
		state.mutex.value.lock()
		state.receiver_closed = true
		state.events.clear()
		state.mutex.value.unlock()
	}
	stream.state.drop()
}

pub fn (stream &CompletionStream) poll() StreamPoll {
	mut state := unsafe { stream.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	if state.events.len > 0 {
		return StreamPoll{status: .event, result: state.events.pop_left()}
	}
	return StreamPoll{status: if state.sender_closed { .closed } else { .pending }}
}

struct PendingCompletion {
	model_id string
	request LanguageModelRequest
	events EventSink
}

struct FakeProviderState {
mut:
	mutex NativeMutex
	models []LanguageModel
	pending []PendingCompletion
	forbid_requests bool
	input_token_counts []u64
	token_requests []LanguageModelRequest
}

pub struct FakeLanguageModelProvider {
	provider_id string
	provider_name string
	state arc.Arc[FakeProviderState]
}

pub fn default_provider() FakeLanguageModelProvider {
	return new_provider('fake'.to_owned(), 'Fake'.to_owned())
}

pub fn new_provider(id string, name string) FakeLanguageModelProvider {
	state := arc.new(FakeProviderState{})
	{
		mut inner := unsafe { state.get() }
		inner.mutex.value.init()
		inner.mutex.initialized = true
	}
	provider := FakeLanguageModelProvider{provider_id: id, provider_name: name, state: state}
	_ = provider.update_model('fake', fn (mut model LanguageModel) { model.name = 'Fake'.to_owned() })
	return provider
}

pub fn (provider &FakeLanguageModelProvider) observable_entity() ?u64 { return none }
pub fn (provider &FakeLanguageModelProvider) id() string { return provider.provider_id.clone() }
pub fn (provider &FakeLanguageModelProvider) name() string { return provider.provider_name.clone() }
pub fn (provider &FakeLanguageModelProvider) is_authenticated() bool { return true }
pub fn (provider &FakeLanguageModelProvider) authenticate() ! {}
pub fn (provider &FakeLanguageModelProvider) settings_view() ?u64 { return none }

pub fn (provider &FakeLanguageModelProvider) default_model() ?LanguageModel {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	if state.models.len == 0 { return none }
	return state.models[0].clone()
}

pub fn (provider &FakeLanguageModelProvider) default_fast_model() ?LanguageModel {
	return provider.default_model()
}

pub fn (provider &FakeLanguageModelProvider) provided_models() []LanguageModel {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	mut result := []LanguageModel{cap: state.models.len}
	for model in &state.models { result << model.clone() }
	return result
}

pub fn (provider &FakeLanguageModelProvider) model(id string) LanguageModel {
	return provider.update_model(id, fn (mut model LanguageModel) {})
}

pub fn (provider &FakeLanguageModelProvider) update_model(id string,
	update fn (mut LanguageModel)) LanguageModel {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	mut index := -1
	for i, model in state.models { if model.id == id { index = i; break } }
	if index < 0 {
		state.models << LanguageModel{id: id.clone(), name: id.clone(),
			provider_id: provider.provider_id.clone(), provider_name: provider.provider_name.clone()}
		index = state.models.len - 1
	}
	update(mut state.models[index])
	return state.models[index].clone()
}

pub fn (provider &FakeLanguageModelProvider) stream_completion(model &LanguageModel,
	request LanguageModelRequest) !CompletionStream {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	if state.forbid_requests { return error('requests are forbidden') }
	sender, receiver := event_channel()
	state.pending << PendingCompletion{model_id: model.id.clone(), request: request, events: sender}
	return receiver
}

pub struct TokenCount { pub: value ?u64 }

pub fn (provider &FakeLanguageModelProvider) count_input_tokens(model &LanguageModel,
	request LanguageModelRequest) !TokenCount {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	if state.forbid_requests { return error('requests are forbidden') }
	state.token_requests << request
	if state.input_token_counts.len == 0 { return TokenCount{} }
	return TokenCount{value: state.input_token_counts.pop_left()}
}

pub fn (provider &FakeLanguageModelProvider) allow_requests() {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock(); state.forbid_requests = false; state.mutex.value.unlock()
}
pub fn (provider &FakeLanguageModelProvider) forbid_requests() {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock(); state.forbid_requests = true; state.mutex.value.unlock()
}
pub fn (provider &FakeLanguageModelProvider) queue_input_token_count(count u64) {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock(); state.input_token_counts << count; state.mutex.value.unlock()
}

pub fn (provider &FakeLanguageModelProvider) input_token_count_requests() []LanguageModelRequest {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	mut result := []LanguageModelRequest{cap: state.token_requests.len}
	for request in &state.token_requests { result << request.clone() }
	return result
}

pub fn (provider &FakeLanguageModelProvider) pending_completions() []LanguageModelRequest {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	mut result := []LanguageModelRequest{cap: state.pending.len}
	for i in 0 .. state.pending.len { result << state.pending[i].request.clone() }
	return result
}

pub fn (provider &FakeLanguageModelProvider) pending_completions_for(model &LanguageModel) []LanguageModelRequest {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	mut result := []LanguageModelRequest{}
	for i in 0 .. state.pending.len { if state.pending[i].model_id == model.id { result << state.pending[i].request.clone() } }
	return result
}

pub fn (provider &FakeLanguageModelProvider) completion_count() int {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock(); count := state.pending.len; state.mutex.value.unlock()
	return count
}

fn (state &FakeProviderState) pending_index(model &LanguageModel, request &LanguageModelRequest) int {
	for i in 0 .. state.pending.len {
		if state.pending[i].model_id == model.id && state.pending[i].request.equals(request) { return i }
	}
	panic('no pending completion to model `${model.id}` matches the request')
}

fn (state &FakeProviderState) last_pending_index(model &LanguageModel) int {
	for i := state.pending.len - 1; i >= 0; i-- {
		if state.pending[i].model_id == model.id { return i }
	}
	panic('no pending completion to model `${model.id}`')
}

fn (state &FakeProviderState) send(index int, event CompletionResult) {
	state.pending[index].events.send(event)
}

pub fn (provider &FakeLanguageModelProvider) send_text(model &LanguageModel, request &LanguageModelRequest, chunk string) {
	provider.send_event(model, request, CompletionEvent{kind: 'text', text: chunk})
}

pub fn (provider &FakeLanguageModelProvider) send_event(model &LanguageModel, request &LanguageModelRequest, event CompletionEvent) {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	state.send(state.pending_index(model, request), CompletionResult{event: event})
}

pub fn (provider &FakeLanguageModelProvider) send_error(model &LanguageModel, request &LanguageModelRequest, message string) {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	state.send(state.pending_index(model, request), CompletionResult{error_message: message})
}

pub fn (provider &FakeLanguageModelProvider) end_stream(model &LanguageModel, request &LanguageModelRequest) {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	state.pending.delete(state.pending_index(model, request))
}

pub fn (provider &FakeLanguageModelProvider) is_stream_closed(model &LanguageModel, request &LanguageModelRequest) bool {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	for i in 0 .. state.pending.len {
		if state.pending[i].model_id == model.id && state.pending[i].request.equals(request) { return state.pending[i].events.is_closed() }
	}
	return true
}

pub fn (provider &FakeLanguageModelProvider) send_last_text(model &LanguageModel, chunk string) {
	provider.send_last_event(model, CompletionEvent{kind: 'text', text: chunk})
}

pub fn (provider &FakeLanguageModelProvider) send_last_event(model &LanguageModel, event CompletionEvent) {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	state.send(state.last_pending_index(model), CompletionResult{event: event})
}

pub fn (provider &FakeLanguageModelProvider) send_last_error(model &LanguageModel, message string) {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	state.send(state.last_pending_index(model), CompletionResult{error_message: message})
}

pub fn (provider &FakeLanguageModelProvider) end_last(model &LanguageModel) {
	mut state := unsafe { provider.state.get() }
	state.mutex.value.lock()
	defer { state.mutex.value.unlock() }
	state.pending.delete(state.last_pending_index(model))
}
