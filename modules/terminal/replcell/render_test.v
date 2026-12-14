module replcell

import sync.arc

fn render_registry() arc.Arc[LanguageRegistry] {
	return arc.new(LanguageRegistry{ id: 41 })
}

fn render_code() CodeCell {
	return new_code_cell(CellSource{}, 'render-code'.to_owned(), map[string]string{}, 'print(1)'.to_owned(), render_registry(), ready_language_task(none))
}

fn test_render_gutter_count_is_nested_and_output_ellipsis_is_inert() {
	mut cell := render_code()
	cell.set_execution_count(0)
	gutter_node := cell.gutter(&RenderSettings{})
	assert gutter_node.children.len == 2
	assert gutter_node.children[0].kind == 'line-position'
	assert 'justify-center' in gutter_node.children[0].attrs
	position := &gutter_node.children[1]
	assert position.kind == 'control-position'
	assert 'flex-col' in position.attrs
	assert !position.attrs.any(it.starts_with('height:'))
	assert position.children.len == 2
	assert position.children[0].text == 'PlayFilled'
	assert 'on-click:cell-control' in position.children[0].attrs
	assert position.children[1].kind == 'execution-count'
	assert position.children[1].text == '0'
	assert cell.gutter_output(&RenderSettings{}).children.len == 1
	mut app := App{}
	cell.handle_message(&JupyterMessage{ kind: .stream, text: 'output' }, 0, mut app)
	output_gutter := cell.gutter_output(&RenderSettings{})
	button := &output_gutter.children[1].children[0]
	assert button.id == 'control'
	assert button.text == 'Ellipsis'
	assert button.attrs.len == 0
	assert cell.gutter(&RenderSettings{}).children[1].children[0].text == 'ArrowCircle'
	cell.start_execution(0)
	assert cell.gutter(&RenderSettings{}).children[1].children[0].text == 'Stop'
}

fn test_render_selection_is_on_rows_and_spacing_wraps_code_frames() {
	mut cell := render_code()
	cell.set_selected(true)
	cell.set_cell_position(.first)
	node := cell.render(&RenderSettings{})
	assert node.attrs == ['size-full']
	assert node.children.len == 2
	assert node.children[0].kind == 'spacer'
	assert !node.children[0].attrs.any(it.starts_with('background:'))
	row := &node.children[1]
	assert 'background:element_hover/0.5' in row.attrs
	assert row.children[1].kind == 'frame-padding'
	assert row.children[1].attrs == ['py-1.5', 'width-full']
	assert row.children[1].children[0].kind == 'editor-frame'
	mut raw := new_raw_cell('raw-render'.to_owned(), map[string]string{}, 'source'.to_owned())
	raw.set_cell_position(.last)
	raw_tree := raw.render(&RenderSettings{})
	assert 'background:transparent' in raw_tree.children[0].attrs
	assert 'pr-2' in raw_tree.children[0].attrs
	assert raw_tree.children[1].kind == 'spacer'
}

fn test_render_running_completion_and_typed_mime_payload_branches() {
	mut cell := render_code()
	assert cell.render(&RenderSettings{}).children.len == 1
	cell.start_execution(1_000_000_000)
	running := cell.render(&RenderSettings{})
	assert running.children.len == 2
	running_frame := &running.children[1].children[1].children[0]
	assert running.children[1].children[1].attrs == ['py-1.5', 'width-full']
	assert running_frame.children[0].children[0].children[0].text == 'ArrowCircle'
	assert running_frame.children[0].children[0].children[1].text == 'Running...'
	assert running_frame.children[1].kind == 'output-scroll'
	assert running_frame.children[1].attrs == ['width-full']
	cell.finish_execution(2_250_000_000)
	finished := cell.render(&RenderSettings{})
	finished_frame := &finished.children[1].children[1].children[0]
	assert finished_frame.children[0].children[0].children[0].text == 'Check'
	assert finished_frame.children[0].children[0].children[1].text == '1.2s'
	cell.clear_outputs()
	assert cell.render(&RenderSettings{}).children.len == 1
	mut app := App{}
	cell.handle_message(&JupyterMessage{
		kind: .display_data
		data: {
			'application/json': '{"nested":[1,2]}'
			'text/plain':       'one\ntwo'
		}
	}, 0, mut app)
	output_tree := cell.render(&RenderSettings{ line_height: 12, output_max_height_lines: 3, max_columns: 4, column_width: 5 })
	output_frame := &output_tree.children[1].children[1].children[0]
	assert output_frame.children.len == 1
	scroll := &output_frame.children[0]
	assert scroll.id == 'render-code:output-scroll'
	assert 'overflow-x-scroll' in scroll.attrs
	assert 'overflow-y-scroll' in scroll.attrs
	assert scroll.children.len == 1
	assert scroll.children[0].attrs == ['backend:outputs']
	assert scroll.children[0].owners.outputs[0].data['application/json'] == '{"nested":[1,2]}'
	assert scroll.children[0].owners.outputs[0].data['text/plain'] == 'one\ntwo'
}

fn retained_code_render() (Node, arc.Weak[Editor]) {
	cell := render_code()
	return cell.render(&RenderSettings{}), cell.editor_handle.downgrade()
}

fn retained_markdown_render() (Node, arc.Weak[MarkdownDocument], arc.Weak[ImageCache]) {
	mut app := App{}
	cell := new_markdown_cell('markdown-render'.to_owned(), map[string]string{}, '# Title'.to_owned(), render_registry(), mut app)
	return cell.render(&RenderSettings{}), cell.markdown_handle.downgrade(), cell.image_cache.downgrade()
}

fn editor_is_alive(weak &arc.Weak[Editor]) bool {
	mut owner := weak.upgrade() or { return false }
	assert owner.get().text() == 'print(1)'
	owner.drop()
	return true
}

fn markdown_is_alive(weak &arc.Weak[MarkdownDocument]) bool {
	mut owner := weak.upgrade() or { return false }
	owner.drop()
	return true
}

fn image_cache_is_alive(weak &arc.Weak[ImageCache]) bool {
	mut owner := weak.upgrade() or { return false }
	owner.drop()
	return true
}

fn test_render_trees_retain_editor_markdown_and_image_cache_owners() {
	mut code_tree, editor_weak := retained_code_render()
	assert editor_is_alive(&editor_weak)
	code_tree.drop()
	assert !editor_is_alive(&editor_weak)
	mut markdown_tree, markdown_weak, cache_weak := retained_markdown_render()
	assert markdown_tree.children[0].children[1].kind == 'markdown-content'
	assert markdown_tree.children[0].children[1].children[0].text == '# Title'
	assert markdown_is_alive(&markdown_weak)
	assert image_cache_is_alive(&cache_weak)
	markdown_tree.drop()
	assert !markdown_is_alive(&markdown_weak)
	assert !image_cache_is_alive(&cache_weak)
	mut app := App{}
	mut editing := new_markdown_cell('editing'.to_owned(), map[string]string{}, ''.to_owned(), render_registry(), mut app)
	editing.set_selected(true)
	editing_tree := editing.render(&RenderSettings{})
	assert 'background:element_hover/0.5' in editing_tree.children[0].attrs
	assert 'stop-left-mouse-down-propagation' in editing_tree.children[0].children[1].attrs
	assert editing_tree.children[0].children[1].children[0].owners.editors.len == 1
}

fn test_cloned_render_tree_retains_and_releases_each_editor_owner_once() {
	mut tree, weak := retained_code_render()
	mut cloned := tree.clone()
	tree.drop()
	assert editor_is_alive(&weak)
	cloned.drop()
	assert !editor_is_alive(&weak)
}
