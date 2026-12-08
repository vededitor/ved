// vtest vflags: -ownership
module vimdigraph

fn test_complete_pinned_table_checksum_and_order() {
	assert default_count() == 1363
	mut hash := u64(14695981039346656037)
	for item in default_digraphs {
		for value in [u32(item.first), u32(item.second), item.codepoint] {
			for shift in [0, 8, 16, 24] {
				hash = (hash ^ ((u64(value) >> shift) & 255)) * u64(1099511628211)
			}
		}
	}
	// Independently calculated over every pinned Rust triple in source order.
	assert hash == u64(0x8dcf89d57134a2f2)
	assert default_at(0)? == Digraph{`N`, `U`, 0}
	assert default_at(1362)? == Digraph{`s`, `t`, 0xfb06}
}

fn test_aliases_controls_and_unicode_ranges() {
	assert lookup(`N`, `U`)? == 0
	assert lookup(`E`, `C`)? == 0x1b
	assert lookup(`!`, `I`)? == 0xa1
	assert lookup(`~`, `!`)? == 0xa1
	assert lookup(`a`, `i`)? == 0x311e
	assert lookup(`f`, `f`)? == 0xfb00
	assert lookup(rune(0x10ffff), `x`) == none
}

fn test_bounds_and_unique_input_pairs() {
	assert default_at(-1) == none
	assert default_at(1363) == none
	for i in 0 .. default_digraphs.len {
		for j in i + 1 .. default_digraphs.len {
			a, b := default_digraphs[i], default_digraphs[j]
			assert a.first != b.first || a.second != b.second
		}
	}
}

fn test_owned_snapshots_are_independent_and_borrowable() {
	first := new_table()
	second := first.clone()
	view := first.values()
	assert view.len == 1363
	assert second.len() == 1363
	assert (*view)[500] == default_at(500)?
	second_view := second.values()
	assert (*second_view)[500] == (*view)[500]
	assert default_count() == 1363
}
