// vtest vflags: -ownership
module streamingdiff

import math

fn apply_operations(old &string, operations &[]CharOperation) string {
	mut offset := 0
	mut result := ''
	for i in 0 .. operations.len {
		op := operations[i]
		match op.kind {
			.insert { result += op.text }
			.delete { offset += op.bytes }
			.keep {
				result += (*old)[offset..offset + op.bytes]
				offset += op.bytes
			}
		}
	}
	assert offset == old.len
	return result
}

fn check_reconstruction(old &string, new_text &string, chunk_size int) {
	mut diff := new_diff(old.clone())
	mut operations := []CharOperation{}
	chars := new_text.runes()
	mut start := 0
	for start < chars.len {
		end := int_min(start + chunk_size, chars.len)
		chunk := chars[start..end].string()
		operations << diff.push_new(&chunk)
		start = end
	}
	operations << diff.finish()
	assert apply_operations(old, &operations) == *new_text
}

fn test_streaming_reconstructs_unicode_insert_delete_and_replace() {
	old_values := ['', 'abc', 'abc', 'aaaa\nbbbb', 'café 😀\nsecond line', 'same same same']
	new_values := ['α😀', '', 'axyzc', 'aaaa\nBBBB\ncccc', 'cafe 😃\nnew second line',
		'same different same']
	for index in 0 .. old_values.len {
		for chunk_size in [1, 2, 5, 100] {
			check_reconstruction(&old_values[index], &new_values[index], chunk_size)
		}
	}
}

fn test_equal_runs_and_final_deletion() {
	old := 'abcdefghijklmnopabcdefghijklmnop trailing'
	new_text := 'abcdefghijklmnopabcdefghijklmnop'
	check_reconstruction(&old, &new_text, 1)
	mut diff := new_diff('abc'.to_owned())
	ops := diff.finish()
	assert ops.len == 1 && ops[0].kind == .delete && ops[0].bytes == 3
}

fn test_matrix_column_swap_and_resize() {
	mut matrix := new_matrix()
	matrix.resize(2, 3)
	matrix.set(0, 0, 1)
	matrix.set(1, 0, 2)
	matrix.set(0, 2, 5)
	matrix.set(1, 2, 6)
	matrix.swap_columns(0, 2)
	assert matrix.get(0, 0) == 5 && matrix.get(1, 0) == 6
	assert matrix.get(0, 2) == 1 && matrix.get(1, 2) == 2
	columns := matrix.adjacent_columns_mut(2)
	assert columns.previous == 2 && columns.current == 4
	matrix.resize(2, 1)
	assert matrix.get(1, 0) == 6
	assert matrix.str().contains('6')
}

fn line_operations(old &string, operations &[]CharOperation) []LineOperation {
	rope := Rope{ text: old.clone() }
	mut diff := LineDiff{}
	diff.push_char_operations(operations, &rope)
	diff.finish(&rope)
	return diff.line_operations()
}

fn test_deleting_first_and_last_line() {
	old := 'aaaa\nbbbb'
	first := [CharOperation{ kind: .delete, bytes: 5 }, CharOperation{ kind: .keep, bytes: 4 }]
	assert line_operations(&old, &first) == [LineOperation{ kind: .delete, lines: 1 },
		LineOperation{ kind: .keep, lines: 1 }]
	last := [CharOperation{ kind: .keep, bytes: 5 }, CharOperation{ kind: .delete, bytes: 4 }]
	assert line_operations(&old, &last) == [LineOperation{ kind: .keep, lines: 1 },
		LineOperation{ kind: .delete, lines: 1 }, LineOperation{ kind: .insert, lines: 1 }]
}

fn test_inserting_and_deleting_newline() {
	old := 'aaaa\nbbbb'
	append := [CharOperation{ kind: .keep, bytes: 9 }, CharOperation{ kind: .insert, text: '\ncccc' }]
	assert line_operations(&old, &append) == [LineOperation{ kind: .keep, lines: 2 },
		LineOperation{ kind: .insert, lines: 1 }]
	prefix := [CharOperation{ kind: .insert, text: '\n' }, CharOperation{ kind: .keep, bytes: 9 }]
	assert line_operations(&old, &prefix) == [LineOperation{ kind: .insert, lines: 1 },
		LineOperation{ kind: .keep, lines: 2 }]
	remove := [CharOperation{ kind: .keep, bytes: 4 }, CharOperation{ kind: .delete, bytes: 1 },
		CharOperation{ kind: .keep, bytes: 4 }]
	assert line_operations(&old, &remove) == [LineOperation{ kind: .delete, lines: 2 },
		LineOperation{ kind: .insert, lines: 1 }]
}

fn test_replacing_middle_line() {
	old := 'aaaa\nbbbb\ncccc'
	operations := [CharOperation{ kind: .keep, bytes: 5 }, CharOperation{ kind: .delete, bytes: 4 },
		CharOperation{ kind: .insert, text: 'BBBB' }, CharOperation{ kind: .keep, bytes: 5 }]
	assert line_operations(&old, &operations) == [
		LineOperation{ kind: .keep, lines: 1 },
		LineOperation{ kind: .delete, lines: 1 },
		LineOperation{ kind: .insert, lines: 1 },
		LineOperation{ kind: .keep, lines: 1 },
	]
}

fn test_common_unicode_suffix_is_kept() {
	rope := Rope{ text: 'old café' }
	mut diff := LineDiff{}
	insert := CharOperation{ kind: .insert, text: 'new café' }
	diff.push_char_operation(&insert, &rope)
	delete := CharOperation{ kind: .delete, bytes: rope.text.len }
	diff.push_char_operation(&delete, &rope)
	diff.finish(&rope)
	assert diff.old_end == rope.max_point()
	assert diff.new_end == rope.max_point()
	assert diff.line_operations() == [LineOperation{ kind: .delete, lines: 1 },
		LineOperation{ kind: .insert, lines: 1 }]
}

fn test_no_operations_keeps_entire_rope() {
	rope := Rope{ text: 'é\n😀' }
	mut diff := LineDiff{}
	diff.finish(&rope)
	assert diff.line_operations() == [LineOperation{ kind: .keep, lines: 2 }]
	assert rope.offset_to_point(rope.text.len) == Point{ row: 1, column: 4 }
	assert rope.point_to_offset(Point{ row: 1, column: 4 }) == rope.text.len
}

fn test_matrix_debug_uses_rust_shortest_decimal_display() {
	mut matrix := new_matrix()
	matrix.resize(2, 4)
	matrix.set(0, 0, 0)
	matrix.set(0, 1, math.f64_from_bits(u64(1) << 63))
	matrix.set(0, 2, 1)
	matrix.set(0, 3, -20)
	matrix.set(1, 0, 1.25)
	matrix.set(1, 1, 1e6)
	matrix.set(1, 2, 1e-8)
	matrix.set(1, 3, math.nan())
	assert matrix.str() == '\n    0   -0    1  -20\n 1.2510000000.00000001  NaN\n'
	assert rust_display_float(1e20) == '100000000000000000000'
	assert rust_display_float(1e-20) == '0.' + '0'.repeat(19) + '1'
	assert rust_display_float(math.f64_from_bits(1)) == '0.' + '0'.repeat(323) + '5'
	assert rust_display_float(math.inf(1)) == 'inf'
	assert rust_display_float(math.inf(-1)) == '-inf'
}
