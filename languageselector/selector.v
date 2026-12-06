// SPDX-License-Identifier: GPL-3.0-or-later
module languageselector

import sync.arc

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

pub struct Buffer {
pub:
	native Resource
}

pub struct Project {
pub:
	native Resource
}

pub struct Registry {
pub:
	native Resource
}

pub struct SelectorToken {
pub:
	native Resource
}

pub struct Matcher implements IClone {
pub:
	path_suffixes []string
}

pub struct LanguageInfo implements IClone {
pub:
	name    string
	hidden  bool
	matcher Matcher
}

pub struct Language implements IClone {
pub:
	info   LanguageInfo
	native Resource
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
	positions    []int
	score        f64
}

pub struct Icon implements IClone {
pub:
	path  string
	muted bool = true
}

pub struct LabelData {
pub:
	label string
	icon  ?Icon
}

pub struct MatchView {
pub:
	id        int
	selected  bool
	inset     bool = true
	sparse    bool = true
	label     string
	positions []int
	icon      ?Icon
}

pub struct RenderPlan {
pub:
	vertical    bool   = true
	key_context string = 'LanguageSelector'
	picker      Resource
}

pub interface Runtime {
mut:
	observe_workspaces() !
	register_toggle() !
	create_selector_token() !Resource
	create_picker() !Resource
	picker_focus(picker &Resource) !Resource
	language_names(registry &Registry) ![]string
	available_language(registry &Registry, name &string) ?LanguageInfo
	buffer_language(buffer &Buffer) ?LanguageInfo
	file_icons_enabled() bool
	icon_for_extension(extension &string) ?string
	match_strings(candidates &[]Candidate, query &string, smart_case bool, match_paths bool, limit int) ![]StringMatch
	load_language(registry &Registry, name &string) !Language
	set_language(project &Project, buffer &Buffer, language Language) !
	dismiss(selector &SelectorToken)
	select_picker_index(index int)
	notify()
}

pub fn init(mut runtime Runtime) ! { runtime.observe_workspaces()! }

pub fn register(mut runtime Runtime) ! { runtime.register_toggle()! }

pub struct Workspace {
pub:
	registry         arc.Arc[Registry]
	project          arc.Arc[Project]
	active_buffer    ?arc.Arc[Buffer]
	active_is_editor bool
	selector_open    bool
}

pub enum ToggleKind {
	unchanged
	opened
	closed
}

pub struct ToggleResult {
pub:
	kind     ToggleKind
	selector ?LanguageSelector
}

fn active_buffer(workspace &Workspace) ?arc.Arc[Buffer] { return workspace.active_buffer?.clone() }

pub fn toggle(workspace &Workspace, mut runtime Runtime) !ToggleResult {
	if !workspace.active_is_editor { return ToggleResult{} }
	buffer := active_buffer(workspace) or { return ToggleResult{} }
	if workspace.selector_open { return ToggleResult{ kind: .closed } }
	selector := new(buffer, workspace.project.clone(), workspace.registry.clone(), mut runtime)!
	return ToggleResult{ kind: .opened, selector: selector }
}

pub struct LanguageSelector implements Drop {
	token  arc.Arc[SelectorToken]
	picker Resource
pub mut:
	delegate Delegate
}

pub fn (mut selector LanguageSelector) drop() {
	selector.token.drop()
	selector.picker.native.drop()
	selector.delegate.drop()
}

struct ConstructorOwner implements Drop {
	buffer   arc.Arc[Buffer]
	project  arc.Arc[Project]
	registry arc.Arc[Registry]
}

fn (mut owner ConstructorOwner) drop() {
	owner.buffer.drop()
	owner.project.drop()
	owner.registry.drop()
}

pub fn new(buffer arc.Arc[Buffer], project arc.Arc[Project], registry arc.Arc[Registry], mut runtime Runtime) !LanguageSelector {
	mut owner := ConstructorOwner{buffer, project, registry}
	defer { owner.drop() }
	mut token := arc.new(SelectorToken{runtime.create_selector_token()!})
	defer { token.drop() }
	current := runtime.buffer_language(owner.buffer.get())
	current_name := if language := current { ?string(language.name.clone()) } else { ?string(none) }
	mut delegate := new_delegate(token.downgrade(), owner.buffer.clone(), owner.project.clone(), owner.registry.clone(), current_name, mut runtime)!
	picker := runtime.create_picker() or {
		delegate.drop()
		return err
	}
	return LanguageSelector{token.clone(), picker, delegate}
}

pub fn (selector &LanguageSelector) render() RenderPlan {
	return RenderPlan{ picker: selector.picker.clone() }
}

pub fn (selector &LanguageSelector) focus_handle(mut runtime Runtime) !Resource {
	return runtime.picker_focus(&selector.picker)
}

pub struct Delegate implements Drop {
	selector arc.Weak[SelectorToken]
	buffer   arc.Arc[Buffer]
	project  arc.Arc[Project]
	registry arc.Arc[Registry]
mut:
	candidates                       []Candidate
	matches                          []StringMatch
	selected                         int
	current_language_candidate_index ?int
}

pub fn (mut delegate Delegate) drop() {
	delegate.selector.drop()
	delegate.buffer.drop()
	delegate.project.drop()
	delegate.registry.drop()
	unsafe {
		delegate.candidates.free()
		delegate.matches.free()
	}
}

