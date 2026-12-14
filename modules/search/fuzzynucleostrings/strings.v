// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of crates/fuzzy_nucleo/src/strings.rs.
module fuzzynucleostrings

import sync
import sync.arc
import math
import modules.search.fuzzymatcher

pub enum Case {
	smart
	ignore
}

pub enum LengthPenalty {
	on
	off
}

pub struct Cancellation implements Drop {
	flag arc.Atomic[bool]
}

pub fn new_cancellation(value bool) Cancellation { return Cancellation{arc.new_atomic(value)} }

pub fn (flag &Cancellation) clone() Cancellation { return Cancellation{flag.flag.clone()} }

pub fn (flag &Cancellation) cancel() { flag.flag.store(true) }

pub fn (flag &Cancellation) is_cancelled() bool { return flag.flag.load() }

fn (mut flag Cancellation) drop() { flag.flag.drop() }

pub struct StringMatchCandidate implements Drop {
pub:
	id       int
	string   arc.Arc[string] @[required]
	char_bag fuzzymatcher.CharBag
}

pub fn new(id int, text string) StringMatchCandidate { return from_shared(id, arc.new(text)) }

pub fn from_shared(id int, text arc.Arc[string]) StringMatchCandidate {
	chars := text.get().runes()
	return StringMatchCandidate{id, text, fuzzymatcher.char_bag(&chars)}
}

pub fn (candidate &StringMatchCandidate) clone() StringMatchCandidate {
	return StringMatchCandidate{candidate.id, candidate.string.clone(), candidate.char_bag}
}

fn (mut candidate StringMatchCandidate) drop() { candidate.string.drop() }

pub struct ByteRange {
pub:
	start int
	end   int
}

pub struct StringMatch implements Drop {
pub:
	candidate_id int
	score        f64
	positions    []int
	string       arc.Arc[string] @[required]
}

pub fn (value &StringMatch) clone() StringMatch {
	return StringMatch{value.candidate_id, value.score, value.positions.clone(), value.string.clone()}
}

fn (mut value StringMatch) drop() {
	value.string.drop()
	unsafe { value.positions.free() }
}

pub fn (value &StringMatch) ranges() []ByteRange {
	mut ranges := []ByteRange{}
	mut i := 0
	for i < value.positions.len {
		start := value.positions[i]
		i++
		length := value.char_len_at_index(start) or { break }
		mut end := start + length
		for i < value.positions.len && end == value.positions[i] {
			length2 := value.char_len_at_index(end) or { break }
			end += length2
			i++
		}
		ranges << ByteRange{start, end}
	}
	return ranges
}

fn (value &StringMatch) char_len_at_index(index int) ?int {
	text := value.string.get()
	if index < 0 || index >= text.len { return none }
	first := (*text)[index]
	if first < 0x80 { return 1 }
	if first >= 0xc2 && first <= 0xdf { return 2 }
	if first >= 0xe0 && first <= 0xef { return 3 }
	if first >= 0xf0 && first <= 0xf4 { return 4 }
	return none
}

fn total_cmp(a f64, b f64) int {
	mut left := i64(math.f64_bits(a))
	mut right := i64(math.f64_bits(b))
	left ^= i64(u64(left >> 63) >> 1)
	right ^= i64(u64(right >> 63) >> 1)
	return if left < right {
		-1
	} else if left > right {
		1
	} else {
		0
	}
}

pub fn (a &StringMatch) cmp(b &StringMatch) int {
	score := total_cmp(a.score, b.score)
	if score != 0 { return score }
	return if a.candidate_id < b.candidate_id {
		-1
	} else if a.candidate_id > b.candidate_id {
		1
	} else {
		0
	}
}

pub fn (a &StringMatch) eq(b &StringMatch) bool { return a.cmp(b) == 0 }

pub fn (a &StringMatch) partial_cmp(b &StringMatch) ?int { return a.cmp(b) }

pub struct StringMatchOptions implements Drop {
pub:
	// Zero represents All; positive limits represent NonZeroUsize.
	max_results    int
	cancel_flag    ?Cancellation
	case_mode      Case
	length_penalty LengthPenalty
}

