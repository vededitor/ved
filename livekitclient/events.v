// SPDX-License-Identifier: GPL-3.0-or-later
module livekitclient

pub struct NativeParticipantWithTracks implements Owned {
pub:
	participant Handle
	tracks []Handle
}
pub struct ParticipantWithTracks implements Owned {
pub:
	participant RemoteParticipant
	tracks []RemoteTrackPublication
}

pub struct NativeParticipantConnected implements Owned {
pub:
	participant Handle
}

pub struct ParticipantConnected implements Owned {
pub:
	participant RemoteParticipant
}

pub struct NativeParticipantDisconnected implements Owned {
pub:
	participant Handle
}

pub struct ParticipantDisconnected implements Owned {
pub:
	participant RemoteParticipant
}

pub struct NativeLocalTrackPublished implements Owned {
pub:
	publication Handle
	track NativeTrack
	participant Handle
}

pub struct LocalTrackPublished implements Owned {
pub:
	publication LocalTrackPublication
	track LocalTrack
	participant LocalParticipant
}

pub struct NativeLocalTrackUnpublished implements Owned {
pub:
	publication Handle
	participant Handle
}

pub struct LocalTrackUnpublished implements Owned {
pub:
	publication LocalTrackPublication
	participant LocalParticipant
}

pub struct NativeLocalTrackSubscribed implements Owned {
pub:
	track NativeTrack
}

pub struct LocalTrackSubscribed implements Owned {
pub:
	track LocalTrack
}

pub struct NativeTrackSubscribed implements Owned {
pub:
	track NativeTrack
	publication Handle
	participant Handle
}

pub struct TrackSubscribed implements Owned {
pub:
	track RemoteTrack
	publication RemoteTrackPublication
	participant RemoteParticipant
}

pub struct NativeTrackUnsubscribed implements Owned {
pub:
	track NativeTrack
	publication Handle
	participant Handle
}

pub struct TrackUnsubscribed implements Owned {
pub:
	track RemoteTrack
	publication RemoteTrackPublication
	participant RemoteParticipant
}

pub struct NativeTrackSubscriptionFailed implements Owned {
pub:
	participant Handle
	track_sid TrackSid
	error_message string
}

pub struct TrackSubscriptionFailed implements Owned {
pub:
	participant RemoteParticipant
	track_sid TrackSid
}

pub struct NativeTrackPublished implements Owned {
pub:
	publication Handle
	participant Handle
}

pub struct TrackPublished implements Owned {
pub:
	publication RemoteTrackPublication
	participant RemoteParticipant
}

pub struct NativeTrackUnpublished implements Owned {
pub:
	publication Handle
	participant Handle
}

pub struct TrackUnpublished implements Owned {
pub:
	publication RemoteTrackPublication
	participant RemoteParticipant
}

pub struct NativeTrackMuted implements Owned {
pub:
	publication NativePublication
	participant NativeParticipant
}

pub struct TrackMuted implements Owned {
pub:
	publication TrackPublication
	participant Participant
}

pub struct NativeTrackUnmuted implements Owned {
pub:
	publication NativePublication
	participant NativeParticipant
}

pub struct TrackUnmuted implements Owned {
pub:
	publication TrackPublication
	participant Participant
}

pub struct NativeRoomMetadataChanged implements Owned {
pub:
	old_metadata string
	metadata string
}

pub struct RoomMetadataChanged implements Owned {
pub:
	old_metadata string
	metadata string
}

pub struct NativeParticipantMetadataChanged implements Owned {
pub:
	participant NativeParticipant
	old_metadata string
	metadata string
}

pub struct ParticipantMetadataChanged implements Owned {
pub:
	participant Participant
	old_metadata string
	metadata string
}

pub struct NativeParticipantNameChanged implements Owned {
pub:
	participant NativeParticipant
	old_name string
	name string
}

pub struct ParticipantNameChanged implements Owned {
pub:
	participant Participant
	old_name string
	name string
}

pub struct NativeParticipantAttributesChanged implements Owned {
pub:
	participant NativeParticipant
	changed_attributes map[string]string
}

