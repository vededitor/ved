// vtest vflags: -ownership
module projectsymbols

import sync.arc
import math

fn release(_ u64) {}

struct TestRuntime {
mut:
	source           []Symbol
	fuzzy_calls      []string
	source_queries   []string
	logs             []string
	actions          []string
	captured_custom  []CustomHighlight
	weak_buffers     []arc.Weak[Lease]
	weak_editors     []arc.Weak[Lease]
	weak_snapshots   []arc.Weak[Lease]
	weak_syntax      []arc.Weak[Lease]
	fail_search      bool
	fail_fuzzy       bool
	fail_open        bool
	fail_editor      bool
	fail_combination bool
	singleton        bool = true
	anchor_found     bool = true
	worktrees        int  = 2
	style            PathStyle
	registered       bool
	dismissals       int
}

fn (mut runtime TestRuntime) register(registration Registration) ! {
	assert registration.observe_workspaces && registration.uniform_list && registration.editor_preview
	runtime.registered = true
}

fn (mut runtime TestRuntime) match_strings(candidates &[]Candidate, query &string, smart bool, paths bool, limit int) ![]StringMatch {
	assert !smart && paths
	runtime.fuzzy_calls << '${*query}:${limit}:${candidates.len}'
	if runtime.fail_fuzzy { return error('fuzzy unavailable') }
	mut matches := []StringMatch{}
	for i in 0 .. candidates.len {
		if matches.len >= limit { break }
		candidate := unsafe { &candidates[i] }
		score := match candidate.text {
			'alpha', 'beta', 'café' { f64(5) }
			'ignored' { f64(100) }
			'ext' { f64(1000) }
			else { f64(1) }
		}
		matches << StringMatch{
			candidate_id: candidate.id
			text:         candidate.text.clone()
			score:        score
			positions:    [if candidate.text == 'café' {
				3
			} else {
				0
			}]
		}
	}
	return matches
}

fn (mut runtime TestRuntime) visible_worktree_count(_ &Project) int { return runtime.worktrees }

fn (mut runtime TestRuntime) symbols(_ &Project, query &string) ![]Symbol {
	runtime.source_queries << query.clone()
	if runtime.fail_search { return error('search failed') }
	return runtime.source.clone()
}

fn (mut _ TestRuntime) entry_ignored(_ &Project, path &ProjectPath) ?bool {
	if path.path == 'missing' { return none }
	return path.path == 'ignored'
}

fn (mut runtime TestRuntime) path_style(_ &Project) PathStyle { return runtime.style }

fn (mut _ TestRuntime) root_name(_ &Project, worktree_id u64) ?string {
	if worktree_id == 1 { return 'repo'.to_owned() }
	return none
}

fn (mut runtime TestRuntime) styled_runs(label &CodeLabel) ![]PaintHighlight {
	assert label.text.len > 0
	value := resource(30, release)
	runtime.weak_syntax << value.native.downgrade()
	return [PaintHighlight{ByteRange{0, label.text.len}, value}]
}

fn (mut _ TestRuntime) theme_style() ThemeStyle {
	return ThemeStyle{ text: Color{ l: f32(0.9) }, accent: Color{ h: 2, s: f32(0.5), l: f32(0.7) }, font_family: 'Mono', font_features: ['liga'], font_fallbacks: ['Fallback'], font_size: 14, font_weight: 500 }
}

fn (mut runtime TestRuntime) combine_highlights(custom &[]CustomHighlight, syntax &[]PaintHighlight) ![]PaintHighlight {
	runtime.captured_custom = custom.clone()
	assert syntax.len == 1
	if runtime.fail_combination { return error('highlight unavailable') }
	return syntax.clone()
}

fn (mut runtime TestRuntime) open_buffer(_ &Project, symbol &Symbol) !Buffer {
	runtime.actions << 'open:${symbol.name}'
	if runtime.fail_open { return error('open failed') }
	value := Buffer{resource(40, release)}
	runtime.weak_buffers << value.native.native.downgrade()
	return value
}

