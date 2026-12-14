module fuzzynucleostrings

import sync.arc
import modules.search.fuzzymatcher
import math

// Deterministic test engine for the typed nucleo boundary. Scoring here is a
// fixture; production matching/scoring belongs to the injected native runtime.
struct ProbeRuntime implements Drop {
	acquired        arc.Atomic[int]
	released        arc.Atomic[int]
	calls           arc.Atomic[int]
	closed          arc.Atomic[int]
	cancel          ?Cancellation
	fixed_indices   []u32
	fixed_score     u32
	fail_acquire_at int
	fail_indices    bool
}

fn (mut runtime ProbeRuntime) drop() {
	runtime.closed.add(1)
	runtime.acquired.drop()
	runtime.released.drop()
	runtime.calls.drop()
	runtime.closed.drop()
	if mut flag := runtime.cancel { flag.drop() }
	unsafe { runtime.fixed_indices.free() }
}

fn (runtime &ProbeRuntime) nucleo_prepare(text &string, case_mode Case) !PreparedQuery {
	parts := text.fields()
	if parts.len == 0 { return PreparedQuery{} }
	pattern := parts.join(' ')
	chars := text.runes()
	mut query_chars := []rune{}
	mut uppercase := false
	for c in chars {
		if c >= `A` && c <= `Z` { uppercase = true }
		if c !in [` `, `\t`, `\r`, `\n`] { query_chars << c }
	}
	return PreparedQuery{ value: Query{pattern, query_chars, case_mode == .smart && uppercase, fuzzymatcher.char_bag(&chars)} }
}

fn (runtime &ProbeRuntime) nucleo_acquire() !u64 {
	next := runtime.acquired.add(1) + 1
	if runtime.fail_acquire_at == next { return error('fixture acquisition failed') }
	return u64(next)
}

fn (runtime &ProbeRuntime) nucleo_release(_ u64) { runtime.released.add(1) }

fn (runtime &ProbeRuntime) nucleo_indices(_ u64, query &Query, text &string) !MatchIndices {
	runtime.calls.add(1)
	if runtime.fail_indices { return error('fixture index failed') }
	if flag := runtime.cancel { flag.cancel() }
	if runtime.fixed_indices.len > 0 {
		return MatchIndices{true, runtime.fixed_score, runtime.fixed_indices.clone()}
	}
	chars := text.runes()
	mut matched := []u32{}
	for word in query.pattern.split(' ') {
		mut next := 0
		for c in word.runes() {
			mut found := false
			for next < chars.len {
				index := next
				next++
				if fuzzymatcher.simple_lowercase(chars[index]) == fuzzymatcher.simple_lowercase(c) {
					matched << u32(index)
					found = true
					break
				}
			}
			if !found { return MatchIndices{} }
		}
	}
	first := if matched.len > 0 { matched[0] } else { u32(0) }
	score := if runtime.fixed_score > 0 {
		runtime.fixed_score
	} else if first < 99 {
		u32(100) - first
	} else {
		u32(1)
	}
	return MatchIndices{true, score, matched}
}

fn factory() MatcherFactory {
	return new_factory(ProbeRuntime{ acquired: arc.new_atomic(0), released: arc.new_atomic(0), calls: arc.new_atomic(0), closed: arc.new_atomic(0) })
}

fn candidates(strings &[]string) CandidateList {
	mut values := []StringMatchCandidate{}
	for i, text in strings { values << new(i, text.clone()) }
	return CandidateList{values}
}

fn names(matches &Matches) []string {
	mut result := []string{}
	for i in 0 .. matches.values.len { result << matches.values[i].string.get().clone() }
	return result
}

fn test_basic_sync_async_multiword_and_prefilter() {
	mut cs := candidates(&['hello', 'world', 'help'])
	defer { cs.drop() }
	runtime := factory()
	options := StringMatchOptions{ case_mode: .ignore, length_penalty: .off }
	query := 'hel'
	sync_result := match_strings(&cs.values, &query, &options, &runtime) or { panic(err) }
	async_result := match_strings_async(&cs.values, &query, &options, BackgroundExecutor{3}, &runtime) or { panic(err) }
	assert names(&sync_result) == names(&async_result)
	assert names(&sync_result) == ['help', 'hello']
	mut paths := candidates(&['src/lib/parser.rs', 'src/bin/main.rs', 'tests/parser_test.rs'])
	defer { paths.drop() }
	words := 'src parser'
	multi := match_strings_async(&paths.values, &words, &options, BackgroundExecutor{2}, &runtime) or { panic(err) }
	assert names(&multi) == ['src/lib/parser.rs']
	missing := 'src xyzzy'
	assert (match_strings(&paths.values, &missing, &options, &runtime) or { panic(err) }).is_empty()
}

