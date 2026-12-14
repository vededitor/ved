//! `ep split` implementation.
//!
//! This command splits a JSONL dataset into multiple files based on size specifications,
//! with optional stratification by a JSON field.
//!
//! # Usage
//!
//! ```text
//! ep split [--stratify=<field>] [input.jsonl] <out1>=<size1> <out2>=<size2> ...
//! ```
//!
//! If `input.jsonl` is not provided or is `-`, reads from stdin.
//!
//! # Size specifications
//!
//! - `80%` - percentage of total examples (lines)
//! - `100` - approximate absolute count of examples (lines)
//! - `rest` - all remaining items (only one split can use this)
//!
//! # Stratification
//!
//! The `--stratify` flag controls how examples are grouped before splitting:
//!
//! - `cursor-path` (default): group by the `cursor_path` JSON field
//! - `project`: group by the first component of the `cursor_path` JSON field
//! - `repo`: group by the `repository_url` JSON field
//! - `none`: no grouping, split individual examples
//!
//! When stratifying, the split ensures each output file contains examples from
//! non-overlapping groups. Size specifications always apply to the number of
//! examples (lines), with whole groups assigned greedily to meet the target.
//! Examples missing the stratification field are treated as individual groups.

// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed contributors. Translation of edit_prediction_cli/src/split_dataset.rs.
module splitdataset

import encoding.utf8
import json2
import math
import os
import strconv

#include "@VMODROOT/modules/agent/edit_prediction/splitdataset/native_io.h"
fn C.zed_split_open(&char, int) voidptr
fn C.zed_split_stdin() voidptr
fn C.zed_split_read(voidptr, &u8, int) int
fn C.zed_split_write(voidptr, &u8, int) int
fn C.zed_split_flush(voidptr) int
fn C.zed_split_close(voidptr)

/// `ep split` CLI args.
pub struct SplitArgs {
pub:
	/// Random seed for reproducibility
	seed ?u64
	/// Stratification field for splitting the dataset
	stratify Stratify = .cursor_path
}

pub enum Stratify { cursor_path project repo none }
pub enum SizeKind { percentage absolute rest }

pub struct SplitSize {
pub:
	kind SizeKind
	percentage f64
	count u64
}

pub struct SplitSpec implements IClone {
pub:
	path string
	size SplitSize
}

// The external rand::StdRng + SliceRandom implementation owns its RNG state.
// Hosts receive the unchanged u64 seed (or none for OS entropy); no substitute
// RNG silently changes seeded output.
pub interface Shuffler {
mut:
	shuffle(mut groups [][]string, seed ?u64) !
}

pub struct MissingShuffler {}

pub fn (mut _ MissingShuffler) shuffle(mut groups [][]string, seed ?u64) ! {
	return error('rand::StdRng/SliceRandom adapter is not connected')
}

struct NativeStream implements Drop {
mut:
	stream voidptr
	close_on_drop bool
}

fn (mut file NativeStream) drop() {
	if file.close_on_drop && file.stream != unsafe { nil } {
		C.zed_split_close(file.stream)
		file.stream = unsafe { nil }
	}
}

pub fn parse_split_spec(spec &string) !SplitSpec {
	equal := spec.last_index('=') or {
		return error("invalid split spec '${*spec}': expected <path>=<size>")
	}
	path := (*spec)[..equal]
	size_text := (*spec)[equal + 1..]
	mut size := SplitSize{}
	if size_text == 'rest' {
		size = SplitSize{kind: .rest}
	} else if size_text.ends_with('%') {
		percentage_text := size_text.trim_right('%')
		// Rust FromStr accepts a leading + and exponents, without whitespace
		// or the digit separators accepted by V's floating-point parser.
		if percentage_text.len == 0 || percentage_text.trim_space() != percentage_text || percentage_text.contains('_') {
			return error("invalid percentage '${percentage_text}' in '${*spec}'")
		}
		percentage := strconv.atof64(percentage_text.clone()) or {
			return error("invalid percentage '${percentage_text}' in '${*spec}'")
		}
		if math.is_nan(percentage) || percentage < 0 || percentage > 100 {
			return error('percentage must be between 0 and 100, got ${percentage}')
		}
		size = SplitSize{kind: .percentage, percentage: percentage / 100.0}
	} else {
		count := parse_unsigned_count(&size_text) or {
			return error("invalid count '${size_text}' in '${*spec}'")
		}
		size = SplitSize{kind: .absolute, count: count}
	}
	return SplitSpec{path: path, size: size}
}

