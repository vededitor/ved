// SPDX-License-Identifier: GPL-3.0-or-later
module remotessh

// Rust derives delegate to serde::Serializer/Deserializer, fmt::Formatter and
// a caller-selected std::hash::Hasher. The corresponding missing runtime is
// explicit here rather than silently replacing its wire format or hash stream.
// Host is externally tagged {"Hostname":"..."} or {"IpAddr":"..."}; IP text
// follows Rust IpAddr canonical formatting. Options serialize exactly the nine
// original snake_case fields, with absent Option values encoded as null.
// Deserialize must preserve None vs Some("") and None vs Some([]), validate u16
// ports and host variants, and use Rust serde's duplicate/missing-field rules.
pub interface DerivedApi {
	serialize_host(host &SshConnectionHost) !string
	deserialize_host(encoded &string) !SshConnectionHost
	serialize_options(options &SshConnectionOptions) !string
	deserialize_options(encoded &string) !SshConnectionOptions
	debug_host(host &SshConnectionHost) string
	debug_options(options &SshConnectionOptions) string
	hash_host(host &SshConnectionHost, hasher u64)
	hash_options(options &SshConnectionOptions, hasher u64)
}

pub fn (host &SshConnectionHost) equals(other &SshConnectionHost) bool {
	return host.kind == other.kind && host.value == other.value
}

fn text_equal(a &Text, b &Text) bool {
	return a.present == b.present && (!a.present || a.value == b.value)
}

fn port_equal(a Port, b Port) bool {
	return a.present == b.present && (!a.present || a.value == b.value)
}

fn texts_equal(a &Texts, b &Texts) bool {
	return a.present == b.present && (!a.present || a.values == b.values)
}

fn forwards_equal(a &Forwards, b &Forwards) bool {
	if a.present != b.present { return false }
	if !a.present { return true }
	if a.values.len != b.values.len { return false }
	for i, forward in a.values {
		other := &b.values[i]
		if !text_equal(&forward.local_host, &other.local_host) || !text_equal(&forward.remote_host, &other.remote_host)
			|| forward.local_port != other.local_port || forward.remote_port != other.remote_port {
			return false
		}
	}
	return true
}

pub fn (options &SshConnectionOptions) equals(other &SshConnectionOptions) bool {
	return options.host.equals(&other.host) && text_equal(&options.username, &other.username)
		&& port_equal(options.port, other.port) && text_equal(&options.password, &other.password) && texts_equal(&options.args, &other.args)
		&& forwards_equal(&options.port_forwards, &other.port_forwards) && port_equal(options.connection_timeout, other.connection_timeout)
		&& text_equal(&options.nickname, &other.nickname) && options.upload_binary_over_ssh == other.upload_binary_over_ssh
}

pub fn (host &SshConnectionHost) serialize(api &DerivedApi) !string {
	return api.serialize_host(host)
}

pub fn deserialize_host(encoded &string, api &DerivedApi) !SshConnectionHost {
	return api.deserialize_host(encoded)
}

pub fn (options &SshConnectionOptions) serialize(api &DerivedApi) !string {
	return api.serialize_options(options)
}

pub fn deserialize_options(encoded &string, api &DerivedApi) !SshConnectionOptions {
	return api.deserialize_options(encoded)
}

pub fn (host &SshConnectionHost) debug(api &DerivedApi) string { return api.debug_host(host) }

pub fn (options &SshConnectionOptions) debug(api &DerivedApi) string {
	return api.debug_options(options)
}

pub fn (host &SshConnectionHost) hash(api &DerivedApi, hasher u64) { api.hash_host(host, hasher) }

pub fn (options &SshConnectionOptions) hash(api &DerivedApi, hasher u64) {
	api.hash_options(options, hasher)
}

pub fn default_options() SshConnectionOptions { return SshConnectionOptions{} }
