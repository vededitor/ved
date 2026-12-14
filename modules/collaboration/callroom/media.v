// SPDX-License-Identifier: GPL-3.0-or-later
module callroom

import sync.arc

pub fn is_sharing_screen(owner &arc.Arc[callroom.RoomCell]) bool {
	guard := owner.get().borrow_mut()
	result := guard.data.live_kit.len > 0 && guard.data.live_kit[0].screen_tracks.len > 0
	drop_owned(guard)
	return result
}

pub fn shared_screen_id(owner &arc.Arc[callroom.RoomCell]) ?u64 {
	guard := owner.get().borrow_mut()
	result := media_screen_metadata(guard.data, &owner.get().host)
	drop_owned(guard)
	return result
}

fn media_screen_metadata(data &RoomData, host &Host) ?u64 {
	if data.live_kit.len == 0 || data.live_kit[0].screen_tracks.len == 0 { return none }
	track := &data.live_kit[0].screen_tracks[0]
	if track.kind != .published || track.streams.len == 0 { return none }
	// Metadata is a synchronous borrowed read of the unique capture stream.
	return host.screen_metadata_id(&track.streams[0])
}

pub fn is_muted(owner &arc.Arc[callroom.RoomCell]) bool {
	guard := owner.get().borrow_mut()
	result := guard.data.live_kit.len > 0 && (guard.data.live_kit[0].microphone_tracks.len == 0 || guard.data.live_kit[0].muted_by_user || guard.data.live_kit[0].deafened)
	drop_owned(guard)
	return result
}

pub fn muted_by_user(owner &arc.Arc[callroom.RoomCell]) bool {
	guard := owner.get().borrow_mut()
	result := guard.data.live_kit.len > 0 && guard.data.live_kit[0].muted_by_user
	drop_owned(guard)
	return result
}

pub fn is_speaking(owner &arc.Arc[callroom.RoomCell]) bool {
	guard := owner.get().borrow_mut()
	result := guard.data.live_kit.len > 0 && guard.data.live_kit[0].speaking
	drop_owned(guard)
	return result
}

pub fn is_deafened(owner &arc.Arc[callroom.RoomCell]) ?bool {
	guard := owner.get().borrow_mut()
	if guard.data.live_kit.len == 0 {
		drop_owned(guard)
		return none
	}
	result := guard.data.live_kit[0].deafened
	drop_owned(guard)
	return result
}

pub fn can_use_microphone(owner &arc.Arc[callroom.RoomCell]) bool {
	guard := owner.get().borrow_mut()
	result := guard.data.local.role in [.admin, .member, .talker]
	drop_owned(guard)
	return result
}

pub fn can_share_projects(owner &arc.Arc[callroom.RoomCell]) bool {
	guard := owner.get().borrow_mut()
	result := guard.data.local.role in [.admin, .member]
	drop_owned(guard)
	return result
}

struct MediaPreparation implements Owned {
	publish_id u64
	room       arc.Arc[callroom.Resource]
}

fn take_local_track(mut tracks []LocalTrack) LocalTrack { return tracks.pop() }

fn drain_local_tracks(mut tracks []LocalTrack) []LocalTrack {
	mut removed := []LocalTrack{}
	for tracks.len > 0 { removed << take_local_track(mut tracks) }
	removed.reverse_in_place()
	return removed
}

