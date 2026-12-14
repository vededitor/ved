// SPDX-License-Identifier: GPL-3.0-or-later
module livekitclient

import sync.arc

pub struct RemoteVideoTrack implements IClone { pub: handle Handle }
pub struct RemoteAudioTrack implements IClone { pub: handle Handle }
pub struct RemoteTrackPublication implements IClone { pub: handle Handle }
pub struct RemoteParticipant implements IClone { pub: handle Handle }
pub struct LocalVideoTrack implements IClone { pub: handle Handle }
pub struct LocalAudioTrack implements IClone { pub: handle Handle }
pub struct LocalTrackPublication implements IClone { pub: handle Handle }
pub struct LocalParticipant implements IClone { pub: handle Handle }

pub fn (value &RemoteVideoTrack) clone() RemoteVideoTrack { return RemoteVideoTrack{ value.handle.clone() } }
pub fn (value &RemoteAudioTrack) clone() RemoteAudioTrack { return RemoteAudioTrack{ value.handle.clone() } }
pub fn (value &RemoteTrackPublication) clone() RemoteTrackPublication { return RemoteTrackPublication{ value.handle.clone() } }
pub fn (value &RemoteParticipant) clone() RemoteParticipant { return RemoteParticipant{ value.handle.clone() } }
pub fn (value &LocalVideoTrack) clone() LocalVideoTrack { return LocalVideoTrack{ value.handle.clone() } }
pub fn (value &LocalAudioTrack) clone() LocalAudioTrack { return LocalAudioTrack{ value.handle.clone() } }
pub fn (value &LocalTrackPublication) clone() LocalTrackPublication { return LocalTrackPublication{ value.handle.clone() } }
pub fn (value &LocalParticipant) clone() LocalParticipant { return LocalParticipant{ value.handle.clone() } }

pub type Participant = LocalParticipant | RemoteParticipant
pub type TrackPublication = LocalTrackPublication | RemoteTrackPublication
pub type LocalTrack = LocalAudioTrack | LocalVideoTrack
pub type RemoteTrack = RemoteAudioTrack | RemoteVideoTrack

pub struct Room implements Owned {
pub:
	handle Handle
	forwarding_task Task[Unit]
	playback AudioStack
}

pub struct Connection implements Owned {
pub:
	room Room
	events EventReceiver
}

pub fn connect(url string, token string, cx &AppContext) !Connection {
	options := ConnectRequest{ url: url, token: token, tls_config: cx.tls_config()! }
	mut connection := await_task(cx.tokio.connect(options)!)!
	defer { drop_owned(connection) }
	mut channel := cx.event_channel()!
	defer { drop_owned(channel) }
	task := cx.spawn_background(EventForwarder{
		events: take_event_stream(mut connection.events)
		sender: take_event_sender(mut channel.sender)
		trace: cx.trace
	})!
	stack := AudioStack{ native: cx.playback.new_audio_stack()!, playback: cx.playback }
	return Connection{
		room: Room{ handle: connection.room.clone(), forwarding_task: task, playback: stack }
		events: take_event_receiver(mut channel.receiver)
	}
}

pub fn (room &Room) local_participant() LocalParticipant {
	return LocalParticipant{ room.handle.sdk.local_participant(room.handle.native.get()) }
}

pub fn (room &Room) remote_participants() map[ParticipantIdentity]RemoteParticipant {
	return convert_remote_participants(room.handle.sdk.remote_participants(room.handle.native.get()))
}

fn convert_remote_participants(participants map[string]Handle) map[ParticipantIdentity]RemoteParticipant {
	defer { drop_owned(participants) }
	mut result := map[ParticipantIdentity]RemoteParticipant{}
	for key, value in participants {
		identity := ParticipantIdentity(key.clone())
		insert_remote_participant(mut result, identity, RemoteParticipant{ value.clone() })
		drop_owned(value)
		drop_owned(key)
	}
	return result
}

pub fn (room &Room) connection_state() ConnectionState {
	return room.handle.sdk.connection_state(room.handle.native.get())
}

pub fn (room &Room) name() string { return room.handle.sdk.room_name(room.handle.native.get()) }

pub fn (room &Room) sid() !string {
	return await_task(room.handle.sdk.room_sid(room.handle.native.get())!)!
}

pub struct MicrophonePublication implements Owned {
pub:
	publication LocalTrackPublication
	stream AudioStream
	input_lag_us arc.Atomic[u64]
}

pub fn (room &Room) publish_local_microphone_track(user_name string, is_staff bool, cx &AppContext) !MicrophonePublication {
	mut capture := room.playback.playback.capture_microphone(&room.playback.native, user_name, is_staff, cx)!
	defer { drop_owned(capture) }
	participant := room.local_participant()
	defer { drop_owned(participant) }
	publication := participant.publish_track(NativeTrack{ kind: .audio, handle: capture.track.handle.clone() }, PublishOptions{ source: .microphone }, cx)!
	return MicrophonePublication{ publication: publication, stream: take_audio_stream(mut capture.stream), input_lag_us: capture.input_lag_us.clone() }
}

