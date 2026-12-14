// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverstore

import modules.agent.contextserveroauth as oauth
import sync.arc

pub fn authenticate_server(owner &arc.Arc[contextserverstore.StoreCell], id &string) ! {
	schedule_authentication(owner, id, '', false)!
}

pub fn submit_client_secret(owner &arc.Arc[contextserverstore.StoreCell], id &string, secret string) ! {
	schedule_authentication(owner, id, secret, true)!
}

fn schedule_authentication(owner &arc.Arc[contextserverstore.StoreCell], id &string, secret string, submit bool) ! {
	global_timeout := timeout_for_server(owner, id)
	guard := owner.get().borrow_mut()
	index := server_index(guard.data, id)
	if index < 0 {
		drop_owned(guard)
		return error('Context server not found')
	}
	expected := if submit { StatusKind.client_secret_required } else { StatusKind.auth_required }
	if guard.data.servers[index].kind != expected {
		drop_owned(guard)
		return error(if submit {
			'Server is not in ClientSecretRequired state'
		} else {
			'Server is not in AuthRequired state'
		})
	}
	if submit && guard.data.servers[index].configuration.get().kind != .http {
		drop_owned(guard)
		return error('OAuth only supported for HTTP servers')
	}
	server := guard.data.servers[index].server.clone()
	configuration := guard.data.servers[index].configuration.clone()
	discovery := guard.data.servers[index].discovery[0].clone()
	drop_owned(guard)
	task := schedule(owner, JobData{ kind: if submit {
		JobKind.submit_secret
	} else {
		JobKind.authenticate
	}, id: id.clone(), secret: secret, global_timeout: global_timeout, servers: [server.clone()], configurations: [configuration.clone()], discoveries: [discovery] })!
	update_server_state(owner, ServerState{ id: id.clone(), kind: .authenticating, server: server, configuration: configuration, tasks: [task] })
}

fn (job &Job) secret_required_state(message ?string) ServerState {
	mut errors := []arc.Arc[contextserverstore.Text]{}
	if value := message { errors << arc.new(Text{ value: value }) }
	return ServerState{ id: job.data.get().id.clone(), kind: .client_secret_required, server: job.data.get().servers[0].clone(), configuration: job.data.get().configurations[0].clone(), discovery: [job.data.get().discoveries[0].clone()], errors: errors }
}

fn (job &Job) authenticate() ! {
	configuration := job.data.get().configurations[0].get()
	if job.data.get().kind == .authenticate && configuration.kind == .http {
		if client := configuration.oauth {
			if client.client_secret == none {
				credentials := job.host.credentials()
				mut has_secret := false
				if secret := load_client_secret(&credentials, &configuration.url, &job.host) {
					has_secret = secret.present
				}
				drop_owned(credentials)
				job.checkpoint()!
				if !has_secret {
					job.publish(job.secret_required_state(none))!
					return
				}
			}
		}
	}
	if job.data.get().kind == .submit_secret && job.data.get().secret != '' {
		// Empty means public client / skip and is deliberately not stored.
		credentials := job.host.credentials()
		store_client_secret(&credentials, &configuration.url, &job.data.get().secret, &job.host) or { job.host.log_message('${job.data.get().id} failed to store client secret in keychain: ${err.msg()}') }
		drop_owned(credentials)
		job.checkpoint()!
	}
	job.run_oauth_flow() or {
		job.checkpoint()!
		job.host.log_message('${job.data.get().id} OAuth authentication failed: ${err.msg()}')
		mut bad_credentials := false
		if err is FlowError { bad_credentials = err.oauth_error == 'unauthorized_client' }
		if err is oauth.OAuthTokenError { bad_credentials = err.error == 'unauthorized_client' }
		if job.data.get().kind == .submit_secret && bad_credentials {
			credentials := job.host.credentials()
			clear_client_secret(&credentials, &configuration.url, &job.host) or { job.host.log_message(err.msg()) }
			drop_owned(credentials)
			job.checkpoint()!
			job.publish(job.secret_required_state(err.msg()))!
		} else {
			job.publish(job.error_state(err.msg()))!
		}
	}
}

