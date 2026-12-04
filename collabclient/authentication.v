// SPDX-License-Identifier: GPL-3.0-or-later
module collabclient

import json2
import encoding.utf8

pub fn (value &Client) authenticate() Task { return value.authenticate_with_browser() }

pub fn (value &Client) authenticate_with_browser() Task {
	return task(value.clone(), .authenticate_browser, NativeRequest{})
}

pub fn (value &Client) authenticate_as_admin(login string, token string) Task {
	return task(value.clone(), .authenticate_admin, NativeRequest{ text: login, second: token })
}

fn form_encode(text &string) string {
	mut out := ''
	digits := '0123456789ABCDEF'
	for byte in text.bytes() {
		if (byte >= `a` && byte <= `z`) || (byte >= `A` && byte <= `Z`) || (byte >= `0` && byte <= `9`) || byte in [
			`*`,
			`-`,
			`.`,
			`_`,
		] {
			out += byte.ascii_str()
		} else if byte == ` ` {
			out += '+'
		} else {
			out += '%' + digits[int(byte >> 4)].ascii_str() + digits[int(byte & 15)].ascii_str()
		}
	}
	return out
}

fn (mut run Runner) authenticate_with_browser(client &Client) !Reply {
	data := client.owner.get()
	mut keys := run.require(&data.host, NativeRequest{ kind: .auth_keypair }) or {
		if is_pending(err) { return err }
		return error('failed to generate keypair for auth: ${err.msg()}')
	}
	defer { keys.drop() }
	if keys.resources.len != 2 {
		return error('failed to generate keypair for auth: adapter returned no keys')
	}
	mut public_key := run.require(&data.host, NativeRequest{ kind: .auth_serialize_public_key, resources: [keys.resources[0].clone()] }) or {
		if is_pending(err) { return err }
		return error('failed to serialize public key for auth: ${err.msg()}')
	}
	defer { public_key.drop() }
	if public_key.texts.len != 1 {
		return error('failed to serialize public key for auth: adapter returned no serialized key')
	}
	if login := data.host.environment.impersonate_login {
		if token := data.host.environment.admin_api_token {
			if !data.host.environment.use_web_login {
				if run.once() { data.host.log('authenticate as admin ${login}, ${token}') }
				mut credentials := run.authenticate_as_admin(client, &login, &token)!
				defer { credentials.drop() }
				run.immediate_void(&data.host, NativeRequest{ kind: .activate, flag: true })!
				return credentials.clone()
			}
		}
	}
	mut bound := run.require(&data.host, NativeRequest{ kind: .auth_bind, text: '127.0.0.1:0' }) or {
		if is_pending(err) { return err }
		return error('failed to bind callback port: ${err.msg()}')
	}
	defer { bound.drop() }
	if bound.resources.len != 1 || bound.number > 65535 {
		return error('server not bound to a TCP address')
	}
	mut system := run.immediate(&data.host, NativeRequest{ kind: .telemetry_system_id, resources: [data.telemetry.clone()] })!
	defer { system.drop() }
	mut query := 'native_app_port=${bound.number}&native_app_public_key=${form_encode(&public_key.texts[0])}'
	if system.texts.len > 0 { query += '&system_id=${form_encode(&system.texts[0])}' }
	path := '/native_app_signin?${query}'
	mut url := run.immediate(&data.host, NativeRequest{ kind: .build_url, resources: [data.http.clone()], text: path, second: data.host.settings.server_url.clone() })!
	defer { url.drop() }
	if url.failure.len > 0 { return error(url.failure.clone()) }
	if url.texts.len != 1 { return error('HTTP sign-in URL adapter returned no URL') }
	// The UI open is a separate effect after the background listener is bound.
	run.immediate_void(&data.host, NativeRequest{ kind: .open_url, text: url.texts[0].clone() })!
	mut callback := Reply{}
	defer { callback.drop() }
	for _ in 0 .. 100 {
		mut received := run.require(&data.host, NativeRequest{ kind: .auth_receive, resources: [bound.resources[0].clone()], timeout_ms: 1000 })!
		defer { received.drop() }
		if !received.flag { continue }
		if received.texts.len != 1 || received.resources.len != 1 {
			return error('authentication HTTP adapter returned no request')
		}
		mut parsed := run.immediate(&data.host, NativeRequest{ kind: .parse_url, text: 'http://example.com${received.texts[0]}' })!
		defer { parsed.drop() }
		if parsed.failure.len > 0 || parsed.urls.len != 1 {
			return error('failed to parse login notification url: ${parsed.failure}')
		}
		callback = run.immediate(&data.host, NativeRequest{ kind: .auth_callback_decode, text: parsed.urls[0].query.clone() })!
		if callback.failure.len > 0 || callback.texts.len != 2 {
			return error('failed to parse sign-in callback query parameters: ${callback.failure}')
		}
		mut after := run.immediate(&data.host, NativeRequest{ kind: .build_url, resources: [data.http.clone()], text: '/native_app_signin_succeeded', second: data.host.settings.server_url.clone() })!
		defer { after.drop() }
		if after.failure.len > 0 || after.texts.len != 1 {
			return error('failed to build post-auth URL')
		}
		mut responded := run.raw(&data.host, NativeRequest{ kind: .auth_respond, resources: [received.resources[0].clone()], headers: {
			'Location': after.texts[0].clone()
		}, user_id: 302 })!
		defer { responded.drop() }
		if responded.failure.len > 0 {
			return error('failed to respond to login http request: ${responded.failure}')
		}
		break
	}
	if callback.texts.len != 2 { return error("didn't receive login redirect") }
	mut decrypted := run.require(&data.host, NativeRequest{ kind: .auth_decrypt, resources: [keys.resources[1].clone()], text: callback.texts[1].clone() }) or {
		if is_pending(err) { return err }
		return error('failed to decrypt access token: ${err.msg()}')
	}
	defer { decrypted.drop() }
	if decrypted.texts.len != 1 { return error('failed to decrypt access token') }
	id := strict_u64(&callback.texts[0])!
	run.immediate_void(&data.host, NativeRequest{ kind: .activate, flag: true })!
	return Reply{ credentials: [Credentials{ user_id: id, access_token: decrypted.texts[0].clone() }] }
}