// Returned lines own their bytes. The stdin handle is borrowed and stays open.
pub fn read_lines_from_input(input ?string) ![]string {
	mut file := NativeStream{}
	if path := input {
		if path.contains('\x00') { return error("failed to open '${path}'") }
		file.stream = C.zed_split_open(path.str, 0)
		file.close_on_drop = true
		if file.stream == unsafe { nil } { return error("failed to open '${path}'") }
	} else {
		file.stream = C.zed_split_stdin()
	}
	mut bytes := []u8{}
	mut buffer := [4096]u8{}
	for {
		count := C.zed_split_read(file.stream, &buffer[0], buffer.len)
		if count < 0 { return error('failed to read input lines') }
		if count == 0 { break }
		bytes << buffer[..count]
	}
	text := bytes.bytestr()
	if !utf8.validate_str(text) { return error('failed to read input lines: invalid UTF-8') }
	return lines_from_text(&text)
}

fn lines_from_text(text &string) []string {
	mut lines := []string{}
	mut start := 0
	for i in 0 .. text.len {
		if (*text)[i] == `\n` {
			end := if i > start && (*text)[i - 1] == `\r` { i - 1 } else { i }
			lines << (*text)[start..end]
			start = i + 1
		}
	}
	if start < text.len { lines << (*text)[start..] }
	return lines
}

pub fn compute_split_counts(specs &[]SplitSpec, total int) ![]int {
	assert total >= 0
	mut counts := []int{len: specs.len}
	mut remaining := total
	mut rest_index := -1
	for i in 0 .. specs.len {
		spec := &(*specs)[i]
		match spec.size.kind {
			.percentage {
				count := int(math.round(f64(total) * spec.size.percentage))
				counts[i] = if count < remaining { count } else { remaining }
				remaining -= counts[i]
			}
			.absolute {
				counts[i] = if spec.size.count < u64(remaining) { int(spec.size.count) } else { remaining }
				remaining -= counts[i]
			}
			.rest {
				if rest_index >= 0 { return error("only one split can use 'rest'") }
				rest_index = i
			}
		}
	}
	if rest_index >= 0 { counts[rest_index] = remaining }
	return counts
}

pub fn write_lines_to_file(path &string, lines &[]string) ! {
	parent := os.dir(*path)
	if parent.len > 0 && parent != '.' {
		os.mkdir_all(parent) or { return error("failed to create directory '${parent}'") }
	}
	if path.contains('\x00') { return error("failed to create '${*path}'") }
	file := NativeStream{stream: C.zed_split_open(path.str, 1), close_on_drop: true}
	if file.stream == unsafe { nil } { return error("failed to create '${*path}'") }
	for i in 0 .. lines.len {
		line := &(*lines)[i]
		if C.zed_split_write(file.stream, line.str, line.len) != 0 || C.zed_split_write(file.stream, c'\n', 1) != 0 {
			return error("failed to write to '${*path}'")
		}
	}
	if C.zed_split_flush(file.stream) != 0 { return error("failed to flush '${*path}'") }
}

