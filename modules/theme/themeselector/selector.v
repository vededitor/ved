// SPDX-License-Identifier: GPL-3.0-or-later
module themeselector

import sync.arc
import modules.search.fuzzymatcher

// Reloads all themes from disk. The native action registry supplies its handler.
pub struct Reload {}

pub enum Appearance {
	dark
	light
}

pub enum AppearanceMode {
	system
	dark
	light
}

pub enum SelectionKind {
	static_
	dynamic
}

pub struct ThemeSelection implements IClone {
pub:
	kind  SelectionKind
	name  string
	mode  AppearanceMode
	light string
	dark  string
}

pub struct ThemeSettings implements IClone {
pub:
	theme ThemeSelection
}

pub struct Theme {
pub:
	name       string
	appearance Appearance
}

pub struct ThemeMeta implements IClone {
pub:
	name       string
	appearance Appearance
}

pub struct StringMatch {
pub:
	candidate_id int
	score        f64
	positions    []int
	text         string
}

pub struct SaveRequest {
pub:
	theme_name        string
	appearance        Appearance
	system_appearance Appearance
}

pub struct FileSystem implements Owned, Drop {
pub:
	id      u64
	write   fn (u64, SaveRequest) ! = missing_write
	release fn (u64)                = fn (_ u64) {}
}

fn missing_write(_ u64, request SaveRequest) ! {
	return error('settings file writer adapter unavailable for ${request.theme_name}')
}

pub fn (mut filesystem FileSystem) drop() { filesystem.release(filesystem.id) }

// update_settings_file owns an Arc clone until its asynchronous write completes.
// The native executor moves this task to its worker; the deterministic adapter
// may drain the same tasks synchronously without changing their ownership.
pub struct SaveTask implements Owned {
	filesystem arc.Arc[FileSystem]
	request    SaveRequest
}

pub fn (task SaveTask) run() ! {
	write_settings(task.filesystem, task.request)!
}

fn write_settings(filesystem arc.Arc[FileSystem], request SaveRequest) ! {
	filesystem.get().write(filesystem.get().id, request)!
}

pub struct SelectorToken {
pub:
	id u64
}

pub struct TelemetryEvent {
pub:
	name    string = 'Settings Changed'
	setting string = 'theme'
	value   string
}

pub struct Toggle implements IClone {
pub:
	themes_filter ?[]string
}

pub enum ModalKind {
	theme
	icon_theme
}

// The workspace adapter consumes this request when toggling its modal. The
// filesystem and optional filter stay owned until the modal is constructed.
pub struct ModalRequest implements Owned {
pub:
	kind             ModalKind
	ensure_workspace bool = true
	filesystem       arc.Arc[FileSystem]
	themes_filter    ?[]string
}

pub fn (request ModalRequest) build_theme_selector(owner arc.Arc[SelectorToken], original_theme arc.Arc[Theme], runtime &Runtime) !ThemeSelector {
	if request.kind != .theme {
		return error('icon theme selector requires its external module adapter')
	}
	delegate := new_delegate(owner.downgrade(), request.filesystem, request.themes_filter, original_theme, runtime)
	return new_selector(delegate, owner)
}

pub struct Runtime {
pub mut:
	settings           ThemeSettings
	system_appearance  Appearance
	registry           []arc.Arc[Theme]
	logs               []string
	telemetry_values   []string
	telemetry_events   []TelemetryEvent
	dismiss_events     []u64
	registered_actions []string
	modal_toggles      []string
	modal_requests     []ModalRequest
	pending_saves      []SaveTask
}

pub fn (mut runtime Runtime) take_save() ?SaveTask {
	if runtime.pending_saves.len == 0 { return none }
	return runtime.pending_saves.pop_left()
}

pub fn (mut runtime Runtime) run_pending_saves() {
	for runtime.pending_saves.len > 0 {
		task := runtime.pending_saves.pop_left()
		task.run() or { runtime.logs << err.msg() }
	}
}

pub fn (runtime &Runtime) get_theme(name &string) !arc.Arc[Theme] {
	for i in 0 .. runtime.registry.len {
		if runtime.registry[i].get().name == *name { return runtime.registry[i].clone() }
	}
	return error('theme not found: ${name}')
}

pub fn init(mut runtime Runtime) {
	runtime.registered_actions << ['theme_selector::Toggle', 'icon_theme_selector::Toggle']
}

