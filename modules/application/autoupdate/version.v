// SPDX-License-Identifier: GPL-3.0-or-later
module autoupdate

// semver::Version's total ordering includes build metadata. V's semver equality
// omits it, so the small value adapter below retains Rust's u64 and total order.
pub struct Version implements IClone {
pub:
	major u64
	minor u64
	patch u64
pub mut:
	pre   string
	build string
}

fn decimal(text string, leading_zeros bool) !u64 {
	if text.len == 0 || (!leading_zeros && text.len > 1 && text[0] == `0`) {
		return error('invalid numeric version component')
	}
	mut value := u64(0)
	for b in text.bytes() {
		if b < `0` || b > `9` { return error('invalid numeric version component') }
		digit := u64(b - `0`)
		if value > (u64(18446744073709551615) - digit) / 10 {
			return error('version component overflows u64')
		}
		value = value * 10 + digit
	}
	return value
}

fn numeric(text string) bool {
	if text.len == 0 { return false }
	for b in text.bytes() { if b < `0` || b > `9` { return false } }
	return true
}

fn identifiers(text string, prerelease bool) ! {
	if text.len == 0 { return error('empty version identifier') }
	for part in text.split('.') {
		if part.len == 0 { return error('empty version identifier') }
		for b in part.bytes() {
			if !((b >= `a` && b <= `z`) || (b >= `A` && b <= `Z`) || (b >= `0` && b <= `9`) || b == `-`) {
				return error('invalid version identifier')
			}
		}
		if prerelease && numeric(part.clone()) && part.len > 1 && part[0] == `0` {
			return error('numeric prerelease has a leading zero')
		}
	}
}

pub fn parse_version(text string) !Version {
	mut base := text.clone()
	mut build := ''
	mut pre := ''
	if index := base.index('+') {
		build = base[index + 1..].clone()
		base = base[..index].clone()
		identifiers(build.clone(), false)!
	}
	if index := base.index('-') {
		pre = base[index + 1..].clone()
		base = base[..index].clone()
		identifiers(pre.clone(), true)!
	}
	parts := base.split('.')
	if parts.len != 3 { return error('version must have three numeric components') }
	return Version{ major: decimal(parts[0], false)!, minor: decimal(parts[1], false)!, patch: decimal(parts[2], false)!, pre: pre, build: build }
}

pub fn (version &Version) str() string {
	pre := if version.pre.len > 0 { '-' + version.pre } else { '' }
	build := if version.build.len > 0 { '+' + version.build } else { '' }
	return '${version.major}.${version.minor}.${version.patch}${pre}${build}'
}

pub fn (version &Version) release() Version {
	return Version{ major: version.major, minor: version.minor, patch: version.patch }
}

pub fn (version &Version) equal(other &Version) bool {
	return version.major == other.major && version.minor == other.minor && version.patch == other.patch && version.pre == other.pre && version.build == other.build
}

fn identifiers_compare(a string, b string, prerelease bool) int {
	if a == b { return 0 }
	if a.len == 0 { return if prerelease { 1 } else { -1 } }
	if b.len == 0 { return if prerelease { -1 } else { 1 } }
	left := a.split('.')
	right := b.split('.')
	for i in 0 .. left.len {
		if i >= right.len { return 1 }
		x := left[i].clone()
		y := right[i].clone()
		if x == y { continue }
		nx := numeric(x.clone())
		ny := numeric(y.clone())
		if nx != ny { return if nx { -1 } else { 1 } }
		if nx {
			xx := x.trim_left('0')
			yy := y.trim_left('0')
			if xx.len != yy.len { return if xx.len < yy.len { -1 } else { 1 } }
			if xx != yy { return if xx < yy { -1 } else { 1 } }
			if x.len != y.len { return if x.len < y.len { -1 } else { 1 } }
		}
		return if x < y { -1 } else { 1 }
	}
	return if left.len < right.len { -1 } else { 0 }
}

pub fn (version &Version) compare(other &Version) int {
	if version.major != other.major { return if version.major < other.major { -1 } else { 1 } }
	if version.minor != other.minor { return if version.minor < other.minor { -1 } else { 1 } }
	if version.patch != other.patch { return if version.patch < other.patch { -1 } else { 1 } }
	pre := identifiers_compare(version.pre, other.pre, true)
	if pre != 0 { return pre }
	return identifiers_compare(version.build, other.build, false)
}

pub fn check_if_fetched_version_is_newer_non_nightly(installed &Version, fetched &Version) ?Version {
	// For non-nightly releases, ignore build and pre-release fields as they're not provided by our endpoints right now.
	plain := installed.release()
	if fetched.compare(&plain) > 0 { return fetched.clone() }
	return none
}

pub fn check_if_fetched_version_is_newer(channel ReleaseChannel, commit_sha ?string, commit_lookup_failed bool, installed &Version, fetched string, previous &AutoUpdateStatus) !OptionalVersion {
	parsed := parse_version(fetched)!
	if channel == .nightly {
		mut download := true
		if previous.kind == .updated {
			download = !parsed.equal(&previous.version)
		} else if !commit_lookup_failed {
			if sha := commit_sha { download = parsed.build.all_after_last('.') != sha }
		}
		if download { return OptionalVersion{ value: parsed } }
		return OptionalVersion{}
	}
	if previous.kind == .updated {
		return OptionalVersion{ value: check_if_fetched_version_is_newer_non_nightly(&previous.version, &parsed) }
	}
	return OptionalVersion{ value: check_if_fetched_version_is_newer_non_nightly(installed, &parsed) }
}