pub fn (room &Room) unpublish_local_track(sid TrackSid, cx &AppContext) !LocalTrackPublication {
	participant := room.local_participant()
	defer { drop_owned(participant) }
	return participant.unpublish_track(sid, cx)!
}

pub fn (room &Room) play_remote_audio_track(track &RemoteAudioTrack, cx &AppContext) !AudioStream {
	output_audio_device := cx.output_audio_device()
	return room.playback.playback.play_audio(&room.playback.native, &track.handle, output_audio_device)
}

pub fn (room &Room) get_stats() !SessionStats {
	return await_task(room.handle.sdk.get_stats(room.handle.native.get())!)!
}

/// Returns a `Task` that fetches room stats on the Tokio runtime.
///
/// LiveKit's SDK is Tokio-based, so the stats fetch must run within
/// a Tokio context rather than on GPUI's smol-based background executor.
pub fn (room &Room) stats_task(cx &AppContext) !Task[SessionStats] {
	return cx.tokio.stats(room.handle.clone())!
}

pub fn (participant &LocalParticipant) connection_quality() ConnectionQuality {
	return connection_quality_from_livekit(participant.handle.sdk.connection_quality(participant.handle.native.get()))
}

pub fn (participant &LocalParticipant) audio_level() f32 {
	return participant.handle.sdk.audio_level(participant.handle.native.get())
}

pub struct ScreensharePublication implements Owned {
pub:
	publication LocalTrackPublication
	stream ScreenCaptureStream
}

pub fn (participant &LocalParticipant) publish_screenshare_track(source &ScreenCaptureSource, cx &AppContext) !ScreensharePublication {
	mut capture := cx.playback.capture_video(source, cx)!
	defer { drop_owned(capture) }
	options := PublishOptions{ source: .screenshare, video_codec: .vp8 }
	publication := participant.publish_track(NativeTrack{ kind: .video, handle: capture.track.handle.clone() }, options, cx)!
	return ScreensharePublication{ publication: publication, stream: take_screen_stream(mut capture.stream) }
}

pub fn (participant &LocalParticipant) publish_track(track NativeTrack, options PublishOptions, cx &AppContext) !LocalTrackPublication {
	task := cx.tokio.publish(PublishRequest{ participant: participant.handle.clone(), track: track, options: options })!
	publication := await_task(task) or {
		if err is TaskFailure {
			if err.kind == .runtime { return err }
		}
		return error('publishing a track: ${err.msg()}')
	}
	return LocalTrackPublication{ publication }
}

pub fn (participant &LocalParticipant) unpublish_track(sid TrackSid, cx &AppContext) !LocalTrackPublication {
	task := cx.tokio.unpublish(UnpublishRequest{ participant: participant.handle.clone(), sid: sid })!
	publication := await_task(task) or {
		if err is TaskFailure {
			if err.kind == .runtime { return err }
		}
		return error('unpublishing a track: ${err.msg()}')
	}
	return LocalTrackPublication{ publication }
}

pub struct WaylandPublication implements Owned {
pub:
	publication LocalTrackPublication
	stream ScreenCaptureStream
	failure_rx Resource
}

pub fn (participant &LocalParticipant) publish_screenshare_track_wayland(cx &AppContext) !WaylandPublication {
	$if linux {
		mut capture := cx.playback.start_wayland(cx)!
		defer { drop_owned(capture) }
		options := PublishOptions{ source: .screenshare, video_codec: .vp8 }
		publication := participant.publish_track(NativeTrack{ kind: .video, handle: capture.track.handle.clone() }, options, cx)!
		return WaylandPublication{
			publication: publication
			stream: ScreenCaptureStream{ stop_flags: [capture.stop_flag.clone()], feed_tasks: [take_task(mut capture.feed_task)] }
			failure_rx: take_resource(mut capture.failure_rx)
		}
	} $else {
		return error('Wayland screen capture is available only on Linux')
	}
}

pub fn (publication &LocalTrackPublication) mute(cx &AppContext) ! {
	task := cx.tokio.mutate(MutationRequest{ publication: publication.handle.clone(), operation: .mute })!
	detach_task(task)
}

pub fn (publication &LocalTrackPublication) unmute(cx &AppContext) ! {
	task := cx.tokio.mutate(MutationRequest{ publication: publication.handle.clone(), operation: .unmute })!
	detach_task(task)
}

pub fn (publication &LocalTrackPublication) sid() TrackSid {
	return TrackSid(publication.handle.sdk.track_sid(publication.handle.native.get()))
}

pub fn (publication &LocalTrackPublication) is_muted() bool {
	return publication.handle.sdk.is_muted(publication.handle.native.get())
}

pub fn (participant &RemoteParticipant) connection_quality() ConnectionQuality {
	return connection_quality_from_livekit(participant.handle.sdk.connection_quality(participant.handle.native.get()))
}

pub fn (participant &RemoteParticipant) audio_level() f32 {
	return participant.handle.sdk.audio_level(participant.handle.native.get())
}

pub fn (participant &RemoteParticipant) identity() ParticipantIdentity {
	return ParticipantIdentity(participant.handle.sdk.identity(participant.handle.native.get()))
}

