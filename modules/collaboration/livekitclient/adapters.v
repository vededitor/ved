// SPDX-License-Identifier: GPL-3.0-or-later
module livekitclient

import sync.arc

pub enum ConnectionQuality { excellent good poor lost }
pub enum NativeConnectionQuality { excellent good poor lost }
pub enum ConnectionState { disconnected connecting connected reconnecting }
pub enum TrackKind { audio video }
pub enum TrackSource { unknown microphone screenshare }
pub enum VideoCodec { default_codec vp8 }
pub enum FailureKind { sdk runtime }
pub struct TaskFailure {
pub:
	kind FailureKind
	detail string
}
pub fn (failure &TaskFailure) msg() string { return failure.detail.clone() }
pub fn (failure &TaskFailure) code() int { return int(failure.kind) }
pub type TrackSid = string
pub type ParticipantIdentity = string

pub struct PublishOptions implements Copy {
pub:
	source TrackSource
	video_codec VideoCodec
}

pub struct NativeTrack implements Owned {
pub:
	kind TrackKind
	handle Handle
}

pub struct NativeParticipant implements Owned {
pub:
	is_local bool
	handle Handle
}

pub struct NativePublication implements Owned {
pub:
	is_local bool
	handle Handle
}

// The native SDK supplies these methods; all wrapping, event mapping and
// runtime selection remain in this module.
pub struct Sdk implements Copy {
pub:
	local_participant fn (&Resource) Handle = missing_handle
	remote_participants fn (&Resource) map[string]Handle = missing_handles
	connection_state fn (&Resource) ConnectionState = missing_state
	room_name fn (&Resource) string = missing_text
	room_sid fn (&Resource) !Task[string] = missing_sid_task
	get_stats fn (&Resource) !Task[SessionStats] = missing_stats_task
	connection_quality fn (&Resource) NativeConnectionQuality = missing_quality
	audio_level fn (&Resource) f32 = missing_audio_level
	identity fn (&Resource) string = missing_text
	track_publications fn (&Resource) map[string]Handle = missing_handles
	track_sid fn (&Resource) string = missing_text
	rtc_track_id fn (&Resource) string = missing_text
	is_muted fn (&Resource) bool = missing_bool
	is_enabled fn (&Resource) bool = missing_bool
	track fn (&Resource) ?NativeTrack = missing_track
	kind fn (&Resource) TrackKind = missing_kind
}

fn missing_handle(_ &Resource) Handle { panic('missing LiveKit SDK handle adapter') }
fn missing_handles(_ &Resource) map[string]Handle { panic('missing LiveKit SDK collection adapter') }
fn missing_state(_ &Resource) ConnectionState { panic('missing LiveKit connection-state adapter') }
fn missing_text(_ &Resource) string { panic('missing LiveKit SDK string adapter') }
fn missing_sid_task(_ &Resource) !Task[string] { return error('missing LiveKit room SID future adapter') }
fn missing_stats_task(_ &Resource) !Task[SessionStats] { return error('missing LiveKit statistics future adapter') }
fn missing_quality(_ &Resource) NativeConnectionQuality { panic('missing LiveKit connection-quality adapter') }
fn missing_audio_level(_ &Resource) f32 { panic('missing LiveKit audio-level adapter') }
fn missing_bool(_ &Resource) bool { panic('missing LiveKit SDK flag adapter') }
fn missing_track(_ &Resource) ?NativeTrack { panic('missing LiveKit publication track adapter') }
fn missing_kind(_ &Resource) TrackKind { panic('missing LiveKit track-kind adapter') }

pub struct ConnectRequest implements Owned {
pub:
	url string
	token string
	tls_config Resource
}

pub struct PublishRequest implements Owned {
pub:
	participant Handle
	track NativeTrack
	options PublishOptions
}

pub struct UnpublishRequest implements Owned {
pub:
	participant Handle
	sid TrackSid
}

pub enum Mutation { mute unmute set_enabled }
pub struct MutationRequest implements Owned {
pub:
	publication Handle
	operation Mutation
	enabled bool
}

