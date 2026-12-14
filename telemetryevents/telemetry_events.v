// Port of crates/telemetry_events/src/telemetry_events.rs (rank 1360).
// See Telemetry in Zed (https://zed.dev/docs/telemetry) for additional information.
module telemetryevents

import semver
import x.json2

pub struct EventRequestBody {
pub:
	// Identifier unique to each system Zed is installed on
	system_id ?string
	// Identifier unique to each Zed installation (differs for stable, preview, dev)
	installation_id ?string
	// Identifier unique to each logged in Zed user (randomly generated on first sign in)
	// Identifier unique to each Zed session (differs for each time you open Zed)
	session_id ?string
	metrics_id ?string
	// True for Zed staff, otherwise false
	is_staff ?bool
	// Zed version number
	app_version string
	os_name string
	os_version ?string
	// The Linux or FreeBSD desktop environment, from XDG_CURRENT_DESKTOP.
	desktop_environment ?string
	architecture string
	// Zed release channel (stable, preview, dev)
	release_channel ?string
	events []EventWrapper
}

pub fn (body &EventRequestBody) semver() ?semver.Version {
	return semver.from(body.app_version.clone()) or { return none }
}

pub struct EventWrapper {
pub:
	signed_in bool
	// Duration between this event's timestamp and the timestamp of the first event in the current batch
	milliseconds_since_first_event i64
	// The event itself
	event FlexibleEvent
}

pub enum AssistantKind {
	panel
	inline
	inline_terminal
}

pub fn (kind AssistantKind) str() string {
	return match kind {
		.panel { 'panel' }
		.inline { 'inline' }
		.inline_terminal { 'inline_terminal' }
	}
}

pub enum AssistantPhase {
	response
	invoked
	accepted
	rejected
}

pub fn (phase AssistantPhase) str() string {
	return match phase {
		.response { 'response' }
		.invoked { 'invoked' }
		.accepted { 'accepted' }
		.rejected { 'rejected' }
	}
}

// Event has one variant; V stores its payload directly and flattens it into
// the request wrapper when constructing the wire object.
pub struct FlexibleEvent {
pub:
	event_type string
	event_properties map[string]json2.Any
}

pub type Event = FlexibleEvent

pub enum EditPredictionRating {
	positive
	negative
}

pub struct AssistantEventData {
pub:
	// Unique random identifier for each assistant tab (None for inline assist)
	conversation_id ?string
	// Server-generated message ID (only supported for some providers)
	message_id ?string
	// The kind of assistant (Panel, Inline)
	kind AssistantKind
	phase AssistantPhase = .response
	// Name of the AI model used (gpt-4o, claude-3-5-sonnet, etc)
	model string
	model_provider string
	response_latency ?Duration
	error_message ?string
	language_name ?string
}

// Rust Duration serializes as seconds and nanoseconds.
pub struct Duration {
pub:
	secs u64
	nanos u32
}

// The serializer bridge must preserve serde's tag/flatten and omission
// rules; these DTOs intentionally describe the wire layout separately.
pub struct EventWire {
pub:
	signed_in bool
	milliseconds_since_first_event i64
	event_kind string @[json: 'type']
	event_type string
	event_properties map[string]json2.Any
}

pub fn (wrapper &EventWrapper) wire() EventWire {
	return EventWire{signed_in: wrapper.signed_in, milliseconds_since_first_event: wrapper.milliseconds_since_first_event, event_kind: 'Flexible', event_type: wrapper.event.event_type.clone(), event_properties: wrapper.event.event_properties.clone()}
}
