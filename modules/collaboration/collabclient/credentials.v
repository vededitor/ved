// SPDX-License-Identifier: GPL-3.0-or-later
module collabclient

import modules.remote.remoteclient
import encoding.utf8

pub fn new_credentials_provider(app &Application) !remoteclient.NativeHandle {
	mut reply := app.owner.get().host.call(NativeRequest{ kind: .credentials_provider })!
	defer { reply.drop() }
	description := 'credentials provider'
	return one_resource(&reply, &description)
}

pub fn (value &Client) server_url() string {
	return value.owner.get().settings.get().value.server_url.clone()
}

pub fn (value &Client) credentials_url() string {
	data := value.owner.get()
	return if url := data.settings.get().value.credentials_url {
		url.clone()
	} else {
		value.server_url()
	}
}

fn (mut run Runner) read_credentials(client &Client) !Reply {
	data := client.owner.get()
	if data.host.environment.impersonate_login != none { return Reply{} }
	mut reply := run.raw(&data.host, NativeRequest{ kind: .read_credentials, resources: [data.credentials_provider.clone()], text: client.credentials_url() })!
	defer { reply.drop() }
	if reply.failure.len > 0 {
		if run.once() { data.host.log(reply.failure.clone()) }
		return Reply{}
	}
	if reply.texts.len == 0 { return Reply{} }
	id := strict_u64(&reply.texts[0]) or { return Reply{} }
	token := reply.bytes.bytestr().clone()
	if !utf8.validate_str(token) { return Reply{} }
	return Reply{ credentials: [Credentials{ user_id: id, access_token: token }] }
}

fn (mut run Runner) write_credentials(client &Client, credentials &Credentials) !Reply {
	data := client.owner.get()
	return run.raw(&data.host, NativeRequest{ kind: .write_credentials, resources: [data.credentials_provider.clone()], text: client.credentials_url(), second: credentials.user_id.str(), bytes: credentials.access_token.bytes() })
}

fn (mut run Runner) delete_credentials(client &Client) !Reply {
	data := client.owner.get()
	return run.raw(&data.host, NativeRequest{ kind: .delete_credentials, resources: [data.credentials_provider.clone()], text: client.credentials_url() })
}

pub fn (value &Client) has_credentials() Task {
	return task(value.clone(), .has_credentials, NativeRequest{})
}

pub fn (value &Client) sign_in(try_provider bool) Task {
	return task(value.clone(), .sign_in, NativeRequest{ flag: try_provider })
}

pub fn (value &Client) sign_in_with_optional_connect(try_provider bool) Task {
	return task(value.clone(), .sign_in_optional, NativeRequest{ flag: try_provider })
}

pub fn (value &Client) sign_out() Task { return task(value.clone(), .sign_out, NativeRequest{}) }

fn (mut run Runner) validate_credentials(client &Client, credentials &Credentials) !bool {
	data := client.owner.get()
	mut reply := run.raw(&data.host, NativeRequest{ kind: .validate_credentials, resources: [data.cloud.clone()], user_id: u64(u32(credentials.user_id)), text: credentials.access_token.clone() })!
	defer { reply.drop() }
	if reply.failure.len > 0 {
		if run.once() { client.set_status(Status{ kind: .authentication_error })! }
		return error('failed to validate credentials: ${reply.failure}')
	}
	return reply.flag
}