pub fn default_options() StringMatchOptions { return StringMatchOptions{} }

pub fn (options &StringMatchOptions) clone() StringMatchOptions {
	return StringMatchOptions{
		max_results:    options.max_results
		case_mode:      options.case_mode
		length_penalty: options.length_penalty
		cancel_flag:    if flag := options.cancel_flag { ?Cancellation(flag.clone()) } else { none }
	}
}

fn (mut options StringMatchOptions) drop() { if mut flag := options.cancel_flag { flag.drop() } }

fn (options &StringMatchOptions) cancelled() bool {
	return if flag := options.cancel_flag { flag.is_cancelled() } else { false }
}

fn (options &StringMatchOptions) limit(count int) int {
	return if options.max_results <= 0 || options.max_results > count {
		count
	} else {
		options.max_results
	}
}

pub struct Query {
pub:
	pattern             string
	query_chars         []rune
	charge_case_penalty bool
	char_bag            fuzzymatcher.CharBag
}

pub struct PreparedQuery {
pub:
	value ?Query
}

pub struct MatchIndices {
pub:
	matched bool
	score   u32
	indices []u32
}

// The native nucleo engine, Query::build and matcher pool are missing siblings.
// A retained interface owns any implementation state and native resources.
pub interface MatcherRuntime {
	nucleo_prepare(query &string, case_mode Case) !PreparedQuery
	nucleo_acquire() !u64
	nucleo_release(id u64)
	nucleo_indices(id u64, query &Query, text &string) !MatchIndices
}

pub struct MatcherFactory implements Drop {
	owner arc.Arc[MatcherRuntime] @[required]
}

pub fn new_factory(runtime MatcherRuntime) MatcherFactory {
	return MatcherFactory{arc.new[MatcherRuntime](runtime)}
}

pub fn (factory &MatcherFactory) clone() MatcherFactory {
	return MatcherFactory{factory.owner.clone()}
}

fn (mut factory MatcherFactory) drop() { factory.owner.drop() }

pub struct UnavailableRuntime {}

pub fn (_ &UnavailableRuntime) nucleo_prepare(query &string, _ Case) !PreparedQuery {
	if query.trim(' \t\n\v\f\r\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000').len == 0 {
		return PreparedQuery{}
	}
	return error('nucleo query parser is not connected')
}

pub fn (_ &UnavailableRuntime) nucleo_acquire() !u64 {
	return error('nucleo matcher pool is not connected')
}

pub fn (_ &UnavailableRuntime) nucleo_release(_ u64) {}

pub fn (_ &UnavailableRuntime) nucleo_indices(_ u64, _ &Query, _ &string) !MatchIndices {
	return error('nucleo matcher is not connected')
}

struct MatcherLease implements Drop {
	id      u64
	factory MatcherFactory
mut:
	released bool
}

fn acquire_matcher(factory &MatcherFactory) !MatcherLease {
	id := factory.owner.get().nucleo_acquire()!
	return MatcherLease{ id: id, factory: factory.clone() }
}

fn (mut lease MatcherLease) drop() {
	if lease.released { return }
	lease.released = true
	lease.factory.owner.get().nucleo_release(lease.id)
	lease.factory.drop()
}

struct LeaseList implements Drop {
mut:
	values []arc.Arc[MatcherLease]
}

fn (mut list LeaseList) drop() {
	for list.values.len > 0 {
		mut value := list.values.pop()
		value.drop()
	}
	unsafe { list.values.free() }
}

struct CandidateList implements Drop {
	values []StringMatchCandidate
}

fn (mut list CandidateList) drop() {
	for list.values.len > 0 {
		mut value := list.values.pop()
		value.drop()
	}
	unsafe { list.values.free() }
}

pub struct Matches implements Drop {
mut:
	values []StringMatch
}

fn (mut matches Matches) drop() {
	for matches.values.len > 0 {
		mut value := matches.values.pop()
		value.drop()
	}
	unsafe { matches.values.free() }
}

pub fn (matches &Matches) clone() Matches {
	mut result := Matches{}
	for i in 0 .. matches.values.len { result.values << matches.values[i].clone() }
	return result
}