fn (mut runtime TestRuntime) clip_point_utf16(_ &Buffer, point Point, bias Bias) Point {
	assert bias == .left
	runtime.actions << 'clip'
	return Point{point.row, point.column / 2}
}

fn (mut runtime TestRuntime) adjacent_pane(_ &Workspace) !Resource {
	runtime.actions << 'adjacent'
	return resource(41, release)
}

fn (mut runtime TestRuntime) active_pane(_ &Workspace) !Resource {
	runtime.actions << 'active'
	return resource(42, release)
}

fn (mut runtime TestRuntime) open_editor(_ &Workspace, pane ?Resource, buffer Buffer, flags OpenFlags) !Editor {
	assert flags.activate_pane && flags.focus_item && flags.keep_old_preview && flags.allow_new_preview
	if value := pane {
		assert value.id() == 41
		runtime.actions << 'editor:secondary'
		drop_owned(value)
	} else {
		runtime.actions << 'editor:primary'
	}
	drop_owned(buffer)
	if runtime.fail_editor { return error('editor failed') }
	value := Editor{resource(43, release)}
	runtime.weak_editors << value.native.native.downgrade()
	return value
}

fn (mut runtime TestRuntime) snapshot(_ &Editor) !Snapshot {
	runtime.actions << 'snapshot'
	value := Snapshot{resource(44, release), runtime.singleton}
	runtime.weak_snapshots << value.native.native.downgrade()
	return value
}

fn (mut runtime TestRuntime) anchor_before(_ &Snapshot, point Point) Anchor {
	assert point == Point{4, 3}
	runtime.actions << 'before'
	return Anchor{70}
}

fn (mut runtime TestRuntime) anchor_in_buffer(_ &Snapshot, anchor Anchor) ?Anchor {
	assert anchor.id == 70
	runtime.actions << 'in-buffer'
	if !runtime.anchor_found { return none }
	return Anchor{71}
}

fn (mut runtime TestRuntime) change_selection(_ &Editor, range AnchorRange, effects SelectionEffects) ! {
	assert range.start == Anchor{71} && range.end == range.start
	assert effects.center && effects.unfold
	runtime.actions << 'selection'
}

fn (mut runtime TestRuntime) dismiss() { runtime.dismissals++ }

fn (mut runtime TestRuntime) log_error(message &string) { runtime.logs << message.clone() }

fn sym(name string, path string, kind LocationKind) Symbol {
	label := 'fn ${name}()'
	return Symbol{ language_server_name: 'server', source_worktree_id: 1, source_language_server_id: 2, path: SymbolLocation{ kind: kind, project_path: ProjectPath{1, path.clone()}, absolute_path: path }, label: CodeLabel{ text: label, filter_range: ByteRange{3, 3 + name.len} }, name: name, kind: 12, range: PointRange{Point{4, 6}, Point{5, 0}}, container_name: 'Container' }
}

fn sample_symbols() []Symbol {
	return [sym('beta', 'src/beta.rs', .in_project), sym('ignored', 'ignored', .in_project),
		sym('ext', '/external.rs', .outside_project), sym('missing', 'missing', .in_project),
		sym('alpha', 'src/alpha.rs', .in_project)]
}

fn new_delegate(workspace &arc.Arc[Workspace]) Delegate {
	return new(workspace.downgrade(), arc.new(Project{resource(2, release)}))
}

fn make_picker() arc.Arc[PickerToken] { return arc.new(PickerToken{resource(3, release)}) }

fn load(mut delegate Delegate, picker &arc.Arc[PickerToken], mut runtime TestRuntime) ! {
	task := delegate.update_matches('module::query'.to_owned(), picker.downgrade(), mut runtime)!
	task.apply(mut delegate, mut runtime)!
}

