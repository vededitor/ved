// SPDX-License-Identifier: GPL-3.0-or-later
module lmprovidersettings

pub struct ProviderHeaderResolver {}

fn reserved_header(name &string, reserved &[]string) bool {
	if *name in ['authorization', 'content-type', 'accept'] {
		return true
	}
	for item in *reserved {
		if item.to_lower() == *name {
			return true
		}
	}
	return false
}

fn valid_header_name(name &string) bool {
	if name.len == 0 || name.len > 32768 {
		return false
	}
	for byte in name.bytes() {
		if byte.is_alnum() || byte in [u8(`!`), `#`, `$`, `%`, `&`, `'`, `*`, `+`, `-`, `.`, `^`, `_`, `\x60`, `|`, `~`] {
			continue
		}
		return false
	}
	return true
}

fn valid_header_value(value &string) bool {
	for byte in value.bytes() {
		if (byte < 32 && byte != 9) || byte == 127 {
			return false
		}
	}
	return true
}

pub fn (_ &ProviderHeaderResolver) resolve_custom_headers(provider_name &string, raw &map[string]string, reserved &[]string) CustomHeaders {
	mut values := map[string]string{}
	for name, value in *raw {
		key := name.to_lower()
		if reserved_header(&key, reserved) {
			eprintln('ignoring custom ${*provider_name} header `${name}`: managed by Zed and cannot be overridden')
		} else if !valid_header_name(&name) {
			eprintln('ignoring custom ${*provider_name} header `${name}`: invalid header name')
		} else if !valid_header_value(&value) {
			eprintln('ignoring custom ${*provider_name} header `${name}`: invalid header value')
		} else {
			values[key] = value.clone()
		}
	}
	return CustomHeaders{values: values}
}