pub fn toggle_theme_selector(toggle &Toggle, filesystem &arc.Arc[FileSystem], mut runtime Runtime) {
	action := toggle.clone()
	runtime.modal_toggles << 'theme_selector'
	runtime.modal_requests << ModalRequest{ kind: .theme, filesystem: filesystem.clone(), themes_filter: action.themes_filter }
}

pub fn toggle_icon_theme_selector(toggle &Toggle, filesystem &arc.Arc[FileSystem], mut runtime Runtime) {
	action := toggle.clone()
	runtime.modal_toggles << 'icon_theme_selector'
	runtime.modal_requests << ModalRequest{ kind: .icon_theme, filesystem: filesystem.clone(), themes_filter: action.themes_filter }
}

pub fn dispatch_toggle(action_name &string, toggle &Toggle, filesystem &arc.Arc[FileSystem], mut runtime Runtime) ! {
	if *action_name !in runtime.registered_actions {
		return error('theme action is not registered')
	}
	if *action_name == 'theme_selector::Toggle' {
		toggle_theme_selector(toggle, filesystem, mut runtime)
	} else if *action_name == 'icon_theme_selector::Toggle' {
		toggle_icon_theme_selector(toggle, filesystem, mut runtime)
	} else {
		return error('unknown theme action')
	}
}

pub struct ThemeSelector {
pub:
	owner arc.Arc[SelectorToken]
pub mut:
	delegate ThemeSelectorDelegate
}

pub fn new_selector(delegate ThemeSelectorDelegate, owner arc.Arc[SelectorToken]) ThemeSelector {
	return ThemeSelector{ owner: owner, delegate: delegate }
}

pub fn (mut selector ThemeSelector) on_before_dismiss(mut runtime Runtime) bool {
	selector.delegate.revert_theme(mut runtime)
	return true
}

pub fn (selector &ThemeSelector) focus_handle() u64 { return selector.owner.get().id }

pub struct SelectorView {
pub:
	key_context  string
	width_rems   f32
	picker_id    u64
	uniform_list bool = true
}

pub fn (selector &ThemeSelector) render() SelectorView {
	return SelectorView{ key_context: 'ThemeSelector', width_rems: 34, picker_id: selector.owner.get().id }
}

pub struct ThemeSelectorDelegate implements Owned {
mut:
	filesystem                 arc.Arc[FileSystem]
	themes                     []ThemeMeta
	matches                    []StringMatch
	original_theme_settings    ThemeSettings
	original_system_appearance Appearance
	original_theme_id          ?int
	new_theme                  arc.Arc[Theme]
	selection_completed        bool
	selected_theme             ?arc.Arc[Theme]
	selected_index_value       int
	selector                   arc.Weak[SelectorToken]
}

pub fn new_delegate(selector arc.Weak[SelectorToken], filesystem arc.Arc[FileSystem], themes_filter ?[]string, original_theme arc.Arc[Theme], runtime &Runtime) ThemeSelectorDelegate {
	mut themes := []ThemeMeta{}
	for i in 0 .. runtime.registry.len {
		theme := runtime.registry[i].get()
		mut include := true
		if filter := themes_filter { include = theme.name in filter }
		if include { themes << ThemeMeta{ name: theme.name.clone(), appearance: theme.appearance } }
	}
	// Sort by dark vs light, then by name.
	themes.sort_with_compare(fn (a &ThemeMeta, b &ThemeMeta) int {
		if a.appearance != b.appearance { return if a.appearance == .dark { -1 } else { 1 } }
		return if a.name < b.name {
			-1
		} else if a.name > b.name {
			1
		} else {
			0
		}
	})
	mut original_id := ?int(none)
	mut matches := []StringMatch{}
	for i in 0 .. themes.len {
		if themes[i].name == original_theme.get().name { original_id = i }
		matches << StringMatch{ candidate_id: i, text: themes[i].name.clone() }
	}
	// The current theme is likely in this list, so default to first showing that.
	selected := original_id or { 0 }
	return ThemeSelectorDelegate{ filesystem: filesystem, themes: themes, matches: matches, original_theme_settings: runtime.settings.clone(), original_system_appearance: runtime.system_appearance, original_theme_id: original_id, new_theme: original_theme, selected_index_value: selected, selector: selector }
}

pub fn (delegate &ThemeSelectorDelegate) is_original_theme(index int) bool {
	if index < 0 || index >= delegate.matches.len { return false }
	id := delegate.original_theme_id or { return false }
	return delegate.matches[index].candidate_id == id
}

