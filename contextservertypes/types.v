module contextservertypes

import json2
import net.urllib

// Protocol DTOs are owned values. Query methods borrow; Text returns a borrow
// tied to the response chunk, and text_contents returns a new owned String.
// Original production comments are preserved in source_comments.v.
pub const version_2024_11_05 = '2024-11-05'
pub const version_2025_03_26 = '2025-03-26'
pub const version_2025_06_18 = '2025-06-18'
pub const latest_protocol_version = '2025-11-25'

pub fn requires_protocol_version_header(version &string) bool {
	return *version in [version_2025_06_18, latest_protocol_version]
}

pub struct Unit {}

pub fn (unit &Unit) to_json() string { return 'null' }

pub fn unit_from_json(source &string) !Unit {
	if source.trim_space() != 'null' { return error('expected null unit') }
	return Unit{}
}

pub struct ProtocolVersion {
pub:
	value string
}

pub fn (version &ProtocolVersion) to_json() string { return json2.encode(version.value) }

pub fn protocol_version_from_json(source &string) !ProtocolVersion {
	return ProtocolVersion{ value: json2.decode_standard[string](*source, strict: true)! }
}

// Typed integration boundary for the external url::Url type.
pub struct Url {
pub:
	value string
}

pub fn url_from_json(source &string) !Url {
	value := json2.decode_standard[string](*source, strict: true)!
	parsed := urllib.parse(value)!
	if parsed.scheme.len == 0 { return error('relative URL without a base') }
	return Url{ value: value }
}

pub fn (url &Url) to_json() string { return json2.encode(url.value) }

pub enum Role {
	user
	assistant
}

pub enum LoggingLevel {
	debug
	info
	notice
	warning
	error
	critical
	alert
	emergency
}

pub enum PromptReferenceType {
	prompt
	resource
}

pub fn prompt_reference_type_from_json(source &string) !PromptReferenceType {
	value := json2.decode_standard[string](*source, strict: true)!
	return match value {
		'ref/prompt' { PromptReferenceType.prompt }
		'ref/resource' { PromptReferenceType.resource }
		else { return error('unknown completion reference type') }
	}
}

pub fn (kind PromptReferenceType) to_json() string {
	return if kind == .prompt { '"ref/prompt"' } else { '"ref/resource"' }
}

pub enum CompletionReferenceKind {
	prompt
	resource
}

pub struct CompletionReference {
pub:
	kind     CompletionReferenceKind
	prompt   PromptReference
	resource ResourceReference
}

pub fn (reference &CompletionReference) to_json() string {
	return if reference.kind == .prompt {
		reference.prompt.to_json()
	} else {
		reference.resource.to_json()
	}
}

pub fn completion_reference_from_json(source &string) !CompletionReference {
	// Serde untagged variants try Prompt before Resource, independent of type value.
	if value := prompt_reference_from_json(source) {
		return CompletionReference{ kind: .prompt, prompt: value }
	}
	return CompletionReference{ kind: .resource, resource: resource_reference_from_json(source)! }
}

pub enum ResourceContentsKind {
	text
	blob
}

pub struct ResourceContentsType {
pub:
	kind ResourceContentsKind
	text TextResourceContents
	blob BlobResourceContents
}

pub fn (contents &ResourceContentsType) to_json() string {
	return if contents.kind == .text { contents.text.to_json() } else { contents.blob.to_json() }
}

pub fn resource_contents_type_from_json(source &string) !ResourceContentsType {
	if value := text_resource_contents_from_json(source) {
		return ResourceContentsType{ kind: .text, text: value }
	}
	return ResourceContentsType{ kind: .blob, blob: blob_resource_contents_from_json(source)! }
}

pub enum ContentKind {
	text
	image
	audio
	resource
	resource_link
}

pub struct MessageContent {
pub:
	kind        ContentKind
	text        string
	data        string
	mime_type   string
	resource    ResourceContents
	annotations ?MessageAnnotations
}

pub struct ToolResponseContent {
pub:
	kind           ContentKind
	text_value     string
	data           string
	mime_type      string
	resource       ResourceContents
	uri            Url
	name           string
	title          ?string
	description    ?string
	link_mime_type ?string
}

pub fn (response &CallToolResponse) text_contents() string {
	mut text := ''
	for chunk in response.content { if chunk.kind == .text { text += chunk.text_value } }
	return text
}

pub fn (chunk &'a ToolResponseContent) text['a]() ?&'a string {
	if chunk.kind == .text { return &chunk.text_value }
	return none
}

pub enum ProgressTokenKind {
	string
	number
}

pub struct ProgressToken {
pub:
	kind         ProgressTokenKind
	string_value string
	number_value f64
}

pub fn (token &ProgressToken) to_json() string {
	return if token.kind == .string {
		json2.encode(token.string_value)
	} else {
		json2.encode(token.number_value)
	}
}

pub fn progress_token_from_json(source &string) !ProgressToken {
	if source.trim_space().starts_with('"') {
		return ProgressToken{
			kind:         .string
			string_value: json2.decode_standard[string](*source,
				strict: true
			)!
		}
	}
	return ProgressToken{
		kind:         .number
		number_value: json2.decode_standard[f64](*source,
			strict: true
		)!
	}
}

// The sibling client::RequestId wire representation is an integer or a string.
pub enum RequestIdKind {
	integer
	string
}

pub struct RequestId {
pub:
	kind          RequestIdKind
	integer_value i32
	string_value  string
}

pub fn (id &RequestId) to_json() string {
	return if id.kind == .integer {
		json2.encode(id.integer_value)
	} else {
		json2.encode(id.string_value)
	}
}

pub fn request_id_from_json(source &string) !RequestId {
	if source.trim_space().starts_with('"') {
		return RequestId{
			kind:         .string
			string_value: json2.decode_standard[string](*source,
				strict: true
			)!
		}
	}
	return RequestId{ kind: .integer, integer_value: json2.decode_standard[i32](*source,
		strict: true
	)! }
}

pub enum ClientNotificationKind {
	initialized
	progress
	roots_list_changed
	cancelled
}

pub struct ClientNotification {
pub:
	kind      ClientNotificationKind
	progress  ProgressParams
	cancelled CancelledParams
}

pub fn (notification &ClientNotification) to_json() string {
	return match notification.kind {
		.initialized, .roots_list_changed { 'null' }
		.progress { notification.progress.to_json() }
		.cancelled { notification.cancelled.to_json() }
	}
}

pub enum CompletionTotalKind {
	exact
	has_more
	unknown
}

pub struct CompletionTotal {
pub:
	kind  CompletionTotalKind
	count u32
}

// Typed expansions of Rust's associated Params/Response request traits.
pub struct Request[P, R] {
pub:
	method string
}

pub struct Notification[P] {
pub:
	method string
}
