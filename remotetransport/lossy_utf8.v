// SPDX-License-Identifier: Apache-2.0
module remotetransport

import strings

fn lossy_utf8(data &[]u8) string {
	mut out := strings.new_builder(data.len)
	mut index := 0
	for index < data.len {
		lead := (*data)[index]
		if lead < 0x80 {
			out.write_u8(lead)
			index++
			continue
		}
		length := if lead >= 0xc2 && lead <= 0xdf {
			2
		} else if lead >= 0xe0 && lead <= 0xef {
			3
		} else if lead >= 0xf0 && lead <= 0xf4 {
			4
		} else {
			0
		}
		if length == 0 {
			out.write_string('\ufffd')
			index++
			continue
		}
		mut valid_prefix := 1
		for valid_prefix < length && index + valid_prefix < data.len {
			byte := (*data)[index + valid_prefix]
			if byte < 0x80 || byte > 0xbf { break }
			if valid_prefix == 1 && ((lead == 0xe0 && byte < 0xa0)
				|| (lead == 0xed && byte >= 0xa0) || (lead == 0xf0 && byte < 0x90)
				|| (lead == 0xf4 && byte >= 0x90)) {
				break
			}
			valid_prefix++
		}
		if valid_prefix == length {
			for offset in 0 .. length { out.write_u8((*data)[index + offset]) }
		} else {
			out.write_string('\ufffd')
		}
		index += valid_prefix
	}
	return out.str()
}