pub fn (mut delegate ThemeSelectorDelegate) show_selected_theme(mut runtime Runtime) ?arc.Arc[Theme] {
	index := delegate.selected_index_value
	if index < 0 || index >= delegate.matches.len { return none }
	name := delegate.matches[index].text.clone()
	theme := runtime.get_theme(&name) or {
		runtime.logs << 'error loading theme ${name}: ${err.msg()}'
		return none
	}
	delegate.set_theme(theme.clone(), mut runtime)
	return theme
}

pub fn (mut delegate ThemeSelectorDelegate) revert_theme(mut runtime Runtime) {
	if !delegate.selection_completed {
		runtime.settings = delegate.original_theme_settings.clone()
		delegate.selection_completed = true
	}
}

pub fn (mut delegate ThemeSelectorDelegate) set_theme(theme arc.Arc[Theme], mut runtime Runtime) {
	// Update the global (in-memory) theme settings.
	override_global_theme(mut runtime, theme.get(), &delegate.original_theme_settings.theme, delegate.original_system_appearance)
	delegate.new_theme = theme
}

pub fn override_global_theme(mut runtime Runtime, new_theme &Theme, original_theme &ThemeSelection, system_appearance Appearance) {
	mut current := runtime.settings.clone()
	if original_theme.kind == .static_ && current.theme.kind == .static_ {
		// Override the currently selected static theme.
		current = ThemeSettings{ theme: ThemeSelection{ kind: .static_, name: new_theme.name.clone() } }
	} else if original_theme.kind == .dynamic && current.theme.kind == .dynamic {
		// If the current theme selection is dynamic, then only override the global setting for the
		// specific mode (light or dark).
		mode := update_mode_if_new_appearance_is_different_from_system(original_theme.mode, system_appearance, new_theme.appearance)
		current = ThemeSettings{ theme: retain_original_opposing_theme(new_theme.appearance == .light, mode, new_theme.name.clone(), &original_theme.light, &original_theme.dark) }
	} else {
		// The theme selection mode changed while selecting new themes (someone edited the settings
		// file on disk while we had the dialogue open), so don't do anything.
		return
	}
	runtime.settings = current
}

pub fn update_mode_if_new_appearance_is_different_from_system(original AppearanceMode, system Appearance, new Appearance) AppearanceMode {
	if original == .system && system == new { return .system }
	return if new == .light { .light } else { .dark }
}

pub fn retain_original_opposing_theme(is_light bool, mode AppearanceMode, name string, original_light &string, original_dark &string) ThemeSelection {
	if is_light {
		return ThemeSelection{ kind: .dynamic, mode: mode, light: name, dark: original_dark.clone() }
	}
	return ThemeSelection{ kind: .dynamic, mode: mode, light: original_light.clone(), dark: name }
}

pub fn name() string { return 'theme selector' }

pub fn (delegate &ThemeSelectorDelegate) placeholder_text() string { return 'Select Theme...' }

pub fn (delegate &ThemeSelectorDelegate) match_count() int { return delegate.matches.len }

pub fn (mut delegate ThemeSelectorDelegate) confirm(mut runtime Runtime) {
	delegate.selection_completed = true
	theme := delegate.new_theme.get()
	runtime.telemetry_values << theme.name.clone()
	runtime.telemetry_events << TelemetryEvent{ value: theme.name.clone() }
	runtime.pending_saves << SaveTask{ filesystem: delegate.filesystem.clone(), request: SaveRequest{ theme_name: theme.name.clone(), appearance: theme.appearance, system_appearance: runtime.system_appearance } }
	if selector := delegate.selector.upgrade() { emit_dismiss_event(selector, mut runtime) }
}

pub fn (mut delegate ThemeSelectorDelegate) dismissed(mut runtime Runtime) {
	delegate.revert_theme(mut runtime)
	if selector := delegate.selector.upgrade() { emit_dismiss_event(selector, mut runtime) }
}

fn emit_dismiss_event(selector arc.Arc[SelectorToken], mut runtime Runtime) {
	runtime.dismiss_events << selector.get().id
}

pub fn (delegate &ThemeSelectorDelegate) selected_index() int {
	return delegate.selected_index_value
}

pub fn (mut delegate ThemeSelectorDelegate) set_selected_index(index int, mut runtime Runtime) {
	delegate.selected_index_value = index
	delegate.selected_theme = delegate.show_selected_theme(mut runtime)
}

pub struct MatchTask implements Owned {
	query      string
	candidates []fuzzymatcher.StringCandidate
}