pub struct ParticipantAttributesChanged implements Owned {
pub:
	participant Participant
	changed_attributes map[string]string
}

pub struct NativeActiveSpeakersChanged implements Owned {
pub:
	speakers []NativeParticipant
}

pub struct ActiveSpeakersChanged implements Owned {
pub:
	speakers []Participant
}

pub struct NativeConnected implements Owned {
pub:
	participants_with_tracks []NativeParticipantWithTracks
}

pub struct Connected implements Owned {
pub:
	participants_with_tracks []ParticipantWithTracks
}

pub struct NativeDisconnected implements Owned {
pub:
	reason string
}

pub struct Disconnected implements Owned {
pub:
	reason string
}

pub struct NativeReconnecting implements Owned {
}

pub struct Reconnecting implements Owned {
}

pub struct NativeReconnected implements Owned {
}

pub struct Reconnected implements Owned {
}

pub struct NativeConnectionQualityChanged implements Owned {
pub:
	participant NativeParticipant
	quality NativeConnectionQuality
}

pub struct ConnectionQualityChanged implements Owned {
pub:
	participant Participant
	quality ConnectionQuality
}

// The SDK adapter supplies reason.as_str_name() in NativeDisconnected.reason.
pub struct NativeUnknownEvent implements Owned {
pub:
	debug string
	payload Resource
}

pub type NativeEvent = NativeParticipantConnected | NativeParticipantDisconnected | NativeLocalTrackPublished | NativeLocalTrackUnpublished | NativeLocalTrackSubscribed | NativeTrackSubscribed | NativeTrackUnsubscribed | NativeTrackSubscriptionFailed | NativeTrackPublished | NativeTrackUnpublished | NativeTrackMuted | NativeTrackUnmuted | NativeRoomMetadataChanged | NativeParticipantMetadataChanged | NativeParticipantNameChanged | NativeParticipantAttributesChanged | NativeActiveSpeakersChanged | NativeConnected | NativeDisconnected | NativeReconnecting | NativeReconnected | NativeConnectionQualityChanged | NativeUnknownEvent
pub type RoomEvent = ParticipantConnected | ParticipantDisconnected | LocalTrackPublished | LocalTrackUnpublished | LocalTrackSubscribed | TrackSubscribed | TrackUnsubscribed | TrackSubscriptionFailed | TrackPublished | TrackUnpublished | TrackMuted | TrackUnmuted | RoomMetadataChanged | ParticipantMetadataChanged | ParticipantNameChanged | ParticipantAttributesChanged | ActiveSpeakersChanged | Connected | Disconnected | Reconnecting | Reconnected | ConnectionQualityChanged

pub fn room_event_from_livekit(event NativeEvent, trace fn (&string)) ?RoomEvent {
	return room_event_from_borrowed(&event, trace)
}

