module proxyupstream

// Replacement decoding matches String::from_utf8_lossy for diagnostic bodies.
fn utf8_lossy(bytes &[]u8) string {
	mut result := []u8{cap: bytes.len}
	mut i := 0
	for i < bytes.len {
		byte := (*bytes)[i]
		if byte < 0x80 { result << byte; i++; continue }
		count := if byte >= 0xc2 && byte <= 0xdf { 2 }
			else if byte >= 0xe0 && byte <= 0xef { 3 }
			else if byte >= 0xf0 && byte <= 0xf4 { 4 } else { 0 }
		mut valid := count > 0
		mut consumed := 1
		for j in 1 .. count {
			if i + j >= bytes.len { valid = false; break }
			current := (*bytes)[i + j]
			if current < 0x80 || current > 0xbf || (j == 1 && ((byte == 0xe0 && current < 0xa0) || (byte == 0xed && current > 0x9f) || (byte == 0xf0 && current < 0x90) || (byte == 0xf4 && current > 0x8f))) {
				valid = false; break
			}
			consumed++
		}
		if valid {
			for j in 0 .. count { result << (*bytes)[i + j] }
			i += count
		} else { result << [u8(0xef), 0xbf, 0xbd]; i += consumed }
	}
	return result.bytestr()
}
