// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.project.projectcore

// A deterministic language-module fixture. These character predicates only
// cover this fixture's characters; a native adapter must supply Unicode data.
struct Snapshot {
	text     string
	word     projectcore.DebugByteRange
	nodes    []projectcore.DebugSyntaxNode
	captures []projectcore.DebugCapture
}

fn (snapshot &Snapshot) point_utf16_to_offset(point projectcore.DebugPoint) int {
	return point.row * 10 + point.column
}

fn (snapshot &Snapshot) point_to_offset(point projectcore.DebugPoint) int {
	return point.row * 10 + point.column
}

fn (snapshot &Snapshot) offset_to_point(offset int) projectcore.DebugPoint {
	return projectcore.DebugPoint{offset / 10, offset % 10}
}

fn (snapshot &Snapshot) surrounding_word(offset int) projectcore.DebugByteRange {
	_ = offset
	return snapshot.word
}

fn (snapshot &Snapshot) syntax_ancestor(range projectcore.DebugByteRange) ?projectcore.DebugSyntaxNode {
	_ = range
	if snapshot.nodes.len == 0 {
		return none
	}
	return snapshot.nodes[0].clone()
}

fn (snapshot &Snapshot) syntax_parent(node_id u64) ?projectcore.DebugSyntaxNode {
	for index, node in snapshot.nodes {
		if node.id == node_id && index + 1 < snapshot.nodes.len {
			return snapshot.nodes[index + 1].clone()
		}
	}
	return none
}

fn (snapshot &Snapshot) debug_variables_query(range projectcore.DebugByteRange) []projectcore.DebugCapture {
	_ = range
	return snapshot.captures.clone()
}

fn (snapshot &Snapshot) text_for_range(range projectcore.DebugByteRange) string {
	return snapshot.text[range.start..range.end]
}

fn (snapshot &Snapshot) anchor_before(offset int) projectcore.DebugAnchor {
	return projectcore.DebugAnchor{ buffer_id: 7, offset: offset, bias: .before }
}

fn (snapshot &Snapshot) anchor_after(offset int) projectcore.DebugAnchor {
	return projectcore.DebugAnchor{ buffer_id: 7, offset: offset, bias: .after }
}

fn (snapshot &Snapshot) is_alphabetic(character rune) bool {
	return (character >= `a` && character <= `z`) || (character >= `A` && character <= `Z`)
		|| character in [rune(0x345), `é`]
}

fn (snapshot &Snapshot) is_alphanumeric(character rune) bool {
	return snapshot.is_alphabetic(character) || (character >= `0` && character <= `9`)
		|| character == `½`
}

fn (snapshot &Snapshot) is_whitespace(character rune) bool {
	return character in [` `, `\t`, `\n`, rune(0xa0)]
}

fn scalar_and_member_checks() {
	assert projectcore.proto_to_prompt(.info) == .info
	assert projectcore.proto_to_prompt(.warning) == .warning
	assert projectcore.proto_to_prompt(.critical) == .critical
	snapshot := projectcore.DebugSnapshot(Snapshot{})
	for expression in ['a.b', 'a[0]', 'a->b', 'a["b"]', 'a.½', 'é.b', 'a.(b)'] {
		assert projectcore.looks_like_debug_hover_member_expression(&expression, &snapshot)
	}
	for expression in ['', 'abc', 'a b.c', 'a+b.c', 'a/b.c', 'a.{b}', 'a.\u00a0b'] {
		assert !projectcore.looks_like_debug_hover_member_expression(&expression, &snapshot)
	}
	exact_limit := 'a'.repeat(126) + '.b'
	over_limit := 'a'.repeat(127) + '.b'
	assert projectcore.looks_like_debug_hover_member_expression(&exact_limit, &snapshot)
	assert !projectcore.looks_like_debug_hover_member_expression(&over_limit, &snapshot)
}

