// SPDX-License-Identifier: GPL-3.0-or-later
module callroom

import sync.arc

// All room decisions and async continuations stay in this module. This table
// contains only APIs belonging to GPUI, RPC, projects, users, settings or LiveKit.
pub struct Host implements Copy {
pub:
	enqueue                   fn (Job) !Resource                                       = missing_enqueue
	detach                    fn (Task)                                                = missing_detach
	wait_io                   fn () !                                                  = missing_wait
	begin                     fn (NativeRequest) !Resource                             = missing_begin
	poll                      fn (&Resource) !NativePoll                               = missing_poll
	next_entity_id            fn () u64                                                = missing_id
	now_ms                    fn () u64                                                = missing_now
	client_user_id            fn (&arc.Arc[callroom.Resource]) ?u64                    = missing_user_id
	current_user              fn (&arc.Arc[callroom.Resource]) ?arc.Arc[callroom.User] = missing_current_user
	default_local_participant fn () LocalParticipant                       = missing_local
	subscribe                 fn (SubscriptionSpec) Resource               = missing_subscribe
	send                      fn (&arc.Arc[callroom.Resource], &Request) ! = missing_send
	notify                    fn (u64)        = missing_notify
	emit                      fn (u64, Event) = missing_emit
	sound                     fn (Sound)      = missing_sound
	log                       fn (&string)    = missing_log
	mute_on_join              fn () bool      = missing_mute_setting
	impersonating             fn () bool      = missing_impersonating
	is_staff                  fn () bool      = missing_staff
	project_snapshot          fn (&arc.Arc[callroom.Resource]) ProjectSnapshot = missing_project
	project_features          fn () []string = missing_features
	project_shared            fn (&arc.Arc[callroom.Resource], u64) !                   = missing_shared
	project_unshare           fn (&arc.Arc[callroom.Resource]) !                        = missing_unshare
	project_disconnect        fn (&arc.Arc[callroom.Resource])                          = missing_disconnect
	project_close             fn (&arc.Arc[callroom.Resource])                          = missing_close
	project_set_role          fn (&arc.Arc[callroom.Resource], Role)                    = missing_role
	project_reshared          fn (&arc.Arc[callroom.Resource], &ProjectResponse) !      = missing_reshared
	project_rejoined          fn (&arc.Arc[callroom.Resource], &ProjectResponse, u32) ! = missing_rejoined
	set_participant_indices   fn (&arc.Arc[callroom.Resource], &[]ParticipantIndex)     = missing_indices
	status_stream             fn (&arc.Arc[callroom.Resource]) Resource                 = missing_status_stream
	status_try_recv           fn (&Resource)                                              = missing_status_try
	status_current            fn (&Resource) ClientStatus                                 = missing_status_current
	status_next               fn (&Resource) !StatusPoll                                  = missing_status_next
	live_connected            fn (&arc.Arc[callroom.Resource]) bool                       = missing_connected
	live_name                 fn (&arc.Arc[callroom.Resource]) string                     = missing_live_name
	live_quality              fn (&arc.Arc[callroom.Resource]) ConnectionQuality          = missing_quality
	local_live_participant    fn (&arc.Arc[callroom.Resource]) arc.Arc[callroom.Resource] = missing_live_participant
	remote_live_participants  fn (&arc.Arc[callroom.Resource]) []LiveParticipant          = missing_live_participants
	event_next                fn (&Resource) !EventPoll = missing_events
	play_audio                fn (&arc.Arc[callroom.Resource], &arc.Arc[callroom.Resource]) !Resource = missing_audio
	publication_enabled       fn (&arc.Arc[callroom.Publication], bool) = missing_enabled
	publication_mute          fn (&arc.Arc[callroom.Publication], bool) = missing_mute
	tokio_handle              fn () Resource                                              = missing_tokio
	input_lag_relaxed         fn (&arc.Arc[callroom.Resource]) u64                        = missing_lag
	screen_metadata_id        fn (&Resource) ?u64                                         = missing_metadata
	wayland_failure           fn (&Resource) !StatusPoll                                  = missing_wayland_failure
	diagnostics               fn (arc.Weak[callroom.RoomCell]) arc.Arc[callroom.Resource] = missing_diagnostics
}

pub struct ParticipantIndex implements Copy {
pub:
	user_id u64
	index   u32
}

fn no_release(_ u64) {}

fn missing_enqueue(job Job) !Resource {
	drop_owned(job)
	return error('missing GPUI enqueue adapter')
}

fn missing_detach(_ Task) { panic('missing GPUI task detach adapter') }

fn missing_wait() ! { return error('missing executor wait adapter') }

fn missing_begin(request NativeRequest) !Resource {
	owner := arc.new(request)
	drop_owned(owner)
	return error('missing native async operation adapter')
}

fn missing_poll(_ &Resource) !NativePoll { return error('missing native future adapter') }

