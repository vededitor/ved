// SPDX-License-Identifier: GPL-3.0-or-later
module markdownrendererbench

import math.bits

// Reproduce rand 0.9.4 StdRng for deterministic benchmark inputs only.
struct FixtureRandom {
mut:
	state [16]u32
	block [16]u32
	index int = 16
}

pub fn seeded_random(value u64) RandomSource {
	mut rng := FixtureRandom{}
	rng.state[0] = 0x61707865
	rng.state[1] = 0x3320646e
	rng.state[2] = 0x79622d32
	rng.state[3] = 0x6b206574
	// SeedableRng expands the seed into eight little-endian PCG32 words.
	mut state := value
	for i in 4 .. 12 {
		state = state * u64(6364136223846793005) + u64(11634580027462260723)
		word := u32(((state >> 18) ^ state) >> 27)
		rotation := int(state >> 59)
		rng.state[i] = if rotation == 0 { word } else { bits.rotate_left_32(word, -rotation) }
	}
	return rng
}

fn (mut rng FixtureRandom) quarter_round(a int, b int, c int, d int) {
	rng.block[a] += rng.block[b]
	rng.block[d] = bits.rotate_left_32(rng.block[d] ^ rng.block[a], 16)
	rng.block[c] += rng.block[d]
	rng.block[b] = bits.rotate_left_32(rng.block[b] ^ rng.block[c], 12)
	rng.block[a] += rng.block[b]
	rng.block[d] = bits.rotate_left_32(rng.block[d] ^ rng.block[a], 8)
	rng.block[c] += rng.block[d]
	rng.block[b] = bits.rotate_left_32(rng.block[b] ^ rng.block[c], 7)
}

fn (mut rng FixtureRandom) next_word() u32 {
	if rng.index == 16 {
		rng.block = rng.state
		// ChaCha12 uses six column/diagonal pairs and a 64-bit block counter.
		for _ in 0 .. 6 {
			for i in 0 .. 4 {
				rng.quarter_round(i, 4 + i, 8 + i, 12 + i)
			}
			for i in 0 .. 4 {
				rng.quarter_round(i, 4 + (i + 1) % 4, 8 + (i + 2) % 4, 12 + (i + 3) % 4)
			}
		}
		for i in 0 .. 16 {
			rng.block[i] += rng.state[i]
		}
		rng.state[12]++
		if rng.state[12] == 0 { rng.state[13]++ }
		rng.index = 0
	}
	rng.index++
	return rng.block[rng.index - 1]
}

fn (mut rng FixtureRandom) boolean() bool {
	return rng.next_word() >> 31 != 0
}

fn (mut rng FixtureRandom) range(lower int, upper_exclusive int) int {
	assert lower >= 0 && lower < upper_exclusive
	width := u64(upper_exclusive - lower)
	product := u64(rng.next_word()) * width
	mut offset := int(product >> 32)
	// Match rand's single-sample range correction, including stream consumption.
	low := u64(u32(product))
	if low > (u64(1) << 32) - width {
		extra := (u64(rng.next_word()) * width) >> 32
		if low + extra > max_u32 { offset++ }
	}
	return lower + offset
}

// crates/benchmarks/src/bench_utils.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
const identifier_parts = ['alpha', 'beta', 'gamma', 'delta', 'epsilon', 'zeta', 'theta',
	'lambda', 'sigma', 'omega']

fn (mut rng FixtureRandom) rust_identifier(salt int) string {
	part := identifier_parts[rng.range(0, identifier_parts.len)]
	suffix := rng.range(0, 10000)
	return '${part}_${salt}_${suffix}'
}

fn (mut rng FixtureRandom) rust_file(line_count int) []string {
	assert line_count >= 0
	if line_count < 15 {
		return []string{len: line_count, init: '// generated benchmark line ${index}'}
	}
	mut lines := [
		'use anyhow::{Context as _, Result};',
		'use collections::HashMap;',
		'',
		'#[derive(Clone, Debug)]',
		'pub struct WorkspaceSnapshot {',
		'    buffers: HashMap<String, usize>,',
		'    version: usize,',
		'}',
		'',
		'impl WorkspaceSnapshot {',
	]
	// Ten header lines and five footer lines surround twelve-line functions.
	body_lines := line_count - 15
	function_count := body_lines / 12
	for function_index in 0 .. function_count {
		function_name := rng.rust_identifier(function_index)
		argument_name := rng.rust_identifier(function_index + 1000)
		local_name := rng.rust_identifier(function_index + 2000)
		branch_name := rng.rust_identifier(function_index + 3000)
		multiplier := rng.range(2, 17)
		offset := rng.range(1, 128)
		lines << [
			'    pub fn ${function_name}(&mut self, ${argument_name}: usize) -> Result<usize> {',
			'        let mut ${local_name} = ${argument_name}.saturating_mul(${multiplier});',
			'        if ${local_name} % 2 == 0 {',
			'            ${local_name} = ${local_name}.saturating_add(self.version + ${offset});',
			'        } else {',
			'            ${local_name} = ${local_name}.saturating_sub(${offset});',
			'        }',
			'        let ${branch_name} = self.buffers.len().saturating_add(${local_name});',
			'        self.version = self.version.saturating_add(${branch_name});',
			'        Ok(${branch_name})',
			'    }',
			'',
		]
	}
	for i in 0 .. body_lines % 12 {
		name := rng.rust_identifier(function_count + 4000 + i)
		lines << '    // benchmark filler ${name}'
	}
	lines << '}'
	lines << ''
	lines << 'pub fn normalize_path(path: &str) -> String {'
	lines << "    path.replace('\\\\', \"/\")"
	lines << '}'
	return lines
}
