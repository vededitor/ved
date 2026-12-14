// SPDX-License-Identifier: GPL-3.0-or-later
module utiljson

import json2

// Scan only the already-validated root object. Serde rejects duplicate struct
// fields but accepts repeated keys inside nested maps.
pub fn reject_duplicate_fields(text &string, known &[]string) ! {
	mut seen := map[string]bool{}
	mut depth := 0
	mut cursor := 0
	for cursor < text.len {
		character := (*text)[cursor]
		if character == `"` {
			key_start := cursor
			cursor++
			for cursor < text.len {
				if (*text)[cursor] == `\\` {
					cursor += 2
					continue
				}
				if (*text)[cursor] == `"` {
					cursor++
					break
				}
				cursor++
			}
			if depth == 1 {
				mut after := cursor
				for after < text.len && (*text)[after] in [` `, `\t`, `\n`, `\r`] { after++ }
				if after < text.len && (*text)[after] == `:` {
					key := json2.decode[string]((*text)[key_start..cursor].clone(), strict: true)!
					if key in *known {
						if key in seen { return error('duplicate field `${key}`') }
						seen[key] = true
					}
				}
			}
			continue
		}
		if character in [`{`, `[`] { depth++ }
		if character in [`}`, `]`] { depth-- }
		cursor++
	}
}
