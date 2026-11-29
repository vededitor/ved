// SPDX-License-Identifier: GPL-3.0-or-later
module bedrock

import json2

pub fn aws_profile_name(auth ?Auth) ?string {
	if value := auth {
		if value.kind in [.named_profile, .single_sign_on] && value.profile_name.len > 0 {
			return value.profile_name.clone()
		}
	}
	return none
}

// Reserve order immediately. Dropping the caller's weak result ticket does not
// drop the state-owned operation or let a later keychain write overtake it.
fn (mut state State) queue_credential_operation(kind HostOperationKind, credentials ?Credentials, auth ?Auth, now i64) TaskTicket {
	task := state.task()
	ticket := task.ticket()
	state.credential_operations << CredentialOperation{ kind: kind, task: task, credentials: credentials, auth: auth, generation: state.auth_generation }
	if state.credential_operations.len == 1 { state.start_credential_operation(now) }
	return ticket
}

pub fn (mut state State) reset_auth(now i64) TaskTicket {
	state.change_auth(none, false, now)
	state.credential_delete_error = none
	return state.queue_credential_operation(.delete_credentials, none, none, now)
}

pub fn (mut state State) set_static_credentials(credentials Credentials, now i64) TaskTicket {
	auth := credentials.clone().into_auth()
	state.auth_generation++
	return state.queue_credential_operation(.write_credentials, credentials, auth, now)
}

pub fn (mut state State) authenticate(now i64) TaskTicket {
	if state.is_authenticated() { return TaskTicket{} }
	state.auth_generation++
	if auth := state.settings_auth() {
		state.change_auth(auth.clone(), false, now)
		return TaskTicket{}
	}
	return state.load_static_credentials(now)
}

pub fn (mut state State) load_static_credentials(now i64) TaskTicket {
	return state.queue_credential_operation(.read_credentials, none, none, now)
}

fn (state &State) environment_static_auth() ?Auth {
	// A present but empty bearer variable prevents trying IAM variables; the
	// keychain is then tried, matching the source's ordered if/else chain.
	if key := state.environment['ZED_BEDROCK_BEARER_TOKEN'] {
		if key.len > 0 { return Auth{ kind: .api_key, api_key: key.clone() } }
		return none
	}
	if access := state.environment['ZED_ACCESS_KEY_ID'] {
		if secret := state.environment['ZED_SECRET_ACCESS_KEY'] {
			if access.len > 0 && secret.len > 0 {
				mut token := ?string(none)
				if value := state.environment['ZED_SESSION_TOKEN'] {
					if value.len > 0 { token = value.clone() }
				}
				return Auth{ kind: .iam_credentials, access_key_id: access.clone(), secret_access_key: secret.clone(), session_token: token }
			}
		}
	}
	return none
}

fn (mut state State) start_credential_operation(now i64) {
	if state.credential_operations.len == 0 { return }
	op := &state.credential_operations[0]
	id := op.task.id
	kind := op.kind
	generation := op.generation
	if kind == .read_credentials {
		if auth := state.environment_static_auth() {
			if state.auth_generation == generation { state.change_auth(auth.clone(), true, now) }
			state.finish_credential_operation(id, '', now)
			return
		}
	}
	mut body := ''
	stored := clone_credentials_option(op.credentials)
	if credentials := stored {
		stored_value := StoredCredentials{
			access_key_id:     credentials.access_key_id.clone()
			secret_access_key: credentials.secret_access_key.clone()
			session_token:     credentials.session_token
			bearer_token:      credentials.bearer_token
		}
		body = json2.encode(&stored_value)
	}
	state.effects << HostOperation{ kind: kind, ticket: op.task.ticket(), path: amazon_aws_url, body: body, credentials: op.credentials }
}

fn (mut state State) finish_credential_operation(id u64, failure string, now i64) bool {
	if state.credential_operations.len == 0 || state.credential_operations[0].task.id != id {
		return false
	}
	state.credential_operations[0].task.finish()
	state.credential_results[id] = failure
	state.credential_operations.delete(0)
	state.start_credential_operation(now)
	return true
}

pub fn (mut state State) complete_credential_operation(id u64, credentials_json ?string, failure ?string, now i64) bool {
	if state.credential_operations.len == 0 || state.credential_operations[0].task.id != id {
		return false
	}
	kind := state.credential_operations[0].kind
	generation := state.credential_operations[0].generation
	auth := clone_auth_option(state.credential_operations[0].auth)
	mut error_text := failure or { '' }
	match kind {
		.delete_credentials {
			if error_text.len > 0 {
				state.credential_delete_error = 'Could not delete stored Bedrock credentials: ${error_text}'
				state.notifications++
			}
		}
		.write_credentials {
			if error_text.len == 0 {
				state.credential_delete_error = none
				if state.auth_generation == generation { state.change_auth(auth, false, now) }
			}
		}
		.read_credentials {
			// A newer sign-in/sign-out wins even when this keychain read failed.
			if state.auth_generation != generation {
				error_text = ''
			} else if error_text.len == 0 {
				if text := credentials_json {
					if credentials := json2.decode[Credentials](text) {
						if resolved := credentials.into_auth() {
							state.change_auth(resolved.clone(), false, now)
						} else {
							error_text = 'CredentialsNotFound'
						}
					} else {
						error_text = 'failed to parse credentials: ${err}'
					}
				} else {
					error_text = 'CredentialsNotFound'
				}
			}
		}
		else { error_text = 'invalid credential operation' }
	}
	return state.finish_credential_operation(id, error_text, now)
}

