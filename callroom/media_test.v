module callroom

import sync.arc

struct MediaQueued implements Owned {
	token u64
mut:
	jobs []Job
}

struct MediaFuture implements Owned {
	token   u64
	request NativeRequest
}

struct MediaFixture {
mut:
	entities          []arc.Arc[callroom.Resource]
	publications      []arc.Arc[callroom.Publication]
	users             []arc.Arc[callroom.User]
	room              []arc.Weak[callroom.RoomCell]
	queued            []MediaQueued
	detached          []Task
	futures           []MediaFuture
	trace             []string
	next_task         u64 = 2000
	next_future       u64 = 3000
	next_stream       u64 = 1000
	publish_error     bool
	unpublish_failure string
	wayland_closed    bool
	wayland_error     bool
	reenter_mute      bool
}

__global (
	media_fixture  MediaFixture
	media_created  [4096]int
	media_released [4096]int
)

fn media_release(id u64) {
	media_released[int(id)]++
	if id >= 3000 {
		for i := 0; i < media_fixture.futures.len; i++ {
			if media_fixture.futures[i].token == id {
				media_fixture.futures.delete(i)
				return
			}
		}
	} else if id >= 2000 {
		for i := 0; i < media_fixture.queued.len; i++ {
			if media_fixture.queued[i].token == id {
				media_fixture.queued.delete(i)
				return
			}
		}
	}
}

fn media_resource(id u64) Resource {
	media_created[int(id)]++
	return Resource{ id: id, release: media_release }
}

fn media_entity(index int) arc.Arc[callroom.Resource] {
	return media_fixture.entities[index].clone()
}

fn media_publication(index int) arc.Arc[callroom.Publication] {
	return media_fixture.publications[index].clone()
}

fn media_take_queue() MediaQueued {
	media_fixture.queued.reverse_in_place()
	item := media_fixture.queued.pop()
	media_fixture.queued.reverse_in_place()
	return item
}

fn media_run_one() {
	mut entry := media_take_queue()
	job := media_take_queued_job(mut entry)
	run_job(job)
	drop_owned(entry)
}

fn media_take_queued_job(mut entry MediaQueued) Job { return entry.jobs.pop() }

fn media_drain() {
	mut limit := 0
	for media_fixture.queued.len > 0 {
		media_run_one()
		limit++
		assert limit < 100
	}
}

fn media_cleanup() {
	for media_fixture.queued.len > 0 {
		entry := media_take_queue()
		drop_owned(entry)
	}
	media_fixture.detached = []Task{}
	media_fixture.futures = []MediaFuture{}
	media_fixture.room = []arc.Weak[callroom.RoomCell]{}
	media_fixture.users = []arc.Arc[callroom.User]{}
	media_fixture.publications = []arc.Arc[callroom.Publication]{}
	media_fixture.entities = []arc.Arc[callroom.Resource]{}
	media_fixture.trace = []string{}
}

fn media_finish() {
	media_cleanup()
	for id in 0 .. media_created.len {
		assert media_created[id] == media_released[id], 'native ${id}: created ${media_created[id]}, released ${media_released[id]}'
	}
}

fn media_reset() {
	media_cleanup()
	media_fixture.next_task = 2000
	media_fixture.next_future = 3000
	media_fixture.next_stream = 1000
	media_fixture.publish_error = false
	media_fixture.unpublish_failure = ''
	media_fixture.wayland_closed = false
	media_fixture.wayland_error = false
	media_fixture.reenter_mute = false
	media_created = [4096]int{}
	media_released = [4096]int{}
	for i in 0 .. 32 { media_fixture.entities << arc.new(media_resource(u64(i))) }
	media_fixture.publications << arc.new(Publication{ native: media_resource(60), sid: 'mic', is_audio: true })
	media_fixture.publications << arc.new(Publication{ native: media_resource(61), sid: 'screen' })
	media_fixture.publications << arc.new(Publication{ native: media_resource(62), sid: 'remote-audio', is_audio: true })
	media_fixture.publications << arc.new(Publication{ native: media_resource(63), sid: 'remote-video' })
	media_fixture.users << arc.new(User{ legacy_id: 7, name: 'Alice', native: media_resource(64) })
}

