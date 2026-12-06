// SPDX-License-Identifier: GPL-3.0-or-later
module iconthemeselector

import sync.arc

pub enum Appearance {
	dark
	light
}

pub struct ThemeMeta implements IClone {
pub:
	name       string
	appearance Appearance
}

pub struct Match implements IClone {
pub:
	candidate_id int
	score        f64
	positions    []int
	text         string
}

pub struct Candidate implements IClone {
pub:
	id   int
	text string
}

pub struct Lease implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease Lease) drop() { lease.release(lease.id) }

pub struct Resource implements IClone {
	owner arc.Arc[Lease]
}

pub fn resource(id u64, release fn (u64)) Resource { return Resource{arc.new(Lease{id, release})} }

pub fn (resource &Resource) id() u64 { return resource.owner.get().id }

pub interface Runtime {
mut:
	list_icon_themes() ![]ThemeMeta
	current_theme() !string
	set_global_icon_theme(name string) !
	match_strings(candidates &[]Candidate, query &string, case_sensitive bool, smart_case bool, limit int) ![]Match
	persist_theme(fs Resource, name string, appearance Appearance)
	telemetry_settings_changed(setting &string, value &string)
	emit_dismiss(selector_id u64)
	create_picker() !Resource
	focus_handle(picker &Resource) u64
	open_url(url &string)
	open_icon_theme_extensions()
}

pub struct Delegate {
	fs       Resource
	selector arc.Weak[Lease]
pub mut:
	themes              []ThemeMeta
	matches             []Match
	original_theme      string
	selection_completed bool
	selected_theme      ?string
	selected_index      int
}

pub fn new_delegate(selector &Resource, fs Resource, themes_filter ?[]string, mut runtime Runtime) !Delegate {
	original := runtime.current_theme()!
	registered := runtime.list_icon_themes()!
	mut themes := []ThemeMeta{}
	for ix in 0 .. registered.len {
		theme := &registered[ix]
		if filter := themes_filter {
			if theme.name !in filter { continue }
		}
		themes << theme.clone()
	}
	themes.sort_with_compare(fn (a &ThemeMeta, b &ThemeMeta) int {
		if a.appearance != b.appearance { return if a.appearance == .dark { -1 } else { 1 } }
		return compare_strings(a.name, b.name)
	})
	mut matches := []Match{}
	for ix in 0 .. themes.len { matches << Match{ candidate_id: 0, text: themes[ix].name.clone() } }
	mut delegate := Delegate{ fs: fs, selector: selector.owner.downgrade(), themes: themes, matches: matches, original_theme: original.clone() }
	delegate.select_if_matching(&original)
	return delegate
}

pub fn (mut delegate Delegate) show_selected_theme(mut runtime Runtime) !OptionalName {
	if delegate.selected_index < 0 || delegate.selected_index >= delegate.matches.len {
		return OptionalName{}
	}
	name := delegate.matches[delegate.selected_index].text.clone()
	set_icon_theme(name.clone(), mut runtime)!
	return OptionalName{name}
}

pub fn (mut delegate Delegate) select_if_matching(theme_name &string) {
	for ix in 0 .. delegate.matches.len {
		if delegate.matches[ix].text == *theme_name {
			delegate.selected_index = ix
			return
		}
	}
}

pub fn (mut delegate Delegate) revert_theme(mut runtime Runtime) ! {
	if !delegate.selection_completed {
		set_icon_theme(delegate.original_theme.clone(), mut runtime)!
		delegate.selection_completed = true
	}
}

pub fn set_icon_theme(name string, mut runtime Runtime) ! { runtime.set_global_icon_theme(name)! }

pub fn name() string { return 'icon theme selector' }

pub fn (delegate &Delegate) placeholder_text() string { return 'Select Icon Theme...' }

pub fn (delegate &Delegate) match_count() int { return delegate.matches.len }

pub fn (mut delegate Delegate) confirm(appearance Appearance, mut runtime Runtime) ! {
	delegate.selection_completed = true
	theme_name := runtime.current_theme()!
	setting := 'icon_theme'
	runtime.telemetry_settings_changed(&setting, &theme_name)
	runtime.persist_theme(delegate.fs.clone(), theme_name, appearance)
	if selector := delegate.selector.upgrade() { runtime.emit_dismiss(selector.get().id) }
}

pub fn (mut delegate Delegate) dismissed(mut runtime Runtime) ! {
	delegate.revert_theme(mut runtime)!
	if selector := delegate.selector.upgrade() { runtime.emit_dismiss(selector.get().id) }
}

pub fn (delegate &Delegate) selected_index() int { return delegate.selected_index }

