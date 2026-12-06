// SPDX-License-Identifier: GPL-3.0-or-later
module projectsymbols

import sync.arc
import math

pub struct Lease implements Drop {
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease Lease) drop() { lease.release(lease.id) }

pub struct Resource implements IClone {
	native arc.Arc[Lease]
}

pub fn resource(id u64, release fn (u64)) Resource { return Resource{arc.new(Lease{id, release})} }

pub fn (resource &Resource) id() u64 { return resource.native.get().id }

pub struct Workspace {
pub:
	native Resource
}

pub struct Project {
pub:
	native Resource
}

pub struct PickerToken {
pub:
	native Resource
}

pub struct Buffer implements IClone {
pub:
	native Resource
}

pub struct Editor {
pub:
	native Resource
}

pub struct Snapshot {
pub:
	native    Resource
	singleton bool
}

pub struct ByteRange implements Copy {
pub:
	start int
	end   int
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct PointRange implements Copy {
pub:
	start Point
	end   Point
}

pub struct CodeRun implements Copy {
pub:
	range        ByteRange
	highlight_id u32
}

pub struct CodeLabel implements IClone {
pub:
	text         string
	runs         []CodeRun
	filter_range ByteRange
}

pub fn (label &CodeLabel) filter_text() string {
	return label.text[label.filter_range.start..label.filter_range.end].clone()
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub enum LocationKind {
	in_project
	outside_project
}

pub struct SymbolLocation implements IClone {
pub:
	kind          LocationKind
	project_path  ProjectPath
	absolute_path string
	signature     [32]u8
}

pub struct Symbol implements IClone {
pub:
	language_server_name      string
	source_worktree_id        u64
	source_language_server_id u64
	path                      SymbolLocation
	label                     CodeLabel
	name                      string
	kind                      u32
	range                     PointRange
	container_name            ?string
}

pub struct Candidate implements IClone {
pub:
	id   int
	text string
}

pub struct StringMatch implements IClone {
pub:
	candidate_id int
	text         string
	score        f64
pub mut:
	positions []int
}

pub enum PathStyle {
	unix
	windows
}

pub enum Bias {
	left
	right
}

pub struct Anchor implements Copy {
pub:
	id u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct SelectionEffects implements Copy {
pub:
	center bool = true
	unfold bool = true
}

pub struct OpenFlags implements Copy {
pub:
	activate_pane     bool = true
	focus_item        bool = true
	keep_old_preview  bool = true
	allow_new_preview bool = true
}

pub struct Registration implements Copy {
pub:
	observe_workspaces bool = true
	uniform_list       bool = true
	editor_preview     bool = true
}

pub struct Color implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}

pub struct ThemeStyle implements IClone {
pub:
	text           Color
	accent         Color
	font_family    string
	font_features  []string
	font_fallbacks []string
	font_size      f32
	font_weight    int
}

pub struct TextStyle implements IClone {
pub:
	color                Color
	font_family          string
	font_features        []string
	font_fallbacks       []string
	font_size            f32
	font_weight          int
	relative_line_height f32 = 1
}

pub struct CustomHighlight implements Copy {
pub:
	range      ByteRange
	background Color
}

pub struct PaintHighlight implements IClone {
pub:
	range  ByteRange
	native Resource
}

pub struct MatchView {
pub:
	id               int
	selected         bool
	inset            bool = true
	sparse           bool = true
	vertical         bool = true
	label            string
	text_style       TextStyle
	highlights       []PaintHighlight
	path             string
	path_small       bool = true
	path_muted       bool = true
	line_label       string
	line_small       bool = true
	line_placeholder bool = true
}

pub struct PreviewUpdate {
pub:
	symbol Symbol
}

pub interface Runtime {
mut:
	register(registration Registration) !
	match_strings(candidates &[]Candidate, query &string, smart_case bool, match_paths bool, limit int) ![]StringMatch
	visible_worktree_count(project &Project) int
	symbols(project &Project, query &string) ![]Symbol
	entry_ignored(project &Project, path &ProjectPath) ?bool
	path_style(project &Project) PathStyle
	root_name(project &Project, worktree_id u64) ?string
	styled_runs(label &CodeLabel) ![]PaintHighlight
	theme_style() ThemeStyle
	combine_highlights(custom &[]CustomHighlight, syntax &[]PaintHighlight) ![]PaintHighlight
	open_buffer(project &Project, symbol &Symbol) !Buffer
	clip_point_utf16(buffer &Buffer, point Point, bias Bias) Point
	adjacent_pane(workspace &Workspace) !Resource
	active_pane(workspace &Workspace) !Resource
	open_editor(workspace &Workspace, pane ?Resource, buffer Buffer, flags OpenFlags) !Editor
	snapshot(editor &Editor) !Snapshot
	anchor_before(snapshot &Snapshot, point Point) Anchor
	anchor_in_buffer(snapshot &Snapshot, anchor Anchor) ?Anchor
	change_selection(editor &Editor, range AnchorRange, effects SelectionEffects) !
	dismiss()
	log_error(message &string)
}

pub fn init(mut runtime Runtime) ! { runtime.register(Registration{})! }

pub struct Delegate implements Drop {
	workspace arc.Weak[Workspace]
	project   arc.Arc[Project]
mut:
	selected_match_index      int
	symbols                   []Symbol
	visible_match_candidates  []Candidate
	external_match_candidates []Candidate
	show_worktree_root_name   bool
	matches                   []StringMatch
}

pub fn (mut delegate Delegate) drop() {
	delegate.workspace.drop()
	delegate.project.drop()
	unsafe {
		delegate.symbols.free()
		delegate.visible_match_candidates.free()
		delegate.external_match_candidates.free()
		delegate.matches.free()
	}
}

pub fn new(workspace arc.Weak[Workspace], project arc.Arc[Project]) Delegate {
	return Delegate{ workspace: workspace, project: project }
}

fn compare_score(a f64, b f64) int {
	if math.is_nan(a) { return if math.is_nan(b) { 0 } else { 1 } }
	if math.is_nan(b) { return -1 }
	if a == b { return 0 }
	return if a < b { -1 } else { 1 }
}

struct MatchBatch implements Drop {
mut:
	values []StringMatch
}

fn (mut batch MatchBatch) drop() {
	unsafe { batch.values.free() }
}

fn compare_match(a &StringMatch, b &StringMatch, symbols &[]Symbol) int {
	score := compare_score(a.score, b.score)
	if score != 0 { return -score }
	left := unsafe { symbols[a.candidate_id].label.filter_text() }
	right := unsafe { symbols[b.candidate_id].label.filter_text() }
	if left == right { return 0 }
	return if left < right { -1 } else { 1 }
}

fn sorted_matches(matches []StringMatch, symbols &[]Symbol) ![]StringMatch {
	mut batch := MatchBatch{ values: matches }
	defer { batch.drop() }
	mut order := []int{}
	for i in 0 .. batch.values.len {
		id := batch.values[i].candidate_id
		if id < 0 || id >= symbols.len {
			return error('fuzzy matcher returned an invalid symbol candidate')
		}
		order << i
	}
	for i in 1 .. order.len {
		mut j := i
		for j > 0 && compare_match(unsafe { &batch.values[order[j]] }, unsafe { &batch.values[order[j - 1]] }, symbols) < 0 {
			previous := order[j - 1]
			order[j - 1] = order[j]
			order[j] = previous
			j--
		}
	}
	mut result := []StringMatch{}
	for index in order { result << batch.values[index].clone() }
	return result
}

pub fn (mut delegate Delegate) filter(query &string, mut runtime Runtime) ! {
	visible := runtime.match_strings(&delegate.visible_match_candidates, query, false, true, 100)!
	mut visible_sorted := sorted_matches(visible, &delegate.symbols)!
	remaining := 100 - if visible_sorted.len < 100 { visible_sorted.len } else { 100 }
	external := runtime.match_strings(&delegate.external_match_candidates, query, false, true, remaining)!
	external_sorted := sorted_matches(external, &delegate.symbols)!
	visible_sorted << external_sorted
	for i in 0 .. visible_sorted.len {
		id := visible_sorted[i].candidate_id
		offset := delegate.symbols[id].label.filter_range.start
		for j in 0 .. visible_sorted[i].positions.len { visible_sorted[i].positions[j] += offset }
	}
	delegate.matches = visible_sorted
	delegate.set_selected_index(0)
}

pub fn name() string { return 'project symbols' }

pub fn placeholder_text() string { return 'Search project symbols...'.to_owned() }

pub fn (_ &Delegate) dismissed() {}

pub fn (delegate &Delegate) match_count() int { return delegate.matches.len }

pub fn (delegate &Delegate) selected_index() int { return delegate.selected_match_index }

pub fn (mut delegate Delegate) set_selected_index(index int) {
	delegate.selected_match_index = index
}

pub fn (delegate &Delegate) try_get_preview_data_for_match() ?PreviewUpdate {
	if delegate.selected_match_index < 0 || delegate.selected_match_index >= delegate.matches.len {
		return none
	}
	id := delegate.matches[delegate.selected_match_index].candidate_id
	if id < 0 || id >= delegate.symbols.len { return none }
	return PreviewUpdate{delegate.symbols[id].clone()}
}

pub struct ConfirmTask implements Drop {
	project   arc.Arc[Project]
	workspace arc.Weak[Workspace]
	symbol    Symbol
	secondary bool
}

pub fn (mut task ConfirmTask) drop() {
	task.project.drop()
	task.workspace.drop()
	drop_owned(task.symbol)
}

pub fn (delegate &Delegate) confirm(secondary bool, mut runtime Runtime) ?ConfirmTask {
	preview := delegate.try_get_preview_data_for_match() or { return none }
	task := ConfirmTask{delegate.project.clone(), delegate.workspace.clone(), preview.symbol, secondary}
	runtime.dismiss()
	return task
}

pub fn (work ConfirmTask) execute(mut runtime Runtime) ! {
	mut task := work
	defer { task.drop() }
	buffer := runtime.open_buffer(task.project.get(), &task.symbol)!
	defer { drop_owned(buffer) }
	mut workspace := task.workspace.upgrade() or { return error('workspace was dropped') }
	defer { workspace.drop() }
	position := runtime.clip_point_utf16(&buffer, task.symbol.range.start, .left)
	pane := if task.secondary {
		runtime.adjacent_pane(workspace.get())!
	} else {
		runtime.active_pane(workspace.get())!
	}
	defer { drop_owned(pane) }
	destination := if task.secondary { ?Resource(pane.clone()) } else { ?Resource(none) }
	editor := runtime.open_editor(workspace.get(), destination, buffer.clone(), OpenFlags{})!
	defer { drop_owned(editor) }
	snapshot := runtime.snapshot(&editor)!
	defer { drop_owned(snapshot) }
	if !snapshot.singleton { return }
	text_anchor := runtime.anchor_before(&snapshot, position)
	anchor := runtime.anchor_in_buffer(&snapshot, text_anchor) or { return }
	runtime.change_selection(&editor, AnchorRange{anchor, anchor}, SelectionEffects{})!
}

pub struct MatchTask implements Drop {
	picker       arc.Weak[PickerToken]
	project      arc.Arc[Project]
	query        string
	query_filter string
}

pub fn (mut task MatchTask) drop() {
	task.picker.drop()
	task.project.drop()
	unsafe {
		task.query.free()
		task.query_filter.free()
	}
}

pub fn query_filter(query &string) string {
	if index := query.last_index('::') { return query[index + 2..].clone() }
	return query.clone()
}

pub fn (task &MatchTask) clone() MatchTask {
	return MatchTask{task.picker.clone(), task.project.clone(), task.query.clone(), task.query_filter.clone()}
}

pub fn (mut delegate Delegate) update_matches(query string, picker arc.Weak[PickerToken], mut runtime Runtime) !MatchTask {
	filter := query_filter(&query)
	mut task := MatchTask{picker, delegate.project.clone(), query, filter}
	defer { task.drop() }
	delegate.filter(&task.query_filter, mut runtime)!
	delegate.show_worktree_root_name = runtime.visible_worktree_count(delegate.project.get()) > 1
	return task.clone()
}

pub fn (work MatchTask) apply(mut delegate Delegate, mut runtime Runtime) ! {
	mut task := work
	defer { task.drop() }
	symbols := runtime.symbols(task.project.get(), &task.query) or {
		message := err.msg()
		runtime.log_error(&message)
		return
	}
	mut picker := task.picker.upgrade() or {
		drop_owned(symbols)
		message := 'picker was dropped'
		runtime.log_error(&message)
		return
	}
	defer { picker.drop() }
	mut visible := []Candidate{}
	mut external := []Candidate{}
	for i in 0 .. symbols.len {
		symbol := &symbols[i]
		candidate := Candidate{i, symbol.label.filter_text()}
		mut is_visible := false
		if symbol.path.kind == .in_project {
			if ignored := runtime.entry_ignored(delegate.project.get(), &symbol.path.project_path) {
				is_visible = !ignored
			}
		}
		if is_visible { visible << candidate } else { external << candidate }
	}
	delegate.visible_match_candidates = visible
	delegate.external_match_candidates = external
	delegate.symbols = symbols
	delegate.filter(&task.query_filter, mut runtime)!
}

pub fn ceil_char_boundary(text &string, index int) int {
	mut position := index
	if position >= text.len { return text.len }
	if position < 0 { return 0 }
	for position < text.len && ((*text)[position] & u8(0xc0)) == u8(0x80) { position++ }
	return position
}

fn joined_relative(root &string, path &string) string {
	if root.len == 0 { return path.clone() }
	if path.len == 0 { return root.clone() }
	return root.trim_right('/') + '/' + *path
}

pub struct RenderResult {
pub:
	view ?MatchView
}

pub fn (delegate &Delegate) render_match(index int, selected bool, mut runtime Runtime) !RenderResult {
	style := runtime.path_style(delegate.project.get())
	if index < 0 || index >= delegate.matches.len { return RenderResult{} }
	matched := &delegate.matches[index]
	if matched.candidate_id < 0 || matched.candidate_id >= delegate.symbols.len {
		return RenderResult{}
	}
	symbol := &delegate.symbols[matched.candidate_id]
	mut syntax := runtime.styled_runs(&symbol.label)!
	defer { unsafe { syntax.free() } }
	mut path := symbol.path.absolute_path.clone()
	if symbol.path.kind == .in_project {
		path = symbol.path.project_path.path.clone()
		if delegate.show_worktree_root_name {
			if root := runtime.root_name(delegate.project.get(), symbol.path.project_path.worktree_id) {
				path = joined_relative(&root, &path)
			}
		}
		if style == .windows { path = path.replace('/', '\\') }
	}
	theme := runtime.theme_style()
	text_style := TextStyle{theme.text, theme.font_family.clone(), theme.font_features.clone(), theme.font_fallbacks.clone(), theme.font_size, theme.font_weight, 1}
	highlight_color := Color{ ...theme.accent, a: f32(0.3) }
	mut custom := []CustomHighlight{}
	for position in matched.positions {
		custom << CustomHighlight{ByteRange{position, ceil_char_boundary(&symbol.label.text, position + 1)}, highlight_color}
	}
	highlights := runtime.combine_highlights(&custom, &syntax)!
	return RenderResult{ view: MatchView{ id: index, selected: selected, label: symbol.label.text.clone(), text_style: text_style, highlights: highlights, path: path, line_label: ':${symbol.range.start.row + 1}' } }
}