fn media_enqueue(job Job) !Resource {
	token := media_fixture.next_task
	media_fixture.next_task++
	media_fixture.queued << MediaQueued{ token: token, jobs: [job] }
	return media_resource(token)
}

fn media_detach(task Task) { media_fixture.detached << task }

fn media_wait() ! {
	if media_fixture.queued.len > 0 {
		media_run_one()
		return
	}
	return error('fixture has no pending I/O')
}

fn media_begin(request NativeRequest) !Resource {
	token := media_fixture.next_future
	media_fixture.next_future++
	media_fixture.futures << MediaFuture{ token: token, request: request }
	return media_resource(token)
}

fn media_poll(future &Resource) !NativePoll {
	mut index := -1
	for i := 0; i < media_fixture.futures.len; i++ {
		if media_fixture.futures[i].token == future.id {
			index = i
			break
		}
	}
	assert index >= 0
	request := &media_fixture.futures[index].request
	match request.kind {
		.publish_microphone, .publish_screen, .publish_wayland {
			media_fixture.trace << 'publish:${request.kind}:${request.user_name}:${request.is_staff}'
			if media_fixture.publish_error { return error('publish failed') }
			id := media_fixture.next_stream
			media_fixture.next_stream++
			publication := media_publication(if request.kind == .publish_microphone { 0 } else { 1 })
			return NativePoll{
				ready:        true
				publications: [PublicationResult{
					publication: publication
					streams:     [media_resource(id)]
					input_lag:   if request.kind == .publish_microphone {
						[media_entity(4)]
					} else {
						[]arc.Arc[callroom.Resource]{}
					}
					failures:    if request.kind == .publish_wayland {
						[media_resource(1500)]
					} else {
						[]Resource{}
					}
				}]
			}
		}
		.unpublish_local, .unpublish_track {
			media_fixture.trace << 'unpublish:${request.kind}:${request.sid}'
			if request.sid == media_fixture.unpublish_failure {
				return error('unpublish failed: ${request.sid}')
			}
			return NativePoll{ ready: true }
		}
		else { return NativePoll{ ready: true } }
	}
}

fn media_notify(_ u64) { media_fixture.trace << 'notify' }

fn media_emit(_ u64, event Event) {
	media_fixture.trace << 'emit:${event.kind}'
	drop_owned(event)
}

fn media_sound(sound Sound) { media_fixture.trace << 'sound:${sound}' }

fn media_log(message &string) { media_fixture.trace << 'log:${*message}' }

fn media_staff() bool { return true }

fn media_user(_ &arc.Arc[callroom.Resource]) ?arc.Arc[callroom.User] {
	return media_fixture.users[0].clone()
}

fn media_participant(_ &arc.Arc[callroom.Resource]) arc.Arc[callroom.Resource] {
	return media_entity(3)
}

fn media_remote(_ &arc.Arc[callroom.Resource]) []LiveParticipant {
	return [LiveParticipant{
		native:       media_entity(5)
		identity:     'remote'
		publications: [
			PublicationState{ publication: media_publication(2) },
			PublicationState{ publication: media_publication(3) },
		]
	}]
}

fn media_enabled(publication &arc.Arc[callroom.Publication], enabled bool) {
	media_fixture.trace << 'enabled:${publication.get().sid}:${enabled}'
}

fn media_mute(publication &arc.Arc[callroom.Publication], muted bool) {
	media_fixture.trace << 'muted:${publication.get().sid}:${muted}'
	if media_fixture.reenter_mute && media_fixture.room.len > 0 {
		if owner := media_fixture.room[0].upgrade() {
			_ = is_muted(&owner)
			drop_owned(owner)
		}
	}
}

fn media_tokio() Resource { return media_resource(1600) }

fn media_metadata(_ &Resource) ?u64 { return u64(777) }

fn media_lag(_ &arc.Arc[callroom.Resource]) u64 { return 123 }

fn media_failure(_ &Resource) !StatusPoll {
	if media_fixture.wayland_error { return error('capture sender dropped') }
	return StatusPoll{ ready: !media_fixture.wayland_closed, closed: media_fixture.wayland_closed }
}

