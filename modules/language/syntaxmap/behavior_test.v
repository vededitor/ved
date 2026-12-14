// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module syntaxmap

#include "@VMODROOT/modules/language/syntaxmap/fixture.h"

fn C.sm_make(int, int) u64
fn C.sm_kind(u64) int
fn C.sm_tag(u64) int
fn C.sm_next(u64) int
fn C.sm_rewind(u64, int)
fn C.sm_range(u64, u64, u64)
fn C.sm_start(u64) u64
fn C.sm_end(u64) u64
fn C.sm_held(u64) voidptr
fn C.sm_set_held(u64, voidptr)
fn C.sm_free(u64)
fn C.sm_live() int
fn C.sm_kind_live(int) int
fn C.sm_made() int
fn C.sm_freed() int
fn C.sm_flag_set(int, int)
fn C.sm_flag(int) int
fn C.sm_event(int)
fn C.sm_event_count(int) int
fn C.sm_clock(u64, u64)
fn C.sm_now() u64
fn C.sm_reset()

@[heap]
struct FixtureNodeOwner {
mut:
	native NativeHandle
}

fn fixture_clear_held(id u64) {
	raw := C.sm_held(id)
	if !isnil(raw) {
		mut owner := unsafe { &FixtureNodeOwner(raw) }
		owner.native.drop()
		unsafe { free(owner) }
		C.sm_set_held(id, unsafe { nil })
	}
}

fn fixture_release(id u64) {
	fixture_clear_held(id)
	C.sm_free(id)
}

fn fixture_native(kind int, tag int) NativeHandle {
	return native_handle(NativeResource{ id: C.sm_make(kind, tag), release: fixture_release })
}

fn fixture_tag(handle &NativeHandle) int {
	return if handle.id() == 0 { 0 } else { C.sm_tag(handle.id()) }
}

fn fixture_now() u64 { return C.sm_now() }

fn fixture_log(_ &NativeHandle, _ &string) { C.sm_event(900) }

fn fixture_background(_ &NativeHandle, layers Shared[Layers]) ! {
	C.sm_event(901)
	drop_owned(layers)
}

fn fixture_host() Shared[Host] {
	return shared(Host{ context: fixture_native(8, 0), buffer: fixture_buffer, tree: fixture_tree, query: fixture_query, parse: fixture_parse, registry_version: fixture_registry_version, lookup_language: fixture_lookup, background_drop: fixture_background, log_error: fixture_log, log_trace: fixture_log, now: fixture_now })
}

fn fixture_buffer_value(text &string) BufferSnapshot {
	bytes := text.bytes()
	maximum := fixture_point(&bytes, u64(bytes.len))
	return BufferSnapshot{ remote_id: 1, native: fixture_native(5, 0), version: fixture_native(6, 1), bytes: bytes, max_point: maximum }
}

fn fixture_offset(buffer &BufferSnapshot, anchor Anchor) u64 {
	return match anchor.boundary {
		.minimum { u64(0) }
		.maximum { u64(buffer.bytes.len) }
		.ordinary { anchor.token }
	}
}

fn fixture_point(bytes &[]u8, offset u64) Point {
	mut result := Point{}
	for i in 0 .. int(u64_min(offset, u64(bytes.len))) {
		if bytes[i] == `\n` {
			result.row++
			result.column = 0
		} else {
			result.column++
		}
	}
	return result
}

fn fixture_point_offset(buffer &BufferSnapshot, point Point) u64 {
	mut row := u64(0)
	mut column := u64(0)
	for i, b in buffer.bytes {
		if row == point.row && column == point.column { return u64(i) }
		if b == `\n` {
			if row == point.row { return u64(i) }
			row++
			column = 0
		} else {
			column++
		}
	}
	return u64(buffer.bytes.len)
}

fn fixture_buffer(_ &NativeHandle, buffer &BufferSnapshot, request &BufferRequest) !BufferReply {
	match request.operation {
		.anchor_before, .anchor_after {
			return BufferReply{
				anchor: Anchor{
					buffer_id: buffer.remote_id
					token:     request.offset
					bias:      if request.operation == .anchor_before {
						.before
					} else {
						.after
					}
				}
			}
		}
		.anchor_offset { return BufferReply{ offset: fixture_offset(buffer, request.anchor) } }
		.anchor_point {
			return BufferReply{ point: fixture_point(&buffer.bytes, fixture_offset(buffer, request.anchor)) }
		}
		.anchor_compare {
			a := request.anchor
			b := request.other_anchor
			mut comparison := compare_u64(fixture_offset(buffer, a), fixture_offset(buffer, b))
			if comparison == 0 {
				if a.boundary == .minimum && b.boundary != .minimum {
					comparison = -1
				} else if a.boundary == .maximum && b.boundary != .maximum {
					comparison = 1
				} else if b.boundary == .minimum && a.boundary != .minimum {
					comparison = 1
				} else if b.boundary == .maximum && a.boundary != .maximum {
					comparison = -1
				} else {
					comparison = compare_u64(u64(a.bias), u64(b.bias))
				}
			}
			return BufferReply{ comparison: comparison }
		}
		.point_offset { return BufferReply{ offset: fixture_point_offset(buffer, request.point) } }
		.line_len {
			start := fixture_point_offset(buffer, Point{ row: request.point.row })
			mut end := start
			for end < u64(buffer.bytes.len) && buffer.bytes[int(end)] != `\n` { end++ }
			return BufferReply{ offset: end - start }
		}
		.edits_since, .anchored_edits_since {
			if C.sm_flag(1) == 0 { return BufferReply{} }
			start := u64(C.sm_flag(2))
			end := u64(C.sm_flag(3))
			return BufferReply{ edits: [Edit{ old_bytes: ByteRange{ start: start, end: end }, new_bytes: ByteRange{ start: start, end: end }, old_start: fixture_point(&buffer.bytes, start), old_end: fixture_point(&buffer.bytes, end), new_start: fixture_point(&buffer.bytes, start), new_end: fixture_point(&buffer.bytes, end), anchors: AnchorRange{ start: Anchor{ buffer_id: 1, token: start, bias: .before }, end: Anchor{ buffer_id: 1, token: end, bias: .after } } }] }
		}
		.format_anchor {
			return BufferReply{ text: 'Anchor(' + fixture_offset(buffer, request.anchor).str() + ')' }
		}
	}
}