fn missing_id() u64 { panic('missing GPUI entity allocation adapter') }

fn missing_now() u64 { panic('missing monotonic executor clock') }

fn missing_user_id(_ &arc.Arc[callroom.Resource]) ?u64 { return none }

fn missing_current_user(_ &arc.Arc[callroom.Resource]) ?arc.Arc[callroom.User] { return none }

fn missing_local() LocalParticipant { panic('missing LocalParticipant::default adapter') }

fn missing_subscribe(_ SubscriptionSpec) Resource {
	panic('missing GPUI/client subscription adapter')
}

fn missing_send(_ &arc.Arc[callroom.Resource], _ &Request) ! {
	return error('missing RPC send adapter')
}

fn missing_notify(_ u64) { panic('missing GPUI notify adapter') }

fn missing_emit(_ u64, _ Event) { panic('missing GPUI event adapter') }

fn missing_sound(_ Sound) { panic('missing Audio::play_sound adapter') }

fn missing_log(_ &string) {}

fn missing_mute_setting() bool { panic('missing CallSettings adapter') }

fn missing_impersonating() bool { panic('missing IMPERSONATE_LOGIN adapter') }

fn missing_staff() bool { panic('missing feature-flags is_staff adapter') }

fn missing_project(_ &arc.Arc[callroom.Resource]) ProjectSnapshot {
	panic('missing Project read adapter')
}

fn missing_features() []string { panic('missing CURRENT_PROJECT_FEATURES adapter') }

fn missing_shared(_ &arc.Arc[callroom.Resource], _ u64) ! {
	return error('missing Project::shared adapter')
}

fn missing_unshare(_ &arc.Arc[callroom.Resource]) ! {
	return error('missing Project::unshare adapter')
}

fn missing_disconnect(_ &arc.Arc[callroom.Resource]) {
	panic('missing Project::disconnected_from_host adapter')
}

fn missing_close(_ &arc.Arc[callroom.Resource]) { panic('missing Project::close adapter') }

fn missing_role(_ &arc.Arc[callroom.Resource], _ Role) {
	panic('missing Project::set_role adapter')
}

fn missing_reshared(_ &arc.Arc[callroom.Resource], _ &ProjectResponse) ! {
	return error('missing Project::reshared adapter')
}

fn missing_rejoined(_ &arc.Arc[callroom.Resource], _ &ProjectResponse, _ u32) ! {
	return error('missing Project::rejoined adapter')
}

fn missing_indices(_ &arc.Arc[callroom.Resource], _ &[]ParticipantIndex) {
	panic('missing UserStore participant indices adapter')
}

fn missing_status_stream(_ &arc.Arc[callroom.Resource]) Resource {
	panic('missing client status watch adapter')
}

fn missing_status_try(_ &Resource) { panic('missing client status try_recv adapter') }

fn missing_status_current(_ &Resource) ClientStatus {
	panic('missing client status borrow adapter')
}

fn missing_status_next(_ &Resource) !StatusPoll {
	return error('missing client status next adapter')
}

fn missing_connected(_ &arc.Arc[callroom.Resource]) bool {
	panic('missing LiveKit connection-state adapter')
}

fn missing_live_name(_ &arc.Arc[callroom.Resource]) string {
	panic('missing LiveKit room name adapter')
}

fn missing_quality(_ &arc.Arc[callroom.Resource]) ConnectionQuality {
	panic('missing LiveKit connection-quality adapter')
}

fn missing_live_participant(_ &arc.Arc[callroom.Resource]) arc.Arc[callroom.Resource] {
	panic('missing LiveKit local participant adapter')
}

fn missing_live_participants(_ &arc.Arc[callroom.Resource]) []LiveParticipant {
	panic('missing LiveKit remote participants adapter')
}

fn missing_events(_ &Resource) !EventPoll { return error('missing LiveKit events adapter') }

fn missing_audio(_ &arc.Arc[callroom.Resource], _ &arc.Arc[callroom.Resource]) !Resource {
	return error('missing LiveKit audio playback adapter')
}

fn missing_enabled(_ &arc.Arc[callroom.Publication], _ bool) {
	panic('missing publication enable adapter')
}

fn missing_mute(_ &arc.Arc[callroom.Publication], _ bool) {
	panic('missing publication mute adapter')
}

fn missing_tokio() Resource { panic('missing Tokio::handle adapter') }

fn missing_lag(_ &arc.Arc[callroom.Resource]) u64 {
	panic('missing AtomicU64 relaxed-load adapter')
}

fn missing_metadata(_ &Resource) ?u64 { return none }

fn missing_wayland_failure(_ &Resource) !StatusPoll {
	return error('missing Wayland capture failure receiver adapter')
}

fn missing_diagnostics(_ arc.Weak[callroom.RoomCell]) arc.Arc[callroom.Resource] {
	panic('missing CallDiagnostics::new adapter')
}

fn (host &Host) log_message(message string) { host.log(&message) }