fn test_empty_query_limits_cancellation_and_empty_input() {
	mut cs := candidates(&['alpha', 'beta', 'gamma', 'delta'])
	defer { cs.drop() }
	runtime := factory()
	options := StringMatchOptions{ max_results: 2, cancel_flag: new_cancellation(true) }
	for query in ['', ' \t\n'] {
		for cpus in [1, 3, 16] {
			result := match_strings_async(&cs.values, &query, &options, BackgroundExecutor{cpus}, &runtime) or { panic(err) }
			assert names(&result) == ['alpha', 'beta']
			assert result.values[0].score == 0.0
		}
	}
	query := 'hel'
	assert (match_strings(&[]StringMatchCandidate{}, &query, &options, &runtime) or { panic(err) }).is_empty()
	assert (match_strings(&cs.values, &query, &options, &runtime) or { panic(err) }).is_empty()
}

fn test_balanced_segmentation_matches_sync() {
	mut cs := candidates(&['ant', 'ape', 'dog', 'axe', 'alpha'])
	defer { cs.drop() }
	runtime := factory()
	options := StringMatchOptions{ case_mode: .ignore, length_penalty: .off }
	query := 'a'
	expected := match_strings(&cs.values, &query, &options, &runtime) or { panic(err) }
	for cpus in [1, 2, 3, 4, 5, 16] {
		actual := match_strings_async(&cs.values, &query, &options, BackgroundExecutor{cpus}, &runtime) or { panic(err) }
		assert names(&actual) == names(&expected)
	}
	limited := StringMatchOptions{ max_results: 2, case_mode: .ignore, length_penalty: .off }
	result := match_strings_async(&cs.values, &query, &limited, BackgroundExecutor{3}, &runtime) or { panic(err) }
	assert result.len() == 2
	assert result.values[0].candidate_id == 4
	assert result.values[1].candidate_id == 3
}

fn test_length_penalty_smart_case_and_negative_scores() {
	mut cs := candidates(&[
		'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa_FooBar',
		'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa_foobar',
	])
	defer { cs.drop() }
	runtime := factory()
	query := 'FooBar'
	options := StringMatchOptions{ case_mode: .smart, length_penalty: .on }
	result := match_strings(&cs.values, &query, &options, &runtime) or { panic(err) }
	assert result.len() == 2
	assert result.values[0].candidate_id == 0
	assert result.values[0].score < 0
	assert result.values[0].score > result.values[1].score
	off := StringMatchOptions{ case_mode: .smart, length_penalty: .off }
	without := match_strings(&cs.values, &query, &off, &runtime) or { panic(err) }
	assert math.abs(without.values[0].score - result.values[0].score - f64(cs.values[0].string.get().len) * 0.01) < 1e-12
}

fn test_unsorted_duplicate_indices_byte_positions_and_ranges() {
	runtime := new_factory(ProbeRuntime{
		acquired:      arc.new_atomic(0)
		released:      arc.new_atomic(0)
		calls:         arc.new_atomic(0)
		closed:        arc.new_atomic(0)
		fixed_indices: [
			u32(3),
			1,
			1,
			0,
		]
		fixed_score:   50
	})
	mut cs := candidates(&['aβcd'])
	defer { cs.drop() }
	options := StringMatchOptions{ case_mode: .ignore, length_penalty: .off }
	query := 'a'
	result := match_strings(&cs.values, &query, &options, &runtime) or { panic(err) }
	assert result.values[0].positions == [0, 1, 4]
	assert result.values[0].ranges() == [ByteRange{0, 3}, ByteRange{4, 5}]
	value := StringMatch{ positions: [0, 1, 3, 7], string: arc.new('aé😀z'.to_owned()) }
	assert value.ranges() == [ByteRange{0, 8}]
	bad := StringMatch{ positions: [2, 3], string: arc.new('aé😀z'.to_owned()) }
	assert bad.ranges().len == 0
	assert value.char_len_at_index(8) == none
}

fn test_total_order_signed_zero_nan_and_id_ties() {
	negative := StringMatch{ score: math.f64_from_bits(u64(1) << 63), string: arc.new('x'.to_owned()) }
	positive := StringMatch{ score: 0, string: arc.new('x'.to_owned()) }
	assert negative.cmp(&positive) < 0
	low := StringMatch{ candidate_id: 2, score: 1, string: arc.new('low'.to_owned()) }
	high := StringMatch{ candidate_id: 3, score: 1, string: arc.new('high'.to_owned()) }
	assert low.cmp(&high) < 0
	assert high.partial_cmp(&low) or { 0 } > 0
	nan := StringMatch{ score: math.f64_from_bits(0x7ff8000000000001), string: arc.new('nan'.to_owned()) }
	assert nan.cmp(&high) > 0
	assert nan.eq(&nan)
}

fn test_native_leases_close_once_after_join_and_factory_drop() {
	acquired := arc.new_atomic(0)
	released := arc.new_atomic(0)
	calls := arc.new_atomic(0)
	closed := arc.new_atomic(0)
	mut runtime := new_factory(ProbeRuntime{ acquired: acquired.clone(), released: released.clone(), calls: calls.clone(), closed: closed.clone() })
	weak := runtime.owner.downgrade()
	mut cs := candidates(&['alpha', 'beta', 'gamma', 'delta', 'epsilon'])
	defer { cs.drop() }
	options := default_options()
	query := 'a'
	result := match_strings_async(&cs.values, &query, &options, BackgroundExecutor{4}, &runtime) or { panic(err) }
	assert result.len() == 4
	assert acquired.load() == 4
	assert released.load() == 4
	assert calls.load() == 4
	runtime.drop()
	assert weak.upgrade() == none
	assert closed.load() == 1
}