pub fn new_delegate(selector arc.Weak[SelectorToken], buffer arc.Arc[Buffer], project arc.Arc[Project], registry arc.Arc[Registry], current ?string, mut runtime Runtime) !Delegate {
	mut owner := Delegate{ selector: selector, buffer: buffer, project: project, registry: registry }
	names := runtime.language_names(owner.registry.get()) or {
		owner.drop()
		return err
	}
	for name in names {
		if available := runtime.available_language(owner.registry.get(), &name) {
			if !available.hidden {
				owner.candidates << Candidate{owner.candidates.len, name.clone()}
			}
		}
	}
	if name := current {
		for index in 0 .. owner.candidates.len {
			if owner.candidates[index].text == name {
				owner.current_language_candidate_index = index
				owner.selected = index
				break
			}
		}
	}
	return owner
}

pub fn (delegate &Delegate) language_icon(matcher &Matcher, mut runtime Runtime) ?Icon {
	for extension in matcher.path_suffixes {
		if path := runtime.icon_for_extension(&extension) { return Icon{ path: path } }
	}
	return none
}

pub fn (delegate &Delegate) language_data_for_match(matched &StringMatch, mut runtime Runtime) LabelData {
	language := runtime.buffer_language(delegate.buffer.get())
	need_icon := runtime.file_icons_enabled()
	if current := language {
		if current.name == matched.text {
			return LabelData{
				label: matched.text + ' (current)'
				icon:  if need_icon {
					delegate.language_icon(&current.matcher, mut runtime)
				} else {
					none
				}
			}
		}
	}
	mut icon := ?Icon(none)
	if need_icon {
		if available := runtime.available_language(delegate.registry.get(), &matched.text) {
			icon = delegate.language_icon(&available.matcher, mut runtime)
		}
	}
	return LabelData{ label: matched.text.clone(), icon: icon }
}

pub fn name() string { return 'language selector' }

pub fn placeholder_text() string { return 'Select a language…'.to_owned() }

pub fn (delegate &Delegate) match_count() int { return delegate.matches.len }

pub fn (delegate &Delegate) selected_index() int { return delegate.selected }

pub fn (mut delegate Delegate) set_selected_index(index int) { delegate.selected = index }

pub fn (delegate &Delegate) dismissed(mut runtime Runtime) {
	if mut selector := delegate.selector.upgrade() {
		defer { selector.drop() }
		runtime.dismiss(selector.get())
	}
}

pub struct ConfirmTask implements Drop {
	registry      arc.Arc[Registry]
	project       arc.Weak[Project]
	buffer        arc.Weak[Buffer]
	language_name string
}

pub fn (mut task ConfirmTask) drop() {
	task.registry.drop()
	task.project.drop()
	task.buffer.drop()
	unsafe { task.language_name.free() }
}

pub fn (delegate &Delegate) confirm(mut runtime Runtime) ?ConfirmTask {
	defer { delegate.dismissed(mut runtime) }
	if delegate.selected < 0 || delegate.selected >= delegate.matches.len { return none }
	matched := &delegate.matches[delegate.selected]
	if matched.candidate_id < 0 || matched.candidate_id >= delegate.candidates.len { return none }
	return ConfirmTask{delegate.registry.clone(), delegate.project.downgrade(), delegate.buffer.downgrade(), delegate.candidates[matched.candidate_id].text.clone()}
}

pub fn (work ConfirmTask) execute(mut runtime Runtime) ! {
	mut task := work
	defer { task.drop() }
	language := runtime.load_language(task.registry.get(), &task.language_name)!
	defer { drop_owned(language) }
	mut project := task.project.upgrade() or { return error('project was dropped') }
	defer { project.drop() }
	mut buffer := task.buffer.upgrade() or { return error('buffer was dropped') }
	defer { buffer.drop() }
	runtime.set_language(project.get(), buffer.get(), language.clone())!
}

pub struct MatchTask implements Drop {
	selector   arc.Weak[SelectorToken]
	query      string
	candidates []Candidate
}

pub fn (mut task MatchTask) drop() {
	task.selector.drop()
	unsafe {
		task.query.free()
		task.candidates.free()
	}
}

pub fn (delegate &Delegate) update_matches(query string) MatchTask {
	return MatchTask{delegate.selector.clone(), query, delegate.candidates.clone()}
}

pub fn (work MatchTask) apply(mut delegate Delegate, mut runtime Runtime) ! {
	mut task := work
	defer { task.drop() }
	query_empty := task.query.len == 0
	mut matches := []StringMatch{}
	if query_empty {
		for i in 0 .. task.candidates.len {
			matches << StringMatch{ candidate_id: i, text: task.candidates[i].text.clone() }
		}
	} else {
		matches = runtime.match_strings(&task.candidates, &task.query, false, true, 100)!
	}
	mut selector := task.selector.upgrade() or { return error('language selector was dropped') }
	defer { selector.drop() }
	if matches.len == 0 {
		delegate.matches = matches
		delegate.selected = 0
		runtime.notify()
		return
	}
	mut selected := 0
	if query_empty {
		if current := delegate.current_language_candidate_index {
			for i in 0 .. matches.len {
				if matches[i].candidate_id == current {
					selected = i
					break
				}
			}
		}
	}
	delegate.matches = matches
	delegate.set_selected_index(selected)
	runtime.select_picker_index(selected)
	runtime.notify()
}

pub fn (delegate &Delegate) render_match(index int, selected bool, mut runtime Runtime) ?MatchView {
	if index < 0 || index >= delegate.matches.len { return none }
	matched := &delegate.matches[index]
	data := delegate.language_data_for_match(matched, mut runtime)
	return MatchView{ id: index, selected: selected, label: data.label, positions: matched.positions.clone(), icon: data.icon }
}
