module callcore
import sync.arc

fn test_one_at_a_time_cancels_previous_without_running_it() {
	mut serial := OneAtATime{}
	mut first := serial.spawn(fn () !Room { panic('cancelled operation must not run') })
	mut second := serial.spawn(fn () !Room { return Room{id: 3} })
	assert serial.running()
	assert (first.run() or { panic(err) }).room == none
	result := second.run() or { panic(err) }
	assert (result.room or { panic('missing room') }).id == 3
	assert !serial.running()
}
fn task_after_owner_drop() JoinTask {
	mut serial := OneAtATime{}
	return serial.spawn(fn () !Room { panic('dropped serial owner must cancel') })
}
fn test_one_at_a_time_owner_drop_cancels_future() {
	mut task := task_after_owner_drop()
	assert (task.run() or { panic(err) }).room == none
}
fn test_incoming_call_cancellation_and_decline() {
	mut call := init(arc.new(Client{services: Services{
		get_user: fn (id u64) !User { return User{id: id, name: 'user ${id}'} }
		decline_call: fn (id u64) ! { assert id == 9 }
	}}))
	call.handle_incoming_call(9, 1, [u64(2), 3], none) or { panic(err) }
	assert call.incoming_revision() == 1
	incoming := call.incoming() or { panic('missing call') }
	assert incoming.participants.len == 2
	call.handle_call_canceled(8)
	assert call.incoming() != none
	call.decline_incoming() or { panic(err) }
	assert call.incoming() == none
}
fn test_invite_creation_and_cleanup() {
	mut call := init(arc.new(Client{services: Services{
		create_room: fn (id u64, project ?u64) !Room { assert id == 12; assert project == ?u64(6); return Room{id: 44} }
		set_location: fn (id u64, _ ?u64) ! { assert id == 44 }
	}}))
	call.invite(12, u64(6)) or { panic(err) }
	assert call.room_id() == ?u64(44)
	assert call.pending_invites().len == 0
}
fn test_concurrent_invites_share_one_creation_and_wait_until_room_is_installed() {
	created := arc.new_atomic(0)
	observed := created.clone()
	mut call := init(arc.new(Client{services: Services{
		create_room: fn [created] (id u64, _ ?u64) !Room { assert id == 12; created.add(1); return Room{id: 77} }
		set_location: fn (id u64, _ ?u64) ! { assert id == 77 }
		share_project: fn (room u64, project u64) !u64 { assert room == 77; return project + 100 }
		call_user: fn (room u64, user u64, project ?u64) ! { assert room == 77; assert user in [u64(13), 14]; assert project == ?u64(user + 100) }
	}}))
	first := call.begin_invite(12, none) or { panic(err) }
	second := call.begin_invite(13, u64(13)) or { panic(err) }
	third := call.begin_invite(14, u64(14)) or { panic(err) }
	assert call.pending_invites().len == 3
	call.begin_invite(13, none) or { assert err.msg() == 'user was already invited' }
	first_result := first.resolve() or { panic(err) }
	assert !call.is_in_room()
	call.finish_invite(first_result) or { panic(err) }
	assert call.is_in_room()
	call.finish_invite(second.resolve() or { panic(err) }) or { panic(err) }
	call.finish_invite(third.resolve() or { panic(err) }) or { panic(err) }
	assert observed.load() == 1
	assert call.pending_invites().len == 0
}
fn test_shared_room_creation_error_reaches_all_waiters() {
	mut call := init(arc.new(Client{services: Services{
		create_room: fn (_ u64, _ ?u64) !Room { return error('network unavailable') }
	}}))
	owner_failure_task := call.begin_invite(12, none) or { panic(err) }
	waiter_failure_task := call.begin_invite(13, none) or { panic(err) }
	owner_failure_task_error := resolve_failure(owner_failure_task)
	assert owner_failure_task_error == 'network unavailable'
	call.finish_invite_failure(12, true, owner_failure_task_error)
	waiter_failure_task_error := resolve_failure(waiter_failure_task)
	assert waiter_failure_task_error == 'network unavailable'
	call.finish_invite_failure(13, false, waiter_failure_task_error)
	assert call.pending_invites().len == 0
	assert call.room_creation() == none
}
fn abandon_join_task(mut serial OneAtATime) {
	task := serial.spawn(fn () !Room { return Room{id: 1} })
	assert !task.finished
}
fn test_dropping_join_task_clears_running_state() {
	mut serial := OneAtATime{}
	abandon_join_task(mut serial)
	assert !serial.running()
}
fn test_room_diagnostics_retained_and_same_channel_short_circuit() {
	mut call := init(arc.new(Client{services: Services{
		set_location: fn (_ u64, _ ?u64) ! {}
		leave_room: fn (id u64) ! { assert id == 1 }
	}}))
	call.set_room(Room{id: 1, channel_id: 8, diagnostics: 'call trace'}) or { panic(err) }
	assert call.join_channel(8) or { false }
	call.hang_up() or { panic(err) }
	assert !call.is_in_room()
	assert call.call_diagnostics() or { '' } == 'call trace'
}
fn test_weak_project_location_does_not_keep_project_alive() {
	mut call := init(arc.new(Client{services: Services{}}))
	set_temporary_location(mut call)
	weak := call.location() or { panic('missing weak handle') }
	assert weak.upgrade() == none
}
fn test_screen_reuse_and_close_events() {
	mut call := init(arc.new(Client{services: Services{set_location: fn (_ u64, _ ?u64) ! {}}}))
	call.set_room(Room{id: 2, participants: [Participant{user: User{id: 3, name: 'peer'}, peer_id: 5, video_tracks: ['track']}]}) or { panic(err) }
	assert call.peer_ids_with_video_tracks() == [u64(5)]
	assert call.peer_id_for_user_in_room(3) == ?u64(5)
	mut screen := call.create_shared_screen(5, []) or { panic('missing screen') }
	screen.observe(&Event{kind: .remote_video_track_unsubscribed, track_sid: 'other'}, false, false)
	assert !screen.closed
	screen.observe(&Event{kind: .remote_video_track_unsubscribed, track_sid: 'track'}, false, false)
	assert screen.closed
}

fn set_temporary_location(mut call ActiveCall) {
	project := arc.new(Project{id: 7, name: 'work'})
	call.set_location(&project) or { panic(err) }
	assert project.strong_count() == 1
}

fn resolve_failure(task InviteTask) string {
	result := task.resolve() or { return err.msg() }
	_ = result
	return ''
}
