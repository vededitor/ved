// vtest vflags: -ownership
module languageselector

import sync.arc

fn release(_ u64) {}

struct TestRuntime {
mut:
	icons          bool = true
	fail_picker    bool
	fail_names     bool
	fail_load      bool
	matches_empty  bool
	observed       int
	registered     int
	dismissals     int
	notifications  int
	selected_calls []int
	icon_calls     []string
	loaded         []string
	changes        []string
	loaded_weak    []arc.Weak[Lease]
	tokens         []arc.Weak[Lease]
}

fn (mut runtime TestRuntime) observe_workspaces() ! { runtime.observed++ }

fn (mut runtime TestRuntime) register_toggle() ! { runtime.registered++ }

fn (mut runtime TestRuntime) create_selector_token() !Resource {
	value := resource(10, release)
	runtime.tokens << value.native.downgrade()
	return value
}

fn (mut runtime TestRuntime) create_picker() !Resource {
	if runtime.fail_picker { return error('picker unavailable') }
	return resource(11, release)
}

fn (mut _ TestRuntime) picker_focus(picker &Resource) !Resource {
	assert picker.id() == 11
	return resource(12, release)
}

fn (mut runtime TestRuntime) language_names(_ &Registry) ![]string {
	if runtime.fail_names { return error('registry unavailable') }
	return ['C', 'Hidden', 'Missing', 'Plain Text', 'Rust', 'Go']
}

fn (mut _ TestRuntime) available_language(_ &Registry, name &string) ?LanguageInfo {
	if *name == 'Missing' { return none }
	return LanguageInfo{ name: name.clone(), hidden: *name == 'Hidden', matcher: Matcher{ path_suffixes: if *name == 'Rust' {
		['none', 'rs']
	} else {
		['none']
	} } }
}

fn (mut _ TestRuntime) buffer_language(buffer &Buffer) ?LanguageInfo {
	if buffer.native.id() == 1 {
		return LanguageInfo{ name: 'Rust', matcher: Matcher{ path_suffixes: [
			'current-none',
			'rs',
		] } }
	}
	if buffer.native.id() == 3 { return LanguageInfo{ name: 'Plain Text' } }
	return none
}

fn (mut runtime TestRuntime) file_icons_enabled() bool { return runtime.icons }

fn (mut runtime TestRuntime) icon_for_extension(extension &string) ?string {
	runtime.icon_calls << extension.clone()
	if *extension == 'rs' { return 'rust.svg'.to_owned() }
	return none
}

fn (mut runtime TestRuntime) match_strings(candidates &[]Candidate, query &string, smart bool, paths bool, limit int) ![]StringMatch {
	assert !smart && paths && limit == 100 && query.len > 0 && candidates.len == 4
	if runtime.matches_empty { return []StringMatch{} }
	return [StringMatch{ candidate_id: 2, text: 'Rust', positions: [0, 1], score: 3 },
		StringMatch{ candidate_id: 3, text: 'Go', positions: [0], score: 1 }]
}

fn (mut runtime TestRuntime) load_language(_ &Registry, name &string) !Language {
	runtime.loaded << name.clone()
	if runtime.fail_load { return error('load failed') }
	value := Language{LanguageInfo{ name: name.clone() }, resource(15, release)}
	runtime.loaded_weak << value.native.native.downgrade()
	return value
}

fn (mut runtime TestRuntime) set_language(project &Project, buffer &Buffer, language Language) ! {
	assert project.native.id() == 2
	runtime.changes << '${buffer.native.id()}:${language.info.name}'
	drop_owned(language)
}

fn (mut runtime TestRuntime) dismiss(selector &SelectorToken) {
	assert selector.native.id() == 10
	runtime.dismissals++
}

fn (mut runtime TestRuntime) select_picker_index(index int) { runtime.selected_calls << index }

fn (mut runtime TestRuntime) notify() { runtime.notifications++ }

fn selector(buffer_id u64, mut runtime TestRuntime) !LanguageSelector {
	return new(arc.new(Buffer{resource(buffer_id, release)}), arc.new(Project{resource(2, release)}), arc.new(Registry{resource(3, release)}), mut runtime)
}

fn test_registration_modal_guards_render_and_focus() {
	mut runtime := TestRuntime{}
	init(mut runtime)!
	register(mut runtime)!
	assert runtime.observed == 1 && runtime.registered == 1
	workspace := Workspace{ registry: arc.new(Registry{resource(3, release)}), project: arc.new(Project{resource(2, release)}), active_is_editor: false }
	assert toggle(&workspace, mut runtime)!.kind == .unchanged
	empty := Workspace{ registry: arc.new(Registry{resource(3, release)}), project: arc.new(Project{resource(2, release)}), active_is_editor: true }
	assert toggle(&empty, mut runtime)!.kind == .unchanged
	closed := Workspace{ registry: arc.new(Registry{resource(3, release)}), project: arc.new(Project{resource(2, release)}), active_buffer: arc.new(Buffer{resource(1, release)}), active_is_editor: true, selector_open: true }
	assert toggle(&closed, mut runtime)!.kind == .closed
	view := selector(1, mut runtime)!
	assert view.render().key_context == 'LanguageSelector'
	assert view.render().vertical && view.focus_handle(mut runtime)!.id() == 12
}

