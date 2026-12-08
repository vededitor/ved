module crashreporting

pub fn abort_message_address(mut env Environment) ?u64 {
	if env.platform != .linux || !env.gnu { return none }
	address := env.adapters.resolve_symbol('__abort_msg', 'GLIBC_PRIVATE', mut env) or { return none }
	if address == 0 { return none }
	return address
}

pub fn read_process_memory(pid u32, address u64, len int, mut env Environment) ?[]u8 {
	read := env.adapters.read_memory(pid, address, len, mut env)
	if read.count < 0 {
		log(mut env, 'warning', 'process_vm_readv of ${len} bytes at ${address:x} in pid ${pid} failed: ${read.failure}')
		return none
	}
	if read.count != len || read.bytes.len != len {
		log(mut env, 'warning', 'process_vm_readv short read at ${address:x} in pid ${pid}: ${read.count} of ${len} bytes')
		return none
	}
	return read.bytes.clone()
}

pub fn abort_message_read_len(size u32, mut env Environment) ?int {
	if size == 0 || size % 4096 != 0 {
		log(mut env, 'warning', '__abort_msg size field ${size} is not page-rounded; layout may have changed')
		return none
	}
	return 4092
}

pub fn read_abort_message(location AbortMessageLocation, mut env Environment) ?string {
	if env.pointer_bytes != 4 && env.pointer_bytes != 8 { return none }
	pointer := read_process_memory(location.pid, location.address, env.pointer_bytes, mut env) or { return none }
	address := native_uint(&pointer, env.little_endian)
	if address == 0 { return none }
	size_bytes := read_process_memory(location.pid, address, 4, mut env) or { return none }
	size := u32(native_uint(&size_bytes, env.little_endian))
	len := abort_message_read_len(size, mut env) or { return none }
	bytes := read_process_memory(location.pid, address + 4, len, mut env) or { return none }
	return parse_abort_message(&bytes)
}

fn native_uint(bytes &[]u8, little_endian bool) u64 {
	mut value := u64(0)
	if little_endian {
		for i in 0 .. bytes.len { value |= u64((*bytes)[i]) << u32(i * 8) }
	} else {
		for b in *bytes { value = (value << 8) | u64(b) }
	}
	return value
}

pub fn parse_abort_message(bytes &[]u8) ?string {
	mut end := bytes.len
	for i in 0 .. bytes.len {
		if (*bytes)[i] == 0 {
			end = i
			break
		}
	}
	text := utf8_lossy(&(*bytes)[..end])
	message := rust_trim(&text)
	if message.len == 0 { return none }
	return message
}

fn utf8_lossy(bytes &[]u8) string {
	mut result := []u8{}
	mut i := 0
	for i < bytes.len {
		first := (*bytes)[i]
		if first < 0x80 {
			result << first
			i++
			continue
		}
		width := if first >= 0xc2 && first <= 0xdf {
			2
		} else if first >= 0xe0 && first <= 0xef {
			3
		} else if first >= 0xf0 && first <= 0xf4 {
			4
		} else {
			0
		}
		if width == 0 {
			result << [u8(0xef), 0xbf, 0xbd]
			i++
			continue
		}
		mut consumed := 1
		mut valid := true
		for offset in 1 .. width {
			if i + offset >= bytes.len {
				valid = false
				break
			}
			byte := (*bytes)[i + offset]
			if byte < 0x80 || byte > 0xbf || (offset == 1 && ((first == 0xe0 && byte < 0xa0) || (first == 0xed && byte > 0x9f) || (first == 0xf0 && byte < 0x90) || (first == 0xf4 && byte > 0x8f))) {
				valid = false
				break
			}
			consumed++
		}
		if valid {
			for k in 0 .. width { result << (*bytes)[i + k] }
			i += width
		} else {
			result << [u8(0xef), 0xbf, 0xbd]
			i += consumed
		}
	}
	return result.bytestr()
}

fn unicode_space(value rune) bool {
	return (value >= 9 && value <= 13) || value == 32 || value == 0x85 || value == 0xa0 || value == 0x1680 || (value >= 0x2000 && value <= 0x200a) || value == 0x2028 || value == 0x2029 || value == 0x202f || value == 0x205f || value == 0x3000
}

fn rust_trim(value &string) string {
	runes := value.runes()
	mut start := 0
	mut end := runes.len
	for start < end && unicode_space(runes[start]) { start++ }
	for end > start && unicode_space(runes[end - 1]) { end-- }
	return runes[start..end].string()
}

pub fn strip_user_string_from_panic(message &string) string {
	prefixes := ['byte index ', 'begin <= end (', 'start byte index ', 'end byte index ',
		'begin > end (']
	if message.ends_with('`') || message.ends_with('`[...]') {
		mut matched := false
		for prefix in prefixes {
			if message.starts_with(prefix) {
				matched = true
				break
			}
		}
		if matched {
			if open := message.index('`') { return '${message[..open]} `<redacted>`' }
		}
	}
	return message.clone()
}