pub struct NativeConnection implements Owned {
pub mut:
	room Handle
	events NativeEventStream
}

// Every callback must spawn on Tokio, including stats and detached mutations.
// Errors returned by await_task distinguish join failure from SDK Result errors
// through the task adapter's error chain.
pub struct Tokio implements Copy {
pub:
	connect fn (ConnectRequest) !Task[NativeConnection] = missing_connect
	publish fn (PublishRequest) !Task[Handle] = missing_publish
	unpublish fn (UnpublishRequest) !Task[Handle] = missing_unpublish
	stats fn (Handle) !Task[SessionStats] = missing_spawn_stats
	mutate fn (MutationRequest) !Task[Unit] = missing_mutate
}

fn missing_connect(value ConnectRequest) !Task[NativeConnection] { drop_owned(value); return error('missing Tokio LiveKit connect adapter') }
fn missing_publish(value PublishRequest) !Task[Handle] { drop_owned(value); return error('missing Tokio LiveKit publish adapter') }
fn missing_unpublish(value UnpublishRequest) !Task[Handle] { drop_owned(value); return error('missing Tokio LiveKit unpublish adapter') }
fn missing_spawn_stats(value Handle) !Task[SessionStats] { drop_owned(value); return error('missing Tokio LiveKit stats adapter') }
fn missing_mutate(value MutationRequest) !Task[Unit] { drop_owned(value); return error('missing Tokio LiveKit mutation adapter') }

pub struct AudioStack implements Owned {
pub:
	native Resource
	playback Playback
}

pub struct MicrophoneCapture implements Owned {
pub mut:
	track LocalAudioTrack
	stream AudioStream
	input_lag_us arc.Atomic[u64]
}

pub struct VideoCapture implements Owned {
pub mut:
	track LocalVideoTrack
	stream ScreenCaptureStream
}

pub struct WaylandCapture implements Owned {
pub mut:
	track LocalVideoTrack
	stop_flag arc.Atomic[bool]
	feed_task Task[Unit]
	failure_rx Resource
}

pub struct Playback implements Copy {
pub:
	new_audio_stack fn () !Resource = missing_audio_stack
	capture_microphone fn (&Resource, string, bool, &AppContext) !MicrophoneCapture = missing_microphone
	play_audio fn (&Resource, &Handle, ?string) AudioStream = missing_play_audio
	capture_video fn (&ScreenCaptureSource, &AppContext) !VideoCapture = missing_video
	start_wayland fn (&AppContext) !WaylandCapture = missing_wayland
	play_remote_video fn (&RemoteVideoTrack) !Resource = missing_play_video
}

fn missing_audio_stack() !Resource { return error('missing playback AudioStack adapter') }
fn missing_microphone(_ &Resource, name string, _ bool, _ &AppContext) !MicrophoneCapture { drop_owned(name); return error('missing microphone capture adapter') }
fn missing_play_audio(_ &Resource, _ &Handle, _ ?string) AudioStream { panic('missing remote audio playback adapter') }
fn missing_video(_ &ScreenCaptureSource, _ &AppContext) !VideoCapture { return error('missing screen video capture adapter') }
fn missing_wayland(_ &AppContext) !WaylandCapture { return error('missing Wayland capture adapter') }
fn missing_play_video(_ &RemoteVideoTrack) !Resource { return error('missing remote video playback adapter') }

pub struct AppContext implements Copy {
pub:
	tokio Tokio
	playback Playback
	tls_config fn () !Resource = missing_tls
	event_channel fn () !EventChannel = missing_channel
	spawn_background fn (EventForwarder) !Task[Unit] = missing_background
	output_audio_device fn () ?string = missing_output_device
	trace fn (&string) = trace_event
}

fn missing_tls() !Resource { return error('missing http_client_tls configuration adapter') }
fn missing_channel() !EventChannel { return error('missing unbounded event channel adapter') }
fn missing_background(value EventForwarder) !Task[Unit] { drop_owned(value); return error('missing GPUI background executor adapter') }
fn missing_output_device() ?string { panic('missing global AudioSettings adapter') }
fn trace_event(message &string) { eprintln(*message) }
