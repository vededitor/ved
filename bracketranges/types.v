// SPDX-License-Identifier: GPL-3.0-or-later
module bracketranges

pub struct ByteRange implements Copy {
pub:
	start int
	end   int
}

pub struct RowRange implements Copy {
pub:
	start u32
	end   u32
}

pub struct RangePair implements Copy {
pub:
	open  ByteRange
	close ByteRange
}

pub struct BracketMatch implements Owned, IClone {
pub:
	open_range         ByteRange
	close_range        ByteRange
	newline_only       bool
	syntax_layer_depth int
pub mut:
	color_index ?int
}

pub fn (value BracketMatch) bracket_ranges() RangePair {
	result := RangePair{ open: value.open_range, close: value.close_range }
	drop_owned(value)
	return result
}

pub struct BracketMatches implements Owned, IClone {
pub mut:
	entries []BracketMatch
}

pub struct ChunkMatches implements Owned, IClone {
pub:
	rows     RowRange
	brackets BracketMatches
}

pub struct BracketsByChunks implements Owned, IClone {
pub mut:
	entries []ChunkMatches
}

pub struct KnownChunks implements Owned, IClone {
pub:
	rows []RowRange
}

struct PatternKey implements Copy {
	grammar_index int
	pattern_index int
}

struct Delimiter implements Copy {
	start   int
	end     int
	pattern PatternKey
}

struct DelimiterPair implements Copy {
	open  Delimiter
	close Delimiter
}

struct BracketMatchCandidate implements Owned, IClone {
	bracket_match   BracketMatch
	pattern         PatternKey
	rainbow_exclude bool
}

fn (candidate &BracketMatchCandidate) open_delimiter() Delimiter {
	return Delimiter{
		start:   candidate.bracket_match.open_range.start
		end:     candidate.bracket_match.open_range.end
		pattern: candidate.pattern
	}
}

fn (candidate &BracketMatchCandidate) close_delimiter() Delimiter {
	return Delimiter{
		start:   candidate.bracket_match.close_range.start
		end:     candidate.bracket_match.close_range.end
		pattern: candidate.pattern
	}
}

struct PatternSet implements Owned {
mut:
	entries []PatternKey
}

fn (set &PatternSet) has(value &PatternKey) bool { return *value in set.entries }

fn (mut set PatternSet) insert(value PatternKey) {
	if !set.has(value) { set.entries << value }
}

struct DelimiterSet implements Owned {
mut:
	entries []Delimiter
}

fn (set &DelimiterSet) has(value &Delimiter) bool { return *value in set.entries }

fn (mut set DelimiterSet) insert(value Delimiter) {
	if !set.has(value) { set.entries << value }
}

fn (set &DelimiterSet) for_pattern(pattern PatternKey) []Delimiter {
	mut result := []Delimiter{}
	for value in set.entries {
		if value.pattern == pattern { result << value }
	}
	return result
}

struct PairSet implements Owned {
mut:
	entries []DelimiterPair
}

fn (set &PairSet) has(value &DelimiterPair) bool { return *value in set.entries }

fn (mut set PairSet) insert(value DelimiterPair) {
	if !set.has(value) { set.entries << value }
}

struct KindsByPattern implements Owned {
	pattern PatternKey
mut:
	opens  []u16
	closes []u16
}

struct UnambiguousKind implements Copy {
	pattern PatternKey
	open    u16
	close   u16
}

struct DelimiterPairCounts implements Owned {
mut:
	opens  map[string]int
	closes map[string]int
}

fn (counts &DelimiterPairCounts) uniquely_paired(open Delimiter, close Delimiter) bool {
	return counts.opens[open.key()] == 1 && counts.closes[close.key()] == 1
}

fn (value Delimiter) key() string {
	return '${value.start}:${value.end}:${value.pattern.grammar_index}:${value.pattern.pattern_index}'
}

fn compare_range(a &ByteRange, b &ByteRange) int {
	if a.start != b.start { return if a.start < b.start { -1 } else { 1 } }
	return if a.end < b.end {
		-1
	} else if a.end > b.end {
		1
	} else {
		0
	}
}

fn compare_delimiter(a &Delimiter, b &Delimiter) int {
	if a.start != b.start { return if a.start < b.start { -1 } else { 1 } }
	if a.end != b.end { return if a.end < b.end { -1 } else { 1 } }
	if a.pattern.grammar_index != b.pattern.grammar_index {
		return if a.pattern.grammar_index < b.pattern.grammar_index { -1 } else { 1 }
	}
	return if a.pattern.pattern_index < b.pattern.pattern_index {
		-1
	} else if a.pattern.pattern_index > b.pattern.pattern_index {
		1
	} else {
		0
	}
}

fn compare_pair(a &DelimiterPair, b &DelimiterPair) int {
	first := compare_delimiter(&a.open, &b.open)
	return if first != 0 { first } else { compare_delimiter(&a.close, &b.close) }
}

fn contains(range ByteRange, offset int) bool { return range.start <= offset && offset < range.end }

fn overlaps(a ByteRange, b ByteRange) bool { return a.start < b.end && b.start < a.end }

// Inclusive bracket end versus the half-open chunk: an equal end/start overlaps.
fn pair_overlaps_chunk(open ByteRange, close ByteRange, chunk ByteRange) bool {
	return open.start < chunk.end && close.end >= chunk.start
}

struct CandidateIndices implements Owned {
	entries []int
}

fn bogus_candidates(candidates &[]BracketMatchCandidate, patterns &PatternSet) CandidateIndices {
	mut indices := []int{}
	for i in 0 .. candidates.len {
		if patterns.has(candidates[i].pattern) { indices << i }
	}
	return CandidateIndices{ entries: indices }
}