pub struct MatchResult {
	query   string
	matches []StringMatch
}

pub fn (delegate &ThemeSelectorDelegate) update_matches(query string) MatchTask {
	mut candidates := []fuzzymatcher.StringCandidate{}
	for i in 0 .. delegate.themes.len {
		candidates << fuzzymatcher.string_candidate(i, delegate.themes[i].name.clone())
	}
	return MatchTask{ query: query, candidates: candidates }
}

fn build_match(candidate &fuzzymatcher.StringCandidate, score f64, positions &[]int) StringMatch {
	return StringMatch{ candidate_id: candidate.id, score: score, positions: positions.clone(), text: candidate.text.clone() }
}

pub fn (task MatchTask) run() MatchResult {
	mut matches := []StringMatch{}
	if task.query.len == 0 {
		for i in 0 .. task.candidates.len {
			matches << StringMatch{ candidate_id: i, text: task.candidates[i].text.clone() }
		}
	} else {
		mut matcher := fuzzymatcher.from_query(&task.query, false, true)
		cancel := arc.new_atomic(false)
		matcher.match_candidates[fuzzymatcher.StringCandidate, StringMatch](&[]rune{}, &[]rune{}, &task.candidates, mut matches, &cancel, build_match)
		matches.sort_with_compare(fn (a &StringMatch, b &StringMatch) int {
			return if a.score > b.score {
				-1
			} else if a.score < b.score {
				1
			} else if a.candidate_id < b.candidate_id {
				-1
			} else if a.candidate_id > b.candidate_id {
				1
			} else {
				0
			}
		})
		if matches.len > 100 { matches = matches[..100].clone() }
	}
	return MatchResult{ query: task.query, matches: matches }
}

pub fn (mut delegate ThemeSelectorDelegate) apply_matches(result MatchResult, mut runtime Runtime) {
	delegate.matches = result.matches
	if result.query.len == 0 && delegate.selected_theme == none {
		last := if delegate.matches.len > 0 { delegate.matches.len - 1 } else { 0 }
		if delegate.selected_index_value > last { delegate.selected_index_value = last }
	} else if delegate.selected_theme != none {
		selected := delegate.selected_theme.clone()
		delegate.selected_index_value = 0
		for i in 0 .. delegate.matches.len {
			if delegate.matches[i].text == selected.get().name {
				delegate.selected_index_value = i
				break
			}
		}
	} else {
		delegate.selected_index_value = 0
	}
	// Preserve the previously selected theme when the filter yields no results.
	if theme := delegate.show_selected_theme(mut runtime) { delegate.selected_theme = theme }
}

pub struct MatchView {
pub:
	id             int
	selected       bool
	text           string
	positions      []int
	original_check bool
	inset          bool = true
	sparse         bool = true
}

pub fn (delegate &ThemeSelectorDelegate) render_match(index int, selected bool) ?MatchView {
	if index < 0 || index >= delegate.matches.len { return none }
	return MatchView{ id: index, selected: selected, text: delegate.matches[index].text.clone(), positions: delegate.matches[index].positions.clone(), original_check: delegate.is_original_theme(index) }
}

pub struct Footer {
pub:
	docs_label         string
	docs_url           string
	install_label      string
	extension_category string
	docs_button_id     string = 'docs'
	install_button_id  string = 'more-themes'
	docs_icon          string = 'ArrowUpRight'
	docs_icon_size     string = 'Small'
	docs_icon_color    string = 'Muted'
	padding_rems       f32    = 0.5
	gap_rems           f32    = 0.5
	full_width         bool   = true
	justify_between    bool   = true
	border_top_px      f32    = 1
	border_color       string = 'border_variant'
}

pub struct ExtensionsAction {
pub:
	category_filter ?string
	id              ?string
}

pub interface FooterHost {
mut:
	open_url(url &string)
	dispatch_extensions(action ExtensionsAction)
}

pub fn (footer &Footer) open_docs(mut host FooterHost) {
	host.open_url(&footer.docs_url)
}

pub fn (footer &Footer) install_themes(mut host FooterHost) {
	host.dispatch_extensions(ExtensionsAction{ category_filter: footer.extension_category.clone() })
}

pub fn (delegate &ThemeSelectorDelegate) render_footer() ?Footer {
	return Footer{ docs_label: 'View Theme Docs', docs_url: 'https://zed.dev/docs/themes', install_label: 'Install Themes', extension_category: 'Themes' }
}
