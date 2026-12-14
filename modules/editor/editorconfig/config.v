// SPDX-License-Identifier: GPL-3.0-or-later
// crates/editor/src/config.rs at 1ee5d079e0c70319134f3579db345be210b808bb, rank 823.
module editorconfig

import sync.arc

pub enum WrapSetting { prefer_line none editor_width bounded }
pub enum WrapKind { none editor_width bounded git_diff }
pub struct SoftWrap { pub: kind WrapKind width int }
pub enum RelativeLineNumbers { disabled enabled wrapped }
pub struct MinimapVisibility { pub: enabled bool setting_configuration bool toggle_override bool }
pub fn (value MinimapVisibility) visible() bool { return value.enabled && value.setting_configuration != value.toggle_override }
pub fn (value MinimapVisibility) hidden() MinimapVisibility { return if value.enabled { MinimapVisibility{enabled: true, setting_configuration: value.setting_configuration, toggle_override: value.setting_configuration} } else { value } }
pub struct BreadcrumbsVisibility { pub: setting_configuration bool toggle_override bool }
pub fn (value BreadcrumbsVisibility) visible() bool { return value.setting_configuration != value.toggle_override }
pub fn (value BreadcrumbsVisibility) toggle_visibility() BreadcrumbsVisibility { return BreadcrumbsVisibility{setting_configuration: value.setting_configuration, toggle_override: !value.toggle_override} }
pub struct ScrollbarAxes { pub: horizontal bool vertical bool }
pub struct WrapGuide { pub: column int primary bool }
pub struct Point { pub: row int column int }
pub struct EditorSettings { pub mut: line_numbers bool relative_line_numbers RelativeLineNumbers tab_bar bool }
pub struct LanguageSettings { pub: soft_wrap WrapSetting preferred_line_length int show_wrap_guides bool wrap_guides []int soft_wrap_indent int indent_guides bool }
pub struct EditorStyle implements IClone { pub: font string font_size f32 relative_to_rem bool }
pub struct TextStyleRefinement { pub: font string size ?f32 }
@[noinit]
pub struct NativeResource implements Drop { pub: id u64 release fn (u64) @[required] }
pub fn (mut resource NativeResource) drop() { resource.release(resource.id) }
pub fn resource(id u64, release fn (u64)) arc.Arc[NativeResource] { return arc.new(NativeResource{id: id, release: release}) }
pub struct SelectionCallback { pub: owner arc.Arc[NativeResource] invoke fn (&NativeResource, Point) @[required] }

// Native views, global settings and sibling display-map operations are supplied
// by the ui2 editor host. The host must not retain borrowed method arguments.
pub interface Ui2Host {
mut:
	create_style() !EditorStyle
	settings() EditorSettings
	override_settings(settings EditorSettings)
	language_settings() LanguageSettings
	notify()
	breadcrumbs_changed()
	set_font(map_id u64, font &string, size f32) !bool
	set_wrap_width(map_id u64, width ?f32) !bool
	set_soft_wrap_indent(map_id u64, indent int) !bool
	inlay_hint_visibility_changed()
	create_minimap_with_show_override() !arc.Arc[NativeResource]
	update_tab_bar_setting(show bool) !
}

pub struct Editor implements Owned {
pub mut:
	styles []EditorStyle
	soft_wrap_mode_override ?WrapSetting
	hard_wrap ?int
	text_style_refinements []TextStyleRefinement
	is_minimap bool
	is_empty bool
	rem_size f32 = 16
	display_map u64
	placeholder_display_map ?u64
	show_wrap_guides ?bool
	show_indent_guides ?bool
	show_line_numbers ?bool
	use_relative_line_numbers ?bool
	show_gutter bool = true
	show_scrollbars ScrollbarAxes
	minimap_visibility MinimapVisibility
	minimaps []arc.Arc[NativeResource]
	breadcrumbs_visibility BreadcrumbsVisibility
	offset_content bool = true
	expand_excerpt_buttons_disabled bool
	show_git_diff_gutter ?bool
	allow_git_diff_scrollbar_markers bool = true
	marker_state_dirty bool
	markers []int
	pending_refresh []arc.Arc[NativeResource]
	show_code_actions ?bool
	show_runnables ?bool
	show_breakpoints ?bool
	show_diff_review_button bool
	has_workspace bool
	number_deleted_lines bool
	delegate_open_excerpts bool
	delegate_expand_excerpts bool
	on_local_selections_changed []SelectionCallback
	suppress_selection_callback bool
}

pub fn (mut editor Editor) style(mut host Ui2Host) !&EditorStyle {
	if editor.styles.len == 0 { editor.styles << host.create_style()! }
	return &editor.styles[0]
}
pub fn (mut editor Editor) set_soft_wrap_mode(mode WrapSetting, mut host Ui2Host) { editor.soft_wrap_mode_override = mode; host.notify() }
pub fn (mut editor Editor) set_hard_wrap(width ?int, mut host Ui2Host) { editor.hard_wrap = width; host.notify() }
pub fn (mut editor Editor) set_text_style_refinement(style TextStyleRefinement) { editor.text_style_refinements = [style] }