fn prepare_media(owner &arc.Arc[callroom.RoomCell], kind JobKind) !MediaPreparation {
	mut guard := owner.get().borrow_mut()
	if guard.data.status.is_offline() {
		drop_owned(guard)
		return error('room is offline')
	}
	if kind != .microphone && guard.data.live_kit.len > 0 && guard.data.live_kit[0].screen_tracks.len > 0 {
		drop_owned(guard)
		return error('screen was already shared')
	}
	if guard.data.live_kit.len == 0 {
		drop_owned(guard)
		return error('live-kit was not initialized')
	}
	publish_id := guard.data.live_kit[0].next_publish_id
	guard.data.live_kit[0].next_publish_id++
	mut removed := []LocalTrack{}
	if kind == .microphone {
		removed = drain_local_tracks(mut guard.data.live_kit[0].microphone_tracks)
		guard.data.live_kit[0].microphone_tracks << LocalTrack{ kind: .pending, publish_id: publish_id }
	} else {
		removed = drain_local_tracks(mut guard.data.live_kit[0].screen_tracks)
		guard.data.live_kit[0].screen_tracks << LocalTrack{ kind: .pending, publish_id: publish_id }
	}
	preparation := MediaPreparation{ publish_id: publish_id, room: guard.data.live_kit[0].room.clone() }
	drop_owned(guard)
	drop_owned(removed)
	owner.get().host.notify(owner.get().entity_id)
	return preparation
}

fn media_username(user &User) string {
	if name := user.name { return name.clone() }
	return 'unknown'
}

pub fn share_microphone(owner &arc.Arc[callroom.RoomCell]) Task {
	preparation := prepare_media(owner, .microphone) or { return failed_task(err.msg()) }
	defer { drop_owned(preparation) }
	is_staff := owner.get().host.is_staff()
	users := users_for(owner)
	mut user_name := 'unknown'
	if user := owner.get().host.current_user(&users) {
		user_name = media_username(user.get())
		drop_owned(user)
	}
	drop_owned(users)
	return schedule(owner, JobData{ kind: .microphone, publish_id: preparation.publish_id, resources: [preparation.room.clone()], user_name: user_name, is_staff: is_staff })
}

pub fn share_screen(owner &arc.Arc[callroom.RoomCell], source arc.Arc[callroom.Resource]) Task {
	defer { drop_owned(source) }
	preparation := prepare_media(owner, .screen) or { return failed_task(err.msg()) }
	defer { drop_owned(preparation) }
	participant := owner.get().host.local_live_participant(&preparation.room)
	return schedule(owner, JobData{
		kind:       .screen
		publish_id: preparation.publish_id
		resources:  [
			participant,
			source.clone(),
		]
	})
}

pub fn share_screen_wayland(owner &arc.Arc[callroom.RoomCell]) Task {
	owner.get().host.log_message('will screenshare on wayland')
	preparation := prepare_media(owner, .wayland) or { return failed_task(err.msg()) }
	defer { drop_owned(preparation) }
	participant := owner.get().host.local_live_participant(&preparation.room)
	return schedule(owner, JobData{ kind: .wayland, publish_id: preparation.publish_id, resources: [participant] })
}

fn take_media_publication(mut poll NativePoll) PublicationResult { return poll.publications.pop() }

fn take_media_resource(mut resources []Resource) Resource { return resources.pop() }

fn drain_media_resources(mut resources []Resource) []Resource {
	mut taken := []Resource{}
	for resources.len > 0 { taken << take_media_resource(mut resources) }
	taken.reverse_in_place()
	return taken
}

fn take_media_arc(mut resources []arc.Arc[callroom.Resource]) arc.Arc[callroom.Resource] {
	return resources.pop()
}

fn drain_media_arcs(mut resources []arc.Arc[callroom.Resource]) []arc.Arc[callroom.Resource] {
	mut taken := []arc.Arc[callroom.Resource]{}
	for resources.len > 0 { taken << take_media_arc(mut resources) }
	taken.reverse_in_place()
	return taken
}

fn publication_canceled(kit &LiveKitRoom, kind JobKind, publish_id u64) bool {
	if kind == .microphone {
		return kit.microphone_tracks.len == 0 || kit.microphone_tracks[0].kind != .pending || kit.microphone_tracks[0].publish_id != publish_id
	}
	return kit.screen_tracks.len == 0 || kit.screen_tracks[0].kind != .pending || kit.screen_tracks[0].publish_id != publish_id
}