fn fixture_tree(_ &NativeHandle, request &TreeRequest) !TreeReply {
	match request.operation {
		.parser_acquire {
			C.sm_event(101)
			return TreeReply{ handles: [fixture_native(3, 0)] }
		}
		.parser_set_ranges {
			C.sm_event(102)
			if C.sm_flag(8) == 1 { return error('invalid included ranges') }
			return TreeReply{}
		}
		.parser_set_language {
			C.sm_event(103)
			return TreeReply{}
		}
		.clone_tree {
			C.sm_event(104)
			native := fixture_native(1, fixture_tag(&request.tree.native))
			C.sm_range(native.id(), C.sm_start(request.tree.native.id()), C.sm_end(request.tree.native.id()))
			return TreeReply{ trees: [Tree{ native: native }] }
		}
		.edit_tree {
			C.sm_event(105)
			C.sm_range(request.tree.native.id(), request.edit.start_byte, request.edit.new_end_byte)
			return TreeReply{}
		}
		.root_node {
			return TreeReply{ nodes: [Node{ native: request.tree.native.clone(), range: TsRange{ start_byte: request.offset_byte, end_byte: request.offset_byte + C.sm_end(request.tree.native.id()), start_point: request.offset_point, end_point: request.offset_point.add(Point{ column: C.sm_end(request.tree.native.id()) }) } }] }
		}
		.included_ranges {
			return TreeReply{ ranges: [TsRange{ start_byte: C.sm_start(request.tree.native.id()), end_byte: C.sm_end(request.tree.native.id()), end_point: Point{ column: C.sm_end(request.tree.native.id()) } }] }
		}
		.changed_ranges {
			if C.sm_flag(9) == 0 { return TreeReply{} }
			return TreeReply{ ranges: [TsRange{ start_byte: 1, end_byte: 2, end_point: Point{ column: 2 } }] }
		}
		.format_tree {
			return TreeReply{ text: 'Tree(' + fixture_tag(&request.tree.native).str() + ')' }
		}
	}
}

fn fixture_parse(_ &NativeHandle, request &ParseRequest, mut progress ParseProgress) ![]Tree {
	C.sm_event(106)
	if C.sm_flag(7) == 1 { return []Tree{} }
	if C.sm_flag(7) == 2 || (C.sm_flag(15) > 0 && C.sm_event_count(106) == C.sm_flag(15)) {
		C.sm_clock(progress.started_ns + 100, 0)
		assert progress.should_stop()
		return []Tree{}
	}
	if C.sm_flag(7) == 3 { return error('native parser failure') }
	assert !progress.should_stop()
	bytes := request.bytes_at(0)
	native := fixture_native(1, 1)
	C.sm_range(native.id(), 0, u64(bytes.len))
	return [Tree{ native: native }]
}

fn fixture_registry_version(_ &NativeHandle, _ &NativeHandle) !u64 { return u64(C.sm_flag(10)) }

fn fixture_lookup(_ &NativeHandle, _ &NativeHandle, name &string) ![]Shared[Language] {
	if *name == 'missing' && C.sm_flag(11) == 0 { return []Shared[Language]{} }
	if *name !in ['inner', 'missing', 'rs'] { return []Shared[Language]{} }
	return [shared(Language{ id: if *name == 'missing' { u64(3) } else { u64(2) }, name: name.clone(), grammars: [shared(Grammar{ id: 2, native: fixture_native(4, 2) })] })]
}

fn fixture_query_node(cursor &NativeHandle, start u64, end u64) Node {
	owner := unsafe { &FixtureNodeOwner(C.sm_held(cursor.id())) }
	return Node{ native: owner.native.clone(), range: TsRange{ start_byte: start, end_byte: end, start_point: Point{ column: start }, end_point: Point{ column: end } }, parent_kind: ['parent'.to_owned()] }
}

