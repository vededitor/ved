// SPDX-License-Identifier: GPL-3.0-or-later
module syntaxmap

pub struct QueryCursorHandle implements Owned, Drop {
mut:
	live   bool
	native NativeHandle
	host   Shared[Host]
}

pub fn new_query_cursor(host Shared[Host]) !QueryCursorHandle {
	reply := query_call(&host, QueryRequest{ operation: .take_cursor })!
	if reply.handles.len != 1 {
		drop_owned(reply)
		return error('syntaxmap: cursor pool must return one owner')
	}
	mut cursor := QueryCursorHandle{ live: true, native: reply.handles[0].clone(), host: host.clone() }
	drop_owned(reply)
	drop_owned(host)
	cursor.command_void(QueryRequest{ operation: .set_match_limit, limit: 64 }) or {
		cursor.drop()
		return err
	}
	return cursor
}

pub fn (cursor &'a QueryCursorHandle) deref() &'a NativeHandle { return &cursor.native }

pub fn (mut cursor QueryCursorHandle) deref_mut() &NativeHandle { return &cursor.native }

fn (cursor &QueryCursorHandle) command(request QueryRequest) !QueryReply {
	full := QueryRequest{ operation: request.operation, cursor: cursor.native.clone(), query: request.query.clone(), node: request.node.clone(), buffer: request.buffer.clone(), bytes: request.bytes.clone(), range: request.range, start_point: request.start_point, end_point: request.end_point, limit: request.limit, depth: request.depth }
	drop_owned(request)
	return query_call(&cursor.host, full)
}

fn (cursor &QueryCursorHandle) command_void(request QueryRequest) ! {
	reply := cursor.command(request)!
	drop_owned(reply)
}

@[markused]
pub fn (mut cursor QueryCursorHandle) drop() {
	if !cursor.live { return }
	cursor.live = false
	for operation in [QueryOperation.set_byte_range, .set_point_range, .set_containing_byte_range,
		.set_containing_point_range, .set_max_start_depth, .return_cursor] {
		cursor.command_void(QueryRequest{ operation: operation, range: ByteRange{ end: max_offset }, end_point: Point{ row: u64(~u32(0)), column: u64(~u32(0)) } }) or { report_error(&cursor.host, err.msg()) }
	}
	cursor.native.drop()
	cursor.host.drop()
}

pub struct SortKey implements Copy {
pub:
	start u64
	end   u64
	depth u64
}

pub fn (a SortKey) compare(b SortKey) int {
	mut order := compare_u64(a.start, b.start)
	if order == 0 { order = compare_u64(b.end, a.end) }
	if order == 0 { order = compare_u64(a.depth, b.depth) }
	return order
}

fn no_key() SortKey { return SortKey{ start: max_offset, depth: max_offset } }

pub struct CaptureLayer implements Owned, Drop {
mut:
	cursor       QueryCursorHandle
	next_capture []Capture
pub:
	depth         u64
	grammar_index int
}

@[markused]
pub fn (mut layer CaptureLayer) drop() {
	layer.cursor.drop()
	layer.next_capture.clear()
	unsafe { layer.next_capture.free() }
}

pub fn (mut layer CaptureLayer) advance() ! {
	reply := layer.cursor.command(QueryRequest{ operation: .next_capture })!
	if reply.captures.len > 1 {
		drop_owned(reply)
		return error('syntaxmap: next_capture returned more than one capture')
	}
	layer.next_capture = reply.captures.clone()
	drop_owned(reply)
}

pub fn (layer &CaptureLayer) sort_key() SortKey {
	if layer.next_capture.len == 0 { return no_key() }
	range := layer.next_capture[0].node.range
	return SortKey{ start: range.start_byte, end: range.end_byte, depth: layer.depth }
}

pub struct MatchLayer implements Owned, Drop {
mut:
	cursor             QueryCursorHandle
	next_pattern_index int
	next_captures      []Capture
	has_next           bool
pub:
	language      Shared[Language]
	query         Query
	depth         u64
	grammar_index int
}

@[markused]
pub fn (mut layer MatchLayer) drop() {
	layer.cursor.drop()
	layer.language.drop()
	layer.query.drop()
	layer.next_captures.clear()
	unsafe { layer.next_captures.free() }
}

pub fn (mut layer MatchLayer) advance() ! {
	for {
		reply := layer.cursor.command(QueryRequest{ operation: .next_match })!
		if reply.matches.len == 0 {
			layer.has_next = false
			drop_owned(reply)
			return
		}
		if reply.matches.len != 1 {
			drop_owned(reply)
			return error('syntaxmap: next_match returned more than one match')
		}
		if !satisfies_custom_predicates(&layer.query, &reply.matches[0]) {
			drop_owned(reply)
			continue
		}
		layer.next_captures = reply.matches[0].captures.clone()
		layer.next_pattern_index = reply.matches[0].pattern_index
		layer.has_next = true
		drop_owned(reply)
		return
	}
}

pub fn (layer &MatchLayer) sort_key() SortKey {
	if !layer.has_next || layer.next_captures.len == 0 { return no_key() }
	return SortKey{ start: layer.next_captures[0].node.range.start_byte, end: layer.next_captures.last().node.range.end_byte, depth: layer.depth }
}

pub fn satisfies_custom_predicates(query &Query, matched &QueryMatch) bool {
	if matched.pattern_index < 0 || matched.pattern_index >= query.patterns.len { return true }
	for predicate_index in 0 .. query.patterns[matched.pattern_index].predicates.len {
		predicate := &query.patterns[matched.pattern_index].predicates[predicate_index]
		satisfied := match predicate.operator {
			'has-parent?' { has_parent(&predicate.args, matched) }
			'not-has-parent?' { !has_parent(&predicate.args, matched) }
			else { true }
		}
		if !satisfied { return false }
	}
	return true
}

pub fn has_parent(args &[]PredicateArg, matched &QueryMatch) bool {
	if args.len < 2 || args[0].kind != .capture || args[1].kind != .text { return false }
	for i in 0 .. matched.captures.len {
		capture := &matched.captures[i]
		if capture.index == args[0].capture {
			return capture.node.parent_kind.len > 0 && capture.node.parent_kind[0] == args[1].text
		}
	}
	return false
}

pub type QuerySelector = fn (&Grammar) OwnedList[Query]

pub fn first_query(grammar &Grammar) OwnedList[Query] {
	if grammar.queries.len == 0 { return OwnedList[Query]{} }
	return OwnedList[Query]{ values: [grammar.queries[0].clone()] }
}

pub struct MapCapture implements Owned, IClone, Drop {
pub:
	node          Node
	index         u32
	grammar_index int
}

pub struct MapMatch implements Owned, IClone, Drop {
pub:
	language      Shared[Language]
	depth         u64
	pattern_index int
	captures      []Capture
	grammar_index int
}

pub struct SyntaxMapCaptures implements Owned, Drop {
	source SyntaxSnapshot
mut:
	layers             []CaptureLayer
	order              []int
	active_layer_count int
	grammar_values     []Shared[Grammar]
	buffer             BufferSnapshot
}

pub struct SyntaxMapMatches implements Owned, Drop {
	source SyntaxSnapshot
mut:
	layers             []MatchLayer
	order              []int
	active_layer_count int
	grammar_values     []Shared[Grammar]
	buffer             BufferSnapshot
}

@[markused]
pub fn (mut captures SyntaxMapCaptures) drop() {
	captures.layers.clear()
	captures.grammar_values.clear()
	captures.buffer.drop()
	captures.source.drop()
	unsafe {
		captures.layers.free()
		captures.grammar_values.free()
		captures.order.free()
	}
}

@[markused]
pub fn (mut matches SyntaxMapMatches) drop() {
	matches.layers.clear()
	matches.grammar_values.clear()
	matches.buffer.drop()
	matches.source.drop()
	unsafe {
		matches.layers.free()
		matches.grammar_values.free()
		matches.order.free()
	}
}

fn grammar_index(mut grammars []Shared[Grammar], grammar &Shared[Grammar]) int {
	for i in 0 .. grammars.len { if grammars[i].get().id == grammar.get().id { return i } }
	grammars << grammar.clone()
	return grammars.len - 1
}

fn rotate_prefix(mut indices []int, count int) {
	if count < 2 { return }
	value := indices[0]
	for i in 1 .. count { indices[i - 1] = indices[i] }
	indices[count - 1] = value
}

pub fn new_captures(source &SyntaxSnapshot, range ByteRange, buffer &BufferSnapshot, selector QuerySelector) !SyntaxMapCaptures {
	mut layers := []CaptureLayer{}
	mut order := []int{}
	mut grammars := []Shared[Grammar]{}
	mut active := 0
	mut views := source.layers_for_range(range, buffer, true)!
	defer { views.drop() }
	for view_index in 0 .. views.values.len {
		mut view := views.values[view_index].clone()
		defer { view.drop() }
		language := view.entry_value.languages[0].get()
		if language.grammars.len == 0 { continue }
		grammar := &language.grammars[0]
		mut queries := selector(grammar.get())
		defer { queries.drop() }
		if queries.values.len == 0 { continue }
		mut cursor := new_query_cursor(source.host.clone())!
		cursor.command_void(QueryRequest{ operation: .set_byte_range, range: range })!
		node := view.node()!
		cursor.command_void(QueryRequest{ operation: .start_captures, query: queries.values[0].clone(), node: node, buffer: buffer.native.clone(), bytes: buffer.bytes.clone() })!
		index := grammar_index(mut grammars, grammar)
		mut layer := CaptureLayer{ cursor: cursor, depth: view.entry_value.depth, grammar_index: index }
		layer.advance()!
		key := layer.sort_key()
		exists := layer.next_capture.len > 0
		item := layers.len
		layers << layer
		if exists {
			mut position := 0
			for position < active && layers[order[position]].sort_key().compare(key) < 0 {
				position++
			}
			order.insert(position, item)
			active++
		} else {
			order << item
		}
	}
	return SyntaxMapCaptures{ source: source.clone(), buffer: buffer.clone(), layers: layers, order: order, grammar_values: grammars, active_layer_count: active }
}

pub fn new_matches(source &SyntaxSnapshot, range ByteRange, buffer &BufferSnapshot, selector QuerySelector, options TreeSitterOptions) !SyntaxMapMatches {
	mut layers := []MatchLayer{}
	mut order := []int{}
	mut grammars := []Shared[Grammar]{}
	mut active := 0
	mut views := source.layers_for_range(range, buffer, true)!
	defer { views.drop() }
	for view_index in 0 .. views.values.len {
		mut view := views.values[view_index].clone()
		defer { view.drop() }
		language := view.entry_value.languages[0].get()
		if language.grammars.len == 0 { continue }
		grammar := &language.grammars[0]
		mut queries := selector(grammar.get())
		defer { queries.drop() }
		if queries.values.len == 0 { continue }
		mut cursor := new_query_cursor(source.host.clone())!
		cursor.command_void(QueryRequest{ operation: .set_max_start_depth, depth: options.max_start_depth })!
		if limit := options.max_bytes_to_query {
			midpoint := (range.start + range.end) / 2
			start := saturating_sub(midpoint, limit / 2)
			cursor.command_void(QueryRequest{ operation: .set_containing_byte_range, range: ByteRange{ start: start, end: saturating_add(start, limit) } })!
		}
		cursor.command_void(QueryRequest{ operation: .set_byte_range, range: range })!
		node := view.node()!
		cursor.command_void(QueryRequest{ operation: .start_matches, query: queries.values[0].clone(), node: node, buffer: buffer.native.clone(), bytes: buffer.bytes.clone() })!
		index := grammar_index(mut grammars, grammar)
		mut layer := MatchLayer{ cursor: cursor, language: view.entry_value.languages[0].clone(), query: queries.values[0].clone(), depth: view.entry_value.depth, grammar_index: index }
		layer.advance()!
		key := layer.sort_key()
		exists := layer.has_next
		item := layers.len
		layers << layer
		if exists {
			mut position := 0
			for position < active && layers[order[position]].sort_key().compare(key) < 0 {
				position++
			}
			order.insert(position, item)
			active++
		} else {
			order << item
		}
	}
	return SyntaxMapMatches{ source: source.clone(), buffer: buffer.clone(), layers: layers, order: order, grammar_values: grammars, active_layer_count: active }
}

pub fn (snapshot &SyntaxSnapshot) captures(range ByteRange, buffer &BufferSnapshot, query QuerySelector) !SyntaxMapCaptures {
	return new_captures(snapshot, range, buffer, query)
}

pub fn (snapshot &SyntaxSnapshot) matches(range ByteRange, buffer &BufferSnapshot, query QuerySelector) !SyntaxMapMatches {
	return new_matches(snapshot, range, buffer, query, TreeSitterOptions{})
}

pub fn (snapshot &SyntaxSnapshot) matches_with_options(range ByteRange, buffer &BufferSnapshot, query QuerySelector, options TreeSitterOptions) !SyntaxMapMatches {
	return new_matches(snapshot, range, buffer, query, options)
}

pub fn (captures &'b SyntaxMapCaptures) grammars['b]() &'b []Shared[Grammar] {
	return &captures.grammar_values
}

