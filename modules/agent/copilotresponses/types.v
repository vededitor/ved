module copilotresponses

import json2
import sync.arc

pub enum ResponseIncludable { reasoning_encrypted_content }
pub enum ToolChoiceKind { auto required none other }
pub struct ToolDefinition { pub: name string description ?string parameters ?json2.Any strict ?bool }
pub struct ToolChoice { pub: kind ToolChoiceKind definition ToolDefinition }
pub enum ReasoningSummary { auto concise detailed }
// Native language_model supplies this external enum's wire name.
pub struct ReasoningEffort { pub: wire_name string }
pub struct ReasoningConfig { pub: effort ReasoningEffort summary ?ReasoningSummary }
pub enum ResponseImageDetail { auto low high }
pub enum InputContentKind { input_text output_text input_image }
pub struct ResponseInputContent implements IClone {
pub:
	kind InputContentKind
	text string
	image_url ?string
	detail ResponseImageDetail
}
pub enum ItemStatus { in_progress completed incomplete }
pub enum FunctionOutputKind { text content }
pub struct ResponseFunctionOutput implements IClone { pub: kind FunctionOutputKind text string content []ResponseInputContent }
pub enum InputItemKind { message function_call function_call_output reasoning }
pub struct ResponseInputItem implements IClone {
pub:
	kind InputItemKind
	role string
	content ?[]ResponseInputContent
	message_status ?string
	call_id string
	name string
	arguments string
	status ?ItemStatus
	thought_signature ?string
	output ResponseFunctionOutput
	id ?string
	summary []ResponseReasoningItem
	encrypted_content ?string
}
pub struct ResponseReasoningInputItem implements IClone { pub: id ?string summary []ResponseReasoningItem encrypted_content ?string }
pub struct ResponseReasoningItem implements IClone { pub: kind string @[json: 'type'; required] text string @[required] }
pub enum IncompleteReason { max_output_tokens content_filter }
pub struct IncompleteDetails implements IClone { pub: reason ?IncompleteReason }
pub struct ResponseError implements IClone { pub: code string @[required] message string @[required] }
pub struct ResponseUsage implements IClone { pub: input_tokens ?u64 output_tokens ?u64 total_tokens ?u64 }
pub enum OutputContentKind { output_text refusal }
pub struct ResponseOutputContent implements IClone { pub: kind OutputContentKind text string refusal string }
pub enum OutputItemKind { message function_call reasoning }
pub struct ResponseOutputItem implements IClone {
pub:
	kind OutputItemKind
	id ?string
	role string
	content ?[]ResponseOutputContent
	call_id string
	name string
	arguments string
	status ?ItemStatus
	thought_signature ?string
	summary ?[]ResponseReasoningItem
	encrypted_content ?string
}
pub struct Response implements IClone {
pub:
	id ?string
	status ?string
	usage ?ResponseUsage
	output []ResponseOutputItem
	incomplete_details ?IncompleteDetails
	error ?ResponseError
}
pub enum EventKind { unknown generic_error created output_item_added output_text_delta output_item_done incomplete completed failed }
pub struct StreamEvent implements IClone {
pub:
	kind EventKind
	error ?ResponseError
	response ?Response
	output_index u64
	sequence_number ?u64
	item ?ResponseOutputItem
	item_id string
	delta string
}
pub struct Request {
pub:
	model string
	input []ResponseInputItem
	stream bool
	temperature ?f32
	max_output_tokens ?u64
	tools []ToolDefinition
	tool_choice ?ToolChoice
	reasoning ?ReasoningConfig
	include ?[]ResponseIncludable
	store bool
}

pub struct NativeResource implements Drop { pub: id u64 release fn (u64) = empty_release }
fn empty_release(_ u64) {}
pub fn (mut resource NativeResource) drop() { resource.release(resource.id) }
pub struct HttpClient { pub: resource NativeResource }
pub struct Body { pub: resource NativeResource }
pub struct ResponseHead { pub: status u16 status_display string body arc.Arc[Body] }
pub struct HttpRequest { pub: method string url string headers map[string]string body string }
pub struct ChatLocation { pub: wire_name string }
pub struct Line { pub: eof bool text string }

pub interface Host {
mut:
	request_headers(oauth_token &string, is_user_initiated bool, location &ChatLocation) !map[string]string
	send(client &HttpClient, request HttpRequest) !ResponseHead
	read_body(body arc.Arc[Body]) !string
	next_line(body &Body) !Line
	log_error(message string)
}
pub struct MissingHost {}
pub fn (mut _ MissingHost) request_headers(_ &string,_ bool,_ &ChatLocation) !map[string]string { return error('missing copilot_request_headers adapter') }
pub fn (mut _ MissingHost) send(_ &HttpClient,_ HttpRequest) !ResponseHead { return error('missing HttpClient.send') }
pub fn (mut _ MissingHost) read_body(_ arc.Arc[Body]) !string { return error('missing UTF-8 response body reader') }
pub fn (mut _ MissingHost) next_line(_ &Body) !Line { return error('missing UTF-8 asynchronous line reader') }
pub fn (mut _ MissingHost) log_error(message string) { eprintln(message) }
