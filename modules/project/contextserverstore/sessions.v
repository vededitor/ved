// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverstore

import modules.agent.contextserveroauth as oauth
import encoding.utf8
import sync.arc

pub fn keychain_key(server_url &oauth.Url) string {
	return 'mcp-oauth:${oauth.canonical_server_uri(server_url)}'
}

pub fn client_secret_keychain_key(server_url &oauth.Url) string {
	return 'mcp-oauth-client-secret:${oauth.canonical_server_uri(server_url)}'
}

pub fn store_session(credentials &arc.Arc[contextserverstore.Resource], server_url &oauth.Url, session &oauth.OAuthSession, host &Host) ! {
	key := keychain_key(server_url)
	json := host.encode_session(session)!
	bytes := json.bytes()
	username := 'mcp-oauth'
	host.write_credentials(credentials.get(), &key, &username, &bytes)!
}

pub fn load_session(credentials &arc.Arc[contextserverstore.Resource], server_url &oauth.Url, host &Host) !SessionOption {
	key := keychain_key(server_url)
	credential := host.read_credentials(credentials.get(), &key)!
	if credential.present {
		return SessionOption{ present: true, value: host.decode_session(&credential.value.password)! }
	}
	return SessionOption{}
}

pub fn clear_session(credentials &arc.Arc[contextserverstore.Resource], server_url &oauth.Url, host &Host) ! {
	key := keychain_key(server_url)
	host.delete_credentials(credentials.get(), &key)!
}

pub fn load_client_secret(credentials &arc.Arc[contextserverstore.Resource], server_url &oauth.Url, host &Host) !oauth.Text {
	key := client_secret_keychain_key(server_url)
	credential := host.read_credentials(credentials.get(), &key)!
	if credential.present {
		secret := credential.value.password.bytestr()
		if !utf8.validate_str(secret) { return error('client secret contains invalid UTF-8') }
		return oauth.some_text(secret)
	}
	return oauth.Text{}
}

pub fn store_client_secret(credentials &arc.Arc[contextserverstore.Resource], server_url &oauth.Url, secret &string, host &Host) ! {
	key := client_secret_keychain_key(server_url)
	username := 'mcp-oauth-client-secret'
	bytes := secret.bytes()
	host.write_credentials(credentials.get(), &key, &username, &bytes)!
}

pub fn clear_client_secret(credentials &arc.Arc[contextserverstore.Resource], server_url &oauth.Url, host &Host) ! {
	key := client_secret_keychain_key(server_url)
	host.delete_credentials(credentials.get(), &key)!
}

pub fn logout_server(owner &arc.Arc[contextserverstore.StoreCell], id &string) ! {
	configuration := configuration_for_server(owner, id) or { return error('Context server not found') }
	if configuration.get().kind != .http {
		return error('logout only applies to HTTP servers with OAuth')
	}
	stop_server(owner, id)!
	task := schedule(owner, JobData{ kind: .logout, id: id.clone(), configurations: [configuration] })!
	owner.get().host.detach(task)
}

fn (job &Job) error_state(message string) ServerState {
	return ServerState{ id: job.data.get().id.clone(), kind: .error, server: job.data.get().servers[0].clone(), configuration: job.data.get().configurations[0].clone(), errors: [arc.new(Text{ value: message })] }
}

fn (job &Job) resolve_start_failure(message string) !ServerState {
	job.checkpoint()!
	mut challenges := []oauth.WwwAuthenticate{}
	if challenge := job.host.auth_challenge(job.data.get().servers[0].get()) {
		challenges << challenge
	}
	// Read the transport challenge even when another startup failure wins the
	// race to become the reported error.
	if challenges.len == 0 {
		configuration := job.data.get().configurations[0].get()
		if configuration.kind != .http || configuration.has_static_auth_header() {
			job.host.log_message('${job.data.get().id} context server failed to start: ${message}')
			return job.error_state(message)
		}
		credentials := job.host.credentials()
		defer { drop_owned(credentials) }
		mut cached := false
		if session := load_session(&credentials, &configuration.url, &job.host) {
			cached = session.present
		}
		job.checkpoint()!
		if !cached {
			job.host.log_message('${job.data.get().id} context server failed to start: ${message}')
			return job.error_state(message)
		}
		job.host.log_message('${job.data.get().id} start failed with a cached OAuth session present; clearing it')
		clear_session(&credentials, &configuration.url, &job.host) or { job.host.log_message(err.msg()) }
		job.checkpoint()!
		challenges << oauth.WwwAuthenticate{}
	}
	challenge := challenges.pop()
	return job.resolve_auth_required(&challenge)!
}

fn (job &Job) resolve_auth_required(challenge &oauth.WwwAuthenticate) !ServerState {
	configuration := job.data.get().configurations[0].get()
	if configuration.has_static_auth_header() {
		job.host.log_message('${job.data.get().id} received 401 with a static Authorization header configured')
		return job.error_state('Server returned 401 Unauthorized. Check your configured Authorization header.')
	}
	if configuration.kind != .http {
		job.host.log_message('${job.data.get().id} got OAuth 401 on a non-HTTP transport')
		return job.error_state('Server returned 401 Unauthorized on a non-HTTP transport')
	}
	http := job.host.http_client()
	defer { drop_owned(http) }
	discovery := job.host.discover(http.get(), &configuration.url, challenge) or {
		job.checkpoint()!
		job.host.log_message('${job.data.get().id} OAuth discovery failed: ${err.msg()}')
		return job.error_state('OAuth discovery failed: ${err.msg()}')
	}
	job.checkpoint()!
	strategy := oauth.determine_registration_strategy(&discovery.auth_server_metadata)
	if strategy.kind == .unavailable && configuration.oauth == none {
		job.host.log_message('${job.data.get().id} authorization server supports neither CIMD nor DCR, and no pre-registered client_id is configured')
		return job.error_state('Authorization server supports neither CIMD nor DCR. Configure a pre-registered client_id in your settings under the "oauth" key.')
	}
	job.host.log_message('${job.data.get().id} requires OAuth authorization (auth server: ${discovery.auth_server_metadata.issuer.serialized})')
	return ServerState{ id: job.data.get().id.clone(), kind: .auth_required, server: job.data.get().servers[0].clone(), configuration: job.data.get().configurations[0].clone(), discovery: [arc.new(discovery)] }
}
