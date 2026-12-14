// SPDX-License-Identifier: GPL-3.0-or-later
module oauthcallback

pub fn start_oauth_callback_server(mut host Host) !StartedServer {
	config := default_config()
	return start_oauth_callback_server_with_config(&config, mut host)!
}

pub fn start_oauth_callback_server_with_config(config &OAuthCallbackServerConfig, mut host Host) !StartedServer {
	server := bind_callback_server(config, mut host)!
	port := server.port or { return error('server not bound to a TCP address') }
	redirect_uri := 'http://${config.host}:${port}${config.path}'
	mut channel := host.completion_channel()
	assert channel.sender.len == 1 && channel.receiver.len == 1
	sender := channel.sender.pop()
	receiver := channel.receiver.pop()
	host.spawn(CallbackTask{server: server, sender: sender, expected_path: config.path.clone()})
	return StartedServer{redirect_uri: redirect_uri, receiver: receiver}
}

// The executor consumes the task. Every exit closes the listener and sender,
// including receiver cancellation, timeout, I/O errors and response failures.
pub fn (task CallbackTask) run(mut host Host) {
	defer { drop_owned(task) }
	started_at := host.now_ms()
	for {
		if host.sender_is_cancelled(task.sender.id) { return }
		// Unsigned elapsed time stays valid across a clock counter rollover.
		elapsed := host.now_ms() - started_at
		if elapsed >= callback_timeout_ms { return }
		remaining := callback_timeout_ms - elapsed
		timeout := if remaining < 500 { remaining } else { u64(500) }
		mut received := host.recv_timeout(task.server.handle.id, timeout) or {
			host.send_completion(task.sender.id, CallbackCompletion{failure: 'OAuth callback server I/O error'})
			return
		}
		if received.requests.len > 0 {
			assert received.requests.len == 1
			mut request := received.requests.pop()
			defer { request.handle.drop() }
			raw_path := request.url.all_before('?')
			if raw_path == cancel_path {
				host.respond(request.handle.id, Response{status: 200, body: 'Cancelled', headers: [Header{'Content-Type', 'text/plain'}, Header{'Connection', 'close'}]}) or {
					message := 'Failed to send OAuth cancel response: ${err.msg()}'
					host.log_error(&message)
				}
				host.send_completion(task.sender.id, CallbackCompletion{failure: 'OAuth callback server was cancelled by another sign-in attempt'})
				return
			}
			mut completion := CallbackCompletion{}
			mut response := Response{}
			if params := handle_oauth_callback_request(&request, &task.expected_path, mut host) {
				completion = CallbackCompletion{params: params}
				title := 'Authorization Successful'
				message := 'You can close this tab and return to Zed.'
				response = Response{status: 200, body: oauth_callback_page(&title, &message, false), headers: callback_headers()}
			} else {
				failure := err.msg()
				message := 'OAuth callback error: ${failure}'
				host.log_error(&message)
				completion = CallbackCompletion{failure: failure}
				title := 'Authorization Failed'
				body := 'Something went wrong. Please try again from Zed.'
				response = Response{status: 400, body: oauth_callback_page(&title, &body, true), headers: callback_headers()}
			}
			host.respond(request.handle.id, response) or {
				message := 'Failed to send OAuth callback response: ${err.msg()}'
				host.log_error(&message)
			}
			host.send_completion(task.sender.id, completion)
			return
		}
	}
}

fn callback_headers() []Header { return [Header{'Content-Type', 'text/html'}, Header{'Keep-Alive', 'timeout=0,max=0'}] }

pub fn handle_oauth_callback_request(request &Request, expected_path &string, mut host Host) !OAuthCallbackParams {
	full_url := 'http://localhost${request.url}'
	url := host.parse_url(&full_url) or { return error('malformed callback request URL: ${err.msg()}') }
	if url.path != *expected_path { return error('unexpected path in OAuth callback: ${url.path}') }
	query := url.query or { return error('OAuth callback has no query string') }
	return parse_query(&query)!
}