fn test_last_candidate_cancellation_discards_results_and_releases_leases() {
	for async_call in [false, true] {
		cancel := new_cancellation(false)
		released := arc.new_atomic(0)
		runtime := new_factory(ProbeRuntime{ acquired: arc.new_atomic(0), released: released.clone(), calls: arc.new_atomic(0), closed: arc.new_atomic(0), cancel: cancel.clone() })
		mut cs := candidates(&['hello'])
		defer { cs.drop() }
		options := StringMatchOptions{ cancel_flag: cancel.clone(), case_mode: .ignore, length_penalty: .off }
		query := 'hel'
		result := if async_call {
			match_strings_async(&cs.values, &query, &options, BackgroundExecutor{8}, &runtime) or { panic(err) }
		} else {
			match_strings(&cs.values, &query, &options, &runtime) or { panic(err) }
		}
		assert result.is_empty()
		assert cancel.is_cancelled()
		assert released.load() == 1
	}
}

fn test_partial_acquisition_and_engine_errors_release_every_lease() {
	for acquisition_error in [true, false] {
		acquired := arc.new_atomic(0)
		released := arc.new_atomic(0)
		runtime := new_factory(ProbeRuntime{
			acquired:        acquired.clone()
			released:        released.clone()
			calls:           arc.new_atomic(0)
			closed:          arc.new_atomic(0)
			fail_acquire_at: if acquisition_error {
				2
			} else {
				0
			}
			fail_indices:    !acquisition_error
		})
		mut cs := candidates(&['aaa', 'aaa', 'aaa'])
		defer { cs.drop() }
		query := 'a'
		options := default_options()
		match_strings_async(&cs.values, &query, &options, BackgroundExecutor{3}, &runtime) or {
			assert released.load() == if acquisition_error { 1 } else { 3 }
			continue
		}
		assert false
	}
}

fn retained_results() (Matches, arc.Weak[string]) {
	text := arc.new('alpha'.to_owned())
	weak := text.downgrade()
	mut cs := CandidateList{[from_shared(7, text)]}
	defer { cs.drop() }
	runtime := new_factory(UnavailableRuntime{})
	query := ''
	options := default_options()
	return match_strings(&cs.values, &query, &options, &runtime) or { panic(err) }, weak
}

fn test_shared_text_survives_candidate_drop_and_expires_after_results() {
	mut matches, weak := retained_results()
	assert matches.len() == 1
	mut value := matches.get(0)
	matches.drop()
	assert *value.string.get() == 'alpha'
	value.drop()
	assert weak.upgrade() == none
}

fn test_unconnected_runtime_only_empty_query_succeeds() {
	runtime := new_factory(UnavailableRuntime{})
	mut cs := candidates(&['hello'])
	defer { cs.drop() }
	options := default_options()
	query := 'hel'
	match_strings(&cs.values, &query, &options, &runtime) or {
		assert err.msg().contains('not connected')
		return
	}
	assert false
}

fn async_retained_results(cancelled bool) (Matches, arc.Weak[string]) {
	text := arc.new('alpha'.to_owned())
	weak := text.downgrade()
	mut cs := CandidateList{[from_shared(0, text), new(1, 'alphabet')]}
	defer { cs.drop() }
	runtime := factory()
	options := StringMatchOptions{ cancel_flag: new_cancellation(cancelled), case_mode: .ignore, length_penalty: .off }
	query := 'a'
	return match_strings_async(&cs.values, &query, &options, BackgroundExecutor{2}, &runtime) or { panic(err) }, weak
}

fn test_parallel_candidate_and_mailbox_owners_are_released() {
	mut matches, weak := async_retained_results(false)
	assert matches.len() == 2
	mut retained := matches.get(1)
	matches.drop()
	assert *retained.string.get() == 'alpha'
	retained.drop()
	assert weak.upgrade() == none
	cancelled, cancelled_weak := async_retained_results(true)
	assert cancelled.is_empty()
	assert cancelled_weak.upgrade() == none
}

fn moved_results_weak() arc.Weak[string] {
	matches, weak := retained_results()
	owned := matches
	assert owned.len() == 1
	value := owned.get(0)
	assert value.candidate_id == 7
	assert *value.string.get() == 'alpha'
	return weak
}

fn test_moved_results_keep_elements_until_their_own_scope_ends() {
	weak := moved_results_weak()
	assert weak.upgrade() == none
	runtime := new_factory(UnavailableRuntime{})
	mut cs := candidates(&['first', 'second', 'third'])
	defer { cs.drop() }
	query := ''
	options := default_options()
	matches := match_strings(&cs.values, &query, &options, &runtime) or { panic(err) }
	owned := matches
	assert owned.len() == 3
	for i in 0 .. owned.len() {
		value := owned.get(i)
		assert value.candidate_id == i
	}
}