fn fixture_query(_ &NativeHandle, request &QueryRequest) !QueryReply {
	C.sm_event(200 + int(request.operation))
	match request.operation {
		.take_cursor { return QueryReply{ handles: [fixture_native(2, 0)] } }
		.set_match_limit {
			assert request.limit == 64
			if C.sm_flag(12) != 0 { return error('cursor setup failed') }
			return QueryReply{}
		}
		.set_byte_range {
			C.sm_range(request.cursor.id(), request.range.start, request.range.end)
			return QueryReply{}
		}
		.start_captures, .start_matches {
			if C.sm_flag(13) != 0 { return error('cursor start failed') }
			fixture_clear_held(request.cursor.id())
			kept := &FixtureNodeOwner{ native: request.node.native.clone() }
			C.sm_set_held(request.cursor.id(), voidptr(kept))
			C.sm_rewind(request.cursor.id(), fixture_tag(&request.query.native))
			return QueryReply{}
		}
		.next_capture {
			tag := fixture_tag(&request.cursor)
			for {
				position := C.sm_next(request.cursor.id())
				if position >= 2 { return QueryReply{} }
				start := if tag == 2 {
					if position == 0 { u64(1) } else { u64(2) }
				} else {
					if position == 0 { u64(0) } else { u64(2) }
				}
				end := if tag == 2 {
					if position == 0 { u64(4) } else { u64(6) }
				} else {
					if position == 0 { u64(8) } else { u64(5) }
				}
				if end <= C.sm_start(request.cursor.id()) || start >= C.sm_end(request.cursor.id()) {
					continue
				}
				return QueryReply{ captures: [Capture{ index: u32(position + tag * 10), node: fixture_query_node(&request.cursor, start, end) }] }
			}
		}
		.next_match {
			if C.sm_flag(14) != 0 { return QueryReply{} }
			tag := fixture_tag(&request.cursor)
			position := C.sm_next(request.cursor.id())
			if tag == 3 {
				if position >= 3 { return QueryReply{} }
				if position == 0 {
					return QueryReply{
						matches: [QueryMatch{
							pattern_index: 0
							captures:      [
								Capture{ index: 0, node: fixture_query_node(&request.cursor, 1, 3) },
								Capture{ index: 0, node: fixture_query_node(&request.cursor, 5, 7) },
							]
						}]
					}
				}
				if position == 1 {
					return QueryReply{ matches: [QueryMatch{ pattern_index: 1, captures: [Capture{ index: 0, node: fixture_query_node(&request.cursor, 3, 4) }] }] }
				}
				return QueryReply{
					matches: [QueryMatch{
						pattern_index: 2
						captures:      [
							Capture{ index: 0, node: fixture_query_node(&request.cursor, 8, 10) },
							Capture{ index: 2, node: fixture_query_node(&request.cursor, 6, 12) },
						]
					}]
				}
			}
			if tag == 4 {
				if position > 0 { return QueryReply{} }
				return QueryReply{
					matches: [QueryMatch{
						pattern_index: 0
						captures:      [
							Capture{ index: 0, node: fixture_query_node(&request.cursor, 8, 10) },
							Capture{ index: 1, node: fixture_query_node(&request.cursor, 0, 7) },
						]
					}]
				}
			}
			if position > 0 { return QueryReply{} }
			return QueryReply{
				matches: [QueryMatch{
					captures: [
						Capture{ index: 1, node: fixture_query_node(&request.cursor, 0, 8) },
						Capture{ index: 2, node: fixture_query_node(&request.cursor, 2, 5) },
					]
				}]
			}
		}
		.return_cursor {
			C.sm_event(300)
			return QueryReply{}
		}
		else { return QueryReply{} }
	}
}

fn exercise_native_handle() {
	handle := fixture_native(9, 0)
	other := handle.clone()
	assert handle.strong_count() == 2
	drop_owned(other)
	assert handle.strong_count() == 1
}

fn test_native_handle_scope_releases_payload() {
	C.sm_reset()
	exercise_native_handle()
	assert C.sm_live() == 0
}

fn test_flatten_overlapping_regions_and_empty_gaps() {
	captures := [
		CaptureRange{ range: ByteRange{ start: 0, end: 8 }, reference: HighlightCaptureRef{ capture_id: 1 } },
		CaptureRange{ range: ByteRange{ start: 2, end: 5 }, reference: HighlightCaptureRef{ capture_id: 2 } },
		CaptureRange{ range: ByteRange{ start: 4, end: 10 }, reference: HighlightCaptureRef{ capture_id: 3 } },
	]
	regions := flatten_capture_regions(ByteRange{ start: 1, end: 12 }, &captures)
	assert regions.len == 5
	assert regions[0].range == ByteRange{ start: 1, end: 2 }
	assert regions[2].range == ByteRange{ start: 4, end: 5 }
	assert regions[2].stack.map(it.capture_id) == [u32(1), 2, 3]
	assert regions[4].range == ByteRange{ start: 8, end: 10 }
	assert regions[4].stack[0].capture_id == 3
	assert flatten_capture_regions(ByteRange{ start: 20, end: 30 }, &captures).len == 0
}

fn test_join_ranges_preserves_touching_and_sorted_unions() {
	a := [ByteRange{ start: 0, end: 2 }, ByteRange{ start: 5, end: 7 },
		ByteRange{ start: 10, end: 10 }]
	b := [ByteRange{ start: 2, end: 6 }, ByteRange{ start: 11, end: 12 }]
	assert join_ranges(&a, &b) == [ByteRange{ start: 0, end: 7 }, ByteRange{ start: 10, end: 10 },
		ByteRange{ start: 11, end: 12 }]
}

fn test_splice_included_ranges_handles_empty_adjacent_boundaries() {
	input := [TsRange{ start_byte: 0, end_byte: 2 }, TsRange{ start_byte: 2, end_byte: 2 },
		TsRange{ start_byte: 2, end_byte: 4 }, TsRange{ start_byte: 7, end_byte: 9 }]
	replacement := TsRange{ start_byte: 2, end_byte: 3 }
	result := splice_included_ranges(input, &[ByteRange{ start: 2, end: 2 }], &[replacement])
	assert result.ranges == [replacement, TsRange{ start_byte: 7, end_byte: 9 }]
	assert result.changed == IndexRange{ start: 0, end: 1 }
	empty := splice_included_ranges([TsRange{ start_byte: 1, end_byte: 3 }], &[]ByteRange{}, &[]TsRange{})
	assert empty.ranges.len == 1 && empty.changed == IndexRange{}
}