pub fn run_split(args &SplitArgs, inputs &[]string, mut rng Shuffler) ! {
	if inputs.len == 0 {
		return error('usage: ep split [input.jsonl] train.jsonl=80% valid.jsonl=rest')
	}
	mut input_path := ?string(none)
	mut spec_start := 0
	if !(*inputs)[0].contains('=') {
		if (*inputs)[0] != '-' { input_path = (*inputs)[0].clone() }
		spec_start = 1
	}
	if spec_start == inputs.len { return error('no split specifications provided') }
	mut specs := []SplitSpec{}
	for i in spec_start .. inputs.len { specs << parse_split_spec(&(*inputs)[i])! }
	lines := read_lines_from_input(input_path)!
	if lines.len == 0 {
		for i in 0 .. specs.len { write_lines_to_file(&specs[i].path, &[]string{})! }
		return
	}
	mut groups := group_lines(&lines, args.stratify)
	if args.stratify != .none {
		eprintln('Stratifying by ${args.stratify} (${groups.len} unique groups, ${lines.len} examples)')
	} else {
		eprintln('No stratification, splitting ${lines.len} examples by line')
	}
	rng.shuffle(mut groups, args.seed)!
	outputs := split_groups(groups, &specs, lines.len)!
	for i in 0 .. specs.len {
		write_lines_to_file(&specs[i].path, &outputs[i])!
		eprintln('${specs[i].path}: ${outputs[i].len} examples')
	}
}

// Consumes shuffled groups, matching Rust's into_iter. Copying nested buffers
// at this boundary gives the returned output independent storage in V.
pub fn split_groups(groups [][]string, specs &[]SplitSpec, total int) ![][]string {
	targets := compute_split_counts(specs, total)!
	mut rest_index := -1
	for i in 0 .. specs.len { if (*specs)[i].size.kind == .rest { rest_index = i; break } }
	mut outputs := [][]string{len: specs.len}
	mut cursor := 0
	for split_index in 0 .. targets.len {
		if split_index == rest_index { continue }
		mut accumulated := 0
		for accumulated < targets[split_index] && cursor < groups.len {
			accumulated += groups[cursor].len
			for j in 0 .. groups[cursor].len { outputs[split_index] << groups[cursor][j].clone() }
			cursor++
		}
	}
	if rest_index >= 0 {
		for cursor < groups.len {
			for j in 0 .. groups[cursor].len { outputs[rest_index] << groups[cursor][j].clone() }
			cursor++
		}
	}
	return outputs
}

/// Groups lines by the specified stratification field.
///
/// When `stratify` is `None`, each line becomes its own group.
/// When a line is missing the stratification field, it is also placed in its own group.
pub fn group_lines(lines &[]string, stratify Stratify) [][]string {
	mut ungrouped := [][]string{}
	mut groups := map[string][]string{}
	for i in 0 .. lines.len {
		if stratify == .none { ungrouped << [(*lines)[i].clone()]; continue }
		if key := group_key(&(*lines)[i], stratify) {
			groups[key] << (*lines)[i].clone()
		} else {
			ungrouped << [(*lines)[i].clone()]
		}
	}
	mut keys := groups.keys()
	keys.sort()
	mut result := [][]string{}
	for i in 0 .. keys.len { result << groups[keys[i]].clone() }
	for i in 0 .. ungrouped.len { result << ungrouped[i].clone() }
	return result
}

fn group_key(line &string, stratify Stratify) ?string {
	json := json2.decode[json2.Any](*line, strict: true) or { return none }
	if json !is map[string]json2.Any { return none }
	field := if stratify == .repo { 'repository_url' } else { 'cursor_path' }
	value := json[field] or { return none }
	if value !is string { return none }
	if stratify == .project {
		for i in 0 .. value.len {
			if value[i] == `/` || value[i] == `\\` { return value[..i] }
		}
	}
	return value.clone()
}

fn parse_unsigned_count(text &string) ?u64 {
 start := if text.starts_with('+') { 1 } else { 0 }
 if start == text.len { return none }
 mut count := u64(0)
 for i in start .. text.len {
  ch := (*text)[i]
  if ch < `0` || ch > `9` { return none }
  digit := u64(ch - `0`)
  if count > u64(18446744073709551615) / 10 || (count == u64(18446744073709551615) / 10 && digit > 5) { return none }
  count = count * 10 + digit
 }
 return count
}
