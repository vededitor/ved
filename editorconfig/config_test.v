// vtest vflags: -ownership -enable-globals
module editorconfig

import sync.arc

__global config_releases int
fn release_config(_ u64) { config_releases++ }
struct TestHost { mut: notifications int breadcrumbs int fonts int font_map u64 width_map u64 inlays int minimaps int tab_updates int globals EditorSettings width_changed bool indent_changed bool }
fn (mut host TestHost) create_style() !EditorStyle { return EditorStyle{font: 'mono'.to_owned(), font_size: 12} }
fn (mut host TestHost) settings() EditorSettings { return host.globals }
fn (mut host TestHost) override_settings(settings EditorSettings) { host.globals = settings }
fn (mut host TestHost) language_settings() LanguageSettings { return LanguageSettings{soft_wrap: .bounded, preferred_line_length: 80, show_wrap_guides: true, wrap_guides: [100, 120], soft_wrap_indent: 4, indent_guides: true} }
fn (mut host TestHost) notify() { host.notifications++ }
fn (mut host TestHost) breadcrumbs_changed() { host.breadcrumbs++ }
fn (mut host TestHost) set_font(id u64, _ &string, _ f32) !bool { host.fonts++; host.font_map = id; return true }
fn (mut host TestHost) set_wrap_width(id u64, _ ?f32) !bool { host.width_map = id; return host.width_changed }
fn (mut host TestHost) set_soft_wrap_indent(_ u64, _ int) !bool { return host.indent_changed }
fn (mut host TestHost) inlay_hint_visibility_changed() { host.inlays++ }
fn (mut host TestHost) create_minimap_with_show_override() !arc.Arc[NativeResource] { host.minimaps++; return resource(1, release_config) }
fn (mut host TestHost) update_tab_bar_setting(_ bool) ! { host.tab_updates++ }
fn callback_config(_ &NativeResource, _ Point) {}

fn test_wrap_modes_guides_and_overrides() {
	mut host := TestHost{}
	mut editor := Editor{}
	guides := editor.wrap_guides(mut host)
	assert guides == [WrapGuide{column: 80, primary: true}, WrapGuide{column: 100}, WrapGuide{column: 120}]
	editor.toggle_soft_wrap(mut host)
	assert editor.soft_wrap_mode(mut host).kind == .none
	editor.toggle_soft_wrap(mut host)
	assert editor.soft_wrap_mode(mut host).kind == .bounded
	editor.set_show_wrap_guides(false, mut host)
	assert editor.wrap_guides(mut host).len == 0
	editor.toggle_indent_guides(mut host)
	assert (editor.should_show_indent_guides() or { panic("missing override") }) == false
}
fn test_style_and_wrap_width_choose_placeholder_without_minimap_side_effects() {
	mut host := TestHost{indent_changed: true}
	mut editor := Editor{is_empty: true, display_map: 4, placeholder_display_map: 9}
	editor.set_style(EditorStyle{font: 'mono'.to_owned()}, mut host) or { panic(err) }
	assert host.font_map == 9 && host.inlays == 1
	assert editor.set_wrap_width(72, mut host) or { panic(err) }
	assert host.width_map == 9 && host.notifications == 0
	editor.is_minimap = true
	editor.set_style(EditorStyle{font: 'mini'.to_owned()}, mut host) or { panic(err) }
	assert host.fonts == 1
	assert editor.style(mut host)!.font == 'mini'
}
fn test_global_relative_breadcrumb_and_tab_settings() {
	mut host := TestHost{globals: EditorSettings{line_numbers: true, relative_line_numbers: .wrapped, tab_bar: true}}
	mut editor := Editor{breadcrumbs_visibility: BreadcrumbsVisibility{setting_configuration: false}}
	assert editor.line_numbers_enabled(mut host)
	editor.toggle_line_numbers(mut host)
	assert !editor.line_numbers_enabled(mut host)
	editor.set_relative_line_number(true, mut host)
	assert editor.relative_line_numbers(mut host) == .wrapped
	editor.toggle_relative_line_numbers(mut host)
	assert editor.relative_line_numbers(mut host) == .disabled
	editor.toggle_breadcrumb(mut host)
	assert editor.breadcrumbs_visible() && host.breadcrumbs == 1
	editor.toggle_tab_bar(mut host) or { panic(err) }
	assert host.tab_updates == 0
	editor.has_workspace = true
	editor.toggle_tab_bar(mut host) or { panic(err) }
	assert host.tab_updates == 1
}
fn test_pending_tasks_and_callback_replacement_release_owners() {
	config_releases = 0
	mut host := TestHost{}
	mut editor := Editor{pending_refresh: [resource(1, release_config)], markers: [1, 2]}
	editor.set_allow_git_diff_scrollbar_markers(false, mut host)
	assert editor.marker_state_dirty && editor.markers.len == 0 && editor.pending_refresh.len == 0
	assert config_releases == 1
	editor.set_on_local_selections_changed([SelectionCallback{owner: resource(2, release_config), invoke: callback_config}])
	editor.set_on_local_selections_changed([])
	assert config_releases == 2
}
