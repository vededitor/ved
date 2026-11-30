// SPDX-License-Identifier: GPL-3.0-or-later
module zedfs

pub fn example_summary() string {
	instant := from_seconds_and_nanos(7, 1500000000)
	timestamp := to_seconds_and_nanos_for_persistence(instant) or { panic('positive timestamp') }
	id := trash_id_from_proto((u64(3) << 32) | 5)
	rope := RopeSnapshot{ chunks: ['first\r\n', 'tail\r'], byte_len: 12 }
	converted := chunks_with_line_ending(&rope, .unix)
	return 'zedfs: mtime=${timestamp.seconds}s+${timestamp.nanos}ns; trash=${trash_id_to_proto(id)}; converted=${converted.join('').len} bytes; bare CR preserved'
}