fn (job &Job) run_oauth_flow() ! {
	discovery := job.data.get().discoveries[0].get()
	configuration := job.data.get().configurations[0].get()
	resource := oauth.canonical_server_uri(&discovery.resource_metadata.resource)
	pkce := job.host.pkce()
	bytes := job.host.random_state()
	mut state := ''
	for byte in bytes { state += '${byte:02x}' }
	// The loopback listener's ephemeral port is part of the redirect URI.
	callback := job.host.start_callback() or { return error_context(err, 'Failed to start OAuth callback server') }
	defer { drop_owned(callback) }
	http := job.host.http_client()
	credentials := job.host.credentials()
	defer {
		drop_owned(http)
		drop_owned(credentials)
	}
	if configuration.kind != .http {
		return error('OAuth authentication only supported for HTTP servers')
	}
	registration := job.resolve_registration(configuration, discovery, &credentials, &http, &callback.redirect_uri)!
	job.checkpoint()!
	auth_url := oauth.build_authorization_url(&discovery.auth_server_metadata, &registration.client_id, &callback.redirect_uri, &discovery.scopes, &resource, &pkce, &state)
	job.host.open_url(&auth_url.serialized)
	mut callbacks := []oauth.OAuthCallback{}
	for callbacks.len == 0 {
		job.checkpoint()!
		poll := job.host.poll_callback(&callback.native) or { return error_context(err, 'OAuth callback server received an invalid request') }
		job.checkpoint()!
		if poll.ready { callbacks << poll.callback.clone() } else { job.host.wait_io()! }
		drop_owned(poll)
	}
	if callbacks[0].state != state {
		return error('OAuth state parameter mismatch (possible CSRF)')
	}
	tokens := job.host.exchange_code(http.get(), &discovery.auth_server_metadata, &callbacks[0].code, &registration.client_id, &callback.redirect_uri, &pkce.verifier, &resource, &registration.client_secret) or { return error_context(err, 'Failed to exchange authorization code for tokens') }
	job.checkpoint()!
	session := oauth.OAuthSession{ token_endpoint: discovery.auth_server_metadata.token_endpoint.clone(), resource: discovery.resource_metadata.resource.clone(), client_registration: registration, tokens: tokens }
	store_session(&credentials, &configuration.url, &session, &job.host) or { return error_context(err, 'Failed to persist OAuth session in keychain') }
	job.checkpoint()!
	provider := create_oauth_token_provider(job.target.clone(), &job.data.get().id, &configuration.url, session, http.clone(), credentials.clone(), &job.host)!
	job.checkpoint()!
	require_store(&job.target)!
	server := job.host.create_http(&job.data.get().id, HttpSpec{ http: http.clone(), url: configuration.url.serialized.clone(), headers: configuration.headers.clone(), timeout: bounded_timeout(configuration.timeout, job.data.get().global_timeout), providers: [provider] })!
	job.checkpoint()!
	owner := job.target_owner()!
	defer { drop_owned(owner) }
	job.control.get().finish()
	run_server(&owner, server, job.data.get().configurations[0].clone())!
}

fn (job &Job) resolve_registration(configuration &Configuration, discovery &oauth.OAuthDiscovery, credentials &arc.Arc[contextserverstore.Resource], http &arc.Arc[contextserverstore.Resource], redirect_uri &string) !oauth.OAuthClientRegistration {
	if client := configuration.oauth {
		mut secret := oauth.Text{}
		if value := client.client_secret {
			secret = oauth.some_text(value)
		} else {
			if loaded := load_client_secret(credentials, &configuration.url, &job.host) {
				secret = loaded
			}
		}
		return oauth.OAuthClientRegistration{ client_id: client.client_id.clone(), client_secret: secret }
	} else {
		return job.host.resolve_registration(http.get(), discovery, redirect_uri) or { return error_context(err, 'Failed to resolve OAuth client registration') }
	}
}
