// vtest vflags: -ownership -enable-globals -nocache -no-parallel
// SPDX-License-Identifier: GPL-3.0-or-later
module bedrock

__global (
	bedrock_native_releases int
	bedrock_native_cancels  int
)

fn track_native(action NativeAction, _ u64) {
	match action {
		.release_services { bedrock_native_releases++ }
		.cancel_task { bedrock_native_cancels++ }
		.unsubscribe_settings {}
	}
}

fn make_expired_state() WeakState {
	provider := new_provider_with_cache(Settings{}, NativeServices{ id: 1, lifecycle: track_native }, map[string]string{}, 'cache')
	return provider.state.downgrade()
}

fn make_retained_view() (ConfigurationView, WeakState) {
	provider := new_provider_with_cache(Settings{ authentication_method: .automatic }, NativeServices{ id: 2, lifecycle: track_native }, map[string]string{}, 'cache')
	weak := provider.state.downgrade()
	view := provider.settings_view(0)
	return view, weak
}

fn scope_retained_view() WeakState {
	mut view, weak := make_retained_view()
	assert state_is_alive(&weak)
	view.render()
	return weak
}

fn make_pending_stream() (CompletionRequest, WeakState, TaskTicket) {
	provider := new_provider_with_cache(Settings{ authentication_method: .automatic }, NativeServices{ id: 3, lifecycle: track_native }, map[string]string{}, 'cache')
	provider.authenticate(0)
	model := ConverseModel{ id: 'm', request_id: 'm', display_name: 'Model' }
	stream := provider.stream_converse_completion(&model, LanguageModelRequest{}, CompletionAdapters{}, 0) or { panic(err) }
	return stream, provider.state.downgrade(), stream.ticket()
}

fn scope_stream() (WeakState, TaskTicket) {
	stream, weak, ticket := make_pending_stream()
	assert stream.stage == .waiting_auth
	assert state_is_alive(&weak)
	assert ticket.is_alive()
	return weak, ticket
}

fn test_shared_state_release_and_weak_non_resurrection() {
	bedrock_native_releases = 0
	bedrock_native_cancels = 0
	weak := make_expired_state()
	assert !state_is_alive(&weak)
	assert bedrock_native_releases == 1
	assert bedrock_native_cancels == 1
}

fn test_configuration_view_retains_state_until_drop() {
	bedrock_native_releases = 0
	bedrock_native_cancels = 0
	weak := scope_retained_view()
	assert !state_is_alive(&weak)
	assert bedrock_native_releases == 1
	assert bedrock_native_cancels == 4
}

fn test_dropped_completion_cancels_auth_and_native_work() {
	bedrock_native_releases = 0
	bedrock_native_cancels = 0
	weak, ticket := scope_stream()
	assert !state_is_alive(&weak)
	assert !ticket.is_alive()
	assert bedrock_native_releases == 1
	// Settings observer, catalog loop, listing task/auth, request auth, stream.
	assert bedrock_native_cancels == 6
}

fn state_is_alive(weak &WeakState) bool {
	if mut owner := weak.upgrade() {
		owner.inner.drop()
		return true
	}
	return false
}

fn completed_auth_scope() {
	provider := new_provider_with_cache(Settings{ authentication_method: .automatic }, NativeServices{ id: 4, lifecycle: track_native }, map[string]string{}, 'cache')
	provider.authenticate(0)
	resolution := provider.resolve_request_auth(0)
	assert provider.state.complete_request_auth(resolution.ticket.id, RequestAuth{ credentials: Credentials{ access_key_id: 'a', secret_access_key: 's', expiry: 1000 } }, none, 1)
	assert provider.state.request_auth_result(resolution.ticket.id).ready
}

fn test_completed_credential_task_releases_native_owner() {
	bedrock_native_releases = 0
	bedrock_native_cancels = 0
	completed_auth_scope()
	assert bedrock_native_releases == 1
	assert bedrock_native_cancels == 4
}

fn timed_out_auth_scope() {
	provider := new_provider_with_cache(Settings{ authentication_method: .automatic }, NativeServices{ id: 5, lifecycle: track_native }, map[string]string{}, 'cache')
	provider.authenticate(0)
	resolution := provider.resolve_request_auth(0)
	provider.state.tick(5)
	assert provider.state.request_auth_result(resolution.ticket.id).error != none
}

fn test_auth_timeout_cancels_native_resolver() {
	bedrock_native_releases = 0
	bedrock_native_cancels = 0
	timed_out_auth_scope()
	assert bedrock_native_releases == 1
	assert bedrock_native_cancels == 4
}
