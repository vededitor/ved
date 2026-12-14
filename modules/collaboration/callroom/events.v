// SPDX-License-Identifier: GPL-3.0-or-later
module callroom

import sync.arc

pub fn livekit_room_updated(owner &arc.Arc[callroom.RoomCell], event LiveEvent) ! {
	event_owner := arc.new(event)
	defer { drop_owned(event_owner) }
	update_live_event(owner, event_owner.get())!
	owner.get().host.notify(owner.get().entity_id)
}

fn update_live_event(owner &arc.Arc[callroom.RoomCell], event &LiveEvent) ! {
	owner.get().host.log_message('livekit event ${event.kind}')
	match event.kind {
		.track_subscribed { track_subscribed(owner, event)! }
		.track_unsubscribed { track_unsubscribed(owner, event)! }
		.active_speakers_changed { active_speakers_changed(owner, &event.speakers) }
		.track_muted, .track_unmuted { track_muted(owner, event)! }
		.local_track_unpublished { local_track_unpublished(owner, event)! }
		.local_track_published {
			if event.publications.len > 0 {
				owner.get().host.log_message('published track ${event.publications[0].get().sid}')
			}
		}
		.disconnected {
			owner.get().host.log_message('disconnected from room: ${event.reason}')
			detach_log(leave(owner), &owner.get().host)
		}
		.other {}
	}
}

pub fn participant_user_id(identity &string) !u64 {
	if identity.len == 0 { return error('cannot parse integer from empty string') }
	start := if (*identity)[0] == `+` { 1 } else { 0 }
	if start == identity.len { return error('invalid digit found in string') }
	mut id := u64(0)
	for i := start; i < identity.len; i++ {
		digit := (*identity)[i]
		if digit < `0` || digit > `9` { return error('invalid digit found in string') }
		value := u64(digit - `0`)
		if id > (u64(18446744073709551615) - value) / 10 {
			return error('number too large to fit in target type')
		}
		id = id * 10 + value
	}
	return id
}

fn track_subscribed(owner &arc.Arc[callroom.RoomCell], event &LiveEvent) ! {
	user_id := participant_user_id(&event.identity)!
	if event.tracks.len == 0 || event.publications.len == 0 {
		return error('missing subscribed track or publication')
	}
	track := &event.tracks[0]
	publication := &event.publications[0]
	guard := owner.get().borrow_mut()
	index := remote_index(guard.data, user_id)
	if index < 0 {
		drop_owned(guard)
		return error('subscribed to track by unknown participant ${user_id}')
	}
	peer := guard.data.remote[index].peer_id
	disabled := guard.data.live_kit.len == 0 || guard.data.live_kit[0].deafened
	mut rooms := []arc.Arc[callroom.Resource]{}
	if guard.data.live_kit.len > 0 { rooms << guard.data.live_kit[0].room.clone() }
	drop_owned(guard)
	defer { drop_owned(rooms) }
	if disabled && publication.get().is_audio {
		owner.get().host.publication_enabled(publication, false)
	}
	if track.kind == .audio {
		owner.get().host.emit(owner.get().entity_id, Event{ kind: .remote_audio_tracks_changed, participant_id: peer })
		if rooms.len > 0 {
			room := rooms[0].clone()
			stream := owner.get().host.play_audio(&room, &track.native) or {
				drop_owned(room)
				return err
			}
			drop_owned(room)
			mut locked := owner.get().borrow_mut()
			current := remote_index(locked.data, user_id)
			if current < 0 {
				drop_owned(locked)
				drop_owned(stream)
				return error('audio participant disappeared')
			}
			removed := put_audio(mut locked.data.remote[current], AudioTrack{ sid: track.sid.clone(), track: track.native.clone(), stream: stream })
			locked.data.remote[current].muted = publication.get().is_muted
			drop_owned(locked)
			drop_owned(removed)
		}
	} else {
		owner.get().host.emit(owner.get().entity_id, Event{ kind: .remote_video_tracks_changed, participant_id: peer })
		mut locked := owner.get().borrow_mut()
		current := remote_index(locked.data, user_id)
		if current < 0 {
			drop_owned(locked)
			return error('video participant disappeared')
		}
		removed := put_video(mut locked.data.remote[current], track.clone())
		drop_owned(locked)
		drop_owned(removed)
	}
}