fn (mut run Runner) sign_in(client &Client, try_provider bool) !Reply {
	data := client.owner.get()
	mut initial := run.snapshot(Reply{ status: data.status.current(), credentials: data.credentials.clone() })
	defer { initial.drop() }
	was_reauth := !initial.status.is_signed_out()
	if run.once() {
		client.set_status(Status{ kind: if was_reauth { .reauthenticating } else { .authenticating } })!
	}
	mut credentials := []Credentials{}
	defer {
		for i in 0 .. credentials.len { credentials[i].drop() }
		credentials = []Credentials{}
	}
	if initial.credentials.len > 0 && run.validate_credentials(client, &initial.credentials[0])! {
		credentials << initial.credentials[0].clone()
	}
	if credentials.len == 0 && try_provider {
		mut stored := run.read_credentials(client)!
		defer { stored.drop() }
		if stored.credentials.len > 0 {
			if run.validate_credentials(client, &stored.credentials[0])! {
				credentials << stored.credentials[0].clone()
			} else {
				mut deleted := run.delete_credentials(client)!
				defer { deleted.drop() }
				if deleted.failure.len > 0 && run.once() { data.host.log(deleted.failure.clone()) }
			}
		}
	}
	if credentials.len == 0 {
		mut observed := run.snapshot(Reply{ number: data.status.version() })
		defer { observed.drop() }
		mut authenticated := run.authenticate_with_browser(client) or {
			if is_pending(err) {
				if data.status.version() != observed.number {
					return error('authentication canceled')
				}
				return err
			}
			if run.once() { client.set_status(Status{ kind: .authentication_error })! }
			return err
		}
		defer { authenticated.drop() }
		if authenticated.failure.len > 0 {
			if run.once() { client.set_status(Status{ kind: .authentication_error })! }
			return error(authenticated.failure.clone())
		}
		if authenticated.credentials.len != 1 {
			return error('authentication returned no credentials')
		}
		if data.host.environment.impersonate_login == none {
			mut written := run.write_credentials(client, &authenticated.credentials[0])!
			defer { written.drop() }
			if written.failure.len > 0 && run.once() { data.host.log(written.failure.clone()) }
		}
		credentials << authenticated.credentials[0].clone()
	}
	if run.once() { client.set_id(credentials[0].user_id + u64(0)) }
	run.immediate_void(&data.host, NativeRequest{ kind: .cloud_set_credentials, resources: [data.cloud.clone()], user_id: u64(u32(credentials[0].user_id)), text: credentials[0].access_token.clone() })!
	if run.once() {
		mut state := unsafe { client.owner.get() }
		for i in 0 .. state.credentials.len { state.credentials[i].drop() }
		state.credentials = [credentials[0].clone()]
		client.set_status(Status{ kind: if was_reauth { .reauthenticated } else { .authenticated } })!
	}
	return Reply{ credentials: [credentials[0].clone()] }
}

fn (mut run Runner) sign_out(client &Client) !Reply {
	data := client.owner.get()
	if run.once() {
		mut state := unsafe { client.owner.get() }
		for i in 0 .. state.credentials.len { state.credentials[i].drop() }
		state.credentials = []Credentials{}
	}
	run.immediate_void(&data.host, NativeRequest{ kind: .cloud_clear_credentials, resources: [data.cloud.clone()] })!
	if run.once() { client.disconnect()! }
	mut stored := run.read_credentials(client)!
	defer { stored.drop() }
	if stored.credentials.len > 0 {
		mut deleted := run.delete_credentials(client)!
		defer { deleted.drop() }
		if deleted.failure.len > 0 && run.once() { data.host.log(deleted.failure.clone()) }
	}
	return Reply{}
}

fn (mut run Runner) sign_in_optional(client &Client, try_provider bool) !Reply {
	data := client.owner.get()
	mut snapshot := run.snapshot(Reply{ status: data.status.current() })
	defer { snapshot.drop() }
	if snapshot.status.is_connected() { return Reply{} }
	mut flags := run.concurrent(&data.host, NativeRequest{ kind: .flags_ready })!
	defer { flags.drop() }
	mut credentials := run.sign_in(client, try_provider)!
	defer { credentials.drop() }
	if run.once() { client.connect_to_cloud()! }
	if run.once() {
		data.host.detach(task(client.clone(), .optional_staff, NativeRequest{ credentials: credentials.credentials.clone(), resources: [], text: '' }).with_operations(flags.operations.clone()))!
	}
	return Reply{}
}

fn (value Task) with_operations(operations []Operation) Task {
	mut owned := value
	defer { owned.drop() }
	mut data := unsafe { owned.owner.get() }
	data.job[0].values.operations = operations
	return owned.clone()
}