pub fn (mut delegate Delegate) set_selected_index(index int, mut runtime Runtime) ! {
	delegate.selected_index = index
	shown := delegate.show_selected_theme(mut runtime)!
	delegate.selected_theme = shown.value
}

// The owned request can be submitted to the host's background executor. Its
// weak target never extends the selector lifetime, matching cx.spawn_in.
pub struct MatchTask {
	selector   arc.Weak[Lease]
	query      string
	candidates []Candidate
}

pub struct MatchUpdate {
	selector        arc.Weak[Lease]
	query_was_empty bool
	matches         []Match
}

pub fn (delegate &Delegate) update_matches(query string) MatchTask {
	mut candidates := []Candidate{}
	for ix in 0 .. delegate.themes.len {
		candidates << Candidate{ix, delegate.themes[ix].name.clone()}
	}
	return MatchTask{delegate.selector.clone(), query, candidates}
}

pub fn run_matches(task MatchTask, mut runtime Runtime) !MatchUpdate {
	mut matches := []Match{}
	is_empty := task.query.len == 0
	if is_empty {
		for ix in 0 .. task.candidates.len {
			matches << Match{ candidate_id: ix, text: task.candidates[ix].text.clone() }
		}
	} else {
		matches = runtime.match_strings(&task.candidates, &task.query, false, true, 100)!
	}
	return MatchUpdate{task.selector, is_empty, matches}
}

pub fn (mut delegate Delegate) apply_matches(update MatchUpdate, mut runtime Runtime) !bool {
	retained := update.selector.upgrade() or { return false }
	_ = retained.get().id
	delegate.matches = update.matches
	if update.query_was_empty && delegate.selected_theme == none {
		delegate.selected_index = int_min(delegate.selected_index, int_max(delegate.matches.len - 1, 0))
	} else if selected := selected_theme_copy(&delegate) {
		mut selected_index := 0
		for ix in 0 .. delegate.matches.len {
			if delegate.matches[ix].text == selected {
				selected_index = ix
				break
			}
		}
		delegate.selected_index = selected_index
	} else {
		delegate.selected_index = 0
	}
	// Preserve the previously selected theme when the filter yields no results.
	shown := delegate.show_selected_theme(mut runtime)!
	if theme := shown.value { delegate.selected_theme = theme }
	return true
}

pub struct ListItem {
pub:
	index       int
	inset       bool = true
	sparse      bool = true
	selected    bool
	text        string
	positions   []int
	check_icon  bool
	check_muted bool = true
}

pub fn (delegate &Delegate) render_match(index int, selected bool) ?ListItem {
	if index < 0 || index >= delegate.matches.len { return none }
	matched := &delegate.matches[index]
	return ListItem{ index: index, selected: selected, text: matched.text.clone(), positions: matched.positions.clone(), check_icon: matched.text == delegate.original_theme }
}

pub struct Footer {
pub:
	padding          int    = 2
	full_width       bool   = true
	justify_between  bool   = true
	gap              int    = 2
	top_border       int    = 1
	border_color     string = 'border_variant'
	docs_id          string = 'docs'
	docs_label       string = 'View Icon Theme Docs'
	docs_icon        string = 'ArrowUpRight'
	docs_icon_small  bool   = true
	docs_icon_muted  bool   = true
	extensions_id    string = 'more-icon-themes'
	extensions_label string = 'Install Icon Themes'
}

pub fn (delegate &Delegate) render_footer() Footer { return Footer{} }

pub fn open_docs(mut runtime Runtime) {
	url := 'https://zed.dev/docs/icon-themes'
	runtime.open_url(&url)
}

pub fn open_extensions(mut runtime Runtime) { runtime.open_icon_theme_extensions() }

pub struct IconThemeSelector {
	picker Resource
pub mut:
	delegate Delegate
}

pub fn new(delegate Delegate, mut runtime Runtime) !IconThemeSelector {
	return IconThemeSelector{runtime.create_picker()!, delegate}
}

pub fn (selector &IconThemeSelector) focus_handle(mut runtime Runtime) u64 {
	return runtime.focus_handle(&selector.picker)
}

pub fn (mut selector IconThemeSelector) on_before_dismiss(mut runtime Runtime) !bool {
	selector.delegate.revert_theme(mut runtime)!
	return true
}

pub struct Presentation {
pub:
	key_context string = 'IconThemeSelector'
	width_rems  f32    = 34
	vertical    bool   = true
	picker      Resource
}

pub fn (selector &IconThemeSelector) render() Presentation {
	return Presentation{ picker: selector.picker.clone() }
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }

pub struct OptionalName {
pub:
	value ?string
}

fn selected_theme_copy(delegate &Delegate) ?string {
	if selected := delegate.selected_theme { return selected.clone() }
	return none
}