fn test_custom_predicates_and_sort_priorities() {
	captured := Capture{ index: 7, node: Node{ range: TsRange{ start_byte: 2, end_byte: 4 }, parent_kind: ['list'.to_owned()] } }
	matched := QueryMatch{ captures: [captured] }
	args := [PredicateArg{ kind: .capture, capture: 7 },
		PredicateArg{ kind: .text, text: 'list'.to_owned() }]
	assert has_parent(&args, &matched)
	assert !has_parent(&[]PredicateArg{}, &matched)
	query := Query{
		patterns: [PatternPredicates{
			predicates: [
				Predicate{ operator: 'has-parent?'.to_owned(), args: args.clone() },
				Predicate{ operator: 'unknown'.to_owned() },
			]
		}]
	}
	assert satisfies_custom_predicates(&query, &matched)
	assert SortKey{ start: 1, end: 9, depth: 2 }.compare(SortKey{ start: 1, end: 8, depth: 1 }) < 0
	assert SortKey{ start: 1, end: 9, depth: 2 }.compare(SortKey{ start: 1, end: 9, depth: 3 }) < 0
}

fn test_parse_priority_and_point_conversion() {
	earlier := ParseStep{ depth: 0, included_ranges: [TsRange{ start_byte: 0, end_byte: 8 }] }
	later := ParseStep{ depth: 1, included_ranges: [TsRange{ start_byte: 0, end_byte: 8 }] }
	assert earlier.compare(&later) > 0 && !earlier.equals(&earlier)
	combined := ParseStep{ mode: .combined, parent_layer_range: ByteRange{ start: 4, end: 12 } }
	assert combined.byte_range() == ByteRange{ start: 4, end: 12 }
	assert Point{ row: 2, column: 3 }.add(Point{ row: 1, column: 5 }) == Point{ row: 3, column: 5 }
	assert Point{ row: 3, column: 5 }.sub(Point{ row: 2, column: 3 }) == Point{ row: 1, column: 5 }
	assert from_ts_point(Point{ row: u64(1) << 32, column: 7 }) == Point{ row: 0, column: 7 }
}

fn fixture_layer(host &Shared[Host], buffer &BufferSnapshot, depth u64, query_tag int, hidden bool) !LayerEntry {
	query := Query{ native: fixture_native(7, query_tag), patterns: [PatternPredicates{}] }
	grammar := shared(Grammar{ id: u64(query_tag), native: fixture_native(4, query_tag), queries: [query] })
	language := shared(Language{ id: u64(query_tag), name: 'language'.to_owned(), hidden: hidden, has_wrap_characters: hidden, grammars: [grammar] })
	tree := fixture_native(1, query_tag)
	C.sm_range(tree.id(), 0, 12)
	range := range_anchors(host, buffer, ByteRange{ start: 0, end: 12 })!
	return LayerEntry{ depth: depth, range: range, languages: [language], parsed_tree: Tree{ native: tree } }
}

fn fixture_snapshot(host &Shared[Host], buffer &BufferSnapshot) !SyntaxSnapshot {
	first := fixture_layer(host, buffer, 0, 1, false)!
	second := fixture_layer(host, buffer, 1, 2, true)!
	return SyntaxSnapshot{ alive: true, layers: shared(Layers{ entries: [first, second] }), host: host.clone() }
}

fn exercise_capture_merge() !Node {
	host := fixture_host()
	text := 'abcdefghijklmnopqrst'.to_owned()
	buffer := fixture_buffer_value(&text)
	source := fixture_snapshot(&host, &buffer)!
	assert source.contains_wrap_characters()
	visible := source.languages(false)
	assert visible.values.len == 1
	mut stream := source.captures(ByteRange{ start: 0, end: 12 }, &buffer, first_query)!
	assert stream.grammars().len == 2
	mut ids := []u32{}
	mut retained := []Node{}
	for {
		items := stream.next()!
		if items.values.len == 0 { break }
		ids << items.values[0].index
		if retained.len == 0 { retained << items.values[0].node.clone() }
	}
	assert ids == [u32(10), 20, 21, 11]
	assert !stream.advance()!
	drop_owned(stream)
	assert C.sm_event_count(300) == 2
	return retained[0].clone()
}

fn test_capture_merge_releases_cursors_and_retains_returned_node() {
	C.sm_reset()
	node := exercise_capture_merge() or { panic(err) }
	assert node.range.start_byte == 0 && node.range.end_byte == 8
	assert C.sm_live() == 1
	drop_owned(node)
	assert_fixture_released()
}

fn exercise_capture_range_reset() ! {
	host := fixture_host()
	text := 'abcdefghijklmnopqrst'.to_owned()
	buffer := fixture_buffer_value(&text)
	source := fixture_snapshot(&host, &buffer)!
	mut captures := source.captures(ByteRange{ start: 0, end: 12 }, &buffer, first_query)!
	captures.set_byte_range(ByteRange{ start: 5, end: 12 })!
	held := captures.peek()
	assert held.values.len == 1 && held.values[0].index == 10
	captures.advance()!
	rest := captures.next()!
	assert rest.values.len == 1 && rest.values[0].index == 21
	assert captures.next()!.values.len == 0
}