fn track_unsubscribed(owner &arc.Arc[callroom.RoomCell], event &LiveEvent) ! {
	user_id := participant_user_id(&event.identity)!
	if event.tracks.len == 0 { return error('missing unsubscribed track') }
	track := &event.tracks[0]
	mut guard := owner.get().borrow_mut()
	index := remote_index(guard.data, user_id)
	if index < 0 {
		drop_owned(guard)
		return error('unsubscribed from track by unknown participant ${user_id}')
	}
	peer := guard.data.remote[index].peer_id
	if track.kind == .audio {
		removed := remove_audio(mut guard.data.remote[index], &track.sid)
		guard.data.remote[index].muted = true
		drop_owned(guard)
		drop_owned(removed)
		owner.get().host.emit(owner.get().entity_id, Event{ kind: .remote_audio_tracks_changed, participant_id: peer })
	} else {
		removed := remove_video(mut guard.data.remote[index], &track.sid)
		drop_owned(guard)
		drop_owned(removed)
		owner.get().host.emit(owner.get().entity_id, Event{ kind: .remote_video_tracks_changed, participant_id: peer })
		owner.get().host.emit(owner.get().entity_id, Event{ kind: .remote_video_track_unsubscribed, sid: track.sid.clone() })
	}
}

fn put_audio(mut participant RemoteParticipant, track AudioTrack) []AudioTrack {
	removed := remove_audio(mut participant, &track.sid)
	participant.audio_tracks << track
	return removed
}

fn put_video(mut participant RemoteParticipant, track RemoteTrack) []RemoteTrack {
	removed := remove_video(mut participant, &track.sid)
	participant.video_tracks << track
	return removed
}

fn remove_audio(mut participant RemoteParticipant, sid &string) []AudioTrack {
	mut removed := []AudioTrack{}
	mut retained := []AudioTrack{}
	for participant.audio_tracks.len > 0 {
		track := participant.audio_tracks.pop()
		if track.sid == *sid { removed << track } else { retained << track }
	}
	retained.reverse_in_place()
	participant.audio_tracks = retained
	return removed
}

fn remove_video(mut participant RemoteParticipant, sid &string) []RemoteTrack {
	mut removed := []RemoteTrack{}
	mut retained := []RemoteTrack{}
	for participant.video_tracks.len > 0 {
		track := participant.video_tracks.pop()
		if track.sid == *sid { removed << track } else { retained << track }
	}
	retained.reverse_in_place()
	participant.video_tracks = retained
	return removed
}

fn active_speakers_changed(owner &arc.Arc[callroom.RoomCell], speakers &[]string) {
	mut ids := []u64{}
	for i := 0; i < speakers.len; i++ {
		identity := speakers[i].clone()
		if id := participant_user_id(&identity) { ids << id }
		drop_owned(identity)
	}
	ids.sort()
	client := client_for(owner)
	local_id := owner.get().host.client_user_id(&client)
	drop_owned(client)
	mut guard := owner.get().borrow_mut()
	for i := 0; i < guard.data.remote.len; i++ {
		guard.data.remote[i].speaking = contains_sorted(&ids, guard.data.remote[i].user_id)
	}
	if id := local_id {
		if guard.data.live_kit.len > 0 {
			guard.data.live_kit[0].speaking = contains_sorted(&ids, id)
		}
	}
	drop_owned(guard)
}

fn contains_sorted(ids &[]u64, id u64) bool {
	mut low := 0
	mut high := ids.len
	for low < high {
		mid := low + (high - low) / 2
		if ids[mid] < id { low = mid + 1 } else { high = mid }
	}
	return low < ids.len && ids[low] == id
}

fn track_muted(owner &arc.Arc[callroom.RoomCell], event &LiveEvent) ! {
	user_id := participant_user_id(&event.identity)!
	if event.publications.len == 0 { return error('missing muted track publication') }
	publication := event.publications[0].get()
	mut guard := owner.get().borrow_mut()
	index := remote_index(guard.data, user_id)
	if index >= 0 {
		for i := 0; i < guard.data.remote[index].audio_tracks.len; i++ {
			if guard.data.remote[index].audio_tracks[i].sid == publication.sid {
				guard.data.remote[index].muted = publication.is_muted
				break
			}
		}
	}
	drop_owned(guard)
}

fn local_track_unpublished(owner &arc.Arc[callroom.RoomCell], event &LiveEvent) ! {
	if event.publications.len == 0 { return error('missing unpublished track publication') }
	sid := &event.publications[0].get().sid
	owner.get().host.log_message('unpublished track ${*sid}')
	mut removed := []LocalTrack{}
	mut guard := owner.get().borrow_mut()
	if guard.data.live_kit.len > 0 {
		if guard.data.live_kit[0].microphone_tracks.len > 0 && guard.data.live_kit[0].microphone_tracks[0].kind == .published && guard.data.live_kit[0].microphone_tracks[0].publications[0].get().sid == *sid {
			removed << guard.data.live_kit[0].microphone_tracks.pop()
		}
		if guard.data.live_kit[0].screen_tracks.len > 0 && guard.data.live_kit[0].screen_tracks[0].kind == .published && guard.data.live_kit[0].screen_tracks[0].publications[0].get().sid == *sid {
			removed << guard.data.live_kit[0].screen_tracks.pop()
		}
	}
	drop_owned(guard)
	drop_owned(removed)
}
