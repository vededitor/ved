// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import crypto.rand
import time

pub fn (mut d Document) insert_uuid(version_seven bool) ! {
	if d.read_only { return error('The document is read-only.') }
	mut bytes := rand.bytes(16)!
	defer { drop_owned(bytes) }
	if version_seven {
		// UUIDv7 starts with the Unix millisecond timestamp in network byte order.
		timestamp := u64(time.now().unix_milli())
		for index in 0 .. 6 {
			bytes[index] = u8(timestamp >> ((5 - index) * 8))
		}
	}
	version := if version_seven { u8(0x70) } else { u8(0x40) }
	bytes[6] = (bytes[6] & 0x0f) | version
	bytes[8] = (bytes[8] & 0x3f) | 0x80
	hex := bytes.hex()
	defer { drop_owned(hex) }
	uuid := '${hex[..8]}-${hex[8..12]}-${hex[12..16]}-${hex[16..20]}-${hex[20..]}'
	d.break_undo_group()
	d.insert(uuid)!
	d.break_undo_group()
}
