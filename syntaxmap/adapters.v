// SPDX-License-Identifier: GPL-3.0-or-later
module syntaxmap

import time

pub enum BufferOperation {
	anchor_before
	anchor_after
	anchor_offset
	anchor_point
	anchor_compare
	point_offset
	line_len
	edits_since
	anchored_edits_since
	format_anchor
}

pub struct BufferRequest implements Owned, IClone, Drop {
pub:
	operation    BufferOperation
	offset       u64
	point        Point
	anchor       Anchor
	other_anchor Anchor
	version      NativeHandle
}

pub struct BufferReply implements Owned, IClone, Drop {
pub:
	text       string
	anchor     Anchor
	point      Point
	offset     u64
	comparison int
	edits      []Edit
}

pub enum TreeOperation {
	clone_tree
	edit_tree
	root_node
	included_ranges
	changed_ranges
	parser_acquire
	parser_set_ranges
	parser_set_language
	format_tree
}

pub struct TreeRequest implements Owned, IClone, Drop {
pub:
	operation    TreeOperation
	tree         Tree
	other_tree   Tree
	parser       NativeHandle
	grammar      NativeHandle
	edit         InputEdit
	ranges       []TsRange
	offset_byte  u64
	offset_point Point
}

pub struct TreeReply implements Owned, IClone, Drop {
pub:
	text    string
	trees   []Tree
	handles []NativeHandle
	nodes   []Node
	ranges  []TsRange
}

pub enum QueryOperation {
	take_cursor
	return_cursor
	set_match_limit
	set_byte_range
	set_point_range
	set_containing_byte_range
	set_containing_point_range
	set_max_start_depth
	start_captures
	start_matches
	next_capture
	next_match
}

pub struct QueryRequest implements Owned, IClone, Drop {
pub:
	operation   QueryOperation
	cursor      NativeHandle
	query       Query
	node        Node
	buffer      NativeHandle
	bytes       []u8
	range       ByteRange
	start_point Point
	end_point   Point
	limit       u32
	depth       ?u32
}

pub struct QueryReply implements Owned, IClone, Drop {
pub:
	handles  []NativeHandle
	captures []Capture
	matches  []QueryMatch
}

pub struct ParseRequest implements Owned, IClone, Drop {
pub:
	parser     NativeHandle
	text       []u8
	start_byte u64
	old_trees  []Tree
}

pub struct ParseProgress {
pub mut:
	started_ns u64
	budget_ns  ?u64
	timed_out  bool
pub:
	now fn () u64 = monotonic_now
}

fn monotonic_now() u64 { return u64(time.sys_mono_now()) }

pub fn (mut progress ParseProgress) should_stop() bool {
	if budget := progress.budget_ns {
		if progress.now() - progress.started_ns > budget {
			progress.timed_out = true
			return true
		}
	}
	return false
}

// Byte requests deliberately permit offsets inside a UTF-8 character.
pub fn (request &ParseRequest) bytes_at(offset u64) []u8 {
	absolute := saturating_add(request.start_byte, offset)
	if absolute >= u64(request.text.len) { return []u8{} }
	return request.text[int(absolute)..].clone()
}

pub struct Host implements Owned, IClone, Drop {
pub:
	context          NativeHandle
	trace_enabled    bool
	log_trace        fn (&NativeHandle, &string) = ignore_trace
	buffer           fn (&NativeHandle, &BufferSnapshot, &BufferRequest) !BufferReply = missing_buffer
	tree             fn (&NativeHandle, &TreeRequest) !TreeReply                      = missing_tree
	query            fn (&NativeHandle, &QueryRequest) !QueryReply                    = missing_query
	parse            fn (&NativeHandle, &ParseRequest, mut ParseProgress) ![]Tree     = missing_parse
	registry_version fn (&NativeHandle, &NativeHandle) !u64                         = missing_registry_version
	lookup_language  fn (&NativeHandle, &NativeHandle, &string) ![]Shared[Language] = missing_language
	// This is the native background executor boundary. It consumes the actual layer owner.
	background_drop fn (&NativeHandle, Shared[Layers]) ! = missing_background_drop
	log_error       fn (&NativeHandle, &string)          = stderr_error
	now             fn () u64 = monotonic_now
}

pub fn default_host() Shared[Host] { return shared(Host{}) }

fn missing_buffer(_ &NativeHandle, _ &BufferSnapshot, _ &BufferRequest) !BufferReply {
	return error('syntaxmap: connect BufferSnapshot anchor/edit service')
}

fn missing_tree(_ &NativeHandle, _ &TreeRequest) !TreeReply {
	return error('syntaxmap: connect Tree-sitter tree/parser service')
}

fn missing_query(_ &NativeHandle, _ &QueryRequest) !QueryReply {
	return error('syntaxmap: connect Tree-sitter query cursor service')
}

fn missing_parse(_ &NativeHandle, _ &ParseRequest, mut _ ParseProgress) ![]Tree {
	return error('syntaxmap: connect Tree-sitter parse service')
}

fn missing_registry_version(_ &NativeHandle, _ &NativeHandle) !u64 {
	return error('syntaxmap: connect language registry version')
}

fn missing_language(_ &NativeHandle, _ &NativeHandle, _ &string) ![]Shared[Language] {
	return error('syntaxmap: connect language registry lookup')
}