fn room_event_from_borrowed(event &NativeEvent, trace fn (&string)) ?RoomEvent {
	match event {
		NativeParticipantConnected {
			return RoomEvent(ParticipantConnected{
				participant: RemoteParticipant{ event.participant.clone() }
			})
		}
		NativeParticipantDisconnected {
			return RoomEvent(ParticipantDisconnected{
				participant: RemoteParticipant{ event.participant.clone() }
			})
		}
		NativeLocalTrackPublished {
			return RoomEvent(LocalTrackPublished{
				publication: LocalTrackPublication{ event.publication.clone() }
				track: local_track_from_borrowed(&event.track)
				participant: LocalParticipant{ event.participant.clone() }
			})
		}
		NativeLocalTrackUnpublished {
			return RoomEvent(LocalTrackUnpublished{
				publication: LocalTrackPublication{ event.publication.clone() }
				participant: LocalParticipant{ event.participant.clone() }
			})
		}
		NativeLocalTrackSubscribed {
			return RoomEvent(LocalTrackSubscribed{
				track: local_track_from_borrowed(&event.track)
			})
		}
		NativeTrackSubscribed {
			return RoomEvent(TrackSubscribed{
				track: remote_track_from_borrowed(&event.track)
				publication: RemoteTrackPublication{ event.publication.clone() }
				participant: RemoteParticipant{ event.participant.clone() }
			})
		}
		NativeTrackUnsubscribed {
			return RoomEvent(TrackUnsubscribed{
				track: remote_track_from_borrowed(&event.track)
				publication: RemoteTrackPublication{ event.publication.clone() }
				participant: RemoteParticipant{ event.participant.clone() }
			})
		}
		NativeTrackSubscriptionFailed {
			return RoomEvent(TrackSubscriptionFailed{
				participant: RemoteParticipant{ event.participant.clone() }
				track_sid: TrackSid(event.track_sid.clone())
			})
		}
		NativeTrackPublished {
			return RoomEvent(TrackPublished{
				publication: RemoteTrackPublication{ event.publication.clone() }
				participant: RemoteParticipant{ event.participant.clone() }
			})
		}
		NativeTrackUnpublished {
			return RoomEvent(TrackUnpublished{
				publication: RemoteTrackPublication{ event.publication.clone() }
				participant: RemoteParticipant{ event.participant.clone() }
			})
		}
		NativeTrackMuted {
			return RoomEvent(TrackMuted{
				publication: publication_from_borrowed(&event.publication)
				participant: participant_from_borrowed(&event.participant)
			})
		}
		NativeTrackUnmuted {
			return RoomEvent(TrackUnmuted{
				publication: publication_from_borrowed(&event.publication)
				participant: participant_from_borrowed(&event.participant)
			})
		}
		NativeRoomMetadataChanged {
			return RoomEvent(RoomMetadataChanged{
				old_metadata: event.old_metadata.clone()
				metadata: event.metadata.clone()
			})
		}
		NativeParticipantMetadataChanged {
			return RoomEvent(ParticipantMetadataChanged{
				participant: participant_from_borrowed(&event.participant)
				old_metadata: event.old_metadata.clone()
				metadata: event.metadata.clone()
			})
		}
		NativeParticipantNameChanged {
			return RoomEvent(ParticipantNameChanged{
				participant: participant_from_borrowed(&event.participant)
				old_name: event.old_name.clone()
				name: event.name.clone()
			})
		}
		NativeParticipantAttributesChanged {
			return RoomEvent(ParticipantAttributesChanged{
				participant: participant_from_borrowed(&event.participant)
				changed_attributes: event.changed_attributes.clone()
			})
		}
		NativeActiveSpeakersChanged {
			mut speakers := []Participant{}
			for index := 0; index < event.speakers.len; index++ {
				speakers << participant_from_borrowed(&event.speakers[index])
			}
			return RoomEvent(ActiveSpeakersChanged{ speakers: speakers })
		}
		NativeConnected {
			mut participants := []ParticipantWithTracks{}
			for index := 0; index < event.participants_with_tracks.len; index++ {
				entry := &event.participants_with_tracks[index]
				mut tracks := []RemoteTrackPublication{}
				for track_index := 0; track_index < entry.tracks.len; track_index++ {
					tracks << RemoteTrackPublication{ entry.tracks[track_index].clone() }
				}
				participants << ParticipantWithTracks{ participant: RemoteParticipant{ entry.participant.clone() }, tracks: tracks }
			}
			return RoomEvent(Connected{ participants_with_tracks: participants })
		}
		NativeDisconnected {
			return RoomEvent(Disconnected{
				reason: event.reason.clone()
			})
		}
		NativeReconnecting {
			return RoomEvent(Reconnecting{
			})
		}
		NativeReconnected {
			return RoomEvent(Reconnected{
			})
		}
		NativeConnectionQualityChanged {
			return RoomEvent(ConnectionQualityChanged{
				participant: participant_from_borrowed(&event.participant)
				quality: connection_quality_from_livekit(event.quality)
			})
		}
		NativeUnknownEvent {
			message := "dropping livekit event: ${event.debug}"
			trace(&message)
			return none
		}
	}
}