/// called by the Element so we know what style we were most recently rendered with.
pub fn (mut editor Editor) set_style(style EditorStyle, mut host Ui2Host) ! {
	// We intentionally do not inform the display map about the minimap style
	// so that wrapping is not recalculated and stays consistent for the editor
	// and its linked minimap.
	if !editor.is_minimap {
		mut map_id := editor.display_map
		if editor.is_empty { if id := editor.placeholder_display_map { map_id = id } }
		size := if style.relative_to_rem { style.font_size * editor.rem_size } else { style.font_size }
		if host.set_font(map_id, &style.font, size)! { host.inlay_hint_visibility_changed() }
	}
	editor.styles = [style]
}
pub fn (mut editor Editor) set_soft_wrap() { editor.soft_wrap_mode_override = WrapSetting.editor_width }
pub fn (mut editor Editor) set_show_wrap_guides(show bool, mut host Ui2Host) { editor.show_wrap_guides = show; host.notify() }
pub fn (mut editor Editor) set_show_indent_guides(show bool, mut host Ui2Host) { editor.show_indent_guides = show; host.notify() }
pub fn (mut editor Editor) toggle_line_numbers(mut host Ui2Host) { mut settings := host.settings(); settings.line_numbers = !settings.line_numbers; host.override_settings(settings) }
pub fn (editor &Editor) line_numbers_enabled(mut host Ui2Host) bool { if show := editor.show_line_numbers { return show }; return host.settings().line_numbers }
pub fn (editor &Editor) relative_line_numbers(mut host Ui2Host) RelativeLineNumbers {
	setting := host.settings().relative_line_numbers
	if enabled := editor.use_relative_line_numbers { if !enabled { return .disabled }; return if setting == .wrapped { RelativeLineNumbers.wrapped } else { RelativeLineNumbers.enabled } }
	return setting
}
pub fn (mut editor Editor) set_relative_line_number(relative ?bool, mut host Ui2Host) { editor.use_relative_line_numbers = relative; host.notify() }
pub fn (mut editor Editor) set_show_gutter(show bool, mut host Ui2Host) { editor.show_gutter = show; host.notify() }
pub fn (mut editor Editor) set_show_vertical_scrollbar(show bool, mut host Ui2Host) { editor.show_scrollbars = ScrollbarAxes{horizontal: editor.show_scrollbars.horizontal, vertical: show}; host.notify() }
pub fn (mut editor Editor) set_minimap_visibility(visibility MinimapVisibility, mut host Ui2Host) ! {
	if editor.minimap_visibility != visibility {
		if visibility.visible() && editor.minimaps.len == 0 { editor.minimaps << host.create_minimap_with_show_override()! }
		editor.minimap_visibility = visibility; host.notify()
	}
}
pub fn (editor &Editor) breadcrumbs_visible() bool { return editor.breadcrumbs_visibility.visible() }
pub fn (mut editor Editor) set_breadcrumbs_visibility(visibility BreadcrumbsVisibility, mut host Ui2Host) {
	if editor.breadcrumbs_visibility != visibility { editor.breadcrumbs_visibility = visibility; host.breadcrumbs_changed(); host.notify() }
}
pub fn (mut editor Editor) toggle_breadcrumb(mut host Ui2Host) { editor.set_breadcrumbs_visibility(editor.breadcrumbs_visibility.toggle_visibility(), mut host) }
pub fn (mut editor Editor) disable_scrollbars_and_minimap(mut host Ui2Host) ! { editor.set_show_scrollbars(false, mut host); editor.set_minimap_visibility(MinimapVisibility{}, mut host)! }
pub fn (mut editor Editor) hide_minimap_by_default(mut host Ui2Host) ! { editor.set_minimap_visibility(editor.minimap_visibility.hidden(), mut host)! }

