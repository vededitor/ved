// SPDX-License-Identifier: GPL-3.0-or-later
// crates/settings_ui/src/pages/skill_creator.rs, production page definitions.
module skillcreatorpage

import modules.extensions.wasmhostv080 as api

pub const url_field_tab_index = 1
pub const name_field_tab_index = 2
pub const description_field_tab_index = 3
pub const disable_model_invocation_tab_index = 4
pub const body_field_tab_index = 5
pub const save_button_tab_index = 6
pub const url_import_debounce_ms = u64(300)

pub enum OpenModeKind {
	form
	url
	install
}

pub struct OpenMode implements IClone {
pub:
	kind        OpenModeKind
	initial_url ?string
	content     string
}

pub enum SkillCreatorEvent {
	dismissed
	saved
}

pub enum ImportStatusKind {
	idle
	fetching
	error
}

pub struct UrlImportStatus implements IClone {
pub:
	kind  ImportStatusKind
	error string
}

pub enum EditorEvent {
	buffer_edited
	other
}

pub enum PageEventKind {
	url
	name
	description
	body
}

pub enum PageAction {
	action_sequence
	save
	cancel
	focus_next
	focus_previous
	menu_next
	menu_previous
	toggle_disable_model_invocation
}

pub struct SkillFields implements IClone {
pub:
	name                     string
	description              string
	body                     string
	disable_model_invocation bool
}

pub enum LocationKind {
	local
	remote_global
	project
}

pub struct SkillLocation implements Owned {
pub:
	kind      LocationKind
	projects  []api.Handle
	worktrees []api.Handle
}

pub struct SettingsSnapshot {
pub:
	project_file    bool
	worktree_id     u64
	original_window []api.Handle
}

pub struct InputOptions implements IClone {
pub:
	placeholder string
	label       ?string
	tab_index   int
	tab_stop    bool
}

pub struct BodyEditorOptions implements IClone {
pub:
	placeholder                 string
	soft_wrap_editor_width      bool
	show_gutter                 bool
	show_wrap_guides            bool
	show_indent_guides          bool
	modal_editing               bool
	current_line_highlight_none bool
}

// Missing GPUI/editor/application APIs. Native handles carry their actual
// Arc/Entity/Focus/Subscription identities and cancellation destructors.
pub interface PageHost {
mut:
	app_fs() api.Handle
	app_languages() api.Handle
	http_client() api.Handle
	new_focus_handle() api.Handle
	new_input(options InputOptions) api.Handle
	new_local_buffer(text string, language_registry api.Handle) api.Handle
	new_body_editor(buffer api.Handle, options BodyEditorOptions) api.Handle
	begin_language_for_name(registry api.Handle, name string) api.Job[api.Handle]
	detach_markdown(task MarkdownTask)
	editor_buffer(editor &api.Handle) api.Handle
	singleton_buffer(buffer &api.Handle) ?api.Handle
	set_buffer_language(buffer api.Handle, language api.Handle) !
	input_editor(field &api.Handle) api.Handle
	current_page_weak() api.WeakHandle
	subscribe_editor(editor api.Handle, page api.WeakHandle, event PageEventKind) api.Handle
	subscribe_body(editor &api.Handle, page api.WeakHandle) api.Handle
	install_page_wake(page api.WeakHandle) api.Handle
	schedule_page_poll()
	new_scroll_handle() api.Handle
	editor_focus(editor &api.Handle) api.Handle
	is_focused(focus &api.Handle) bool
	contains_focused(focus &api.Handle) bool
	focus_with_tab(focus api.Handle, index int, stop bool) api.Handle
	focus(focus &api.Handle)
	focus_next()
	focus_previous()
	editor_text(editor &api.Handle) string
	set_input_text(editor &api.Handle, text &string)
	set_body_text(editor &api.Handle, text string)
	set_input_error(editor &api.Handle, error ?string)
	validate_name(name &string) !
	validate_description(description &string) !
	notify()
	emit(event SkillCreatorEvent)
	defer_action(action DeferredAction)
	update_page(page &api.WeakHandle, mutation PageMutation) !
	log_error(error api.Failure)
	begin_timer(milliseconds u64) api.Job[api.Unit]
	settings_snapshot(window &api.Handle) SettingsSnapshot
	all_projects(original_window []api.Handle) []api.Handle
	worktree_for_id(project &api.Handle, id u64) ?api.Handle
	remote_global_project(window &api.Handle) ?api.Handle
	global_skills_dir() api.NativePath
	begin_write_disk(fs api.Handle, directory api.NativePath, fields SkillFields) api.Job[ImportedSkillPath]
	begin_remote_global(project api.Handle, fields SkillFields) !api.Job[ImportedSkillPath]
	skills_updated_hook() ?api.Handle
	invoke_skills_updated(hook api.Handle)
	clipboard_text() ?string
	creator_page(window &api.Handle) ?api.Handle
	theme() PageTheme
	boxed_clone_action(action &api.Handle) api.Handle
	dispatch_action(action api.Handle)
}

