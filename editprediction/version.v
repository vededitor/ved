// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

struct SemanticVersion implements Owned, IClone {
	major      u64
	minor      u64
	patch      u64
	prerelease []string
	build      []string
	raw        string
}

fn parse_semantic_version(value string) !SemanticVersion {
	if value.len == 0 { return error('empty semantic version') }
	build_parts := value.split('+')
	if build_parts.len > 2 { return error('invalid semantic version build metadata') }
	if build_parts.len == 2 { validate_version_identifiers(build_parts[1], false)! }
	base := build_parts[0]
	mut core := base.clone()
	mut prerelease := []string{}
	if dash := base.index('-') {
		core = base[..dash].clone()
		suffix := base[dash + 1..].clone()
		validate_version_identifiers(suffix.clone(), true)!
		prerelease = suffix.split('.')
	}
	numbers := core.split('.')
	if numbers.len != 3 { return error('semantic version requires major.minor.patch') }
	return SemanticVersion{
		major:      parse_version_number(numbers[0])!
		minor:      parse_version_number(numbers[1])!
		patch:      parse_version_number(numbers[2])!
		prerelease: prerelease
		build:      if build_parts.len == 2 {
			build_parts[1].split('.')
		} else {
			[]string{}
		}
		raw:        value.clone()
	}
}

fn parse_version_number(value string) !u64 {
	if value.len == 0 || (value.len > 1 && value[0] == `0`) {
		return error('invalid semantic version number')
	}
	mut result := u64(0)
	for byte in value {
		if byte < `0` || byte > `9` { return error('invalid semantic version number') }
		digit := u64(byte - `0`)
		if result > (~u64(0) - digit) / 10 { return error('semantic version number overflow') }
		result = result * 10 + digit
	}
	return result
}

fn validate_version_identifiers(value string, prerelease bool) ! {
	for part in value.split('.') {
		if part.len == 0 { return error('empty semantic version identifier') }
		mut numeric := true
		for byte in part {
			if !((byte >= `0` && byte <= `9`) || (byte >= `a` && byte <= `z`) || (byte >= `A` && byte <= `Z`) || byte == `-`) {
				return error('invalid semantic version identifier')
			}
			if byte < `0` || byte > `9` { numeric = false }
		}
		if prerelease && numeric && part.len > 1 && part[0] == `0` {
			return error('leading zero in semantic version prerelease')
		}
	}
}

fn semantic_version_less(left &SemanticVersion, right &SemanticVersion) bool {
	if left.major != right.major { return left.major < right.major }
	if left.minor != right.minor { return left.minor < right.minor }
	if left.patch != right.patch { return left.patch < right.patch }
	if left.prerelease.len == 0 && right.prerelease.len > 0 { return false }
	if left.prerelease.len > 0 && right.prerelease.len == 0 { return true }
	pre := compare_version_identifiers(&left.prerelease, &right.prerelease, false)
	if pre != 0 { return pre < 0 }
	return compare_version_identifiers(&left.build, &right.build, true) < 0
}

fn compare_version_identifiers(left &[]string, right &[]string, build bool) int {
	count := if left.len < right.len { left.len } else { right.len }
	for i in 0 .. count {
		a := left[i].clone()
		b := right[i].clone()
		if a == b { continue }
		an := numeric_identifier(a.clone())
		bn := numeric_identifier(b.clone())
		if an != bn { return if an { -1 } else { 1 } }
		if an {
			av := if build { a.trim_left('0') } else { a.clone() }
			bv := if build { b.trim_left('0') } else { b.clone() }
			if av.len != bv.len { return if av.len < bv.len { -1 } else { 1 } }
			if av != bv { return if av < bv { -1 } else { 1 } }
			if a.len != b.len { return if a.len < b.len { -1 } else { 1 } }
		} else {
			return if a < b { -1 } else { 1 }
		}
	}
	if left.len == right.len { return 0 }
	return if left.len < right.len { -1 } else { 1 }
}

fn numeric_identifier(value string) bool {
	if value.len == 0 { return false }
	for byte in value { if byte < `0` || byte > `9` { return false } }
	return true
}
