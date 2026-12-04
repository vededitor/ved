// SPDX-License-Identifier: Apache-2.0
module linuxplatform

import math

pub struct Duration implements Copy {
pub:
	seconds u64
	nanos   u32
}

pub fn (duration Duration) debug_string() string {
	if duration.seconds != 0 {
		if duration.nanos == 0 { return '${duration.seconds}s' }
		return '${duration.seconds}.${duration.nanos:09}'.trim_right('0') + 's'
	}
	if duration.nanos >= 1000000 {
		return '${duration.nanos / 1000000}.${duration.nanos % 1000000:06}'.trim_right('0').trim_right('.') + 'ms'
	}
	if duration.nanos >= 1000 {
		return '${duration.nanos / 1000}.${duration.nanos % 1000:03}'.trim_right('0').trim_right('.') + 'µs'
	}
	return '${duration.nanos}ns'
}

pub fn is_within_click_distance(a Point, b Point) bool {
	return math.abs(a.x - b.x) <= double_click_distance && math.abs(a.y - b.y) <= double_click_distance
}

pub fn read_fd_with_timeout(fd Resource, timeout Duration, host &Host) ![]u8 {
	mut owned := fd
	defer { owned.drop() }
	host.call_void(Call{ op: .fd_nonblocking, subjects: [owned.clone()], flag: true })!
	mut buffer := []u8{}
	for {
		mut poll := host.call(Call{ op: .fd_poll, subjects: [owned.clone()], number: timeout.seconds, other_number: timeout.nanos, flag: true })!
		status := poll.status
		ready := poll.number
		poll.drop()
		if status == .interrupted { continue }
		if ready == 0 {
			return error('timed out waiting for data on pipe after ${timeout.debug_string()}')
		}
		mut read := host.call(Call{ op: .fd_read, subjects: [owned.clone()], number: 8192 })!
		if read.status == .would_block || read.status == .interrupted {
			read.drop()
			continue
		}
		if read.bytes.len == 0 {
			read.drop()
			return buffer
		}
		assert read.bytes.len <= 8192
		buffer << read.bytes
		read.drop()
	}
}

pub fn dev_major(dev u64) u32 { return u32((dev >> 8) & 0xfff) | u32((dev >> 32) & ~u64(0xfff)) }

pub fn dev_minor(dev u64) u32 { return u32(dev & 0xff) | u32((dev >> 12) & ~u64(0xff)) }

fn unicode_space(ch rune) bool {
	return ch == 0x20 || (ch >= 9 && ch <= 13) || ch == 0x85 || ch == 0xa0 || ch == 0x1680 || (ch >= 0x2000 && ch <= 0x200a) || ch == 0x2028 || ch == 0x2029 || ch == 0x202f || ch == 0x205f || ch == 0x3000
}

fn trim_unicode(text &string) string {
	runes := text.runes()
	mut start := 0
	mut end := runes.len
	for start < end && unicode_space(runes[start]) { start++ }
	for end > start && unicode_space(runes[end - 1]) { end-- }
	return runes[start..end].string()
}

pub fn read_sysfs_hex_id(path &string, host &Host) ?u32 {
	content := host.call_text(Call{ op: .read_text, text: path.clone() }) or { return none }
	trimmed := trim_unicode(&content).trim_string_left('0x')
	mut number := u64(0)
	mut start := 0
	if trimmed.starts_with('+') { start = 1 }
	if start == trimmed.len { return none }
	for ch in trimmed[start..].bytes() {
		digit := if ch >= `0` && ch <= `9` {
			u64(ch - `0`)
		} else if ch >= `a` && ch <= `f` {
			u64(ch - `a` + 10)
		} else if ch >= `A` && ch <= `F` {
			u64(ch - `A` + 10)
		} else {
			return none
		}
		number = number * 16 + digit
		if number > u64(0xffffffff) { return none }
	}
	return u32(number)
}

pub struct CompositorGpuHint implements Copy {
pub:
	vendor_id u32
	device_id u32
}

pub fn compositor_gpu_hint_from_dev_t(dev u64, host &Host) ?CompositorGpuHint {
	major := dev_major(dev)
	minor := dev_minor(dev)
	vendor_path := '/sys/dev/char/${major}:${minor}/device/vendor'
	device_path := '/sys/dev/char/${major}:${minor}/device/device'
	vendor := read_sysfs_hex_id(&vendor_path, host) or { return none }
	device := read_sysfs_hex_id(&device_path, host) or { return none }
	host.log(.info, 'Compositor GPU hint: vendor=0x${vendor:04x}, device=0x${device:04x} (from dev ${major}:${minor})')
	return CompositorGpuHint{ vendor_id: vendor, device_id: device }
}