fn test_registration_query_suffix_and_visible_external_ordering() {
	mut runtime := TestRuntime{ source: sample_symbols() }
	init(mut runtime)!
	assert runtime.registered
	workspace := arc.new(Workspace{resource(1, release)})
	picker := make_picker()
	mut delegate := new_delegate(&workspace)
	load(mut delegate, &picker, mut runtime)!
	assert runtime.source_queries == ['module::query']
	assert runtime.fuzzy_calls == ['query:100:0', 'query:100:0', 'query:100:2', 'query:98:3']
	assert delegate.matches.map(it.candidate_id) == [4, 0, 2, 1, 3]
	assert delegate.visible_match_candidates.len == 2 && delegate.external_match_candidates.len == 3
	assert delegate.matches[0].positions == [3]
	assert delegate.selected_index() == 0 && delegate.match_count() == 5
	assert delegate.show_worktree_root_name
	text := 'path::nested::'
	assert query_filter(&text) == ''
	simple := 'ordinary'
	assert query_filter(&simple) == 'ordinary'
	assert name() == 'project symbols' && placeholder_text() == 'Search project symbols...'
}

fn test_ordered_float_nan_and_label_ties() {
	entries := [sym('beta', 'a', .in_project), sym('alpha', 'b', .in_project),
		sym('nan', 'c', .in_project)]
	matches := [StringMatch{ candidate_id: 0, score: 5 }, StringMatch{ candidate_id: 1, score: 5 },
		StringMatch{ candidate_id: 2, score: math.nan() }]
	sorted := sorted_matches(matches, &entries)!
	assert sorted.map(it.candidate_id) == [2, 1, 0]
	assert compare_score(f64(-0.0), f64(0.0)) == 0
}

fn test_render_root_paths_unicode_highlights_and_owned_preview() {
	mut runtime := TestRuntime{ source: [sym('café', 'src/file.rs', .in_project)], style: .windows }
	workspace := arc.new(Workspace{resource(1, release)})
	picker := make_picker()
	mut delegate := new_delegate(&workspace)
	load(mut delegate, &picker, mut runtime)!
	view := delegate.render_match(0, true, mut runtime)!.view?
	assert view.inset && view.sparse && view.vertical && view.selected
	assert view.label == 'fn café()' && view.path == 'repo\\src\\file.rs' && view.line_label == ':5'
	assert view.text_style.font_family == 'Mono' && view.text_style.font_size == 14 && view.text_style.relative_line_height == 1
	assert runtime.captured_custom[0].range == ByteRange{6, 8}
	assert runtime.captured_custom[0].background.a == f32(0.3)
	assert view.path_muted && view.path_small && view.line_placeholder && view.line_small
	preview := delegate.try_get_preview_data_for_match()?
	delegate.drop()
	assert preview.symbol.name == 'café' && preview.symbol.language_server_name == 'server'
	assert preview.symbol.source_language_server_id == 2 && preview.symbol.container_name? == 'Container'
	assert view.label == 'fn café()'
}

fn test_external_paths_missing_roots_and_out_of_range_render() {
	mut runtime := TestRuntime{ source: [sym('ext', '/external.rs', .outside_project)] }
	workspace := arc.new(Workspace{resource(1, release)})
	picker := make_picker()
	mut delegate := new_delegate(&workspace)
	load(mut delegate, &picker, mut runtime)!
	assert delegate.render_match(0, false, mut runtime)!.view?.path == '/external.rs'
	assert delegate.render_match(99, false, mut runtime)!.view == none
	delegate.set_selected_index(99)
	assert delegate.try_get_preview_data_for_match() == none && delegate.confirm(false, mut runtime) == none
	assert runtime.dismissals == 0
	delegate.dismissed()
}

fn test_search_failure_and_dead_picker_preserve_prior_symbols() {
	mut runtime := TestRuntime{ source: sample_symbols() }
	workspace := arc.new(Workspace{resource(1, release)})
	mut picker := make_picker()
	mut delegate := new_delegate(&workspace)
	load(mut delegate, &picker, mut runtime)!
	runtime.fail_search = true
	failed := delegate.update_matches('failed', picker.downgrade(), mut runtime)!
	failed.apply(mut delegate, mut runtime)!
	assert runtime.logs == ['search failed'] && delegate.symbols.len == 5
	runtime.fail_search = false
	gone := delegate.update_matches('gone', picker.downgrade(), mut runtime)!
	picker.drop()
	gone.apply(mut delegate, mut runtime)!
	assert runtime.logs == ['search failed', 'picker was dropped'] && delegate.symbols.len == 5
}