pub struct SkillCreatorPage implements Owned {
pub:
	focus_owner        api.Handle
	fs                 api.Handle
	http_client        api.Handle
	url_editor         api.Handle
	name_editor        api.Handle
	description_editor api.Handle
	body_editor        api.Handle
	settings_window    api.WeakHandle
	scroll_handle      api.Handle
	subscriptions      []api.Handle
	wake_registration  api.Handle
pub mut:
	disable_model_invocation bool
	body_error               ?string
	save_error               ?string
	url_import_status        UrlImportStatus
	saving                   bool
mut:
	debounce_jobs  []api.Job[api.Unit]
	import_tasks   []FetchSkillTask
	save_jobs      []api.Job[ImportedSkillPath]
	worktree_tasks []WorktreeWriteTask
	save_captures  []SaveCapture
	save_errors    []api.Failure
}

struct SaveCapture implements Owned {
	fs       api.Handle
	location SkillLocation
	fields   SkillFields
}

pub struct MarkdownTask implements Owned {
mut:
	editor api.WeakHandle
	jobs   []api.Job[api.Handle]
	done   bool
}

pub enum MutationKind {
	start_url
	imported_fields
}

pub struct PageMutation {
pub:
	kind                     MutationKind
	disable_model_invocation bool
}

pub enum DeferredKind {
	url
	imported
}

pub struct DeferredAction implements Owned {
pub:
	kind         DeferredKind
	page         api.WeakHandle
	editors      []api.Handle
	text         string
	should_fetch bool
	imported     []ImportedSkill
}

// A typed render tree lowers to the imported GPUI builders. All layout values,
// conditional children, action routing and theme selection are decided locally.
pub struct PageColor implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}

pub fn (color PageColor) opacity(value f32) PageColor {
	return PageColor{ ...color, a: color.a * value }
}

pub struct PageTheme implements IClone {
pub:
	error_border           PageColor
	border_focused         PageColor
	border                 PageColor
	editor_background      PageColor
	text                   PageColor
	border_variant         PageColor
	buffer_font_family     string
	buffer_font_features   api.Handle
	buffer_font_weight     f32
	buffer_line_height     f32
	local_player           api.Handle
	syntax                 api.Handle
	inlay_hints_style      api.Handle
	edit_prediction_styles api.Handle
}

pub struct EditorAppearance implements IClone {
pub:
	local_player           api.Handle
	text_color             PageColor
	font_family            string
	font_features          api.Handle
	font_size_rem          f32
	font_weight            f32
	line_height_relative   f32
	syntax                 api.Handle
	inlay_hints_style      api.Handle
	edit_prediction_styles api.Handle
	text_defaults          bool
	editor_defaults        bool
}

pub enum ElementKind {
	empty
	container
	label
	loading
	icon
	entity
	switch_field
	divider
	editor
	button
	banner
}

pub enum FlexDirection {
	none
	vertical
	horizontal
}

pub enum Overflow {
	none
	hidden
	scroll_y
}

pub enum LabelColor {
	normal
	muted
	error
}

pub enum ElementSize {
	normal
	small
	medium
}

pub enum ButtonStyle {
	normal
	outlined
}

pub struct Layout implements Copy {
pub:
	direction        FlexDirection
	shrink_zero      bool
	grow_one         bool
	flex_one         bool
	gap              f32
	width_full       bool
	size_full        bool
	min_height       ?f32
	padding          f32
	padding_x        f32
	padding_y        f32
	rounded_md       bool
	border_width     f32
	border_top_width f32
	border_color     ?PageColor
	background       ?PageColor
	overflow         Overflow
	justify_end      bool
}

pub struct Element implements IClone {
pub:
	kind               ElementKind
	id                 string
	key_context        string
	label              string
	description        string
	label_color        LabelColor
	size               ElementSize
	button_style       ButtonStyle
	x_circle           bool
	error_severity     bool
	loading            bool
	toggle_state       bool
	tab_index          ?int
	tab_stop           ?bool
	tab_group          bool
	layout             Layout
	entities           []api.Handle
	focus_handles      []api.Handle
	scroll_handles     []api.Handle
	vertical_scrollbar bool
	actions            []PageAction
	direct_action      ?PageAction
	editor_styles      []EditorAppearance
	children           []Element
}
