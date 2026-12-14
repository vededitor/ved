// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module ropebenchmark

import crypto.sha256
import tooling.markdownrendererbench as fixtures
import modules.text.textrope

fn test_rust_inputs_and_range_totals() {
	hashes := ['268306e7085ab36ed4212f1b95d7ae46023b5784385a11b311f8f350f89faa7c',
		'c615e95e9525bb24ff3d5b1b2317b549e5b43339288e9ca0d25f52c87149ae99',
		'b8f664716465d74177b9fa6e55e4b3c183d9b131bb7e26ca0fc1e535ff2978d5',
		'5c813f8bd8977b23158f528d98497424d6e61468e01ce3fc8ccda1229e623a45']
	for i, size in [4096, 65536, 4096, 65536] {
		mut rng := fixtures.seeded_random(seed)
		text := generate_random_text(mut rng, size, i >= 2)
		assert sha256.hexhash(text) == hashes[i]
		rope := textrope.rope_from_str(&text)
		ranges := generate_random_rope_ranges(mut rng, &rope)
		assert ranges.len == [77, 1280, 81, 1263][i]
		mut total := 0
		for span in ranges {
			assert span.start < span.end && span.end <= size
			assert rope.is_char_boundary(span.start) && rope.is_char_boundary(span.end)
			total += span.end - span.start
		}
		assert total == [1984, 33017, 2018, 31468][i]
	}
}

fn test_workloads() {
	cases := rope_benchmarks()
	assert cases.len == 18
	assert cases[0].name() == 'push/4096'
	assert cases[15].name() == 'cursor/65536'
	assert cases[16].name() == 'append many/small to large'
	assert cases[17].name() == 'append many/large to small'
	for i, c in cases {
		if i >= 16 {
			assert c.size == 12_800_000
			assert Case{c.workload, 128 * 24}.measure(2, false).checksum == 128 * 48
		} else {
			assert c.size == if i % 2 == 0 { 4096 } else { 65536 }
			result := Case{c.workload, 512}.measure(2, false)
			assert result.checksum > 0
		}
	}
}

fn test_iteration_counts() {
	assert Case{.push, 128}.measure(2, true).checksum == 2560
	assert Case{.append, 128}.measure(2, true).checksum == 1280
	assert Case{.chars, 4096}.measure(1, false).checksum == 2348
	assert Case{.slice, 4096}.measure(1, false).checksum == 1984
	assert Case{.bytes_in_range, 4096}.measure(1, false).checksum == 1984
	assert Case{.point_to_offset, 512}.measure(2, false).checksum == Case{.cursor, 512}.measure(2, false).checksum
}
