// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

pub enum ReportEditorEventKind {
	saved
	editor_opened
	closed
}

pub struct ReportEditorEvent {
pub mut:
	kind       ReportEditorEventKind
	auto_saved bool
}

pub fn (event ReportEditorEvent) event_type() string {
	return match event.kind {
		.saved { 'Editor Saved' }
		.editor_opened { 'Editor Opened' }
		.closed { 'Editor Closed' }
	}
}

pub enum Navigated {
	yes
	no
}

pub fn Navigated.from_bool(yes bool) Navigated { return if yes { .yes } else { .no } }

pub struct ActiveDebugLine {}

pub struct DebugStackFrameLine {}

pub struct ConflictsOuter {}

pub struct ConflictsOurs {}

pub struct ConflictsTheirs {}

pub struct ConflictsOursMarker {}

pub struct ConflictsTheirsMarker {}

pub struct SearchWithinRange {}

pub enum SelectPhaseKind {
	begin
	begin_columnar
	extend
	update
	end
}

pub enum ColumnarMode {
	from_mouse
	from_selection
}

pub struct SelectPhase {
pub mut:
	kind         SelectPhaseKind
	position     DisplayPoint
	add          bool
	click_count  int
	reset        bool
	mode         ColumnarMode
	goal_column  int
	scroll_delta PixelPoint
}

pub enum SelectModeKind {
	character
	word
	line
	all
}

pub struct SelectMode {
pub mut:
	kind  SelectModeKind
	range AnchorRange
}

pub enum SelectionDragKind {
	none
	ready_to_drag
	dragging
}

pub struct SelectionDragState implements IClone {
pub mut:
	kind           SelectionDragKind
	selection      Selection
	click_position PixelPoint
	mouse_down_ms  i64
}

pub struct HoveredCursor {
pub mut:
	replica_id   u64
	selection_id u64
}

pub struct NavigationData {
pub mut:
	cursor_anchor   Anchor
	cursor_position Point
	scroll_anchor   ScrollState
	scroll_top_row  int
}

pub enum GotoDefinitionKind {
	symbol
	declaration
	type_definition
	implementation
}

pub enum MultibufferSelectionMode {
	first
	all
}

pub struct RewrapOptions {
pub mut:
	override_language_settings   bool
	preserve_existing_whitespace bool
	line_length                  ?int
}

pub enum BreakpointPromptEditAction {
	log
	condition
	hit_condition
}

pub const update_debounce_ms = i64(50)

pub struct LineManipulationResult implements IClone {
pub mut:
	new_text          string
	line_count_before int
	line_count_after  int
}

pub enum ContextMenuPlacement {
	above
	below
}

pub struct ContextMenuOptions {
pub mut:
	min_entries_visible int
	max_entries_visible int
	placement           ?ContextMenuPlacement
}

pub fn init(mut cx EditorContext) {
	cx.registrations << ['global:default_blame_renderer', 'global:render_breadcrumb_text',
		'project_item:Editor', 'followable_view:Editor', 'serializable_item:Editor',
		'observe_new:Workspace', 'global_action:NewFile', 'global_action:NewWindow']
	if !cx.erased_factory_registered { cx.erased_factory_registered = true }
	if !cx.excerpt_context_factory_registered { cx.excerpt_context_factory_registered = true }
}

// The following callbacks are registered by init. Workspace/project APIs live
// in other Rust modules; the host executes these typed requests and delivers the
// open-window completion back here before the next step runs.
pub fn editor_workspace_created(workspace_id u64, project_id u64, window_id ?u64, mut cx EditorContext) {
	for action in ['NewFile', 'NewFileSplit', 'NewFileVertical', 'NewFileHorizontal',
		'CancelLanguageServerWork', 'ToggleFocus', 'ViewBookmarks'] {
		cx.request(EditorRequest{
			kind:         'workspace_register_editor_action'
			workspace_id: workspace_id
			project_id:   project_id
			payload:      {
				'action': action
			}
		})
	}
	if id := window_id {
		cx.request(EditorRequest{
			kind:         'subscribe_language_server_show_document'
			workspace_id: workspace_id
			project_id:   project_id
			payload:      {
				'window_id': id.str()
			}
		})
	}
}

pub fn editor_workspace_project_event(workspace_id u64, event string, payload map[string]string, mut cx EditorContext) {
	if event == 'language_server_show_document' {
		cx.request(EditorRequest{ kind: 'handle_lsp_show_document', workspace_id: workspace_id, payload: payload.clone() })
	}
}

pub fn editor_global_new_file(new_window bool, mut cx EditorContext) u64 {
	return cx.request(EditorRequest{
		kind:    'workspace_open_new'
		payload: {
			'activate':   new_window.str()
			'completion': 'editor_workspace_opened'
		}
	})
}

