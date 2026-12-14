// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/rope/benches/rope_benchmark.rs.
module ropebenchmark

import tooling.markdownrendererbench as fixtures
import strings
import modules.text.textrope
import time

const seed = u64(9999)
const chunk_size = 128
const append_count = 100_000

// Match util::RandomCharIter using the existing rand 0.9 StdRng fixture.
fn random_char(mut rng fixtures.RandomSource, simple bool) rune {
	draw := rng.range(0, 100)
	if simple {
		if draw < 5 { return `\n` }
	} else {
		if draw < 20 { return [` `, `\n`, `\r`, `\t`]![rng.range(0, 4)] }
		if draw < 33 { return rune(rng.range(int(`α`), int(`ω`) + 1)) }
		if draw < 46 { return [`✋`, `✅`, `❌`, `❎`, `⭐`]![rng.range(0, 5)] }
		if draw < 59 { return [`🍐`, `🏀`, `🍗`, `🎉`]![rng.range(0, 4)] }
	}
	return rune(rng.range(int(`a`), int(`z`) + 1))
}

fn generate_random_text(mut rng fixtures.RandomSource, limit int, simple bool) string {
	mut text := strings.new_builder(limit)
	for {
		ch := random_char(mut rng, simple)
		if text.len + ch.length_in_bytes() > limit { break }
		text.write_rune(ch)
	}
	return text.str()
}

fn generate_random_rope(mut rng fixtures.RandomSource, size int, simple bool) textrope.Rope {
	text := generate_random_text(mut rng, size, simple)
	return textrope.rope_from_str(&text)
}

fn generate_random_rope_ranges(mut rng fixtures.RandomSource, rope &textrope.Rope) []textrope.ByteRange {
	count := rope.len() / 50
	mut ranges := []textrope.ByteRange{cap: count}
	mut start := 0
	for _ in 0 .. count {
		a := rope.clip_offset(rng.range(start, start + 51), .left)
		b := rope.clip_offset(rng.range(a, a + 50), .right)
		if a < b { ranges << textrope.ByteRange{a, b} }
		start = b + 1
	}
	return ranges
}

fn generate_random_rope_points(mut rng fixtures.RandomSource, rope &textrope.Rope) []textrope.Point {
	return []textrope.Point{len: rope.len() / 10, init: rope.offset_to_point(rng.range(0, rope.len()))}
}

pub enum Workload {
	push
	append
	slice
	bytes_in_range
	chars
	clip_point
	point_to_offset
	cursor
	small_to_large
	large_to_small
}

pub struct Case implements Copy {
pub:
	workload Workload
	size int
}

pub fn (c Case) name() string {
	return match c.workload {
		.small_to_large { 'append many/small to large' }
		.large_to_small { 'append many/large to small' }
		else { '${c.workload}/${c.size}' }
	}
}

pub fn rope_benchmarks() []Case {
	mut cases := []Case{}
	for op in [Workload.push, .append, .slice, .bytes_in_range, .chars, .clip_point,
		.point_to_offset, .cursor] {
		for size in [4096, 65536] { cases << Case{op, size} }
	}
	for op in [Workload.small_to_large, .large_to_small] {
		cases << Case{op, chunk_size * append_count}
	}
	return cases
}

pub struct Measurement implements Owned {
pub:
	benchmark Case
	elapsed_ns u64
	checksum u64
}

fn append_many(size int, prepend bool) int {
	assert size % chunk_size == 0
	mut rope := textrope.new_rope()
	small := textrope.rope_from_string('A'.repeat(chunk_size))
	for _ in 0 .. size / chunk_size {
		if prepend {
			mut next := small.clone()
			next.append(rope)
			rope = next
		} else {
			rope.append(small.clone())
		}
	}
	assert rope.len() == size
	return rope.len()
}

// Prepare each batch before starting the clock. Returning an aggregate keeps
// the results observable in optimized builds, including both clipping biases.
pub fn (c Case) measure(iterations int, simple bool) Measurement {
	assert iterations > 0 && c.size > 0
	mut rng := fixtures.seeded_random(seed)
	mut text := ''.to_owned()
	mut sources := []textrope.Rope{}
	mut rope := textrope.new_rope()
	match c.workload {
		.push { text = generate_random_text(mut rng, c.size, simple) }
		.append {
			for _ in 0 .. 5 { sources << generate_random_rope(mut rng, c.size, simple) }
		}
		.small_to_large, .large_to_small {}
		else { rope = generate_random_rope(mut rng, c.size, simple) }
	}
	mut elapsed := u64(0)
	mut checksum := u64(0)
	for _ in 0 .. iterations {
		mut ranges := []textrope.ByteRange{}
		mut points := []textrope.Point{}
		mut offsets := []int{}
		match c.workload {
			.slice, .bytes_in_range { ranges = generate_random_rope_ranges(mut rng, &rope) }
			.clip_point, .point_to_offset { points = generate_random_rope_points(mut rng, &rope) }
			.cursor { offsets = []int{len: rope.len() / 10, init: rng.range(0, rope.len())} }
			else {}
		}
		start := time.sys_mono_now()
		match c.workload {
			.push {
				mut target := textrope.new_rope()
				for _ in 0 .. 10 { target.push(&text) }
				checksum += u64(target.len())
			}
			.append {
				mut target := textrope.new_rope()
				for source in &sources { target.append(source.clone()) }
				checksum += u64(target.len())
			}
			.slice {
				for span in ranges {
					part := rope.slice(span)
					checksum += u64(part.len())
				}
			}
			.bytes_in_range {
				for span in ranges {
					mut bytes := rope.bytes_in_range(span)
					mut count := 0
					for {
						chunk := bytes.next() or { break }
						count += chunk.len
					}
					assert count > 0
					checksum += u64(count)
				}
			}
			.chars {
				mut chars := rope.chars()
				mut count := 0
				for {
					_ := chars.next() or { break }
					count++
				}
				assert count > 0
				checksum += u64(count)
			}
			.clip_point {
				for point in points {
					left := rope.clip_point(point, .left)
					right := rope.clip_point(point, .right)
					checksum += u64(left.row) + left.column + right.row + right.column
				}
			}
			.point_to_offset {
				for point in points { checksum += u64(rope.point_to_offset(point)) }
			}
			.cursor {
				for offset in offsets {
					cursor := rope.cursor(offset)
					checksum += u64(cursor.offset())
				}
			}
			.small_to_large, .large_to_small {
				checksum += u64(append_many(c.size, c.workload == .large_to_small))
			}
		}
		elapsed += u64(time.sys_mono_now() - start)
	}
	return Measurement{c, elapsed, checksum}
}
