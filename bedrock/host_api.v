// SPDX-License-Identifier: GPL-3.0-or-later
module bedrock

// The native event loop receives typed requests and supplies explicit results.
// None of these operations reports success merely because it was dispatched.
pub fn (handle &StateHandle) take_effects() []HostOperation {
	weak := handle.downgrade()
	return handle.update[[]HostOperation](fn [weak] (mut state State) []HostOperation {
		mut effects := state.take_effects()
		for mut effect in effects { effect.target = weak.clone() }
		return effects
	})
}

pub fn (handle &StateHandle) sync_settings(settings Settings, now i64) {
	handle.update[bool](fn [settings, now] (mut state State) bool {
		state.sync_settings(settings.clone(), now)
		return true
	})
}

pub fn (handle &StateHandle) tick(now i64) {
	handle.update[bool](fn [now] (mut state State) bool {
		state.tick(now)
		return true
	})
}

pub fn (handle &StateHandle) complete_model_listing(id u64, catalog ?Catalog, failure ?string) bool {
	return handle.update[bool](fn [id, catalog, failure] (mut state State) bool {
		return state.complete_model_listing(id, catalog, failure)
	})
}

pub fn (handle &StateHandle) complete_catalog_cache(id u64, catalog ?Catalog, fresh bool, now i64) bool {
	return handle.update[bool](fn [id, catalog, fresh, now] (mut state State) bool {
		return state.complete_catalog_cache(id, catalog, fresh, now)
	})
}

pub fn (handle &StateHandle) complete_capability_fetch(id u64, catalog ?Catalog, cache_body string, failure ?string, now i64) bool {
	return handle.update[bool](fn [id, catalog, cache_body, failure, now] (mut state State) bool {
		return state.complete_capability_fetch(id, catalog, cache_body.clone(), failure, now)
	})
}

pub fn (handle &StateHandle) complete_credential_operation(id u64, credentials_json ?string, failure ?string, now i64) bool {
	return handle.update[bool](fn [id, credentials_json, failure, now] (mut state State) bool {
		return state.complete_credential_operation(id, credentials_json, failure, now)
	})
}

pub fn (handle &StateHandle) complete_request_auth(id u64, auth ?RequestAuth, failure ?string, now i64) bool {
	return handle.update[bool](fn [id, auth, failure, now] (mut state State) bool {
		return state.complete_request_auth(id, auth, failure, now)
	})
}

pub fn (handle &StateHandle) set_static_credentials(credentials Credentials, now i64) TaskTicket {
	return handle.update[TaskTicket](fn [credentials, now] (mut state State) TaskTicket {
		return state.set_static_credentials(credentials.clone(), now)
	})
}

pub fn (handle &StateHandle) reset_auth(now i64) TaskTicket {
	return handle.update[TaskTicket](fn [now] (mut state State) TaskTicket {
		return state.reset_auth(now)
	})
}

pub struct CredentialResult implements IClone {
pub:
	ready bool
	error ?string
}

pub fn (handle &StateHandle) credential_result(id u64) CredentialResult {
	return handle.update[CredentialResult](fn [id] (mut state State) CredentialResult {
		if message := state.credential_result(id) {
			return CredentialResult{ ready: true, error: if message.len > 0 {
				?string(message.clone())
			} else {
				none
			} }
		}
		return CredentialResult{}
	})
}

pub fn (handle &StateHandle) request_auth_result(id u64) AuthResolution {
	return handle.update[AuthResolution](fn [id] (mut state State) AuthResolution {
		return state.request_auth_result(id) or { AuthResolution{} }
	})
}