pub fn (matches &'b SyntaxMapMatches) grammars['b]() &'b []Shared[Grammar] {
	return &matches.grammar_values
}

pub fn (captures &SyntaxMapCaptures) peek() OwnedList[MapCapture] {
	if captures.active_layer_count == 0 { return OwnedList[MapCapture]{} }
	layer := &captures.layers[captures.order[0]]
	capture := &layer.next_capture[0]
	return OwnedList[MapCapture]{ values: [MapCapture{ node: capture.node.clone(), index: capture.index, grammar_index: layer.grammar_index }] }
}

pub fn (mut captures SyntaxMapCaptures) advance() !bool {
	if captures.active_layer_count == 0 { return false }
	index := captures.order[0]
	captures.layers[index].advance()!
	if captures.layers[index].next_capture.len > 0 {
		key := captures.layers[index].sort_key()
		mut end := 1
		for end < captures.active_layer_count && key.compare(captures.layers[captures.order[end]].sort_key()) >= 0 {
			end++
		}
		rotate_prefix(mut captures.order, end)
	} else {
		rotate_prefix(mut captures.order, captures.active_layer_count)
		captures.active_layer_count--
	}
	return true
}

pub fn (mut captures SyntaxMapCaptures) next() !OwnedList[MapCapture] {
	mut selected := captures.peek()
	defer { selected.drop() }
	output := selected.clone()
	captures.advance()!
	return output
}