/// Normally the text in full mode and auto height editors is padded on the
/// left side by roughly half a character width for improved hit testing.
///
/// Use this method to disable this for cases where this is not wanted (e.g.
/// if you want to align the editor text with some other text above or below)
/// or if you want to add this padding to single-line editors.
pub fn (mut editor Editor) set_offset_content(offset bool, mut host Ui2Host) { editor.offset_content = offset; host.notify() }
pub fn (mut editor Editor) set_show_line_numbers(show bool, mut host Ui2Host) { editor.show_line_numbers = show; host.notify() }
pub fn (mut editor Editor) disable_expand_excerpt_buttons(mut host Ui2Host) { editor.expand_excerpt_buttons_disabled = true; host.notify() }
pub fn (mut editor Editor) set_show_git_diff_gutter(show bool, mut host Ui2Host) { editor.show_git_diff_gutter = show; host.notify() }
pub fn (mut editor Editor) set_allow_git_diff_scrollbar_markers(allow bool, mut host Ui2Host) {
	if editor.allow_git_diff_scrollbar_markers != allow { editor.allow_git_diff_scrollbar_markers = allow; editor.marker_state_dirty = true; editor.markers = []; editor.pending_refresh = []; host.notify() }
}
pub fn (mut editor Editor) set_show_code_actions(show bool, mut host Ui2Host) { editor.show_code_actions = show; host.notify() }
pub fn (mut editor Editor) set_show_runnables(show bool, mut host Ui2Host) { editor.show_runnables = show; host.notify() }
pub fn (mut editor Editor) set_show_breakpoints(show bool, mut host Ui2Host) { editor.show_breakpoints = show; host.notify() }
pub fn (mut editor Editor) set_show_diff_review_button(show bool, mut host Ui2Host) { editor.show_diff_review_button = show; host.notify() }
pub fn (mut editor Editor) set_show_scrollbars(show bool, mut host Ui2Host) { editor.show_scrollbars = ScrollbarAxes{horizontal: show, vertical: show}; host.notify() }
pub fn (editor &Editor) wrap_guides(mut host Ui2Host) []WrapGuide {
	mut guides := []WrapGuide{}
	if show := editor.show_wrap_guides { if !show { return guides } }
	settings := host.language_settings()
	if settings.show_wrap_guides {
		mode := editor.soft_wrap_mode(mut host)
		if mode.kind == .bounded { guides << WrapGuide{column: mode.width, primary: true} }
		for guide in settings.wrap_guides { guides << WrapGuide{column: guide} }
	}
	return guides
}
pub fn (editor &Editor) soft_wrap_indent(mut host Ui2Host) int { return host.language_settings().soft_wrap_indent }
pub fn (editor &Editor) soft_wrap_mode(mut host Ui2Host) SoftWrap {
	settings := host.language_settings()
	mode := editor.soft_wrap_mode_override or { settings.soft_wrap }
	return match mode { .prefer_line, .none { SoftWrap{kind: .none} } .editor_width { SoftWrap{kind: .editor_width} } .bounded { SoftWrap{kind: .bounded, width: settings.preferred_line_length} } }
}

// Called by the element. This method is not designed to be called outside of the editor
// element's layout code because it does not notify when rewrapping is computed synchronously.
pub fn (mut editor Editor) set_wrap_width(width ?f32, mut host Ui2Host) !bool {
	indent := editor.soft_wrap_indent(mut host)
	mut map_id := editor.display_map
	if editor.is_empty { map_id = editor.placeholder_display_map or { return false } }
	width_changed := host.set_wrap_width(map_id, width)!
	indent_changed := host.set_soft_wrap_indent(map_id, indent)!
	changed := width_changed || indent_changed
	if changed { host.inlay_hint_visibility_changed() }
	return changed
}
pub fn (mut editor Editor) toggle_soft_wrap(mut host Ui2Host) {
	if editor.soft_wrap_mode_override != none { editor.soft_wrap_mode_override = none }
	else {
		mode := editor.soft_wrap_mode(mut host)
		if mode.kind == .git_diff { return }
		editor.soft_wrap_mode_override = if mode.kind == .none { WrapSetting.editor_width } else { WrapSetting.none }
	}
	host.notify()
}
pub fn (mut editor Editor) toggle_tab_bar(mut host Ui2Host) ! { if !editor.has_workspace { return }; host.update_tab_bar_setting(!host.settings().tab_bar)! }
pub fn (mut editor Editor) toggle_indent_guides(mut host Ui2Host) { current := editor.show_indent_guides or { host.language_settings().indent_guides }; editor.show_indent_guides = !current; host.notify() }
pub fn (editor &Editor) should_show_indent_guides() ?bool { return editor.show_indent_guides }
pub fn (mut editor Editor) toggle_relative_line_numbers(mut host Ui2Host) { current := editor.relative_line_numbers(mut host); editor.set_relative_line_number(current == .disabled, mut host) }
pub fn (mut editor Editor) set_number_deleted_lines(number bool, mut host Ui2Host) { editor.number_deleted_lines = number; host.notify() }
pub fn (mut editor Editor) set_delegate_open_excerpts(delegate bool) { editor.delegate_open_excerpts = delegate }
pub fn (mut editor Editor) set_delegate_expand_excerpts(delegate bool) { editor.delegate_expand_excerpts = delegate }
pub fn (mut editor Editor) set_on_local_selections_changed(callback []SelectionCallback) { assert callback.len <= 1; editor.on_local_selections_changed = callback }
pub fn (mut editor Editor) set_suppress_selection_callback(suppress bool) { editor.suppress_selection_callback = suppress }