pub fn (matches &Matches) len() int { return matches.values.len }

pub fn (matches &Matches) is_empty() bool { return matches.values.len == 0 }

pub fn (matches &Matches) get(index int) StringMatch { return matches.values[index].clone() }

fn finish(mut matches Matches, limit int) {
	matches.values.sort_with_compare(fn (a &StringMatch, b &StringMatch) int { return b.cmp(a) })
	for matches.values.len > limit {
		mut value := matches.values.pop()
		value.drop()
	}
}

fn empty_query_results(candidates &[]StringMatchCandidate, max_results int) Matches {
	mut result := Matches{}
	for i in 0 .. max_results {
		candidate := &(*candidates)[i]
		result.values << StringMatch{ candidate_id: candidate.id, string: candidate.string.clone() }
	}
	return result
}

fn ascii_lower(c rune) rune { return if c >= `A` && c <= `Z` { c + 32 } else { c } }

fn count_case_mismatches(query &Query, positions &[]u32, text &string) u32 {
	if !query.charge_case_penalty || query.query_chars.len != positions.len { return 0 }
	chars := text.runes()
	mut mismatches := u32(0)
	for i, index in *positions {
		if int(index) < chars.len && chars[index] != query.query_chars[i] && ascii_lower(chars[index]) == ascii_lower(query.query_chars[i]) {
			mismatches++
		}
	}
	return mismatches
}

fn positions_from_sorted(text &string, indices &[]u32) []int {
	mut positions := []int{cap: indices.len}
	mut next := 0
	mut offset := 0
	for i, c in text.runes() {
		if next >= indices.len { break }
		if (*indices)[next] == u32(i) {
			positions << offset
			next++
		}
		offset += c.length_in_bytes()
	}
	return positions
}

fn match_string_helper(candidates &[]StringMatchCandidate, start int, end int, query &Query, matcher &MatcherLease,
	options &StringMatchOptions, mut results Matches) !bool {
	for i in start .. end {
		if options.cancelled() { return true }
		candidate := &(*candidates)[i]
		if !candidate.char_bag.is_superset(query.char_bag) { continue }
		matched := matcher.factory.owner.get().nucleo_indices(matcher.id, query, candidate.string.get())!
		if !matched.matched { continue }
		mismatches := count_case_mismatches(query, &matched.indices, candidate.string.get())
		mut sorted := matched.indices.clone()
		sorted.sort()
		mut unique := []u32{}
		for position in sorted {
			if unique.len == 0 || unique.last() != position { unique << position }
		}
		positive := f64(matched.score) * math.pow(0.9, f64(mismatches))
		adjusted_score := positive - length_penalty_for(candidate.string.get(), options.length_penalty)
		positions := positions_from_sorted(candidate.string.get(), &unique)
		results.values << StringMatch{candidate.id, adjusted_score, positions, candidate.string.clone()}
	}
	return false
}

fn length_penalty_for(text &string, penalty LengthPenalty) f64 {
	return if penalty == .on { f64(text.len) * 0.01 } else { 0.0 }
}

pub fn match_strings(candidates &[]StringMatchCandidate, text &string, options &StringMatchOptions, factory &MatcherFactory) !Matches {
	if candidates.len == 0 { return Matches{} }
	limit := options.limit(candidates.len)
	prepared := factory.owner.get().nucleo_prepare(text, options.case_mode)!
	query := prepared.value or { return empty_query_results(candidates, limit) }
	mut matcher := acquire_matcher(factory)!
	defer { matcher.drop() }
	mut results := Matches{}
	cancelled := match_string_helper(candidates, 0, candidates.len, &query, &matcher, options, mut results)!
	matcher.drop()
	if cancelled || options.cancelled() {
		results.drop()
		return Matches{}
	}
	finish(mut results, limit)
	return results
}

pub struct BackgroundExecutor {
pub:
	num_cpus int = 1
}

struct MutexOwner implements Drop {
	pointer &sync.Mutex = sync.new_mutex()
}

fn (mut mutex MutexOwner) drop() {
	mutex.pointer.destroy()
	unsafe { free(mutex.pointer) }
}