struct ImpersonateUserBody {
	github_login string
}

fn (mut run Runner) authenticate_as_admin(client &Client, login &string, token &string) !Reply {
	data := client.owner.get()
	mut url := run.immediate(&data.host, NativeRequest{ kind: .build_cloud_url, resources: [data.http.clone()], text: '/internal/users/impersonate' })!
	defer { url.drop() }
	if url.failure.len > 0 { return error(url.failure.clone()) }
	if url.texts.len != 1 { return error('cloud URL adapter returned no URL') }
	body := json2.encode(ImpersonateUserBody{ github_login: login.clone() })
	headers := {
		'Content-Type':  'application/json'
		'Authorization': 'Bearer ${*token}'
	}
	if !valid_header_values(&headers) { return error('failed to parse header value') }
	mut response := run.require(&data.host, NativeRequest{ kind: .http_send, resources: [data.http.clone()], method: 'POST', text: url.texts[0].clone(), headers: headers, bytes: body.bytes() })!
	defer { response.drop() }
	body_text := response.bytes.bytestr().clone()
	if !utf8.validate_str(body_text) { return error('stream did not contain valid UTF-8') }
	if response.status_code < 200 || response.status_code >= 300 {
		return error('admin user request failed ${response.status_code} - ${body_text}')
	}
	mut parsed := run.immediate(&data.host, NativeRequest{ kind: .admin_decode, bytes: response.bytes.clone() })!
	defer { parsed.drop() }
	if parsed.failure.len > 0 { return error(parsed.failure.clone()) }
	if parsed.credentials.len != 1 { return error('invalid impersonation credentials response') }
	return Reply{ credentials: parsed.credentials.clone() }
}