fn query_and_identifier_checks() {
	snapshot := projectcore.DebugSnapshot(Snapshot{
		text:     'obj.member'
		word:     projectcore.DebugByteRange{4, 10}
		nodes:    [projectcore.DebugSyntaxNode{
			id:    1
			kind:  'identifier'
			range: projectcore.DebugByteRange{4, 10}
		}, projectcore.DebugSyntaxNode{
			id:    2
			kind:  'member_expression'
			range: projectcore.DebugByteRange{0, 10}
		}]
		captures: [projectcore.DebugCapture{
			range: projectcore.DebugByteRange{0, 10}
			kind:  .variable
		}, projectcore.DebugCapture{
			range: projectcore.DebugByteRange{4, 10}
			kind:  .variable
		}]
	})
	query := projectcore.hovered_debug_expression(&snapshot, projectcore.DebugPoint{0, 6}) or {
		panic('query should win')
	}
	assert query.expression == 'member'
	assert query.range.start.offset == 4 && query.range.start.bias == .before
	assert query.range.end.offset == 10 && query.range.end.bias == .after
	endpoint := projectcore.hovered_debug_variable_expression(&snapshot, projectcore.DebugPoint{1, 0}) or {
		panic('variable captures include the endpoint')
	}
	assert endpoint.expression == 'member'
	assert projectcore.hovered_debug_identifier_expression(&snapshot, projectcore.DebugPoint{1, 0}) == none
	member := projectcore.hovered_debug_member_expression(&snapshot, projectcore.DebugPoint{0, 6}) or {
		panic('member ancestor should match')
	}
	assert member.expression == 'obj.member'
	identifier := projectcore.hovered_debug_identifier_expression(&snapshot, projectcore.DebugPoint{0, 6}) or {
		panic('syntax-checked identifier should match')
	}
	assert identifier.expression == 'member'
	wrong_kind := projectcore.DebugSnapshot(Snapshot{
		text:  '123'
		word:  projectcore.DebugByteRange{0, 3}
		nodes: [projectcore.DebugSyntaxNode{
			id:    1
			kind:  'identifier'
			range: projectcore.DebugByteRange{0, 3}
		}]
	})
	assert projectcore.hovered_debug_identifier_expression(&wrong_kind, projectcore.DebugPoint{0, 1}) == none
	unicode := projectcore.DebugSnapshot(Snapshot{
		text:  '\u0345x'
		word:  projectcore.DebugByteRange{0, 3}
		nodes: [projectcore.DebugSyntaxNode{
			id:    1
			kind:  'identifier'
			range: projectcore.DebugByteRange{0, 3}
		}]
	})
	unicode_identifier := projectcore.hovered_debug_identifier_expression(&unicode, projectcore.DebugPoint{0, 1}) or {
		panic('Unicode Alphabetic includes this combining character')
	}
	assert unicode_identifier.expression == '\u0345x'
}

fn scope_and_dedup_checks() {
	snapshot := projectcore.DebugSnapshot(Snapshot{
		text: 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'
	})
	captures := [projectcore.DebugCapture{
		range: projectcore.DebugByteRange{0, 60}
		kind:  .scope
	}, projectcore.DebugCapture{
		range: projectcore.DebugByteRange{1, 3}
		kind:  .variable
	}, projectcore.DebugCapture{
		range: projectcore.DebugByteRange{2, 3}
		kind:  .variable
	}, projectcore.DebugCapture{
		range: projectcore.DebugByteRange{10, 20}
		kind:  .scope
	}, projectcore.DebugCapture{
		range: projectcore.DebugByteRange{11, 14}
		kind:  .variable
	}, projectcore.DebugCapture{
		range: projectcore.DebugByteRange{21, 24}
		kind:  .variable
	}, projectcore.DebugCapture{
		range: projectcore.DebugByteRange{31, 34}
		kind:  .variable
	}, projectcore.DebugCapture{
		range: projectcore.DebugByteRange{41, 44}
		kind:  .variable
	}, projectcore.DebugCapture{
		range: projectcore.DebugByteRange{25, 28}
		kind:  .variable
	}]
	values := projectcore.provide_inline_values(&captures, &snapshot, 3)
	assert values.len == 4
	assert values[0].variable_name == 'bc' && values[0].scope == .local
	assert values[1].variable_name == 'lmn' && values[1].scope == .global
	assert values[2].variable_name == 'vwx' && values[2].scope == .local
	assert values[3].row == 3 && values[3].column == 4
	for value in values {
		assert value.lookup == .variable
	}
}

fn main() {
	$if !ownership ? {
		$compile_error('run this example with -ownership')
	}
	scalar_and_member_checks()
	query_and_identifier_checks()
	scope_and_dedup_checks()
	println('Project debugger helpers: severity, hover priority, Unicode predicates, bounds, scopes and deduplication passed.')
}