pub fn (state &State) credential_result(id u64) ?string {
	if id == 0 { return '' }
	if result := state.credential_results[id] { return result.clone() }
	return none
}

// Resolves owned explicit auth immediately. AWS's automatic/profile/SSO chain
// remains a pending typed native operation with the source's five-second limit.
pub fn resolve_request_auth(auth Auth, region string) ?RequestAuth {
	match auth.kind {
		.api_key { return RequestAuth{ is_api_key: true, api_key: auth.api_key.clone() } }
		.iam_credentials {
			return RequestAuth{ credentials: Credentials{ access_key_id: auth.access_key_id.clone(), secret_access_key: auth.secret_access_key.clone(), session_token: auth.session_token } }
		}
		.automatic, .named_profile, .single_sign_on { return none }
	}
}

pub fn (mut state State) resolve_cached_request_auth(environment &map[string]string, now i64) AuthResolution {
	auth := state.auth_copy() or { return AuthResolution{ ready: true, error: 'Amazon Bedrock is not authenticated' } }
	region := state.get_region()
	if auth.kind != .api_key {
		if token := environment_bearer_token(environment) {
			return AuthResolution{ ready: true, auth: RequestAuth{ is_api_key: true, api_key: token } }
		}
	}
	if cached := state.credentials_cache_copy() {
		if cached.auth == state.auth && cached.region == region {
			if expiry := cached.credentials.expiry {
				if expiry > now + credentials_expiry_margin {
					return AuthResolution{ ready: true, auth: RequestAuth{ credentials: cached.credentials.clone() } }
				}
			}
		}
	}
	if resolved := resolve_request_auth(auth.clone(), region.clone()) {
		return AuthResolution{ ready: true, auth: resolved }
	}
	task := state.task()
	ticket := task.ticket()
	id := task.id
	state.effects << HostOperation{ kind: .resolve_credentials, ticket: ticket.clone(), auth: auth.clone(), region: region.clone(), profile_name: aws_profile_name(auth.clone()), deadline: now + credentials_load_timeout }
	state.auth_resolutions[id] = CredentialResolution{ task: task, auth: auth.clone(), region: region, generation: state.auth_generation, deadline: now + credentials_load_timeout }
	return AuthResolution{ ticket: ticket }
}

pub fn (mut state State) complete_request_auth(id u64, request_auth ?RequestAuth, failure ?string, now i64) bool {
	mut entry := state.auth_resolutions[id] or { return false }
	auth := entry.auth.clone()
	region := entry.region.clone()
	generation := entry.generation
	ticket := entry.task.ticket()
	entry.task.finish()
	entry.task.drop()
	state.auth_resolutions.delete(id)
	mut error_text := failure
	if request_auth == none && error_text == none {
		error_text = 'AWS credential resolution returned no credentials'
	}
	if request := request_auth {
		if !request.is_api_key && request.credentials.expiry != none && state.auth_generation == generation && state.get_region() == region {
			state.expiring_credentials = ExpiringCredentials{ auth: auth, region: region, credentials: request.credentials.clone() }
		}
		state.auth_results[id] = AuthResolution{ ticket: ticket, ready: true, auth: request.clone(), error: error_text }
	} else {
		state.auth_results[id] = AuthResolution{ ticket: ticket, ready: true, error: error_text }
	}
	state.resume_listing_auth(id)
	return true
}

pub fn (state &State) request_auth_result(id u64) ?AuthResolution {
	if result := state.auth_results[id] { return result.clone() }
	return none
}

fn clone_credentials_option(value ?Credentials) ?Credentials {
	if credentials := value { return credentials.clone() }
	return none
}

fn (mut state State) timeout_request_auth(id u64) {
	if id !in state.auth_resolutions { return }
	ticket := state.auth_resolutions[id].task.ticket()
	// Removing an unfinished owner invokes native cancellation, unlike receiving
	// an ordinary completed result. The failure remains available to the waiter.
	state.auth_resolutions.delete(id)
	state.auth_results[id] = AuthResolution{ ticket: ticket, ready: true, error: 'timed out after 5s resolving AWS credentials' }
	state.resume_listing_auth(id)
}

// Keychain wire shape is exactly the source's BedrockCredentials. AWS expiry
// belongs to resolved request credentials and is never persisted here.
struct StoredCredentials {
	access_key_id     string
	secret_access_key string
	session_token     ?string
	bearer_token      ?string
}