struct SegmentMailbox implements Drop {
	lock MutexOwner
mut:
	matches       Matches
	error_message string
}

fn (mut mailbox SegmentMailbox) drop() {
	mailbox.matches.drop()
	mailbox.lock.drop()
	unsafe { mailbox.error_message.free() }
}

struct Mailboxes implements Drop {
mut:
	values []arc.Arc[SegmentMailbox]
}

fn (mut outputs Mailboxes) drop() {
	for outputs.values.len > 0 {
		mut value := outputs.values.pop()
		value.drop()
	}
	unsafe { outputs.values.free() }
}

struct SegmentTask implements Drop {
	candidates arc.Arc[CandidateList]      @[required]
	query      arc.Arc[Query]              @[required]
	options    arc.Arc[StringMatchOptions] @[required]
	matcher    arc.Arc[MatcherLease]       @[required]
	output     arc.Arc[SegmentMailbox]     @[required]
	start      int
	end        int
	capacity   int
}

fn (mut task SegmentTask) drop() {
	task.candidates.drop()
	task.query.drop()
	task.options.drop()
	task.matcher.drop()
	task.output.drop()
}

fn run_segment(task SegmentTask) {
	mut owned := task
	defer { owned.drop() }
	mut results := Matches{ values: []StringMatch{cap: owned.capacity} }
	mut error_message := ''
	match_string_helper(&owned.candidates.get().values, owned.start, owned.end, owned.query.get(), owned.matcher.get(), owned.options.get(), mut results) or { error_message = err.msg() }
	// Mutable access is synchronized; the caller retains the Arc until join.
	mut output := unsafe { owned.output.get() }
	output.lock.pointer.lock()
	output.matches = results
	output.error_message = error_message
	output.lock.pointer.unlock()
}

pub fn match_strings_async(candidates &[]StringMatchCandidate, text &string, options &StringMatchOptions, executor BackgroundExecutor, factory &MatcherFactory) !Matches {
	if candidates.len == 0 { return Matches{} }
	limit := options.limit(candidates.len)
	prepared := factory.owner.get().nucleo_prepare(text, options.case_mode)!
	query := prepared.value or { return empty_query_results(candidates, limit) }
	if executor.num_cpus < 1 { return error('background executor must report at least one CPU') }
	workers := if executor.num_cpus < candidates.len { executor.num_cpus } else { candidates.len }
	base_size := candidates.len / workers
	remainder := candidates.len % workers
	segment_capacity := if limit < (candidates.len + workers - 1) / workers {
		limit
	} else {
		(candidates.len + workers - 1) / workers
	}
	mut leases := LeaseList{}
	defer { leases.drop() }
	for _ in 0 .. workers { leases.values << arc.new(acquire_matcher(factory)!) }
	mut copies := []StringMatchCandidate{cap: candidates.len}
	for candidate in candidates { copies << candidate.clone() }
	candidate_owner := arc.new(CandidateList{copies})
	query_owner := arc.new(query)
	option_owner := arc.new(options.clone())
	mut outputs := Mailboxes{}
	defer { outputs.drop() }
	mut jobs := []thread{}
	for i in 0 .. workers {
		start := i * base_size + if i < remainder { i } else { remainder }
		end := (i + 1) * base_size + if i + 1 < remainder { i + 1 } else { remainder }
		output := arc.new(SegmentMailbox{})
		outputs.values << output.clone()
		task := SegmentTask{candidate_owner.clone(), query_owner.clone(), option_owner.clone(), leases.values[i].clone(), output, start, end, segment_capacity}
		jobs << spawn run_segment(task)
	}
	for job in jobs { job.wait() }
	// All scoped workers are joined before returning any matcher to its pool.
	leases.drop()
	if options.cancelled() { return Matches{} }
	mut results := Matches{}
	for i in 0 .. outputs.values.len {
		output := outputs.values[i].get()
		if output.error_message.len > 0 { return error(output.error_message.clone()) }
		for j in 0 .. output.matches.values.len {
			results.values << output.matches.values[j].clone()
		}
	}
	finish(mut results, limit)
	return results
}
