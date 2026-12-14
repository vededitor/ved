// SPDX-License-Identifier: GPL-3.0-or-later
module settingsui

import modules.settings.settingspage

pub const navbar_container_tab_index = 0
pub const navbar_group_tab_index = 1
pub const header_container_tab_index = 2
pub const header_group_tab_index = 3
pub const content_container_tab_index = 4
pub const content_group_tab_index = 5
pub const sidebar_width = f32(226)
pub const content_min_width = f32(400)
pub const agent_skills_settings_path = 'agent.skills'

pub enum FileKind {
	user
	project
	server
	defaults
	global
}

pub struct SettingsUiFile implements IClone {
pub mut:
	kind        FileKind
	tree_id     u64
	path        string
	server_name string
}

// Rust: settings_ui.rs:1737
pub fn (file &SettingsUiFile) setting_type() string {
	return match file.kind {
		.user { 'User' }
		.project { 'Project' }
		.server { 'Server' }
		.defaults { 'Default' }
		.global { 'Global' }
	}
}

// Rust: settings_ui.rs:1745
pub fn (file &SettingsUiFile) is_server() bool { return file.kind == .server }

// Rust: settings_ui.rs:1749
pub fn (file &SettingsUiFile) worktree_id() ?u64 {
	if file.kind == .project { return file.tree_id }
	return none
}

// Rust: settings_ui.rs:1757
pub fn file_from_settings(file SettingsUiFile) ?SettingsUiFile {
	if file.kind in [.defaults, .global] { return none }
	mut result := file.clone()
	if result.kind == .server { result.server_name = 'todo: server name' }
	return result
}

// Rust: settings_ui.rs:1767
pub fn (file &SettingsUiFile) to_settings() SettingsUiFile {
	mut result := file.clone()
	result.server_name = ''
	return result
}

// Rust: settings_ui.rs:1775
pub fn (file &SettingsUiFile) mask() u8 {
	return match file.kind {
		.user { settingspage.user }
		.project { settingspage.project }
		.server { settingspage.server }
		else { u8(0) }
	}
}

pub fn (file &SettingsUiFile) key() string { return '${file.kind}:${file.tree_id}:${file.path}' }

pub struct FileEntry implements IClone {
pub mut:
	file  SettingsUiFile
	focus u64
}

pub struct SettingsFileTarget {
pub:
	kind    FileKind
	tree_id u64
}

// Rust: settings_ui.rs:694
pub fn settings_file_target(kind FileKind, tree_id u64) SettingsFileTarget {
	return SettingsFileTarget{ kind: kind, tree_id: tree_id }
}

pub struct NavBarEntry implements IClone {
pub mut:
	title      string
	is_root    bool
	expanded   bool
	page_index int
	item_index ?int
	focus      u64
}

pub struct SubPage implements IClone {
pub mut:
	link           settingspage.SubPageLink
	section_header string
	scroll_handle  u64
}

// Rust: settings_ui.rs:1046
pub fn new_sub_page(link settingspage.SubPageLink, section_header string, mut cx Host) SubPage {
	link.activate(mut cx.page_context)
	return SubPage{ link: link.clone(), section_header: section_header, scroll_handle: cx.local_object(.scroll) }
}

// Rust: settings_ui.rs:1062
pub fn (mut page SubPage) drop(mut cx Host) {
	page.link.deactivate(mut cx.page_context)
	cx.drop_object(page.scroll_handle)
}

// Rust: settings_ui.rs:945
pub fn active_language(cx &Host) ?string { return cx.page_context.active_language }

// Rust: settings_ui.rs:952
pub fn set_active_language(value ?string, mut cx Host) { cx.page_context.active_language = value }

pub struct SearchDocument implements IClone {
pub mut:
	id    int
	words []string
}

pub struct SearchCandidate implements IClone {
pub mut:
	id   int
	text string
}

pub struct SearchKeyLUTEntry implements IClone {
pub mut:
	page_index   int
	header_index int
	item_index   int
	json_path    ?string
}

pub struct SearchIndex implements IClone {
pub mut:
	documents  []SearchDocument
	candidates []SearchCandidate
	key_lut    []SearchKeyLUTEntry
}

pub struct FuzzyMatch {
pub:
	candidate_id int
	score        f64
}

pub struct Rect {
pub:
	x      f32
	y      f32
	width  f32
	height f32
}

pub fn (a Rect) intersects(b Rect) bool {
	return a.x < b.x + b.width && a.x + a.width > b.x && a.y < b.y + b.height && a.y + a.height > b.y
}

pub struct ListState implements IClone {
pub mut:
	count            int
	logical_top      int
	offset           f32
	viewport         Rect
	item_bounds      map[int]Rect
	remeasure_all    bool
	remeasure_ranges []IndexRange
}

pub struct IndexRange {
pub:
	start int
	end   int
}

pub struct DeletedSkill implements IClone {
pub:
	project        bool
	tree_id        u64
	directory_path string
}

pub enum SkillOpenKind {
	form
	url
}

pub struct SkillOpenMode implements IClone {
pub:
	kind        SkillOpenKind
	initial_url ?string
}

pub struct ExternalForm implements IClone {
pub mut:
	entity u64
	data   settingspage.Value
}

pub struct SkillCreator implements IClone {
pub mut:
	entity       u64
	subscription u64
	name_focus   u64
}