fn test_confirm_opens_clips_selects_and_dismisses_before_execution() {
	mut runtime := TestRuntime{ source: [sym('beta', 'src/file.rs', .in_project)] }
	workspace := arc.new(Workspace{resource(1, release)})
	picker := make_picker()
	mut delegate := new_delegate(&workspace)
	load(mut delegate, &picker, mut runtime)!
	primary := delegate.confirm(false, mut runtime)?
	assert runtime.dismissals == 1 && runtime.actions.len == 0
	primary.execute(mut runtime)!
	assert runtime.actions == ['open:beta', 'clip', 'active', 'editor:primary', 'snapshot', 'before',
		'in-buffer', 'selection']
	assert runtime.weak_buffers[0].upgrade() == none && runtime.weak_editors[0].upgrade() == none && runtime.weak_snapshots[0].upgrade() == none
	runtime.actions.clear()
	secondary := delegate.confirm(true, mut runtime)?
	secondary.execute(mut runtime)!
	assert runtime.actions[2] == 'adjacent' && runtime.actions[3] == 'editor:secondary'
}

fn test_confirm_non_singleton_missing_anchor_and_workspace_failure_release_resources() {
	mut runtime := TestRuntime{ source: [sym('beta', 'src/file.rs', .in_project)], singleton: false }
	mut workspace := arc.new(Workspace{resource(1, release)})
	picker := make_picker()
	mut delegate := new_delegate(&workspace)
	load(mut delegate, &picker, mut runtime)!
	first := delegate.confirm(false, mut runtime)?
	first.execute(mut runtime)!
	assert runtime.actions.last() == 'snapshot'
	assert runtime.weak_buffers[0].upgrade() == none && runtime.weak_snapshots[0].upgrade() == none
	runtime.singleton = true
	runtime.anchor_found = false
	second := delegate.confirm(false, mut runtime)?
	second.execute(mut runtime)!
	assert runtime.actions.last() == 'in-buffer'
	assert runtime.weak_editors[1].upgrade() == none && runtime.weak_snapshots[1].upgrade() == none
	third := delegate.confirm(false, mut runtime)?
	workspace.drop()
	third.execute(mut runtime) or { assert err.msg() == 'workspace was dropped' }
	assert runtime.weak_buffers[2].upgrade() == none
}

fn test_native_open_and_highlight_errors_release_owners() {
	mut runtime := TestRuntime{ source: [sym('beta', 'src/file.rs', .in_project)], fail_editor: true }
	workspace := arc.new(Workspace{resource(1, release)})
	picker := make_picker()
	mut delegate := new_delegate(&workspace)
	load(mut delegate, &picker, mut runtime)!
	task := delegate.confirm(true, mut runtime)?
	task.execute(mut runtime) or { assert err.msg() == 'editor failed' }
	assert runtime.weak_buffers[0].upgrade() == none
	runtime.fail_combination = true
	delegate.render_match(0, false, mut runtime) or { assert err.msg() == 'highlight unavailable' }
	assert runtime.weak_syntax[0].upgrade() == none
}

fn test_shared_match_budget_and_fuzzy_failure_release_deferred_inputs() {
	mut source := []Symbol{}
	for i in 0 .. 105 { source << sym('symbol${i}', 'src/file${i}.rs', .in_project) }
	source << sym('ext', '/external.rs', .outside_project)
	mut runtime := TestRuntime{ source: source }
	workspace := arc.new(Workspace{resource(1, release)})
	picker := make_picker()
	mut delegate := new_delegate(&workspace)
	load(mut delegate, &picker, mut runtime)!
	assert delegate.match_count() == 100
	assert runtime.fuzzy_calls.last() == 'query:0:1'
	before := delegate.project.strong_count()
	runtime.fail_fuzzy = true
	delegate.update_matches('failure'.to_owned(), picker.downgrade(), mut runtime) or { assert err.msg() == 'fuzzy unavailable' }
	assert delegate.project.strong_count() == before
}