pub fn editor_workspace_opened(workspace_id u64, activate bool, failure ?string, mut cx EditorContext) {
	if message := failure {
		cx.errors << message.clone()
		return
	}
	if activate {
		cx.request(EditorRequest{
			kind:    'activate_application'
			payload: {
				'ignoring_other_apps': 'true'
			}
		})
	}
	cx.request(EditorRequest{ kind: 'workspace_editor_new_file', workspace_id: workspace_id })
}

pub fn EditorMode.full() EditorMode {
	return EditorMode{ kind: .full, scale_ui_elements_with_buffer_font_size: true, show_active_line_background: true, sizing_behavior: .default }
}

pub fn (mode &EditorMode) is_full() bool { return mode.kind == .full }

pub fn (mode &EditorMode) is_single_line() bool { return mode.kind == .single_line }

pub fn (mode &EditorMode) is_minimap() bool { return mode.kind == .minimap }

// Placeholder for the external theme::StatusColors::dark palette. Hosts inject
// real theme values through EditorContext.theme; all window styles use those.
fn external_dark_status_colors() StatusColors { return StatusColors{} }

pub fn EditorStyle.default_style() EditorStyle {
	return EditorStyle{ status: external_dark_status_colors(), scrollbar_width: 0, show_underlines: true }
}

pub fn make_inlay_hints_style(cx &EditorContext) HighlightStyle {
	mut style := HighlightStyle{}
	if found := cx.theme.syntax['hint'] { style = found.clone() }
	if style.color == none { style.color = cx.theme.status.hint }
	if !cx.settings.inlay_hint_background {
		style.background_color = none
		return style
	}
	if style.background_color == none { style.background_color = cx.theme.status.hint_background }
	return style
}

pub struct EditorActionId {
pub mut:
	value u64
}

pub fn (mut id EditorActionId) post_inc() EditorActionId {
	old := EditorActionId{ value: id.value }
	id.value++
	return old
}

pub struct PaintQuad {
pub mut:
	bounds     Bounds
	background Color
	border     Color
}

pub struct ScrollbarMarkerState implements IClone {
pub mut:
	scrollbar_size  PixelSize
	dirty           bool
	markers         []PaintQuad
	pending_refresh ?u64
}

pub fn (state &ScrollbarMarkerState) should_refresh(size PixelSize) bool {
	return state.pending_refresh == none && (state.scrollbar_size != size || state.dirty)
}

pub struct MinimapVisibility {
pub mut:
	enabled               bool
	setting_configuration bool
	toggle_override       bool
}

pub fn MinimapVisibility.for_mode(mode &EditorMode, cx &EditorContext) MinimapVisibility {
	return if mode.is_full() {
		MinimapVisibility{ enabled: true, setting_configuration: cx.settings.minimap_enabled }
	} else {
		MinimapVisibility{}
	}
}

pub fn (visibility MinimapVisibility) hidden() MinimapVisibility {
	return if visibility.enabled {
		MinimapVisibility{ enabled: true, setting_configuration: visibility.setting_configuration, toggle_override: visibility.setting_configuration }
	} else {
		visibility
	}
}

pub fn (visibility MinimapVisibility) disabled() bool { return !visibility.enabled }

pub fn (visibility MinimapVisibility) settings_visibility() bool {
	return visibility.enabled && visibility.setting_configuration
}

pub fn (visibility MinimapVisibility) visible() bool {
	return visibility.enabled && visibility.setting_configuration != visibility.toggle_override
}

pub fn (visibility MinimapVisibility) toggle_visibility() MinimapVisibility {
	return if visibility.enabled {
		MinimapVisibility{ enabled: true, setting_configuration: visibility.setting_configuration, toggle_override: !visibility.toggle_override }
	} else {
		visibility
	}
}

pub struct BreadcrumbsVisibility {
pub mut:
	setting_configuration bool
	toggle_override       bool
}

pub fn BreadcrumbsVisibility.from_settings(cx &EditorContext) BreadcrumbsVisibility {
	return BreadcrumbsVisibility.new_visibility(cx.settings.breadcrumbs)
}

pub fn BreadcrumbsVisibility.new_visibility(configuration bool) BreadcrumbsVisibility {
	return BreadcrumbsVisibility{ setting_configuration: configuration }
}

pub fn (visibility BreadcrumbsVisibility) settings_visibility() bool {
	return visibility.setting_configuration
}

pub fn (visibility BreadcrumbsVisibility) visible() bool {
	return visibility.setting_configuration != visibility.toggle_override
}

pub fn (visibility BreadcrumbsVisibility) toggle_visibility() BreadcrumbsVisibility {
	return BreadcrumbsVisibility{ setting_configuration: visibility.setting_configuration, toggle_override: !visibility.toggle_override }
}

pub enum BufferSerialization {
	all
	non_dirty_buffers
}

pub fn BufferSerialization.new_serialization(restore_unsaved_buffers bool) BufferSerialization {
	return if restore_unsaved_buffers { .all } else { .non_dirty_buffers }
}