pub struct SettingsWindow implements IClone {
pub mut:
	ollama_picker []OllamaModelPickerDelegate
	id                               u64
	title_bar                        ?u64
	original_window                  ?u64
	files                            []FileEntry
	worktree_root_dirs               map[u64]string
	current_file                     SettingsUiFile
	pages                            []settingspage.SettingsPage
	sub_page_stack                   []SubPage
	opening_link                     bool
	search_bar                       u64
	search_text                      string
	search_task                      ?u64
	search_generation                u64
	project_setting_file_buffers     map[string]u64
	navbar_entry                     int
	navbar_entries                   []NavBarEntry
	navbar_scroll_handle             u64
	navbar_focus_subscriptions       []u64
	filter_table                     [][]bool
	has_query                        bool
	content_handles                  [][]u64
	focus_handle                     u64
	navbar_focus_handle              u64
	content_focus_handle             u64
	files_focus_handle               u64
	search_index                     ?SearchIndex
	list_state                       ListState
	bottom_spacer_height             f32
	shown_errors                     map[string]bool
	hidden_deleted_skills            []DeletedSkill
	regex_validation_error           ?string
	sandbox_host_validation_error    ?string
	last_copied_link_path            ?string
	provider_configuration_views     map[string]u64
	configuring_provider             ?string
	last_copied_skill_directory_path ?string
	llm_provider_form                ?ExternalForm
	llm_provider_add_focus_handle    u64
	mcp_server_form                  ?ExternalForm
	mcp_add_server_focus_handle      u64
	custom_agent_form                ?ExternalForm
	external_agent_add_focus_handle  u64
	skill_creator                    ?SkillCreator
	observed_font_size               f32
	observed_staff                   bool
}

pub enum RendererKind {
	unimplemented
	toggle
	text
	number
	dropdown
	font
	theme
	icon_theme
	ollama
	audio_input
	audio_output
	custom
}

pub struct FieldType implements IClone {
pub mut:
	name     string
	variants []settingspage.Value
	labels   []string
	minimum  settingspage.Value
}

pub struct SettingFieldRenderer implements IClone {
pub mut:
	renderers map[string]RendererKind
}

// Rust: settings_ui.rs:307
pub fn (mut registry SettingFieldRenderer) add_basic_renderer(name string, kind RendererKind) {
	registry.add_renderer(name, kind)
}

// Rust: settings_ui.rs:343
pub fn (mut registry SettingFieldRenderer) add_renderer(name string, kind RendererKind) {
	registry.add_renderer_erased(name, kind)
}

// Rust: settings_ui.rs:388
pub fn (mut registry SettingFieldRenderer) add_renderer_erased(name string, kind RendererKind) {
	registry.renderers[name] = kind
}

pub enum Action {
	minimize
	toggle_focus_nav
	expand_nav_entry
	collapse_nav_entry
	focus_next_file
	focus_previous_file
	open_current_file
	focus_previous_root_nav_entry
	focus_next_root_nav_entry
	focus_first_nav_entry
	focus_last_nav_entry
	focus_next_nav_entry
	focus_previous_nav_entry
	focus_file
	focus_search
	select_next
	select_previous
}

pub enum UiEventKind {
	click
	confirm
	change
	expand
	collapse
	focus
	children_prepainted
	measure
}

pub enum CallbackKind {
	open_current_file
	reset_field
	copy_link
	configure_subpage
	invoke_page_action
	change_file
	change_scope
	clear_search
	nav_toggle
	nav_click
	nav_focus
	pop_subpage
	create_skill
	manage_trust
	write_text
	write_toggle
	write_number
	write_dropdown
	write_picker
	open_ollama
	query_ollama
	confirm_ollama
	dismiss_ollama
	show_picker
	hide_picker
	measure_list
	prepaint
	next_frame_focus
	next_frame_notify
}

pub struct UiBinding implements IClone {
pub mut:
	id     u64
	owner  WeakEntity
	kind   CallbackKind
	event  UiEventKind
	index  int
	field  settingspage.SettingField
	file   SettingsUiFile
	value  ?settingspage.Value
	link   settingspage.SubPageLink
	action settingspage.ActionLink
	text   string
	focus  u64
	leases []StrongLease
}

pub struct UiEvent implements IClone {
pub:
	clicks        int = 1
	text          ?string
	value         ?settingspage.Value
	selected      bool
	viewport      Rect
	measured_last Rect
}

pub struct UiElement implements IClone {
pub mut:
	kind        string
	id          string
	text        string
	role        string
	label       string
	description string
	value       ?settingspage.Value
	disabled    bool
	selected    bool
	focus       u64
	tab_index   int
	properties  map[string]string
	callbacks   []UiBinding
	children    []UiElement
}

pub fn element(kind string, id string, text string) UiElement {
	return UiElement{ kind: kind, id: id, text: text }
}

pub fn (mut item UiElement) prop(name string, value string) { item.properties[name] = value }

pub fn (mut item UiElement) add(child UiElement) { item.children << child }

pub fn (mut item UiElement) bind(binding UiBinding, mut cx Host) {
	mut retained := binding.clone()
	retained.id = cx.alloc_id()
	if retained.focus != 0 {
		if lease := cx.retain(retained.focus) { retained.leases << lease }
	}
	cx.bindings[retained.id] = retained.clone()
	item.callbacks << retained
}

fn max[T](a T, b T) T {
	if a > b { return a }
	return b
}

fn min[T](a T, b T) T {
	if a < b { return a }
	return b
}

pub struct OptionalValue implements IClone {
pub:
	value ?settingspage.Value
}
