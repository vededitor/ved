// vtest vflags: -ownership -gc none
module utilcore

__global (
	resources_created  int
	resources_released int
)

fn release_resource(_ u64) { resources_released++ }

fn fixture_handle(id u64) Handle {
	resources_created++
	return handle(id, release_resource)
}

fn test_unicode_truncation_and_exact_source_limits() {
	owner := text('αβγδεζη'.to_owned())
	value := owner.view()
	assert *truncate(value, 2) == 'αβ'
	assert *truncate(value, 0) == ''
	assert *truncate(value, 99) == *value
	assert truncate_and_trailoff(value, 5) == 'αβγδε…'
	assert truncate_and_remove_front(value, 5) == '…γδεζη'
	assert *truncate_to_byte_limit(value, 5) == 'αβ'
	assert *truncate_to_byte_limit(value, 4) == 'α'
	assert *truncate_to_byte_limit(value, 0) == ''
	lines := 'a\r\nb\nc'
	assert *truncate_lines_to_byte_limit(&lines, 3) == 'a\r\n'
	assert *truncate_lines_to_byte_limit(&lines, 2) == 'a'
	assert truncate_lines_and_trailoff(&lines, 2) == 'a\n…'
	one := 'a'
	assert truncate_lines_and_trailoff(&one, 1) == '\n…'
	cr := 'a\r\r\nb\r'
	assert truncate_lines_and_trailoff(&cr, 5) == 'a\r\nb\r'
}

fn test_os_release_exact_keys_quotes_duplicates_and_crlf() {
	content := ' NAME=ignored\nID=""fedora""\r\nVERSION_ID="40"\nID=arch\n'
	assert parse_os_release(&content) or { '' } == 'arch 40'
	empty_version := 'ID=""\nVERSION_ID=""'
	assert parse_os_release(&empty_version) or { 'missing' } == ' '
	missing := 'NAME=Ubuntu\n'
	assert parse_os_release(&missing) == none
	cr := 'ID=one\r'
	assert parse_os_release(&cr) or { '' } == 'one\r'
}

fn test_split_ranges_borrow_original_utf8_and_skip_empty_segments() {
	owner := text(' α,β,,🐈 '.to_owned())
	parts := split_str_with_ranges(owner.view(), fn (value rune) bool {
		return value == ` ` || value == `,`
	})
	assert parts.len == 3
	assert parts[0].range == ByteRange{ start: 1, end: 3 } && *parts[0].text == 'α'
	assert parts[1].range == ByteRange{ start: 4, end: 6 } && *parts[1].text == 'β'
	assert parts[2].range == ByteRange{ start: 8, end: 12 } && *parts[2].text == '🐈'
}

fn compare_int(a &int, b &int) int {
	return if *a < *b {
		-1
	} else if *a > *b {
		1
	} else {
		0
	}
}

fn compare_text(a &string, b &string) int {
	return if *a < *b {
		-1
	} else if *a > *b {
		1
	} else {
		0
	}
}

fn test_extend_sorted_dedup_limit_and_trimming_last_owner() {
	mut values := [2, 4, 8]
	extend_sorted(mut values, [1, 2, 3, 9], 3, compare_int)
	assert values == [1, 2, 3]
	mut strings := ['b'.to_owned(), 'd'.to_owned()]
	extend_sorted(mut strings, ['a'.to_owned(), 'c'.to_owned(), 'c'.to_owned(), 'z'.to_owned()], 3, compare_text)
	assert strings == ['a', 'b', 'c']
	mut empty := []int{}
	extend_sorted(mut empty, [1, 2], 0, compare_int)
	assert empty.len == 0
}

fn range_values(mut range WrappedRange) []u64 {
	mut result := []u64{}
	for { if value := range.next() { result << value } else { break } }
	return result
}

fn outward_values(mut range OutwardRange) []u64 {
	mut result := []u64{}
	for { if value := range.next() { result << value } else { break } }
	return result
}

fn test_wrapped_ranges_preserve_branches_and_alternating_order() {
	mut a := expanded_and_wrapped_usize_range(UsizeRange{ start: 1, end: 3 }, 2, 1, 8)
	assert range_values(mut a) == [u64(0), 1, 2, 3, 7]
	mut b := expanded_and_wrapped_usize_range(UsizeRange{ start: 6, end: 8 }, 1, 2, 8)
	assert range_values(mut b) == [u64(0), 1, 5, 6, 7]
	mut c := expanded_and_wrapped_usize_range(UsizeRange{ start: 1, end: 7 }, 2, 2, 8)
	assert range_values(mut c) == [u64(0), 1, 2, 3, 4, 5, 6, 7]
	mut d := expanded_and_wrapped_usize_range(UsizeRange{ start: 3, end: 4 }, 1, 2, 8)
	assert range_values(mut d) == [u64(2), 3, 4, 5]
	mut out := wrapped_usize_outward_from(0, 3, 3, 5)
	assert outward_values(mut out) == [u64(0), 1, 4, 2, 3]
	mut after := wrapped_usize_outward_from(1, 0, 3, 8)
	assert outward_values(mut after) == [u64(1), 2, 3, 4]
	mut zero := wrapped_usize_outward_from(99, 20, 20, 0)
	assert outward_values(mut zero).len == 0
}

fn test_generic_ranges_sort_and_distinguish_inclusive_endpoints() {
	range := Range[int]{ start: 9, end: 2 }
	assert range.sorted() == Range[int]{ start: 2, end: 9 }
	a := Range[int]{ start: 1, end: 3 }
	b := Range[int]{ start: 3, end: 5 }
	assert !a.overlaps(&b)
	assert a.to_inclusive().overlaps(&b)
	inner := Range[int]{ start: 1, end: 3 }
	assert a.contains_inclusive(&inner)
	names := InclusiveRange[string]{ start: 'z'.to_owned(), end: 'a'.to_owned() }
	assert names.sorted().start == 'a'
	assert names.to_inclusive().end == 'a'
	assert default_value[int](fn () int { return 0 }) == 0
	assert default_value[int](fn () int { return 41 }) == 41
}