fn (job &Job) publish_media() ! {
	kind := job.data.get().kind
	native_kind := match kind {
		.microphone { NativeKind.publish_microphone }
		.screen { NativeKind.publish_screen }
		else { NativeKind.publish_wayland }
	}
	mut poll := NativePoll{}
	mut failures := []string{}
	poll = job.begin(NativeRequest{ kind: native_kind, resources: clone_resources(&job.data.get().resources), user_name: job.data.get().user_name.clone(), is_staff: job.data.get().is_staff }) or {
		failures << err.msg()
		NativePoll{}
	}
	defer { drop_owned(poll) }
	owner := job.target_owner()!
	defer { drop_owned(owner) }
	if failures.len > 0 {
		message := failures[0].clone()
		job.complete_publication_error(&owner, kind, &message)!
		return
	}
	if poll.publications.len != 1 {
		return error('native publication did not return one publication')
	}
	mut publication := take_media_publication(mut poll)
	defer { drop_owned(publication) }
	job.complete_publication(&owner, kind, mut publication)!
}

fn (job &Job) complete_publication_error(owner &arc.Arc[callroom.RoomCell], kind JobKind, message &string) ! {
	mut guard := owner.get().borrow_mut()
	if guard.data.live_kit.len == 0 {
		drop_owned(guard)
		return error('live-kit was not initialized')
	}
	canceled := publication_canceled(&guard.data.live_kit[0], kind, job.data.get().publish_id)
	if canceled {
		drop_owned(guard)
		return
	}
	mut removed := []LocalTrack{}
	if kind == .microphone {
		removed = drain_local_tracks(mut guard.data.live_kit[0].microphone_tracks)
	} else {
		removed = drain_local_tracks(mut guard.data.live_kit[0].screen_tracks)
	}
	drop_owned(guard)
	drop_owned(removed)
	job.host.notify(owner.get().entity_id)
	return error(message.clone())
}

fn (job &Job) complete_publication(owner &arc.Arc[callroom.RoomCell], kind JobKind, mut publication PublicationResult) ! {
	mut guard := owner.get().borrow_mut()
	if guard.data.live_kit.len == 0 {
		drop_owned(guard)
		return error('live-kit was not initialized')
	}
	canceled := publication_canceled(&guard.data.live_kit[0], kind, job.data.get().publish_id)
	if canceled {
		drop_owned(guard)
		unpublish := schedule_free(JobData{
			kind:         .unpublish
			native_kind:  if kind == .microphone {
				NativeKind.unpublish_local
			} else {
				NativeKind.unpublish_track
			}
			resources:    [job.data.get().resources[0].clone()]
			ids:          [publication.publication.get().sid.clone()]
			publications: [publication.publication.clone()]
		}, &job.host)
		if kind == .microphone {
			detach_log(unpublish, &job.host)
		} else {
			job.host.detach(unpublish)
		}
		if kind != .microphone { job.host.sound(.start_screenshare) }
		return
	}
	mut removed := []LocalTrack{}
	mut old_lag := []arc.Arc[callroom.Resource]{}
	mut capture_failures := []Resource{}
	mut should_mute := false
	if kind == .microphone {
		should_mute = guard.data.live_kit[0].muted_by_user || guard.data.live_kit[0].deafened
		old_lag = drain_media_arcs(mut guard.data.live_kit[0].input_lag)
		guard.data.live_kit[0].input_lag = drain_media_arcs(mut publication.input_lag)
		removed = drain_local_tracks(mut guard.data.live_kit[0].microphone_tracks)
		guard.data.live_kit[0].microphone_tracks << LocalTrack{ kind: .published, publications: [publication.publication.clone()], streams: drain_media_resources(mut publication.streams) }
	} else {
		if kind == .wayland { capture_failures = drain_media_resources(mut publication.failures) }
		removed = drain_local_tracks(mut guard.data.live_kit[0].screen_tracks)
		guard.data.live_kit[0].screen_tracks << LocalTrack{ kind: .published, publications: [publication.publication.clone()], streams: drain_media_resources(mut publication.streams) }
	}
	drop_owned(guard)
	drop_owned(removed)
	drop_owned(old_lag)
	if should_mute { job.host.publication_mute(&publication.publication, true) }
	if kind == .wayland {
		if capture_failures.len > 0 {
			job.host.detach(schedule(owner, JobData{ kind: .wayland_watch, native: capture_failures }))
		}
	} else {
		drop_owned(capture_failures)
	}
	if kind == .screen {
		job.host.emit(owner.get().entity_id, Event{ kind: .local_screen_share_started })
	}
	job.host.notify(owner.get().entity_id)
	if kind != .microphone { job.host.sound(.start_screenshare) }
}