fn test_capture_range_reset_retains_current_capture_by_end_boundary() {
	C.sm_reset()
	exercise_capture_range_reset() or { panic(err) }
	assert_fixture_released()
}

fn exercise_matches() ! {
	host := fixture_host()
	text := 'abcdefghijklmnopqrst'.to_owned()
	buffer := fixture_buffer_value(&text)
	source := fixture_snapshot(&host, &buffer)!
	mut matches := source.matches_with_options(ByteRange{ start: 0, end: 12 }, &buffer, first_query, TreeSitterOptions{ max_start_depth: 3, max_bytes_to_query: 8 })!
	assert matches.grammars().len == 2
	first := matches.peek()
	assert first.values.len == 1 && first.values[0].depth == 0 && first.values[0].captures.len == 2
	assert matches.advance()!
	second := matches.peek()
	assert second.values.len == 1 && second.values[0].depth == 1
	assert matches.advance()!
	assert matches.peek().values.len == 0
	assert matches.advance()!
}

fn test_match_merge_options_and_exhausted_advance_contract() {
	C.sm_reset()
	exercise_matches() or { panic(err) }
	assert C.sm_live() == 0 && C.sm_event_count(300) == 2
}

fn exercise_cursor_error() ! {
	host := fixture_host()
	C.sm_flag_set(12, 1)
	if _ := new_query_cursor(host.clone()) { panic('setup must fail') }
	C.sm_flag_set(12, 0)
	text := 'abcdefghijklmnopqrst'.to_owned()
	buffer := fixture_buffer_value(&text)
	source := fixture_snapshot(&host, &buffer)!
	C.sm_flag_set(13, 1)
	if _ := source.captures(ByteRange{ start: 0, end: 12 }, &buffer, first_query) {
		panic('start must fail')
	}
	C.sm_flag_set(13, 0)
}

fn test_cursor_early_errors_return_and_release_native_resources() {
	C.sm_reset()
	exercise_cursor_error() or { panic(err) }
	assert_fixture_released()
	assert C.sm_event_count(300) == 2
}

fn exercise_newlines() ! {
	host := fixture_host()
	text := 'abc\ndef\nghi'.to_owned()
	buffer := fixture_buffer_value(&text)
	mut ranges := [
		TsRange{ start_byte: 0, end_byte: 1, end_point: Point{ column: 1 } },
		TsRange{ start_byte: 4, end_byte: 7, start_point: Point{ row: 1 }, end_point: Point{ row: 1, column: 3 } },
		TsRange{ start_byte: 8, end_byte: 9, start_point: Point{ row: 2 }, end_point: Point{ row: 2, column: 1 } },
	]
	insert_newlines_between_ranges(IndexRange{ end: 3 }, mut ranges, &buffer, &host, 0, Point{})!
	assert ranges.len == 4
	assert ranges[1] == TsRange{ start_byte: 3, end_byte: 4, start_point: Point{ column: 3 }, end_point: Point{ row: 1 } }
	assert ranges[2].end_byte == 8 && ranges[2].end_point == Point{ row: 2 }
	assert log_included_ranges(&ranges).contains('(0, 3)..(1, 0)')
}

fn test_combined_range_newlines_insert_or_extend_at_line_end() {
	C.sm_reset()
	exercise_newlines() or { panic(err) }
	assert C.sm_live() == 0
}

fn fixture_plain_language() Shared[Language] {
	return shared(Language{ id: 1, name: 'root'.to_owned(), grammars: [shared(Grammar{ id: 1, native: fixture_native(4, 1) })] })
}

fn exercise_parse_budget() ! {
	host := fixture_host()
	text := 'a💡z'.to_owned()
	buffer := fixture_buffer_value(&text)
	grammar := Grammar{ id: 1, native: fixture_native(4, 1) }
	ranges := [TsRange{ end_byte: u64(buffer.bytes.len), end_point: buffer.max_point }]
	mut budget := ParseBudget{ remaining: 100 }
	C.sm_clock(100, 3)
	tree := parse_text(&host, &grammar, &buffer, 0, &ranges, &[]Tree{}, mut budget)!
	assert C.sm_end(tree.native.id()) == 6
	assert (budget.remaining or { panic('missing budget') }) == 94
	request := ParseRequest{ text: buffer.bytes.clone(), start_byte: 1 }
	assert request.bytes_at(1) == [u8(0x9f), 0x92, 0xa1, `z`]
	assert request.bytes_at(100).len == 0
	mut progress := ParseProgress{ started_ns: 10, budget_ns: 5, now: fixture_now }
	C.sm_clock(15, 0)
	assert !progress.should_stop()
	C.sm_clock(16, 0)
	assert progress.should_stop() && progress.timed_out
	for failure in [1, 2, 3] {
		C.sm_flag_set(7, failure)
		C.sm_clock(50, 0)
		mut failed_budget := ParseBudget{ remaining: 10 }
		mut rejected := false
		if _ := parse_text(&host, &grammar, &buffer, 0, &ranges, &[]Tree{}, mut failed_budget) {
		} else {
			rejected = true
			if failure == 2 {
				assert err is ParseTimeout
			} else {
				assert !(err is ParseTimeout)
			}
		}
		assert rejected && (failed_budget.remaining or { panic('missing budget') }) == 10
	}
	C.sm_flag_set(7, 0)
	C.sm_flag_set(8, 1)
	mut invalid := false
	if _ := parse_text(&host, &grammar, &buffer, 0, &ranges, &[]Tree{}, mut budget) {
	} else {
		invalid = true
		assert err.msg() == 'invalid included ranges'
	}
	assert invalid
}