fn media_host() Host {
	return Host{ enqueue: media_enqueue, detach: media_detach, wait_io: media_wait, begin: media_begin, poll: media_poll, notify: media_notify, emit: media_emit, sound: media_sound, log: media_log, is_staff: media_staff, current_user: media_user, local_live_participant: media_participant, remote_live_participants: media_remote, publication_enabled: media_enabled, publication_mute: media_mute, tokio_handle: media_tokio, screen_metadata_id: media_metadata, input_lag_relaxed: media_lag, wayland_failure: media_failure }
}

fn media_owner(status RoomStatus, live bool, role Role) arc.Arc[callroom.RoomCell] {
	host := media_host()
	mut kits := []LiveKitRoom{}
	if live { kits << LiveKitRoom{ room: media_entity(2) } }
	owner := arc.new(RoomCell{ entity_id: 99, host: host, states: [RoomData{ id: 33, status: status, client: media_entity(0), users: media_entity(1), local: LocalParticipant{ role: role }, live_kit: kits }] })
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	media_fixture.room = [owner.downgrade()]
	return owner
}

fn media_close(owner arc.Arc[callroom.RoomCell]) {
	mut guard := owner.get().borrow_mut()
	guard.data.status = .offline
	drop_owned(guard)
	drop_owned(owner)
}

fn media_assert_task(task &Task, message string) {
	result := task.poll()
	if message.len == 0 {
		assert result.done && result.errors.len == 0, 'expected success; done=${result.done}, canceled=${result.cancelled}, error=${media_error(&result)}, trace=${media_fixture.trace}'
	} else {
		assert result.done && result.errors.len == 1 && result.errors[0].get().message == message, 'expected ${message}; done=${result.done}, canceled=${result.cancelled}, error=${media_error(&result)}, trace=${media_fixture.trace}'
	}
	drop_owned(result)
}

fn media_install_tracks(owner &arc.Arc[callroom.RoomCell]) {
	mut guard := owner.get().borrow_mut()
	guard.data.live_kit[0].microphone_tracks << LocalTrack{ kind: .published, publications: [media_publication(0)], streams: [media_resource(1700)] }
	guard.data.live_kit[0].screen_tracks << LocalTrack{ kind: .published, publications: [media_publication(1)], streams: [media_resource(1701)] }
	guard.data.live_kit[0].input_lag << media_entity(4)
	drop_owned(guard)
}

fn media_clear_trace() { media_fixture.trace = []string{} }

fn test_media_predicates_roles_and_immediate_errors() {
	media_reset()
	absent := media_owner(.online, false, .guest)
	assert !is_sharing_screen(&absent) && shared_screen_id(&absent) == none
	assert !is_muted(&absent) && !muted_by_user(&absent) && !is_speaking(&absent) && is_deafened(&absent) == none
	assert !can_use_microphone(&absent) && !can_share_projects(&absent)
	missing := share_microphone(&absent)
	media_assert_task(&missing, 'live-kit was not initialized')
	drop_owned(missing)
	media_close(absent)
	offline := media_owner(.offline, true, .member)
	failed := share_microphone(&offline)
	media_assert_task(&failed, 'room is offline')
	drop_owned(failed)
	media_close(offline)
	owner := media_owner(.online, true, .admin)
	for role in [Role.admin, .member, .talker, .guest, .banned] {
		{
			mut guard := owner.get().borrow_mut()
			guard.data.local.role = role
			drop_owned(guard)
		}
		assert can_use_microphone(&owner) == (role in [.admin, .member, .talker])
		assert can_share_projects(&owner) == (role in [.admin, .member])
	}
	assert is_muted(&owner) && is_deafened(&owner) == ?bool(false)
	source := media_entity(6)
	task := share_screen(&owner, source.clone())
	assert is_sharing_screen(&owner) && shared_screen_id(&owner) == none
	assert source.strong_count() == 3
	duplicate := share_screen(&owner, source.clone())
	media_assert_task(&duplicate, 'screen was already shared')
	assert source.strong_count() == 3
	drop_owned(duplicate)
	drop_owned(task)
	assert source.strong_count() == 2 && media_fixture.queued.len == 0
	drop_owned(source)
	media_close(owner)
	assert media_fixture.entities[2].strong_count() == 1
	media_finish()
}