fn json_number(value string) Json {
	return Json{ kind: .number, number: JsonNumber{ positive: value.u64() } }
}

fn object(value map[string]Json) Json { return Json{ kind: .object, properties: value } }

fn json_array(value []Json) Json { return Json{ kind: .array, items: value } }

fn test_four_json_merge_rules_keep_distinct_array_and_null_behavior() {
	source := object({
		'nested': object({
			'x': json_number('2')
		})
		'array':  json_array([json_number('2'), json_number('3')])
		'empty':  Json{}
	})
	base := object({
		'nested': object({
			'keep': json_number('1')
		})
		'array':  json_array([json_number('1'), json_number('2')])
		'empty':  json_number('7')
	})
	mut replace := base.clone()
	merge_json_value_into(source.clone(), mut replace)
	assert replace.properties['nested'].properties.len == 2
	assert replace.properties['array'].items.len == 2
	assert replace.properties['empty'].kind == .null
	mut append := base.clone()
	merge_json_lenient_value_into(source.clone(), mut append)
	assert append.properties['array'].items.len == 4
	mut united := base.clone()
	union_json_value_into(source.clone(), mut united)
	assert united.properties['array'].items.len == 3
	assert united.properties['array'].items[2].number.positive == 3
	mut nonnull := base.clone()
	merge_non_null_json_value_into(source.clone(), mut nonnull)
	assert nonnull.properties['empty'].number.positive == 7
	mut scalar := json_number('1')
	merge_non_null_json_value_into(object({
		'ignored': Json{}
		'kept':    object({
			'deep': Json{}
		})
	}), mut scalar)
	assert scalar.kind == .object && 'ignored' !in scalar.properties
	// A previously absent non-null object is inserted wholesale, including its null child.
	assert scalar.properties['kept'].properties['deep'].kind == .null
	mut signed_zero := json_array([Json{ kind: .number, number: JsonNumber{ kind: .floating_point, floating: -0.0 } }])
	union_json_value_into(json_array([
		Json{ kind: .number, number: JsonNumber{ kind: .floating_point, floating: 0.0 } },
		json_number('0'),
	]), mut signed_zero)
	assert signed_zero.items.len == 2
}

fn test_connection_result_consumes_success_and_preserves_error_variants() {
	result := connection_from(ResultValue[string]{ values: ['ok'.to_owned()] })
	assert result.into_response()! == 'ok'
	timeout := connection_timeout[string]()
	timeout.into_response() or { assert err.msg() == 'Request timed out' }
	reset := connection_reset[string]()
	reset.into_response() or { assert err.msg() == 'Server reset the connection' }
	failure := connection_from(ResultValue[string]{ errors: ['native failure'.to_owned()] })
	failure.into_response() or { assert err.msg() == 'native failure' }
}

struct FixtureUnicode {
mut:
	compiles int
	matches  map[string][]ByteRange
}

fn (mut host FixtureUnicode) case_insensitive_compare(a &string, b &string) int {
	left := a.to_lower()
	right := b.to_lower()
	return compare_text(&left, &right)
}

fn (mut host FixtureUnicode) compile_regex(pattern &string) !Handle {
	assert *pattern == emoji_pattern
	host.compiles++
	return fixture_handle(7)
}

fn (mut host FixtureUnicode) regex_matches(_ &Handle, text &string) []ByteRange {
	return host.matches[*text].clone()
}

fn test_numeric_prefix_overflow_order_and_case_sensitive_tie_break() {
	mut host := FixtureUnicode{}
	a := text('2-abc'.to_owned())
	b := text('10'.to_owned())
	c := text('abc'.to_owned())
	pa := from_numeric_prefixed_str(a.view())
	pb := from_numeric_prefixed_str(b.view())
	pc := from_numeric_prefixed_str(c.view())
	assert pa.cmp(&pb, mut host) < 0
	assert pb.cmp(&pc, mut host) < 0
	lower := text('a'.to_owned())
	upper := text('A'.to_owned())
	pl := from_numeric_prefixed_str(lower.view())
	pu := from_numeric_prefixed_str(upper.view())
	assert pl.cmp(&pu, mut host) < 0
	overflow := text('18446744073709551616tail'.to_owned())
	parsed := from_numeric_prefixed_str(overflow.view())
	assert parsed.prefix == none && *parsed.suffix == 'tail'
	max := text('18446744073709551615tail'.to_owned())
	assert from_numeric_prefixed_str(max.view()).prefix or { 0 } == u64(0xffffffffffffffff)
}

fn exercise_regex_cache() {
	mut host := FixtureUnicode{
		matches: {
			'👋':  [ByteRange{ start: 0, end: 4 }]
			'👋!': [ByteRange{ start: 0, end: 4 }]
			'!👋': [ByteRange{ start: 1, end: 5 }]
		}
	}
	cache := regex_cache()
	empty := ''
	emoji := '👋'
	suffix := '👋!'
	prefix := '!👋'
	assert word_consists_of_emojis(&empty, &cache, mut host)
	assert word_consists_of_emojis(&emoji, &cache, mut host)
	assert !word_consists_of_emojis(&suffix, &cache, mut host)
	assert !word_consists_of_emojis(&prefix, &cache, mut host)
	assert host.compiles == 1
}

fn test_emoji_contiguous_coverage_cache_and_native_release() {
	created := resources_created
	released := resources_released
	exercise_regex_cache()
	assert resources_created - created == 1 && resources_released - released == 1
}
