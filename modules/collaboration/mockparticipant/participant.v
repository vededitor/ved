// SPDX-License-Identifier: GPL-3.0-or-later
module mockparticipant

import sync.arc
import modules.collaboration.livekitclient as lk

pub struct Track implements IClone {
pub:
 sid string
 publisher_id string
 kind lk.TrackKind
}
pub interface TestServer {
 publish_audio_track(string) !string
 publish_video_track(string) !string
 unpublish_track(string,string) !
 audio_tracks(string) ![]Track
 video_tracks(string) ![]Track
}

// The test Room owns its token and server adapter. Remote participants and
// publications hold weak references and cannot keep a dropped room alive.
pub struct Room {
pub:
 token string
 server TestServer
}
pub struct LocalParticipant implements Owned {
pub:
 identity string
 room arc.Arc[Room] @[required]
}
pub struct RemoteParticipant implements Owned {
pub:
 identity string
 room arc.Weak[Room] @[required]
}
pub type Participant = LocalParticipant | RemoteParticipant
pub fn (p &Participant) identity() string {
 return match p {
  LocalParticipant { p.identity.clone() }
  RemoteParticipant { p.identity.clone() }
 }
}
pub fn (p &Participant) connection_quality() lk.ConnectionQuality { return .excellent }
pub fn (p &Participant) audio_level() f32 { return 0 }
pub fn (p &LocalParticipant) connection_quality() lk.ConnectionQuality { return .excellent }
pub fn (p &LocalParticipant) audio_level() f32 { return 0 }
pub fn (p &RemoteParticipant) connection_quality() lk.ConnectionQuality { return .excellent }
pub fn (p &RemoteParticipant) audio_level() f32 { return 0 }
pub fn (p &RemoteParticipant) identity() string { return p.identity.clone() }

pub struct LocalTrackPublication implements Owned {
pub:
 room arc.Weak[Room] @[required]
 sid string
}
pub struct RemoteTrackPublication implements Owned {
pub:
 sid string
 room arc.Weak[Room] @[required]
 track Track
}
pub struct AudioStream {}
pub struct MicrophonePublication implements Owned {
pub:
 publication LocalTrackPublication
 stream AudioStream
 dropped_frames arc.Atomic[u64]
}
pub struct SourceMetadata {
pub:
 id u64
 is_main ?bool
 label ?string
 width int = 1
 height int = 1
}
pub struct TestScreenCaptureStream {
pub:
 id u64
}
pub fn (stream &TestScreenCaptureStream) metadata() SourceMetadata { return SourceMetadata{id: stream.id} }
pub struct ScreenPublication implements Owned {
pub:
 publication LocalTrackPublication
 stream TestScreenCaptureStream
}
pub fn (p &LocalParticipant) unpublish_track(sid string) ! {
 room := p.room.get()
 room.server.unpublish_track(room.token.clone(),sid)!
}
pub fn (p &LocalParticipant) publish_microphone_track() !MicrophonePublication {
 room := p.room.get()
 sid := room.server.publish_audio_track(room.token.clone())!
 return MicrophonePublication{publication: LocalTrackPublication{room: p.room.downgrade(),sid:sid},stream:AudioStream{},dropped_frames:arc.new_atomic(u64(0))}
}
pub fn (p &LocalParticipant) publish_screenshare_track() !ScreenPublication {
 room := p.room.get()
 sid := room.server.publish_video_track(room.token.clone())!
 return ScreenPublication{publication:LocalTrackPublication{room:p.room.downgrade(),sid:sid},stream:TestScreenCaptureStream{}}
}

// Each mock Wayland stream gets a unique ID. The runtime adapter supplies
// the atomic counter and owns the one-shot failure receiver.
pub interface WaylandRuntime {
 next_share_id() u64
 failure_receiver() chan bool
}
pub struct WaylandPublication implements Owned {
pub:
 screen ScreenPublication
 failure chan bool
}
pub fn (p &LocalParticipant) publish_screenshare_track_wayland(runtime &WaylandRuntime) !WaylandPublication {
 room := p.room.get()
 sid := room.server.publish_video_track(room.token.clone())!
 stream := TestScreenCaptureStream{id:runtime.next_share_id()}
 return WaylandPublication{screen:ScreenPublication{publication:LocalTrackPublication{room:p.room.downgrade(),sid:sid},stream:stream},failure:runtime.failure_receiver()}
}
pub fn (p &RemoteParticipant) track_publications() !map[string]RemoteTrackPublication {
 mut values := map[string]RemoteTrackPublication{}
 room := p.room.upgrade() or { return values }
 server_room := room.get()
 for track in server_room.server.audio_tracks(server_room.token.clone())! {
  if track.publisher_id != p.identity { continue }
  values[track.sid.clone()] = RemoteTrackPublication{sid:track.sid.clone(),room:p.room.clone(),track:track.clone()}
 }
 for track in server_room.server.video_tracks(server_room.token.clone())! {
  if track.publisher_id != p.identity { continue }
  values[track.sid.clone()] = RemoteTrackPublication{sid:track.sid.clone(),room:p.room.clone(),track:track.clone()}
 }
 return values
}
