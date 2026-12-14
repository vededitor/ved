// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhost

import sync.arc
import modules.extensions.wasmwit as wit

// The reason we wait until we're done parsing all of the Wasm bytes to return the version
// is to work around a panic that can happen inside of Wasmtime when the bytes are invalid.
//
// By parsing the entirety of the Wasm bytes before we return, we're able to detect this problem
// earlier as an `Err` rather than as a panic.
pub fn parse_wasm_extension_version(extension_id &string, wasm_bytes &[]u8, factory &Runtime) !wit.Version {
	mut parser := factory.parser(arc.new(wasm_bytes.clone()))
	mut version := ?wit.Version(none)
	for {
		mut part := parser.next() or { return error('error parsing wasm extension: ${err.msg()}') }
		if part.values.len > 0 {
			assert part.values.len == 1
			payload := part.values.pop()
			if payload.custom && payload.name == 'zed:api-version' {
				parsed := parse_wasm_extension_version_custom_section(&payload.data) or {
					return error('extension ${*extension_id} has invalid zed:api-version section: ${payload.data}')
				}
				version = parsed
			}
		} else {
			break
		}
	}
	return version or { return error('extension ${*extension_id} has no zed:api-version section') }
}

pub fn parse_wasm_extension_version_custom_section(data &[]u8) ?wit.Version {
	if data.len != 6 { return none }
	return wit.Version{
		major: (u64((*data)[0]) << 8) | u64((*data)[1])
		minor: (u64((*data)[2]) << 8) | u64((*data)[3])
		patch: (u64((*data)[4]) << 8) | u64((*data)[5])
	}
}
