// SPDX-License-Identifier: GPL-3.0-or-later
module contextserveroauth

pub fn parse_callback_query(host &Host, query &string) !OAuthCallback {
	core := host.core.get()
	// This is intentionally the sibling oauth_callback_server parser contract.
	// The original function delegates query validation to that module too.
	return core.api.parse_callback(core.id, query)
}

pub fn start_callback_server(host &Host) !CallbackFuture {
	core := host.core.get()
	binding := core.api.start_callback(core.id)!
	return CallbackFuture{host: host.clone(), id: binding.id, redirect_uri: binding.redirect_uri.clone()}
}

pub fn (mut future CallbackFuture) poll() !CallbackPoll {
	if future.finished { return error('OAuth callback future was already completed') }
	value := poll_callback(&future.host, future.id) or {
		future.finished = true
		release_callback(mut future)
		return err
	}
	if value.status == .pending { return CallbackPoll{} }
	future.finished = true
	release_callback(mut future)
	match value.status {
		.received { return CallbackPoll{ready: true, callback: value.callback.clone()} }
		.failed { return error(value.error_text.clone()) }
		.channel_closed { return error('OAuth callback server was shut down before receiving a response') }
		.pending { return CallbackPoll{} }
	}
}

fn poll_callback(host &Host, id u64) !NativeCallback {
	core := host.core.get()
	return core.api.poll_callback(core.id, id)
}

fn release_callback(mut future CallbackFuture) {
	if future.released { return }
	future.released = true
	core := future.host.core.get()
	core.api.stop_callback(core.id, future.id)
}

@[markused]
pub fn (mut future CallbackFuture) drop() {
	// Own the native receiver until completion or cancellation. The stop hook
	// drops that receiver exactly once, then releases its parent service lease.
	release_callback(mut future)
	future.redirect_uri = ''
	future.host.drop()
}
