// vtest vflags: -ownership
module repljson

fn test_root_defaults_toggle_and_nested_rendering() {
	root := 'root'
	nested := 'root.nested'
	missing := 'missing'
	array_path := 'root.arr'
	value := parse_value('{"z":true,"nested":{"a":1},"arr":[null,"x"]}') or { panic(err) }
	mut view := from_value(value) or { panic(err) }
	assert view.is_expanded(&root)
	assert !view.is_expanded(&nested)
	assert !view.is_expanded(&missing)
	first := view.render()
	assert first.full_width
	assert first.children[0].children.len == 3
	assert first.children[0].children[0].path == 'root.arr'
	assert first.children[0].children[0].labels[2].text == ' [ 2 items ] '
	view.toggle_path(&array_path)
	view.toggle_path(&nested)
	assert view.notifications == 2
	second := view.render()
	assert second.children[0].children[0].children[0].labels[0].color == .disabled
	assert second.children[0].children[0].children[1].labels[0].color == .success
	assert second.children[0].children[1].children[0].indent_px == 32
	assert second.children[0].children[1].children[0].labels[1].color == .modified
	view.toggle_path(&nested)
	assert !view.is_expanded(&nested)
}

fn test_empty_containers_and_pretty_json() {
	value := parse_value('{"empty":{},"list":[],"escaped":"a\\nb","num":42}') or { panic(err) }
	view := from_value(value) or { panic(err) }
	node := view.render()
	assert !node.children[0].children[0].disclosure
	assert node.children[0].children[0].labels[1].text == '{}'
	text := view.clipboard_content() or { panic('missing clipboard') }
	assert text == '{\n  "empty": {},\n  "escaped": "a\\nb",\n  "list": [],\n  "num": 42\n}'
	assert view.has_buffer_content() && view.has_clipboard_content()
}

struct TestBufferHost {}
fn (_ TestBufferHost) create_buffer(buffer Buffer) !u64 {
	assert buffer.language == 'Plain Text'
	assert buffer.read_only
	assert buffer.text == 'true'
	return 17
}

fn test_buffer_adapter_and_identity() {
	root := 'root'
	index_path := 'root[0]'
	view := from_value(Value{kind: .boolean, text: 'true'.to_owned()}) or { panic(err) }
	host := BufferHost(TestBufferHost{})
	assert view.buffer_content(&host) or { 0 } == 17
	missing := BufferHost(MissingBufferHost{})
	assert view.buffer_content(&missing) == none
	assert path_hash(&root) == path_hash(&root)
	assert path_hash(&root) != path_hash(&index_path)
}

fn test_value_clone_keeps_owned_tree_independent() {
	root := 'root'
	value := parse_value('{"name":"alpha"}') or { panic(err) }
	copy := value.clone()
	view := from_value(copy) or { panic(err) }
	assert value.children[0].text == 'alpha'
	assert view.is_expanded(&root)
}