// Default Addon trait behavior. Concrete addon values retain a host-owned id;
// external addons can supply their own overrides through their typed adapter.
pub struct Addon implements IClone {
pub mut:
	type_id  string
	value_id u64
}

pub fn (addon &Addon) extend_key_context(mut context StateKeyContext, cx &EditorContext) {
	_ = addon
	_ = context
	_ = cx
}

pub fn (addon &Addon) render_buffer_header_controls(excerpt Excerpt, buffer &BufferSnapshot, window &EditorWindow, cx &EditorContext) ?UiElement {
	_ = addon
	_ = excerpt
	_ = buffer
	_ = window
	_ = cx
	return none
}

pub fn (addon &Addon) extend_buffer_header_context_menu(menu UiElement, buffer &BufferSnapshot, mut window EditorWindow, mut cx EditorContext) UiElement {
	_ = addon
	_ = buffer
	_ = window
	_ = cx
	return menu.clone()
}

pub fn (addon &Addon) override_status_for_buffer_id(buffer_id u64, cx &EditorContext) ?string {
	_ = addon
	_ = buffer_id
	_ = cx
	return none
}

pub fn (addon &Addon) to_any() u64 { return addon.value_id }

pub fn (mut addon Addon) to_any_mut() ?u64 { return none }

pub fn debounce_value(milliseconds u64) ?i64 {
	if milliseconds == 0 { return none }
	return i64(milliseconds)
}

pub enum NextScrollCursorCenterTopBottom {
	center
	top
	bottom
}

pub fn (state NextScrollCursorCenterTopBottom) next() NextScrollCursorCenterTopBottom {
	return match state {
		.center { .top }
		.top { .bottom }
		.bottom { .center }
	}
}

pub fn GutterDimensions.default_with_margin(font_id int, font_size f32, cx &EditorContext) GutterDimensions {
	return GutterDimensions{ margin: GutterDimensions.default_gutter_margin(font_id, font_size, cx) }
}

pub fn GutterDimensions.default_gutter_margin(font_id int, font_size f32, cx &EditorContext) f32 {
	_ = font_id
	_ = font_size
	return -cx.font_metrics.descent
}

pub fn (dimensions GutterDimensions) full_width() f32 {
	return dimensions.margin + dimensions.width
}

pub enum GutterButtonIntent {
	set_bookmark
	set_breakpoint
}

pub fn (intent GutterButtonIntent) as_str() string {
	return if intent == .set_bookmark { 'Set Bookmark' } else { 'Set Breakpoint' }
}

pub fn (intent GutterButtonIntent) icon() string {
	return if intent == .set_bookmark { 'Bookmark' } else { 'DebugBreakpoint' }
}

pub fn (intent GutterButtonIntent) color() string {
	return if intent == .set_bookmark { 'Info' } else { 'Hint' }
}

pub fn (intent GutterButtonIntent) action() string {
	return if intent == .set_bookmark { 'ToggleBookmark' } else { 'ToggleBreakpoint' }
}

pub struct GutterButtonTooltip {
pub mut:
	primary      GutterButtonIntent
	secondary    GutterButtonIntent
	focus_handle u64
}

pub fn (tooltip &GutterButtonTooltip) active_intent(modifiers Modifiers, cx &EditorContext) GutterButtonIntent {
	return if modifiers.secondary(cx.platform) { tooltip.secondary } else { tooltip.primary }
}

pub fn (tooltip &GutterButtonTooltip) meta_text(cx &EditorContext) string {
	hint := 'right-click for more options'
	if tooltip.primary == tooltip.secondary { return hint }
	modifier := if cx.platform == 'macos' || cx.platform == 'mac' { '⌘' } else { 'Ctrl' }
	secondary := if tooltip.secondary == .set_bookmark { 'bookmark' } else { 'breakpoint' }
	return '${modifier}-click to add a ${secondary}\n${hint}'
}

pub fn (tooltip &GutterButtonTooltip) render(window &EditorWindow, cx &EditorContext) UiElement {
	intent := tooltip.active_intent(window.modifiers, cx)
	binding := cx.key_bindings['${tooltip.focus_handle}:${intent.action()}'] or { cx.key_bindings[intent.action()] or { '' } }
	return UiElement{
		kind:     'tooltip_container'
		children: [
			UiElement{
				kind:     'h_flex'
				styles:   {
					'justify': 'between'
				}
				children: [UiElement{ kind: 'label', text: intent.as_str() },
					UiElement{ kind: 'key_binding', text: binding.clone() }]
			},
			UiElement{
				kind:   'label'
				text:   tooltip.meta_text(cx)
				color:  'muted'
				styles: {
					'size': 'small'
				}
			},
		]
	}
}

pub fn multibuffer_context_lines(cx &EditorContext) int {
	return int_min(int_max(0, cx.settings.excerpt_context_lines), 32)
}