fn missing_background_drop(_ &NativeHandle, layers Shared[Layers]) ! {
	drop_owned(layers)
	return error('syntaxmap: background drop executor unavailable; released layers synchronously')
}

fn stderr_error(_ &NativeHandle, message &string) { eprintln(*message) }

fn buffer_call(host &Shared[Host], buffer &BufferSnapshot, request BufferRequest) !BufferReply {
	h := host.get()
	return h.buffer(&h.context, buffer, &request)
}

fn tree_call(host &Shared[Host], request TreeRequest) !TreeReply {
	h := host.get()
	return h.tree(&h.context, &request)
}

fn tree_void(host &Shared[Host], request TreeRequest) ! {
	reply := tree_call(host, request)!
	drop_owned(reply)
}

fn query_call(host &Shared[Host], request QueryRequest) !QueryReply {
	h := host.get()
	return h.query(&h.context, &request)
}

fn anchor_at(host &Shared[Host], buffer &BufferSnapshot, offset u64, bias Bias) !Anchor {
	reply := buffer_call(host, buffer, BufferRequest{
		operation: if bias == .before {
			.anchor_before
		} else {
			.anchor_after
		}
		offset:    offset
	})!
	result := reply.anchor
	drop_owned(reply)
	return result
}

fn anchor_cmp(host &Shared[Host], buffer &BufferSnapshot, a Anchor, b Anchor) !int {
	if a == b { return 0 }
	reply := buffer_call(host, buffer, BufferRequest{ operation: .anchor_compare, anchor: a, other_anchor: b })!
	result := reply.comparison
	drop_owned(reply)
	return result
}

fn anchor_offset(host &Shared[Host], buffer &BufferSnapshot, anchor Anchor) !u64 {
	reply := buffer_call(host, buffer, BufferRequest{ operation: .anchor_offset, anchor: anchor })!
	result := reply.offset
	drop_owned(reply)
	return result
}

fn anchor_point(host &Shared[Host], buffer &BufferSnapshot, anchor Anchor) !Point {
	reply := buffer_call(host, buffer, BufferRequest{ operation: .anchor_point, anchor: anchor })!
	result := reply.point
	drop_owned(reply)
	return result
}

fn point_offset(host &Shared[Host], buffer &BufferSnapshot, point Point) !u64 {
	reply := buffer_call(host, buffer, BufferRequest{ operation: .point_offset, point: point })!
	result := reply.offset
	drop_owned(reply)
	return result
}

fn offset_point(host &Shared[Host], buffer &BufferSnapshot, offset u64) !Point {
	anchor := anchor_at(host, buffer, offset, .before)!
	return anchor_point(host, buffer, anchor)
}

fn range_offsets(host &Shared[Host], buffer &BufferSnapshot, range AnchorRange) !ByteRange {
	return ByteRange{ start: anchor_offset(host, buffer, range.start)!, end: anchor_offset(host, buffer, range.end)! }
}

fn range_anchors(host &Shared[Host], buffer &BufferSnapshot, range ByteRange) !AnchorRange {
	return AnchorRange{ start: anchor_at(host, buffer, range.start, .before)!, end: anchor_at(host, buffer, range.end, .after)! }
}

fn buffer_edits(host &Shared[Host], buffer &BufferSnapshot, version &NativeHandle, anchored bool) ![]Edit {
	reply := buffer_call(host, buffer, BufferRequest{
		operation: if anchored {
			.anchored_edits_since
		} else {
			.edits_since
		}
		version:   version.clone()
	})!
	result := reply.edits.clone()
	drop_owned(reply)
	return result
}

fn tree_root(host &Shared[Host], tree &Tree, offset_byte u64, offset_point Point) !Node {
	reply := tree_call(host, TreeRequest{ operation: .root_node, tree: tree.clone(), offset_byte: offset_byte, offset_point: offset_point })!
	if reply.nodes.len != 1 {
		drop_owned(reply)
		return error('syntaxmap: native root requires one node')
	}
	result := reply.nodes[0].clone()
	drop_owned(reply)
	return result
}

fn clone_tree(host &Shared[Host], tree &Tree) !Tree {
	reply := tree_call(host, TreeRequest{ operation: .clone_tree, tree: tree.clone() })!
	if reply.trees.len != 1 {
		drop_owned(reply)
		return error('syntaxmap: native clone requires one tree')
	}
	result := reply.trees[0].clone()
	drop_owned(reply)
	return result
}

fn tree_ranges(host &Shared[Host], tree &Tree, other &Tree, changed bool) ![]TsRange {
	reply := tree_call(host, TreeRequest{
		operation:  if changed {
			.changed_ranges
		} else {
			.included_ranges
		}
		tree:       tree.clone()
		other_tree: other.clone()
	})!
	result := reply.ranges.clone()
	drop_owned(reply)
	return result
}

fn lookup_language(host &Shared[Host], registry &NativeHandle, name &string) !OwnedList[Shared[Language]] {
	h := host.get()
	return OwnedList[Shared[Language]]{ values: h.lookup_language(&h.context, registry, name)! }
}

fn report_error(host &Shared[Host], message string) {
	h := host.get()
	h.log_error(&h.context, &message)
}
