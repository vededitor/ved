// SPDX-License-Identifier: GPL-3.0-or-later
module syntaxmap

pub fn log_point(point Point) string {
	return '(' + point.row.str() + ', ' + point.column.str() + ')'
}

pub fn log_included_ranges(ranges &[]TsRange) string {
	mut values := []string{}
	for range in ranges {
		values << log_point(range.start_point) + '..' + log_point(range.end_point)
	}
	return '[' + values.join(', ') + ']'
}

pub fn log_anchor_range(range AnchorRange, buffer &BufferSnapshot, host &Shared[Host]) !string {
	return log_point(anchor_point(host, buffer, range.start)!) + '..' + log_point(anchor_point(host, buffer, range.end)!)
}

pub fn log_offset_ranges(ranges &[]ByteRange, buffer &BufferSnapshot, host &Shared[Host]) !string {
	mut values := []string{}
	for range in ranges {
		values << log_point(offset_point(host, buffer, range.start)!) + '..' + log_point(offset_point(host, buffer, range.end)!)
	}
	return '[' + values.join(', ') + ']'
}

pub fn log_changed_regions(regions &ChangeRegionSet, buffer &BufferSnapshot, host &Shared[Host]) !string {
	mut values := []string{}
	for region in regions.regions { values << log_anchor_range(region.range, buffer, host)! }
	return '[' + values.join(', ') + ']'
}

pub fn (entry &LayerEntry) debug_string(buffer &BufferSnapshot, host &Shared[Host]) !string {
	start_reply := buffer_call(host, buffer, BufferRequest{ operation: .format_anchor, anchor: entry.range.start })!
	first := start_reply.text.clone()
	drop_owned(start_reply)
	end_reply := buffer_call(host, buffer, BufferRequest{ operation: .format_anchor, anchor: entry.range.end })!
	last := end_reply.text.clone()
	drop_owned(end_reply)
	mut tree_description := 'None'.to_owned()
	if entry.kind == .parsed {
		reply := tree_call(host, TreeRequest{ operation: .format_tree, tree: entry.parsed_tree.clone() })!
		tree_description = 'Some(' + reply.text + ')'
		drop_owned(reply)
	}
	return 'SyntaxLayer { depth: ' + entry.depth.str() + ', range: ' + first + '..' + last + ', tree: ' + tree_description + ' }'
}

fn trace(host &Shared[Host], message string) {
	h := host.get()
	if h.trace_enabled { h.log_trace(&h.context, &message) }
}

fn ignore_trace(_ &NativeHandle, _ &string) {}