fn test_parse_deadlines_utf8_byte_provider_and_failed_budget_retention() {
	C.sm_reset()
	exercise_parse_budget() or { panic(err) }
	assert_fixture_released()
	assert C.sm_event_count(101) == 5
}

fn exercise_reparse_transaction() ! {
	host := fixture_host()
	text := 'abcdefghijklmnopqrst'.to_owned()
	buffer := fixture_buffer_value(&text)
	path := 'source.rs'.to_owned()
	language := fixture_plain_language()
	mut snapshot := new_snapshot(&buffer, host.clone())
	assert snapshot.is_empty() && snapshot.update_count() == 0
	snapshot.reparse_with_timeout(&buffer, &path, []NativeHandle{}, language.clone(), 100)!
	assert !snapshot.is_empty() && snapshot.update_count() == 1
	roots := snapshot.root_language()
	assert roots.values.len == 1 && roots.values[0].get().id == 1
	old := snapshot.clone()
	old_tree_id := old.layers.get().entries[0].parsed_tree.native.id()
	C.sm_flag_set(7, 2)
	mut timed_out := false
	if _ := snapshot.reparse_with_timeout(&buffer, &path, []NativeHandle{}, language.clone(), 10) {
	} else {
		timed_out = err is ParseTimeout
	}
	assert timed_out && snapshot.update_count() == 1
	assert snapshot.layers.get().entries[0].parsed_tree.native.id() == old_tree_id
	C.sm_flag_set(7, 0)
	C.sm_flag_set(9, 1)
	snapshot.reparse_with_timeout(&buffer, &path, []NativeHandle{}, language.clone(), 100)!
	assert snapshot.update_count() == 2 && old.update_count() == 1
	assert snapshot.layers.get().entries[0].parsed_tree.native.id() != old_tree_id
	C.sm_flag_set(7, 1)
	snapshot.reparse_with_timeout(&buffer, &path, []NativeHandle{}, language.clone(), 100)!
	assert snapshot.is_empty() && snapshot.update_count() == 3 && !old.is_empty()
	assert C.sm_event_count(900) == 1
}

fn test_reparse_commits_only_completed_layers_and_retains_prior_snapshots() {
	C.sm_reset()
	exercise_reparse_transaction() or { panic(err) }
	assert_fixture_released()
}

fn exercise_interpolation_and_map() ! {
	host := fixture_host()
	text := 'abcdefghijklmnopqrst'.to_owned()
	buffer := fixture_buffer_value(&text)
	mut snapshot := fixture_snapshot(&host, &buffer)!
	old := snapshot.clone()
	tree_id := old.layers.get().entries[0].parsed_tree.native.id()
	C.sm_flag_set(1, 1)
	C.sm_flag_set(2, 2)
	C.sm_flag_set(3, 4)
	snapshot.interpolate(&buffer)!
	assert C.sm_event_count(104) == 2 && C.sm_event_count(105) == 2
	assert old.layers.get().entries[0].parsed_tree.native.id() == tree_id
	assert C.sm_end(tree_id) == 12
	assert C.sm_end(snapshot.layers.get().entries[0].parsed_tree.native.id()) == 4
	mut syntax := new_syntax_map(&buffer, host.clone())
	syntax.set_language_registry(fixture_native(9, 0))
	retained_registry := syntax.language_registry()
	assert retained_registry.values.len == 1
	syntax.did_parse(snapshot)
	assert syntax.deref().contains_wrap_characters()
	retained_snapshot := syntax.snapshot()
	syntax.clear(&buffer)
	assert syntax.deref().is_empty() && syntax.deref().update_count() == 1
	assert !retained_snapshot.is_empty()
}

fn test_interpolation_copies_native_trees_before_edits_and_map_replaces_snapshots() {
	C.sm_reset()
	exercise_interpolation_and_map() or { panic(err) }
	assert_fixture_released()
}

fn assert_fixture_released() {
	if C.sm_live() != 0 {
		for kind in 0 .. 10 {
			eprintln('unreleased kind ' + kind.str() + ': ' + C.sm_kind_live(kind).str())
		}
	}
	assert C.sm_live() == 0 && C.sm_made() == C.sm_freed()
}

fn fixture_injections() InjectionConfig {
	return InjectionConfig{
		query:              Query{ native: fixture_native(7, 3) }
		content_capture_ix: 0
		host_capture_ix:    2
		patterns:           [
			InjectionPattern{ language: ['inner'.to_owned()], combined: true },
			InjectionPattern{ language: ['missing'.to_owned()] },
			InjectionPattern{ language: ['inner'.to_owned()], combined: true },
		]
	}
}

