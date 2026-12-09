// vtest vflags: -ownership
module gpuiaccessibility

fn test_global_ids_follow_identified_ancestors() {
	inner := div('inner-id'.to_owned(), .label, []Element{})
	middle := div(none, none, [inner])
	outer := div('outer-id'.to_owned(), .button, [middle])
	nodes := accessible_nodes(&outer) or { panic(err) }
	assert nodes.len == 2
	assert nodes[1].global_id == ['outer-id', 'inner-id']
}

fn make_text(text string) Element { file := 'guide.v'; return text_at(&file, 130, 1, text) }
fn test_text_source_identity_and_explicit_ids() {
	file := 'guide.v'
	a := text_at(&file, 1, 1, 'a'.to_owned())
	b := text_at(&file, 2, 1, 'b'.to_owned())
	assert a.id != b.id
	c := make_text('a'.to_owned())
	d := make_text('b'.to_owned())
	assert c.id == d.id
	bad := div('todo-list'.to_owned(), .document, [c, d])
	if _ := accessible_nodes(&bad) { assert false } else { assert err.msg().contains('duplicate') }
	good := div('todo-list'.to_owned(), .document, [make_text('a'.to_owned()).with_id('0'.to_owned()), make_text('b'.to_owned()).with_id('1'.to_owned())])
	assert (accessible_nodes(&good) or { panic(err) }).len == 3
}

fn test_wrapper_ids_and_inaccessible_text() {
	root := div('todo-list'.to_owned(), .document, [
		div('0'.to_owned(), none, [make_text('a'.to_owned())]),
		div('1'.to_owned(), none, [make_text('b'.to_owned())]),
		inaccessible_text('decorative'.to_owned())])
	nodes := accessible_nodes(&root) or { panic(err) }
	assert nodes.len == 3
	assert nodes[1].global_id[1] == '0'
	assert nodes[2].global_id[1] == '1'
}

fn test_accessible_actions_and_synthetic_utf8_runs() {
	mut state := ExampleState{}
	handler := slider_handler()
	assert !handler.dispatch(.click, mut state)
	assert handler.dispatch(.increment, mut state)
	assert state.position == 1 && state.notifications == 1
	tree := synthetic_text('aé🦀'.to_owned(), 2)
	assert tree.children[0].character_lengths == [u8(1), 2, 4]
	assert tree.selection.anchor == tree.selection.focus
	assert tree.selection.focus.character_index == 2
}