fn test_media_microphone_publish_muting_and_capture_cleanup() {
	media_reset()
	owner := media_owner(.online, true, .member)
	{
		mut guard := owner.get().borrow_mut()
		guard.data.live_kit[0].muted_by_user = true
		drop_owned(guard)
	}
	media_fixture.reenter_mute = true
	task := share_microphone(&owner)
	assert media_fixture.users[0].strong_count() == 1
	media_run_one()
	media_assert_task(&task, '')
	assert media_fixture.trace == ['notify', 'publish:publish_microphone:Alice:true', 'muted:mic:true',
		'notify']
	assert input_lag(&owner) == ?u64(u64(123))
	assert media_fixture.publications[0].strong_count() == 2 && media_fixture.entities[4].strong_count() == 2
	assert media_created[1000] == 1 && media_released[1000] == 0
	drop_owned(task)
	media_close(owner)
	assert media_released[1000] == 1 && media_fixture.publications[0].strong_count() == 1 && media_fixture.entities[4].strong_count() == 1
	assert media_fixture.entities[2].strong_count() == 1
	media_finish()
}

fn test_media_microphone_failure_and_canceled_success_unpublish() {
	media_reset()
	owner := media_owner(.online, true, .member)
	media_fixture.publish_error = true
	failed := share_microphone(&owner)
	media_run_one()
	media_assert_task(&failed, 'publish failed')
	assert is_muted(&owner)
	drop_owned(failed)
	media_fixture.publish_error = false
	old := share_microphone(&owner)
	newer := share_microphone(&owner)
	media_clear_trace()
	media_run_one()
	media_assert_task(&old, '')
	assert media_fixture.publications[0].strong_count() == 2
	assert media_released[1000] == 1
	assert !('notify' in media_fixture.trace)
	// Drop the replacement publication task to isolate the canceled old result.
	drop_owned(newer)
	media_drain()
	assert 'unpublish:unpublish_local:mic' in media_fixture.trace
	assert media_fixture.publications[0].strong_count() == 1
	drop_owned(old)
	// A stale failure is ignored and leaves the replacement pending state alone.
	media_fixture.publish_error = true
	stale := share_microphone(&owner)
	replacement := share_microphone(&owner)
	media_clear_trace()
	media_run_one()
	media_assert_task(&stale, '')
	assert media_fixture.trace == ['publish:publish_microphone:Alice:true']
	drop_owned(replacement)
	drop_owned(stale)
	media_close(owner)
	media_finish()
}

fn test_media_screen_success_pending_cancel_and_canceled_sound_order() {
	media_reset()
	owner := media_owner(.online, true, .member)
	source := media_entity(6)
	task := share_screen(&owner, source.clone())
	media_run_one()
	media_assert_task(&task, '')
	assert shared_screen_id(&owner) == ?u64(u64(777))
	assert media_fixture.trace == ['notify', 'publish:publish_screen::false',
		'emit:local_screen_share_started', 'notify', 'sound:start_screenshare']
	media_clear_trace()
	unshare_screen(&owner, true) or { panic(err) }
	assert !is_sharing_screen(&owner) && media_released[1000] == 1
	assert media_fixture.trace == ['emit:local_screen_share_stopped', 'notify', 'sound:stop_screenshare']
	media_drain()
	assert 'unpublish:unpublish_track:screen' in media_fixture.trace
	drop_owned(task)
	canceled := share_screen(&owner, source.clone())
	media_clear_trace()
	unshare_screen(&owner, true) or { panic(err) }
	assert media_fixture.trace == ['notify']
	media_clear_trace()
	media_run_one()
	media_assert_task(&canceled, '')
	assert media_fixture.trace == ['publish:publish_screen::false', 'sound:start_screenshare']
	assert media_fixture.publications[1].strong_count() == 2 && media_released[1001] == 1
	media_drain()
	assert media_fixture.publications[1].strong_count() == 1
	drop_owned(canceled)
	assert source.strong_count() == 2
	drop_owned(source)
	media_close(owner)
	media_finish()
}