fn exercise_injection_groups() ! {
	host := fixture_host()
	text := 'abcdefghijklmnopqrst'.to_owned()
	buffer := fixture_buffer_value(&text)
	registry := fixture_native(9, 0)
	config := fixture_injections()
	native := fixture_native(1, 0)
	C.sm_range(native.id(), 0, 20)
	node := Node{ native: native, range: TsRange{ end_byte: 20, end_point: Point{ column: 20 } } }
	outer := full_anchor_range(1)
	changed := [ByteRange{ end: 20 }]
	mut queue := []ParseStep{}
	defer {
		queue.clear()
		unsafe { queue.free() }
	}
	get_injections(&host, &config, &buffer, outer, &node, &registry, 1, &changed, mut queue)!
	assert queue.len == 3
	assert queue[0].languages.len == 0 && queue[0].pending_name == 'missing' && queue[0].range.start.token == 3
	assert queue[1].mode == .combined && queue[1].range == outer && queue[1].included_ranges.len == 2
	assert queue[1].included_ranges[0].start_byte == 1 && queue[1].included_ranges[1].start_byte == 5
	assert queue[2].mode == .single && queue[2].range.start.token == 6 && queue[2].range.end.token == 12
	assert queue[2].included_ranges.len == 1 && queue[2].included_ranges[0].start_byte == 8
	queue.clear()
	C.sm_flag_set(14, 1)
	get_injections(&host, &config, &buffer, outer, &node, &registry, 2, &changed, mut queue)!
	assert queue.len == 1 && queue[0].mode == .combined && queue[0].included_ranges.len == 0 && queue[0].depth == 2
}

fn test_injections_preseed_empty_combined_groups_and_prioritize_host_ranges() {
	C.sm_reset()
	exercise_injection_groups() or { panic(err) }
	assert_fixture_released()
}

fn exercise_language_capture_and_duplicate_match() ! {
	host := fixture_host()
	text := 'file.rs___xx'.to_owned()
	buffer := fixture_buffer_value(&text)
	registry := fixture_native(9, 0)
	config := InjectionConfig{ query: Query{ native: fixture_native(7, 4) }, content_capture_ix: 0, language_capture_ix: 1, patterns: [InjectionPattern{}] }
	native := fixture_native(1, 0)
	C.sm_range(native.id(), 0, 12)
	node := Node{ native: native, range: TsRange{ end_byte: 12 } }
	mut queue := []ParseStep{}
	defer {
		queue.clear()
		unsafe { queue.free() }
	}
	changes := [ByteRange{ start: 0, end: 10 }, ByteRange{ start: 5, end: 12 }]
	get_injections(&host, &config, &buffer, full_anchor_range(1), &node, &registry, 3, &changes, mut queue)!
	assert queue.len == 1 && queue[0].languages[0].get().name == 'rs'
	assert queue[0].range.start.token == 0 && queue[0].range.end.token == 10
	assert queue[0].included_ranges[0].start_byte == 8
}

fn test_injected_language_path_extension_expands_anchor_span_and_deduplicates() {
	C.sm_reset()
	exercise_language_capture_and_duplicate_match() or { panic(err) }
	assert_fixture_released()
}

fn exercise_overrides_and_owned_layer() ! {
	host := fixture_host()
	text := 'abcdefghijklmnopqrst'.to_owned()
	buffer := fixture_buffer_value(&text)
	config := OverrideConfig{
		query:  Query{ native: fixture_native(7, 9) }
		values: [
			OverrideEntry{ capture: 1, range_is_inclusive: true },
			OverrideEntry{ capture: 2, range_is_inclusive: false },
		]
	}
	grammar := shared(Grammar{ id: 1, native: fixture_native(4, 1), overrides: [config] })
	language := shared(Language{ id: 1, name: 'outer'.to_owned(), grammars: [grammar] })
	native := fixture_native(1, 1)
	C.sm_range(native.id(), 0, 12)
	entry := LayerEntry{ range: full_anchor_range(1), languages: [language], parsed_tree: Tree{ native: native } }
	mut source := SyntaxSnapshot{ alive: true, layers: shared(Layers{ entries: [entry] }), host: host.clone() }
	mut views := source.layers_for_range(ByteRange{ start: 0, end: 20 }, &buffer, false)!
	defer { views.drop() }
	assert views.values.len == 1
	// The view retains the actual immutable tree, language and host after the
	// snapshot which produced the fallible collection has been destroyed.
	source.drop()
	for offset in [u64(2), 3, 5, 8, 9] {
		selected := views.values[0].override_id(offset, &buffer)!
		if offset == 3 {
			assert selected.value == ?u32(2)
		} else if offset == 9 {
			assert selected.value == none
		} else {
			assert selected.value == ?u32(1)
		}
	}
	owned := views.values[0].to_owned()!
	assert owned.tree.native.id() != views.values[0].entry().parsed_tree.native.id()
	node := owned.node()!
	assert node.range.end_byte == 12
	provider := TextProvider{ buffer: &buffer }
	assert provider.text(&node) == text.bytes()[..12]
	diagnostic := views.values[0].entry().debug_string(&buffer, &host)!
	assert diagnostic.contains('SyntaxLayer') && diagnostic.contains('Tree(1)')
}

fn test_smallest_override_obeys_endpoint_policy_and_owned_layers_copy_trees() {
	C.sm_reset()
	exercise_overrides_and_owned_layer() or { panic(err) }
	assert_fixture_released()
}