fn (job &Job) unpublish() ! {
	for i := 0; i < job.data.get().ids.len; i++ {
		poll := job.begin(NativeRequest{ kind: job.data.get().native_kind, resources: [job.data.get().resources[0].clone()], sid: job.data.get().ids[i].clone() }) or {
			if job.data.get().continue_on_error {
				job.host.log_message(err.msg())
				continue
			}
			return err
		}
		drop_owned(poll)
	}
}

fn (job &Job) watch_wayland() ! {
	if job.data.get().native.len == 0 { return }
	for {
		job.checkpoint()!
		poll := job.host.wayland_failure(&job.data.get().native[0]) or { return }
		if poll.closed { return }
		if poll.ready {
			job.host.log_message('Wayland capture died, auto-unsharing screen')
			if owner := job.target.upgrade() {
				unshare_screen(&owner, false) or {}
				drop_owned(owner)
			}
			return
		}
		job.host.wait_io()!
	}
}

pub fn toggle_mute(owner &arc.Arc[callroom.RoomCell]) {
	mut guard := owner.get().borrow_mut()
	if guard.data.live_kit.len == 0 {
		drop_owned(guard)
		return
	}
	// When unmuting, undeafen if the user was deafened before.
	was_deafened := guard.data.live_kit[0].deafened
	if guard.data.live_kit[0].muted_by_user || guard.data.live_kit[0].deafened || guard.data.live_kit[0].microphone_tracks.len == 0 {
		guard.data.live_kit[0].muted_by_user = false
		guard.data.live_kit[0].deafened = false
	} else {
		guard.data.live_kit[0].muted_by_user = true
	}
	muted := guard.data.live_kit[0].muted_by_user
	undeafen := was_deafened && !guard.data.live_kit[0].deafened
	drop_owned(guard)
	mut tasks := set_mute(owner, muted)
	for tasks.len > 0 {
		task := take_media_task(mut tasks)
		detach_log(task, &owner.get().host)
	}
	if undeafen { set_deafened(owner, false) }
}

pub fn toggle_deafen(owner &arc.Arc[callroom.RoomCell]) {
	mut guard := owner.get().borrow_mut()
	if guard.data.live_kit.len == 0 {
		drop_owned(guard)
		return
	}
	// When deafening, mute the microphone if it was not already muted.
	// When un-deafening, unmute the microphone, unless it was explicitly muted.
	deafened := !guard.data.live_kit[0].deafened
	guard.data.live_kit[0].deafened = deafened
	change_mute := !guard.data.live_kit[0].muted_by_user
	drop_owned(guard)
	set_deafened(owner, deafened)
	if change_mute {
		mut tasks := set_mute(owner, deafened)
		for tasks.len > 0 {
			task := take_media_task(mut tasks)
			detach_log(task, &owner.get().host)
		}
	}
}

fn take_media_task(mut tasks []Task) Task { return tasks.pop() }