fn test_media_wayland_failure_watcher_and_closed_receiver() {
	media_reset()
	owner := media_owner(.online, true, .member)
	task := share_screen_wayland(&owner)
	media_run_one()
	media_assert_task(&task, '')
	assert is_sharing_screen(&owner)
	assert !('emit:local_screen_share_started' in media_fixture.trace)
	assert 'sound:start_screenshare' in media_fixture.trace
	assert media_released[1500] == 0
	media_clear_trace()
	media_run_one()
	assert !is_sharing_screen(&owner)
	assert 'log:Wayland capture died, auto-unsharing screen' in media_fixture.trace
	assert 'emit:local_screen_share_stopped' in media_fixture.trace
	assert !('sound:stop_screenshare' in media_fixture.trace)
	media_drain()
	assert media_released[1500] == 1 && media_released[1000] == 1
	drop_owned(task)
	media_fixture.wayland_closed = true
	second := share_screen_wayland(&owner)
	media_run_one()
	media_clear_trace()
	media_run_one()
	assert is_sharing_screen(&owner) && media_fixture.trace.len == 0
	assert media_released[1500] == 2
	unshare_screen(&owner, false) or { panic(err) }
	media_drain()
	drop_owned(second)
	media_close(owner)
	media_finish()
}

fn test_media_mute_deafen_audio_only_and_explicit_mute_rules() {
	media_reset()
	owner := media_owner(.online, true, .member)
	media_install_tracks(&owner)
	media_fixture.reenter_mute = true
	toggle_deafen(&owner)
	assert is_deafened(&owner) == ?bool(true) && is_muted(&owner) && !muted_by_user(&owner)
	assert media_fixture.trace == ['notify', 'enabled:remote-audio:false', 'notify', 'sound:mute',
		'muted:mic:true']
	assert media_created[1600] == 1 && media_released[1600] == 1
	media_clear_trace()
	toggle_mute(&owner)
	assert is_deafened(&owner) == ?bool(false) && !is_muted(&owner)
	assert media_fixture.trace == ['notify', 'sound:unmute', 'muted:mic:false', 'notify',
		'enabled:remote-audio:true']
	media_clear_trace()
	toggle_mute(&owner)
	assert muted_by_user(&owner)
	media_clear_trace()
	toggle_deafen(&owner)
	assert media_fixture.trace == ['notify', 'enabled:remote-audio:false']
	media_clear_trace()
	toggle_deafen(&owner)
	assert media_fixture.trace == ['notify', 'enabled:remote-audio:true'] && is_muted(&owner)
	media_close(owner)
	assert media_released[1700] == 1 && media_released[1701] == 1
	media_finish()
}

fn test_media_stop_publishing_drains_tracks_logs_errors_and_keeps_pending_lag() {
	media_reset()
	owner := media_owner(.online, true, .member)
	media_install_tracks(&owner)
	media_fixture.unpublish_failure = 'mic'
	stop_publishing(&owner)
	assert !is_sharing_screen(&owner) && is_muted(&owner) && input_lag(&owner) == none
	assert media_fixture.trace == ['notify', 'notify']
	assert media_released[1700] == 1 && media_released[1701] == 1
	assert media_fixture.publications[0].strong_count() == 1 && media_fixture.publications[1].strong_count() == 1
	media_drain()
	assert media_fixture.trace == ['notify', 'notify', 'unpublish:unpublish_track:mic',
		'log:unpublish failed: mic', 'unpublish:unpublish_track:screen']
	{
		mut guard := owner.get().borrow_mut()
		guard.data.live_kit[0].microphone_tracks << LocalTrack{ kind: .pending, publish_id: 90 }
		guard.data.live_kit[0].screen_tracks << LocalTrack{ kind: .pending, publish_id: 91 }
		guard.data.live_kit[0].input_lag << media_entity(4)
		drop_owned(guard)
	}
	media_clear_trace()
	stop_publishing(&owner)
	assert media_fixture.trace.len == 0 && input_lag(&owner) == ?u64(u64(123))
	assert media_fixture.queued.len == 1
	media_drain()
	assert media_fixture.trace.len == 0
	media_close(owner)
	assert media_fixture.entities[4].strong_count() == 1
	media_finish()
}

fn media_error(result &TaskResult) string {
	if result.errors.len > 0 { return result.errors[0].get().message.clone() }
	return '<none>'
}
