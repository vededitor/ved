module noderuntime

import strconv

// Semver's total ordering includes build metadata; precedence alone does not.
pub struct Version implements IClone {
pub:
	major u64
	minor u64
	patch u64
	pre string
	build string
}

pub fn parse_version(text &string) !Version {
	mut core := text.clone()
	mut build := ''
	mut pre := ''
	if plus := core.index('+') { build = core[plus + 1..].clone(); core = core[..plus].clone(); validate_identifiers(&build, false)! }
	if dash := core.index('-') { pre = core[dash + 1..].clone(); core = core[..dash].clone(); validate_identifiers(&pre, true)! }
	parts := core.split('.')
	if parts.len != 3 { return error('semantic version must have major.minor.patch') }
	mut numbers := []u64{}
	for part in parts {
		if !digits(&part) || (part.len > 1 && part[0] == `0`) { return error('invalid semantic version numeric component: ${part}') }
		numbers << strconv.parse_uint(part, 10, 64)!
	}
	return Version{major: numbers[0], minor: numbers[1], patch: numbers[2], pre: pre, build: build}
}

fn digits(text &string) bool {
	if text.len == 0 { return false }
	for byte in text.bytes() { if byte < `0` || byte > `9` { return false } }
	return true
}

fn validate_identifiers(text &string, prerelease bool) ! {
	for part in text.split('.') {
		if part.len == 0 { return error('empty semantic version identifier') }
		for byte in part.bytes() { if !((byte >= `0` && byte <= `9`) || (byte >= `a` && byte <= `z`) || (byte >= `A` && byte <= `Z`) || byte == `-`) { return error('invalid semantic version identifier: ${part}') } }
		if prerelease && digits(&part) && part.len > 1 && part[0] == `0` { return error('numeric prerelease identifier has a leading zero') }
	}
}

pub fn (version &Version) str() string {
	mut value := '${version.major}.${version.minor}.${version.patch}'
	if version.pre != '' { value += '-' + version.pre }
	if version.build != '' { value += '+' + version.build }
	return value
}

fn compare_identifiers(left &string, right &string, prerelease bool) int {
	if *left == *right { return 0 }
	if left.len == 0 { return if prerelease { 1 } else { -1 } }
	if right.len == 0 { return if prerelease { -1 } else { 1 } }
	a := left.split('.')
	b := right.split('.')
	for i in 0 .. if a.len < b.len { a.len } else { b.len } {
		if a[i] == b[i] { continue }
		an := digits(&a[i]); bn := digits(&b[i])
		if an && !bn { return -1 }
		if !an && bn { return 1 }
		if an {
			av := a[i].trim_left('0'); bv := b[i].trim_left('0')
			if av.len != bv.len { return if av.len < bv.len { -1 } else { 1 } }
			if av != bv { return if av < bv { -1 } else { 1 } }
			if a[i].len != b[i].len { return if a[i].len < b[i].len { -1 } else { 1 } }
		}
		return if a[i] < b[i] { -1 } else { 1 }
	}
	return if a.len < b.len { -1 } else { 1 }
}

pub fn (left &Version) compare(right &Version) int {
	if left.major != right.major { return if left.major < right.major { -1 } else { 1 } }
	if left.minor != right.minor { return if left.minor < right.minor { -1 } else { 1 } }
	if left.patch != right.patch { return if left.patch < right.patch { -1 } else { 1 } }
	pre := compare_identifiers(&left.pre, &right.pre, true)
	if pre != 0 { return pre }
	return compare_identifiers(&left.build, &right.build, false)
}

pub enum VersionStrategyKind { pin latest }
pub struct VersionStrategy['a] {
pub:
	kind VersionStrategyKind
	version &'a Version
}

pub fn should_install_npm_package_version(installed &Version, strategy VersionStrategy) bool {
	comparison := installed.compare(strategy.version)
	return if strategy.kind == .pin { comparison != 0 } else { comparison < 0 }
}
