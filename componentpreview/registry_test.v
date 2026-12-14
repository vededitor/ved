// vtest vflags: -ownership
module componentpreview

fn render_sample(mut host Host) Node {
	host.notify_count++
	return Node{kind: 'sample'}
}

fn sample_button() Component {
	return Component{
		name: 'ui::forms::Button'
		id: 'button'
		sort_name: 'Z'
		description: 'Press to activate'
		scope: .input
		status: .engineering_ready
		preview: render_sample
	}
}

fn test_registration_snapshot_and_preview() {
	data := init_components([new_component_fn(sample_button)])
	shared := data.clone()
	before := data.snapshot()
	assert before.len() == 1
	shared.register_component(Component{name: 'Replacement', id: 'button', description: '', preview: render_sample})
	after := data.snapshot()
	assert after.len() == 1
	key := 'button'
	old := before.get(&key) or { panic('missing original') }
	assert old.scopeless_name == 'Button'
	assert old.scope == 'Forms & Input'
	assert old.description == 'Press to activate'
	assert old.sort_name == 'Z'
	assert after.components[0].name == 'Replacement'
	assert after.components[0].sort_name == 'Replacement'
	assert after.components[0].scope == 'Unsorted'
	assert after.components[0].status == .live
	missing := 'unknown'
	assert after.get(&missing) == none
	mut host := Host{}
	page := new_page(old.clone(), 0)
	badge := page.render_component_status() or { panic('missing status') }
	assert badge.text == 'Ready To Build'
	assert badge.properties['tooltip'].contains('ready for an engineer')
	node := page.render_preview(mut host)
	assert node.children[0].kind == 'sample'
	assert host.notify_count == 1
}

fn test_registry_sorting_defaults_and_owned_copies() {
	data := init_components([]ComponentFn{})
	data.register_component(Component{name: 'Zulu', sort_name: 'A', description: '', preview: render_sample})
	data.register_component(Component{name: 'Alpha', sort_name: 'Z', description: '', preview: render_sample})
	snapshot := data.snapshot()
	assert snapshot.previews().len == 2
	sorted := snapshot.sorted_components()
	assert sorted[0].name == 'Alpha'
	assert sorted[1].name == 'Zulu'
	mut entries := snapshot.component_map()
	entries.delete('Alpha')
	assert snapshot.len() == 2
	defaults := component_for[Host]('Host preview', render_sample).metadata()
	assert defaults.name == typeof(Host{}).name
	assert defaults.id == defaults.name
	assert defaults.sort_name == defaults.name
}

fn test_status_and_scope_round_trips() {
	$for item in ComponentScope.values {
		label := item.value.label()
		assert (parse_component_scope(&label) or { panic(label) }) == item.value
	}
	$for item in ComponentStatus.values {
		label := item.value.label()
		assert (parse_component_status(&label) or { panic(label) }) == item.value
		assert item.value.description().len > 0
	}
	invalid := 'unknown'
	assert parse_component_scope(&invalid) == none
	assert parse_component_status(&invalid) == none
}
