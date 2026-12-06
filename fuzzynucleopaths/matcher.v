// SPDX-License-Identifier: GPL-3.0-or-later
module fuzzynucleopaths

pub struct Query implements Owned {
pub:
	pattern string
	char_bag CharBag
	query_chars []rune
	charge_case_penalty bool
}
pub struct PreparedQuery implements Owned { pub: value ?Query }
pub struct MatchIndices implements Owned {
pub:
	matched bool
	score u32
	indices []u32
}
pub struct MatcherFactory {
pub:
	prepare fn (&string, Case) !PreparedQuery = missing_prepare
	acquire fn () !u64 = missing_acquire
	release fn (u64) = no_release
	indices fn (u64, &Query, &string) !MatchIndices = missing_indices
	filename_scores fn (u64, &Query, &string) ![]u16 = missing_scores
}
struct MatcherLease implements Owned, Drop {
	id u64
	factory MatcherFactory
mut:
	released bool
}
fn acquire(factory &MatcherFactory) !MatcherLease { return MatcherLease{id: factory.acquire()!, factory: *factory} }
fn (mut matcher MatcherLease) release() { if !matcher.released { matcher.released = true; matcher.factory.release(matcher.id) } }
fn (mut matcher MatcherLease) drop() { matcher.release() }
pub struct BackgroundExecutor implements Owned { pub: num_cpus int = 1 }
fn missing_prepare(_ &string, _ Case) !PreparedQuery { return error('nucleo query parser is not connected') }
fn missing_acquire() !u64 { return error('nucleo matcher pool is not connected') }
fn no_release(_ u64) {}
fn missing_indices(_ u64, _ &Query, _ &string) !MatchIndices { return error('nucleo matcher is not connected') }
fn missing_scores(_ u64, _ &Query, _ &string) ![]u16 { return error('nucleo atom scorer is not connected') }