pub fn (mut captures SyntaxMapCaptures) set_byte_range(range ByteRange) ! {
	for index in captures.order {
		captures.layers[index].cursor.command_void(QueryRequest{ operation: .set_byte_range, range: range })!
		if captures.layers[index].next_capture.len > 0 && captures.layers[index].next_capture[0].node.range.end_byte > range.start {
			continue
		}
		captures.layers[index].advance()!
	}
	for i in 1 .. captures.order.len {
		mut j := i
		for j > 0 && captures.layers[captures.order[j]].sort_key().compare(captures.layers[captures.order[j - 1]].sort_key()) < 0 {
			captures.order[j], captures.order[j - 1] = captures.order[j - 1], captures.order[j]
			j--
		}
	}
	captures.active_layer_count = captures.order.len
	for i, index in captures.order {
		if captures.layers[index].next_capture.len == 0 {
			captures.active_layer_count = i
			break
		}
	}
}

pub fn (matches &SyntaxMapMatches) peek() OwnedList[MapMatch] {
	if matches.order.len == 0 { return OwnedList[MapMatch]{} }
	layer := &matches.layers[matches.order[0]]
	if !layer.has_next { return OwnedList[MapMatch]{} }
	return OwnedList[MapMatch]{ values: [MapMatch{ language: layer.language.clone(), depth: layer.depth, pattern_index: layer.next_pattern_index, captures: layer.next_captures.clone(), grammar_index: layer.grammar_index }] }
}

