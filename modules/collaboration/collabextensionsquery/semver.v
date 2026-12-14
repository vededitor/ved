// SPDX-License-Identifier: GPL-3.0-or-later
module collabextensionsquery

import strconv

pub struct Version implements IClone {
pub:
	numbers [3]u64
	pre     string
	build   string
}

// Rust semver::Version's total order includes BuildMetadata after prerelease,
// and its parser uses u64 components. V's standard SemVer precedence comparator
// intentionally omits build metadata, so use the source crate's total order.
pub fn parse_version(input string) ?Version {
	mut version := input
	mut build := ''
	mut pre := ''
	if index := version.index('+') {
		build = version[index + 1..]
		if !valid_identifiers(build, false) { return none }
		version = version[..index]
	}
	if index := version.index('-') {
		pre = version[index + 1..]
		if !valid_identifiers(pre, true) { return none }
		version = version[..index]
	}
	parts := version.split('.')
	if parts.len != 3 { return none }
	mut numbers := [3]u64{}
	for index in 0 .. 3 {
		if !digits(parts[index]) || parts[index].len > 1 && parts[index][0] == `0` { return none }
		numbers[index] = strconv.parse_uint(parts[index], 10, 64) or { return none }
	}
	return Version{ numbers: numbers, pre: pre, build: build }
}

fn digits(value &string) bool {
	if value.len == 0 { return false }
	for byte in value { if byte < `0` || byte > `9` { return false } }
	return true
}

fn valid_identifiers(value &string, prerelease bool) bool {
	for part in value.split('.') {
		if part.len == 0 { return false }
		for byte in part {
			if !((byte >= `0` && byte <= `9`) || (byte >= `A` && byte <= `Z`) || (byte >= `a` && byte <= `z`) || byte == `-`) {
				return false
			}
		}
		if prerelease && digits(part) && part.len > 1 && part[0] == `0` { return false }
	}
	return true
}

fn cmp_string(left string, right string) int {
	return if left < right {
		-1
	} else if left > right {
		1
	} else {
		0
	}
}

fn cmp_int(left int, right int) int {
	return if left < right {
		-1
	} else if left > right {
		1
	} else {
		0
	}
}

fn compare_identifiers(left string, right string, build bool) int {
	if left == right { return 0 }
	if !build {
		if left == '' { return 1 }
		if right == '' { return -1 }
	}
	a := left.split('.')
	b := right.split('.')
	for index in 0 .. a.len {
		if index >= b.len { return 1 }
		if a[index] == b[index] { continue }
		an := digits(a[index]) || build && a[index] == ''
		bn := digits(b[index]) || build && b[index] == ''
		mut order := 0
		if an && bn {
			av := a[index].trim_left('0')
			bv := b[index].trim_left('0')
			order = cmp_int(av.len, bv.len)
			if order == 0 { order = cmp_string(av, bv) }
			if order == 0 && build { order = cmp_int(a[index].len, b[index].len) }
		} else if an != bn {
			order = if an { -1 } else { 1 }
		} else {
			order = cmp_string(a[index], b[index])
		}
		if order != 0 { return order }
	}
	return cmp_int(a.len, b.len)
}

pub fn compare_versions(left &Version, right &Version) int {
	for index in 0 .. 3 {
		if left.numbers[index] != right.numbers[index] {
			return if left.numbers[index] < right.numbers[index] { -1 } else { 1 }
		}
	}
	pre := compare_identifiers(left.pre, right.pre, false)
	if pre != 0 { return pre }
	return compare_identifiers(left.build, right.build, true)
}

pub fn (version &Version) str() string {
	mut text := '${version.numbers[0]}.${version.numbers[1]}.${version.numbers[2]}'
	if version.pre.len > 0 { text += '-' + version.pre }
	if version.build.len > 0 { text += '+' + version.build }
	return text
}