pub fn (participant &RemoteParticipant) track_publications() map[TrackSid]RemoteTrackPublication {
	return convert_remote_publications(participant.handle.sdk.track_publications(participant.handle.native.get()))
}

fn convert_remote_publications(publications map[string]Handle) map[TrackSid]RemoteTrackPublication {
	defer { drop_owned(publications) }
	mut result := map[TrackSid]RemoteTrackPublication{}
	for sid, publication in publications {
		track_sid := TrackSid(sid.clone())
		insert_remote_publication(mut result, track_sid, RemoteTrackPublication{ publication.clone() })
		drop_owned(publication)
		drop_owned(sid)
	}
	return result
}

pub fn (track &RemoteAudioTrack) sid() TrackSid { return TrackSid(track.handle.sdk.track_sid(track.handle.native.get())) }
pub fn (track &RemoteAudioTrack) rtc_track_id() string { return track.handle.sdk.rtc_track_id(track.handle.native.get()) }
pub fn (track &RemoteVideoTrack) sid() TrackSid { return TrackSid(track.handle.sdk.track_sid(track.handle.native.get())) }

pub fn (publication &RemoteTrackPublication) is_muted() bool { return publication.handle.sdk.is_muted(publication.handle.native.get()) }
pub fn (publication &RemoteTrackPublication) is_enabled() bool { return publication.handle.sdk.is_enabled(publication.handle.native.get()) }
pub fn (publication &RemoteTrackPublication) track() ?RemoteTrack {
	track := publication.handle.sdk.track(publication.handle.native.get()) or { return none }
	return remote_track_from_livekit(track)
}
pub fn (publication &RemoteTrackPublication) is_audio() bool { return publication.handle.sdk.kind(publication.handle.native.get()) == .audio }
pub fn (publication &RemoteTrackPublication) set_enabled(enabled bool, cx &AppContext) ! {
	task := cx.tokio.mutate(MutationRequest{ publication: publication.handle.clone(), operation: .set_enabled, enabled: enabled })!
	detach_task(task)
}
pub fn (publication &RemoteTrackPublication) sid() TrackSid { return TrackSid(publication.handle.sdk.track_sid(publication.handle.native.get())) }

pub fn (participant &Participant) identity() ParticipantIdentity {
	match participant {
		LocalParticipant { return ParticipantIdentity(participant.handle.sdk.identity(participant.handle.native.get())) }
		RemoteParticipant { return participant.identity() }
	}
}
pub fn (participant &Participant) connection_quality() ConnectionQuality {
	match participant {
		LocalParticipant { return participant.connection_quality() }
		RemoteParticipant { return participant.connection_quality() }
	}
}
pub fn (participant &Participant) audio_level() f32 {
	match participant {
		LocalParticipant { return participant.audio_level() }
		RemoteParticipant { return participant.audio_level() }
	}
}

pub fn connection_quality_from_livekit(quality NativeConnectionQuality) ConnectionQuality {
	return match quality {
		.excellent { ConnectionQuality.excellent }
		.good { ConnectionQuality.good }
		.poor { ConnectionQuality.poor }
		.lost { ConnectionQuality.lost }
	}
}

pub fn participant_from_livekit(participant NativeParticipant) Participant {
	return participant_from_borrowed(&participant)
}
fn participant_from_borrowed(participant &NativeParticipant) Participant {
	if participant.is_local { return Participant(LocalParticipant{ participant.handle.clone() }) }
	return Participant(RemoteParticipant{ participant.handle.clone() })
}
pub fn publication_from_livekit(publication NativePublication) TrackPublication {
	return publication_from_borrowed(&publication)
}
fn publication_from_borrowed(publication &NativePublication) TrackPublication {
	if publication.is_local { return TrackPublication(LocalTrackPublication{ publication.handle.clone() }) }
	return TrackPublication(RemoteTrackPublication{ publication.handle.clone() })
}
pub fn remote_track_from_livekit(track NativeTrack) RemoteTrack {
	return remote_track_from_borrowed(&track)
}
fn remote_track_from_borrowed(track &NativeTrack) RemoteTrack {
	if track.kind == .audio { return RemoteTrack(RemoteAudioTrack{ track.handle.clone() }) }
	return RemoteTrack(RemoteVideoTrack{ track.handle.clone() })
}
pub fn local_track_from_livekit(track NativeTrack) LocalTrack {
	return local_track_from_borrowed(&track)
}
fn local_track_from_borrowed(track &NativeTrack) LocalTrack {
	if track.kind == .audio { return LocalTrack(LocalAudioTrack{ track.handle.clone() }) }
	return LocalTrack(LocalVideoTrack{ track.handle.clone() })
}

pub fn play_remote_video_track(track &RemoteVideoTrack, playback &Playback) !Resource {
	return playback.play_remote_video(track)!
}

fn insert_remote_participant(mut participants map[ParticipantIdentity]RemoteParticipant, identity ParticipantIdentity, participant RemoteParticipant) { participants[identity] = participant }

fn insert_remote_publication(mut publications map[TrackSid]RemoteTrackPublication, sid TrackSid, publication RemoteTrackPublication) { publications[sid] = publication }