pub fn (mut matches SyntaxMapMatches) advance() !bool {
	if matches.order.len == 0 { return false }
	index := matches.order[0]
	matches.layers[index].advance()!
	if matches.layers[index].has_next {
		key := matches.layers[index].sort_key()
		mut end := 1
		for end < matches.active_layer_count && key.compare(matches.layers[matches.order[end]].sort_key()) >= 0 {
			end++
		}
		rotate_prefix(mut matches.order, end)
	} else if matches.active_layer_count != 0 {
		rotate_prefix(mut matches.order, matches.active_layer_count)
		matches.active_layer_count--
	}
	return true
}

pub fn flattened_highlight_regions(input SyntaxMapCaptures, range ByteRange) ![]HighlightRegion {
	mut captures := input
	mut values := []CaptureRange{}
	for {
		next := captures.next()!
		if next.values.len == 0 { break }
		values << CaptureRange{ range: ByteRange{ start: next.values[0].node.range.start_byte, end: next.values[0].node.range.end_byte }, reference: HighlightCaptureRef{ grammar_index: next.values[0].grammar_index, capture_id: next.values[0].index } }
	}
	return flatten_capture_regions(range, &values)
}

pub struct TextProvider['a] {
pub:
	buffer &'a BufferSnapshot
}

pub fn (provider &TextProvider['a]) text['a](node &Node) []u8 {
	assert node.range.end_byte <= u64(provider.buffer.bytes.len)
	return provider.buffer.bytes[int(node.range.start_byte)..int(node.range.end_byte)].clone()
}
