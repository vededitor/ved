// vtest vflags: -ownership
module iconthemeselector

fn release(_ u64) {}

struct Host {
mut:
	current    string = 'Dark B'
	persisted  string
	dismissed  int
	sets       []string
	filtered   []Match
	seen_limit int
}

fn (mut host Host) list_icon_themes() ![]ThemeMeta {
	return [ThemeMeta{'Light A', .light}, ThemeMeta{'Dark B', .dark}, ThemeMeta{'Dark A', .dark}]
}

fn (mut host Host) current_theme() !string { return host.current.clone() }

fn (mut host Host) set_global_icon_theme(value string) ! {
	host.sets << value.clone()
	host.current = value
}

fn (mut host Host) match_strings(candidates &[]Candidate, query &string, case_sensitive bool, smart_case bool, limit int) ![]Match {
	assert !case_sensitive && smart_case && *query == 'search'
	assert candidates.len == 3
	host.seen_limit = limit
	return host.filtered.clone()
}

fn (mut host Host) persist_theme(fs Resource, value string, appearance Appearance) {
	assert fs.id() == 2
	host.persisted = value
}

fn (mut host Host) telemetry_settings_changed(setting &string, value &string) {
	assert *setting == 'icon_theme' && *value == host.current
}

fn (mut host Host) emit_dismiss(id u64) {
	assert id == 1
	host.dismissed++
}

fn (mut host Host) create_picker() !Resource { return resource(3, release) }

fn (mut host Host) focus_handle(picker &Resource) u64 { return picker.id() }

fn (mut host Host) open_url(url &string) {
	assert *url == 'https://zed.dev/docs/icon-themes'
}

fn (mut host Host) open_icon_theme_extensions() {}

fn test_sort_original_preview_and_revert_are_stable() {
	mut host := Host{}
	owner := resource(1, release)
	mut delegate := new_delegate(&owner, resource(2, release), none, mut host)!
	assert delegate.themes[0].name == 'Dark A' && delegate.themes[1].name == 'Dark B'
	assert delegate.selected_index() == 1
	assert delegate.render_match(1, true)?.check_icon
	delegate.set_selected_index(2, mut host)!
	assert host.current == 'Light A'
	delegate.revert_theme(mut host)!
	delegate.revert_theme(mut host)!
	assert host.current == 'Dark B' && host.sets.len == 2
}

fn test_empty_filter_preserves_preview_and_empty_query_restores_selection() {
	mut host := Host{}
	owner := resource(1, release)
	mut delegate := new_delegate(&owner, resource(2, release), none, mut host)!
	delegate.set_selected_index(0, mut host)!
	assert delegate.apply_matches(run_matches(delegate.update_matches('search'), mut host)!, mut host)!
	assert delegate.match_count() == 0 && delegate.selected_theme? == 'Dark A'
	assert host.current == 'Dark A' && host.seen_limit == 100
	assert delegate.apply_matches(run_matches(delegate.update_matches(''), mut host)!, mut host)!
	assert delegate.match_count() == 3 && delegate.selected_index() == 0
}

fn test_confirm_keeps_preview_and_dismiss_does_not_revert() {
	mut host := Host{}
	owner := resource(1, release)
	mut delegate := new_delegate(&owner, resource(2, release), ['Light A'], mut host)!
	assert delegate.match_count() == 1
	delegate.set_selected_index(0, mut host)!
	delegate.confirm(.light, mut host)!
	delegate.dismissed(mut host)!
	assert host.current == 'Light A' && host.persisted == 'Light A' && host.dismissed == 2
	assert delegate.render_footer().docs_label == 'View Icon Theme Docs'
}
