// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/http_proxy/src/allowlist.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module proxyallowlist

import sync.arc

#flag -lidn2
#include <idn2.h>
#include <arpa/inet.h>

fn C.idn2_lookup_u8(&u8, &&u8, int) int
fn C.idn2_strerror(int) &char
fn C.idn2_free(voidptr)
fn C.inet_pton(int, &char, voidptr) int

pub enum PatternKind {
	exact
	subdomain
}

pub enum PatternErrorKind {
	empty
	ip_literal
	invalid_wildcard
	invalid
}

pub struct HostPattern implements IClone {
pub:
	kind PatternKind
	host string
}

pub struct HostPatternError {
pub:
	kind    PatternErrorKind
	pattern string
	reason  string
}

pub fn (err &HostPatternError) code() int { return int(err.kind) }

pub fn (err &HostPatternError) msg() string {
	return match err.kind {
		.empty { 'host pattern cannot be empty' }
		.ip_literal {
			"host pattern '${err.pattern}' is an IP literal or local hostname; only remote hostnames are allowed"
		}
		.invalid_wildcard {
			"host pattern '${err.pattern}' has a wildcard somewhere other than the leading label"
		}
		.invalid { "host pattern '${err.pattern}' is not a valid hostname: ${err.reason}" }
	}
}

pub fn (pattern &HostPattern) str() string {
	return if pattern.kind == .subdomain { '*.${pattern.host}' } else { pattern.host.clone() }
}

fn fail(kind PatternErrorKind, input &string, reason string) IError {
	return HostPatternError{ kind: kind, pattern: input.clone(), reason: reason }
}

fn ip_literal(input &string) bool {
	mut text := input.clone()
	if text.starts_with('[') && text.ends_with(']') { text = text[1..text.len - 1].clone() }
	mut address := [u8(0)].repeat(16)
	return unsafe { C.inet_pton(C.AF_INET, text.str, address.data) == 1 || C.inet_pton(C.AF_INET6, text.str, address.data) == 1 }
}

fn domain_to_ascii(input &string) !string {
	// libidn2 supplies the external IDNA/UTS #46 conversion used by Rust's idna crate.
	if input.contains('\x00') { return error('embedded NUL') }
	mut result := &u8(unsafe { nil })
	status := unsafe { C.idn2_lookup_u8(input.str, &result, 8) }
	if status != 0 { return error(unsafe { cstring_to_vstring(C.idn2_strerror(status)) }) }
	defer { unsafe { C.idn2_free(result) } }
	return unsafe { cstring_to_vstring(result) }
}

fn strip_dot(input &string) string {
	return if input.ends_with('.') { (*input)[..input.len - 1].clone() } else { input.clone() }
}

pub fn parse(input &string) !HostPattern {
	trimmed := input.trim_space()
	if trimmed.len == 0 { return fail(.empty, input, '') }
	is_subdomain := trimmed.starts_with('*.')
	rest := if is_subdomain { trimmed[2..].clone() } else { trimmed.clone() }
	if rest.contains('*') { return fail(.invalid_wildcard, input, '') }
	without_trailing_dot := strip_dot(&rest)
	if without_trailing_dot.len == 0 { return fail(.empty, input, '') }
	// IP parsing precedes native IDNA conversion because that library rejects IPv6 punctuation.
	if ip_literal(&without_trailing_dot) { return fail(.ip_literal, input, '') }
	ascii := domain_to_ascii(&without_trailing_dot) or { return fail(.invalid, input, 'idna conversion failed: ${err.msg()}') }
	if ascii.len == 0 { return fail(.empty, input, '') }
	if ip_literal(&ascii) { return fail(.ip_literal, input, '') }
	if ascii.starts_with('.') || ascii.ends_with('.') || ascii.contains('..') {
		return fail(.invalid, input, 'empty label')
	}
	canonical := ascii.to_lower()
	if canonical == 'localhost' || canonical.ends_with('.localhost') {
		return fail(.ip_literal, input, '')
	}
	return HostPattern{ kind: if is_subdomain { .subdomain } else { .exact }, host: canonical }
}

pub fn (pattern &HostPattern) matches(host &string) bool {
	canonical := strip_dot(host).to_lower()
	if pattern.kind == .exact { return canonical == pattern.host }
	if !canonical.ends_with(pattern.host) { return false }
	prefix := canonical[..canonical.len - pattern.host.len]
	return prefix.len > 0 && prefix.ends_with('.')
}

pub fn (pattern &HostPattern) covers(other &HostPattern) bool {
	if pattern.kind == .exact { return other.kind == .exact && pattern.host == other.host }
	if other.kind == .subdomain && other.host == pattern.host { return true }
	return is_subdomain_of(&other.host, &pattern.host)
}

pub fn is_subdomain_of(host &string, parent &string) bool {
	if !host.ends_with(*parent) || host.len <= parent.len + 1 { return false }
	return (*host)[host.len - parent.len - 1] == `.`
}

pub struct PatternStorage { entries []HostPattern }

pub struct PatternView implements IClone {
 storage arc.Arc[PatternStorage]
pub:
 len int
}

pub fn (view &PatternView) get(index int) ?HostPattern {
 if index < 0 || index >= view.len { return none }
 return view.storage.get().entries[index].clone()
}

pub struct Allowlist implements IClone {
 storage arc.Arc[PatternStorage]
 allow_any bool
}

pub fn empty() Allowlist { return from_patterns([]HostPattern{}) }
pub fn any_host() Allowlist { return Allowlist{storage: arc.new(PatternStorage{}), allow_any: true} }
pub fn from_patterns(patterns []HostPattern) Allowlist { return Allowlist{storage: arc.new(PatternStorage{entries: patterns})} }
pub fn from_iter(patterns []HostPattern) Allowlist { return from_patterns(patterns) }
pub fn (list &Allowlist) allows(host &string) bool {
 if list.allow_any { return true }
 storage := list.storage.get()
 for i in 0 .. storage.entries.len { if storage.entries[i].matches(host) { return true } }
 return false
}
// An immutable retained view provides the source slice semantics while keeping
// its owner alive even across the current compiler's projected-reference gap.
pub fn (list &Allowlist) patterns() PatternView {
 return PatternView{storage: list.storage.clone(), len: list.storage.get().entries.len}
}
pub fn (list &Allowlist) allows_any() bool { return list.allow_any }
pub fn (list &Allowlist) is_deny_all() bool { return !list.allow_any && list.storage.get().entries.len == 0 }