fn exercise_injection_registry_and_partial_timeout() ! {
	host := fixture_host()
	text := 'abcdefghijklmnopqrst'.to_owned()
	buffer := fixture_buffer_value(&text)
	path := 'source.rs'.to_owned()
	registry := fixture_native(9, 0)
	language := shared(Language{ id: 1, name: 'outer'.to_owned(), grammars: [shared(Grammar{ id: 1, native: fixture_native(4, 1), injections: [fixture_injections()] })] })
	mut snapshot := new_snapshot(&buffer, host.clone())
	C.sm_flag_set(15, 2)
	mut timed_out := false
	if _ := snapshot.reparse_with_timeout(&buffer, &path, [registry.clone()], language.clone(), 10) {
	} else {
		timed_out = err is ParseTimeout
	}
	assert timed_out && snapshot.is_empty() && snapshot.update_count() == 0
	C.sm_flag_set(15, 0)
	snapshot.reparse_with_timeout(&buffer, &path, [registry.clone()], language.clone(), 100)!
	assert snapshot.layers.get().entries.len == 4 && snapshot.contains_unknown_injections()
	assert snapshot.layers.get().entries[1].has_included_sub_ranges && snapshot.layers.get().entries[1].included_sub_ranges.len == 2
	assert snapshot.layers.get().entries[3].included_sub_ranges.len == 0
	old := snapshot.clone()
	C.sm_flag_set(10, 1)
	C.sm_flag_set(11, 1)
	snapshot.reparse_with_timeout(&buffer, &path, [registry.clone()], language.clone(), 100)!
	assert snapshot.layers.get().entries.len == 4 && !snapshot.contains_unknown_injections()
	assert snapshot.language_registry_version() == 1 && snapshot.update_count() == 2
	assert old.contains_unknown_injections() && old.language_registry_version() == 0
	assert snapshot.layers.get().entries[2].language_id() == ?u64(3)
}

fn test_injection_timeout_drops_partial_layers_and_registry_resolves_pending_language() {
	C.sm_reset()
	exercise_injection_registry_and_partial_timeout() or { panic(err) }
	assert_fixture_released()
}

fn exercise_summary_and_change_regions() ! {
	host := fixture_host()
	text := 'aaa\nbbb\nccc\nddd\neee'.to_owned()
	buffer := fixture_buffer_value(&text)
	mut changes := ChangeRegionSet{}
	assert changes.start_position(1).depth == max_offset
	a := ChangedRegion{ depth: 1, range: range_anchors(&host, &buffer, ByteRange{ start: 2, end: 8 })! }
	b := ChangedRegion{ depth: 2, range: range_anchors(&host, &buffer, ByteRange{ start: 4, end: 12 })! }
	changes.insert(b, &buffer, &host)!
	changes.insert(a, &buffer, &host)!
	changes.insert(a, &buffer, &host)!
	assert changes.regions.len == 2 && changes.start_position(1).depth == 1
	layer := LayerEntry{ depth: 1, kind: .pending, pending_name: 'pending'.to_owned(), range: range_anchors(&host, &buffer, ByteRange{ start: 6, end: 10 })! }
	assert changes.intersects(&layer, &buffer, &host)!
	summary := layer.summary()
	assert summary.contains_unknown_injections && summary.min_depth == 1 && summary.max_depth == 1
	mut total := zero_summary(1)
	total.add_summary(summary, &buffer, &host)!
	assert total.max_depth == 1 && total.min_depth == 0 && total.range == layer.range
	position := LayerPosition{ depth: 1, range: layer.range }
	assert position.compare(summary, &buffer, &host)! == 0
	assert (ChangeStartPosition{ depth: 0, position: min_anchor(1) }).compare(summary, &buffer, &host)! < 0
	assert (LayerPositionBeforeChange{ position: position, change: ChangeStartPosition{ depth: 0 } }).compare(summary, &buffer, &host)! == -1
	assert changes.prune(LayerSummary{ max_depth: 1, last_layer_range: range_anchors(&host, &buffer, ByteRange{ start: 9, end: 10 })! }, &buffer, &host)!
	assert changes.regions.len == 1 && changes.regions[0].depth == 2
	expanded := expanded_changed_ranges(&host, &buffer, &[
		ByteRange{ start: 5, end: 6 },
		ByteRange{ start: 9, end: 10 },
	])!
	assert expanded == [ByteRange{ start: 0, end: 16 }]
	assert log_changed_regions(&changes, &buffer, &host)!.contains('(1, 0)..(3, 0)')
}

fn test_layer_summary_seek_order_invalidation_pruning_and_row_expansion() {
	C.sm_reset()
	exercise_summary_and_change_regions() or { panic(err) }
	assert_fixture_released()
}

fn exercise_unavailable_boundaries() ! {
	host := shared(Host{ context: fixture_native(8, 0), log_error: fixture_log })
	buffer := BufferSnapshot{}
	mut failures := 0
	if _ := anchor_at(&host, &buffer, 0, .before) {
	} else {
		assert err.msg().contains('anchor/edit')
		failures++
	}
	if _ := new_query_cursor(host.clone()) {
	} else {
		assert err.msg().contains('query cursor')
		failures++
	}
	name := 'rust'.to_owned()
	if _ := lookup_language(&host, &NativeHandle{}, &name) {
	} else {
		assert err.msg().contains('registry lookup')
		failures++
	}
	mut budget := ParseBudget{ remaining: 10 }
	if _ := parse_text(&host, &Grammar{}, &buffer, 0, &[]TsRange{}, &[]Tree{}, mut budget) {
	} else {
		assert err.msg().contains('tree/parser')
		failures++
	}
	snapshot := new_snapshot(&buffer, host.clone())
	assert snapshot.is_empty() && failures == 4
}

fn test_missing_external_services_fail_explicitly_and_snapshot_drop_releases_layers() {
	C.sm_reset()
	exercise_unavailable_boundaries() or { panic(err) }
	assert_fixture_released()
	assert C.sm_event_count(900) == 1
}