fn test_candidates_filter_hidden_missing_and_restore_current_on_empty_query() {
	mut runtime := TestRuntime{}
	mut view := selector(1, mut runtime)!
	assert view.delegate.candidates.len == 4
	assert view.delegate.candidates[0].text == 'C' && view.delegate.candidates[1].text == 'Plain Text'
	assert view.delegate.selected_index() == 2 && view.delegate.match_count() == 0
	task := view.delegate.update_matches(''.to_owned())
	task.apply(mut view.delegate, mut runtime)!
	assert view.delegate.match_count() == 4 && view.delegate.selected_index() == 2
	assert view.delegate.matches[2].text == 'Rust' && view.delegate.matches[2].positions.len == 0
	assert runtime.selected_calls == [2] && runtime.notifications == 1
	query_task := view.delegate.update_matches('ru'.to_owned())
	query_task.apply(mut view.delegate, mut runtime)!
	assert view.delegate.selected_index() == 0 && runtime.selected_calls == [2, 0]
	runtime.matches_empty = true
	empty_task := view.delegate.update_matches('none'.to_owned())
	empty_task.apply(mut view.delegate, mut runtime)!
	assert view.delegate.selected_index() == 0 && view.delegate.match_count() == 0
	assert runtime.selected_calls == [2, 0] && runtime.notifications == 3
}

fn test_current_labels_icons_and_match_positions() {
	mut runtime := TestRuntime{}
	mut view := selector(1, mut runtime)!
	task := view.delegate.update_matches('ru'.to_owned())
	task.apply(mut view.delegate, mut runtime)!
	item := view.delegate.render_match(0, true, mut runtime)?
	assert item.id == 0 && item.inset && item.sparse && item.selected
	assert item.label == 'Rust (current)' && item.positions == [0, 1]
	assert item.icon?.path == 'rust.svg' && item.icon?.muted
	assert runtime.icon_calls == ['current-none', 'rs']
	other := view.delegate.render_match(1, false, mut runtime)?
	assert other.label == 'Go' && other.icon == none
	runtime.icons = false
	runtime.icon_calls.clear()
	no_icon := view.delegate.render_match(0, false, mut runtime)?
	assert no_icon.icon == none && runtime.icon_calls.len == 0
	assert view.delegate.render_match(99, false, mut runtime) == none
	assert name() == 'language selector' && placeholder_text() == 'Select a language…'
}

fn test_confirm_dismisses_always_and_owned_task_loads_then_sets_language() {
	mut runtime := TestRuntime{}
	mut view := selector(1, mut runtime)!
	assert view.delegate.confirm(mut runtime) == none && runtime.dismissals == 1
	work := view.delegate.update_matches('ru')
	work.apply(mut view.delegate, mut runtime)!
	task := view.delegate.confirm(mut runtime)?
	assert runtime.dismissals == 2 && runtime.loaded.len == 0
	task.execute(mut runtime)!
	assert runtime.loaded == ['Rust'] && runtime.changes == ['1:Rust']
	assert runtime.loaded_weak[0].upgrade() == none
}

fn test_confirm_weak_project_and_buffer_failures_release_loaded_language() {
	mut runtime := TestRuntime{}
	mut view := selector(1, mut runtime)!
	work := view.delegate.update_matches('')
	work.apply(mut view.delegate, mut runtime)!
	task := view.delegate.confirm(mut runtime)?
	view.drop()
	task.execute(mut runtime) or { assert err.msg() == 'project was dropped' }
	assert runtime.loaded_weak[0].upgrade() == none
	mut second := selector(1, mut runtime)!
	retained_project := second.delegate.project.clone()
	second_work := second.delegate.update_matches('')
	second_work.apply(mut second.delegate, mut runtime)!
	second_task := second.delegate.confirm(mut runtime)?
	second.drop()
	second_task.execute(mut runtime) or { assert err.msg() == 'buffer was dropped' }
	assert retained_project.get().native.id() == 2 && runtime.loaded_weak[1].upgrade() == none
}

fn test_construction_failures_drop_inputs_and_match_tasks_reject_dead_selector() {
	mut runtime := TestRuntime{ fail_picker: true }
	buffer := arc.new(Buffer{resource(1, release)})
	weak := buffer.downgrade()
	new(buffer, arc.new(Project{resource(2, release)}), arc.new(Registry{resource(3, release)}), mut runtime) or { assert err.msg() == 'picker unavailable' }
	assert weak.upgrade() == none && runtime.tokens[0].upgrade() == none
	runtime.fail_picker = false
	runtime.fail_names = true
	selector(1, mut runtime) or { assert err.msg() == 'registry unavailable' }
	assert runtime.tokens[1].upgrade() == none
	runtime.fail_names = false
	mut live := selector(2, mut runtime)!
	assert live.delegate.current_language_candidate_index == none && live.delegate.selected_index() == 0
	task := live.delegate.update_matches('query')
	live.token.drop()
	task.apply(mut live.delegate, mut runtime) or { assert err.msg() == 'language selector was dropped' }
}
