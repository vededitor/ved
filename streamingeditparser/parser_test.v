// vtest vflags: -ownership
module streamingeditparser

fn test_content_escape_and_utf8_boundaries() {
	mut parser := StreamingParser{}
	first := 'hello\\'
	a := parser.push_content(&first)
	assert a.len == 1 && a[0].chunk == 'hello'
	second := 'hello\nworld'
	b := parser.push_content(&second)
	assert b.len == 1 && b[0].chunk == '\nworld'
	assert parser.push_content(&second).len == 0
	assert parser.finalize_content(&second).len == 0
	text := 'aé😀z'
	assert find_char_boundary(&text, 2) == 1
	assert find_char_boundary(&text, 6) == 3
	assert find_char_boundary(&text, 999) == text.len
}

fn test_old_then_new_streaming() {
	mut parser := StreamingParser{}
	one := [PartialEdit{ old_text: 'old\n' }]
	a := parser.push_edits(&one)
	assert a.len == 1 && a[0].chunk == 'old' && !a[0].done
	two := [PartialEdit{ old_text: 'old\n', new_text: 'new\n' }]
	b := parser.push_edits(&two)
	assert b.len == 2 && b[0].chunk == '\n' && b[0].done
	assert b[1].chunk == 'new' && !b[1].done
	final := [Edit{ old_text: 'old\n', new_text: 'new\n' }]
	c := parser.finalize_edits(&final)
	assert c.len == 1 && c[0].chunk == '\n' && c[0].done
	assert parser.finalize_edits(&final).len == 0
}

fn test_simultaneous_fields_wait_for_completion() {
	mut parser := StreamingParser{}
	partial := [PartialEdit{ old_text: 'before', new_text: 'after' }]
	assert parser.push_edits(&partial).len == 0
	final := [Edit{ old_text: 'before corrected', new_text: 'after corrected' }]
	events := parser.finalize_edits(&final)
	assert events.len == 2
	assert events[0].chunk == 'before corrected' && events[0].done
	assert events[1].chunk == 'after corrected' && events[1].done
}

fn test_new_field_first_is_buffered() {
	mut parser := StreamingParser{}
	one := [PartialEdit{ new_text: 'replacement' }]
	assert parser.push_edits(&one).len == 0
	two := [PartialEdit{ old_text: 'source', new_text: 'replacement' }]
	events := parser.push_edits(&two)
	assert events.len == 1 && events[0].kind == .old_text && !events[0].done
	final := [Edit{ old_text: 'source', new_text: 'replacement' }]
	remaining := parser.finalize_edits(&final)
	assert remaining.len == 2 && remaining[0].chunk == '' && remaining[0].done
	assert remaining[1].chunk == 'replacement' && remaining[1].done
}

fn test_new_edit_finalizes_held_previous() {
	mut parser := StreamingParser{}
	one := [PartialEdit{ old_text: 'a', new_text: 'b' }]
	assert parser.push_edits(&one).len == 0
	two := [PartialEdit{ old_text: 'a', new_text: 'b' }, PartialEdit{ old_text: 'c' }]
	events := parser.push_edits(&two)
	assert events.len == 3
	assert events[0].chunk == 'a' && events[0].done
	assert events[1].chunk == 'b' && events[1].done
	assert events[2].chunk == 'c' && events[2].edit_index == 1
}

fn test_finalize_unseen_and_empty_edits() {
	mut parser := StreamingParser{}
	edits := [Edit{ old_text: '', new_text: '' }, Edit{ old_text: 'x', new_text: 'y' }]
	events := parser.finalize_edits(&edits)
	assert events.len == 4
	assert events[0].done && events[0].chunk == ''
	assert events[1].done && events[1].chunk == ''
	assert events[2].chunk == 'x' && events[3].chunk == 'y'
}

fn test_held_escape_and_newline_are_emitted_at_finish() {
	mut parser := StreamingParser{}
	partial := [PartialEdit{ old_text: 'a\n\\' }]
	first := parser.push_edits(&partial)
	assert first.len == 1 && first[0].chunk == 'a'
	final := [Edit{ old_text: 'a\n\\', new_text: '' }]
	last := parser.finalize_edits(&final)
	assert last.len == 2 && last[0].chunk == '\n\\' && last[0].done
}