pub fn unshare_screen(owner &arc.Arc[callroom.RoomCell], play_sound bool) ! {
	mut guard := owner.get().borrow_mut()
	if guard.data.status.is_offline() {
		drop_owned(guard)
		return error('room is offline')
	}
	if guard.data.live_kit.len == 0 {
		drop_owned(guard)
		return error('live-kit was not initialized')
	}
	if guard.data.live_kit[0].screen_tracks.len == 0 {
		drop_owned(guard)
		return error('screen was not shared')
	}
	tracks := drain_local_tracks(mut guard.data.live_kit[0].screen_tracks)
	room := guard.data.live_kit[0].room.clone()
	drop_owned(guard)
	defer {
		drop_owned(tracks)
		drop_owned(room)
	}
	if tracks[0].kind == .pending {
		owner.get().host.notify(owner.get().entity_id)
		return
	}
	participant := owner.get().host.local_live_participant(&room)
	ids := [tracks[0].publications[0].get().sid.clone()]
	task := schedule_free(JobData{ kind: .unpublish, native_kind: .unpublish_track, resources: [participant], ids: ids }, &owner.get().host)
	detach_log(task, &owner.get().host)
	owner.get().host.emit(owner.get().entity_id, Event{ kind: .local_screen_share_stopped })
	owner.get().host.notify(owner.get().entity_id)
	if play_sound { owner.get().host.sound(.stop_screenshare) }
}

pub fn set_deafened(owner &arc.Arc[callroom.RoomCell], deafened bool) {
	room := live_room(owner) or { return }
	defer { drop_owned(room) }
	owner.get().host.notify(owner.get().entity_id)
	participants := owner.get().host.remote_live_participants(&room)
	for i := 0; i < participants.len; i++ {
		for j := 0; j < participants[i].publications.len; j++ {
			publication := &participants[i].publications[j].publication
			if publication.get().is_audio {
				owner.get().host.publication_enabled(publication, !deafened)
			}
		}
	}
	drop_owned(participants)
}

pub fn set_mute(owner &arc.Arc[callroom.RoomCell], should_mute bool) []Task {
	guard := owner.get().borrow_mut()
	if guard.data.live_kit.len == 0 {
		drop_owned(guard)
		return []Task{}
	}
	empty := guard.data.live_kit[0].microphone_tracks.len == 0
	mut published := []arc.Arc[callroom.Publication]{}
	if !empty && guard.data.live_kit[0].microphone_tracks[0].kind == .published {
		published << guard.data.live_kit[0].microphone_tracks[0].publications[0].clone()
	}
	drop_owned(guard)
	owner.get().host.notify(owner.get().entity_id)
	owner.get().host.sound(if should_mute { Sound.mute } else { Sound.unmute })
	if empty {
		drop_owned(published)
		if should_mute { return []Task{} }
		return [share_microphone(owner)]
	}
	if published.len > 0 {
		handle := owner.get().host.tokio_handle()
		publication := published[0].clone()
		owner.get().host.publication_mute(&publication, should_mute)
		drop_owned(publication)
		drop_owned(handle)
	}
	drop_owned(published)
	return []Task{}
}

pub fn stop_publishing(owner &arc.Arc[callroom.RoomCell]) {
	mut guard := owner.get().borrow_mut()
	if guard.data.live_kit.len == 0 {
		drop_owned(guard)
		return
	}
	microphone := drain_local_tracks(mut guard.data.live_kit[0].microphone_tracks)
	screen := drain_local_tracks(mut guard.data.live_kit[0].screen_tracks)
	mut lag := []arc.Arc[callroom.Resource]{}
	mut ids := []string{}
	mut notify_count := 0
	if microphone.len > 0 && microphone[0].kind == .published {
		ids << microphone[0].publications[0].get().sid.clone()
		lag = drain_media_arcs(mut guard.data.live_kit[0].input_lag)
		notify_count++
	}
	if screen.len > 0 && screen[0].kind == .published {
		ids << screen[0].publications[0].get().sid.clone()
		notify_count++
	}
	room := guard.data.live_kit[0].room.clone()
	drop_owned(guard)
	drop_owned(lag)
	for _ in 0 .. notify_count { owner.get().host.notify(owner.get().entity_id) }
	drop_owned(microphone)
	drop_owned(screen)
	participant := owner.get().host.local_live_participant(&room)
	drop_owned(room)
	owner.get().host.detach(schedule_free(JobData{ kind: .unpublish, native_kind: .unpublish_track, resources: [participant], ids: ids, continue_on_error: true }, &owner.get().host))
}
