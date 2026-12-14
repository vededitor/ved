// SPDX-License-Identifier: GPL-3.0-or-later
// crates/agent_ui/src/inline_prompt_editor.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module inlineprompt

import sync.arc

pub const max_lines = 8

pub struct Resource implements Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

fn (mut resource Resource) drop() { resource.release(resource.id) }

pub struct OptionalText implements IClone {
pub:
	present bool
	text    string
}

pub fn some_text(text string) OptionalText { return OptionalText{ present: true, text: text } }

pub struct Window implements Copy {
pub:
	id u64
}

pub enum ModeKind {
	buffer
	terminal
}

pub enum StatusKind {
	idle
	pending
	done
	error
}

pub struct CodegenStatus implements IClone {
pub:
	kind  StatusKind
	error string
}

pub enum CompletionKind {
	pending
	generated
	rated
}

pub struct CompletionState implements IClone {
pub:
	kind CompletionKind
	text OptionalText
}

pub struct SessionState {
pub:
	session_id string
pub mut:
	completion CompletionState
}

pub struct InlineAssistId implements Copy {
pub mut:
	value uint
}

pub fn (mut id InlineAssistId) post_inc() InlineAssistId {
	previous := id
	id.value++
	return previous
}

pub struct TerminalInlineAssistId implements Copy {
pub mut:
	value uint
}

pub fn (mut id TerminalInlineAssistId) post_inc() TerminalInlineAssistId {
	previous := id
	id.value++
	return previous
}

pub struct EditorMargins implements Copy {
pub:
	gutter_full_width f32
	gutter_margin     f32
	right             f32
}

pub struct PromptEditorMode {
pub:
	kind        ModeKind
	buffer_id   InlineAssistId
	terminal_id TerminalInlineAssistId
	codegen     arc.Arc[inlineprompt.Resource]
	margins     []arc.Arc[inlineprompt.MarginCell]
pub mut:
	height_in_lines u8 = 1
}

pub struct PromptEditor {
pub:
	owner                arc.Arc[inlineprompt.Resource]
	mention_set          arc.Arc[inlineprompt.Resource]
	workspace            arc.Weak[inlineprompt.Resource]
	model_selector       arc.Arc[inlineprompt.Resource]
	codegen_subscription Resource
pub mut:
	editor                 arc.Arc[inlineprompt.Resource]
	mode                   PromptEditorMode
	edited_since_done      bool
	prompt_history         []string
	prompt_history_ix      ?int
	pending_prompt         string
	editor_subscriptions   []Resource
	show_rate_limit_notice bool
	session                SessionState
}

pub struct CodegenSnapshot implements IClone {
pub:
	kind               ModeKind
	status             CodegenStatus
	is_insertion       bool
	alternative_count  int
	active_alternative int
	description        OptionalText
	failure            OptionalText
	language_name      OptionalText
	selected_text      OptionalText
	completion         OptionalText
}

pub struct Model implements IClone {
pub:
	entity          arc.Arc[inlineprompt.Resource]
	provider_id     string
	model_id        string
	name            string
	telemetry_id    string
	supports_images bool
}

pub struct ModelRegistry implements IClone {
pub:
	inline_model       []Model
	default_model      []Model
	alternative_models []Model
}

pub struct ModelCallbacks {
pub:
	fs arc.Arc[inlineprompt.Resource]
}

pub struct SelectedModel implements IClone {
pub:
	provider string
	model    string
}

pub struct AgentModelSettings {
pub mut:
	inline_assistant_model []SelectedModel
}

pub struct SettingsFile {
pub mut:
	agent []AgentModelSettings
}

pub struct ModelSettingsEdit {
pub:
	provider string
	model    string
}

pub struct EditorConfig {
pub:
	prompt_buffer              []arc.Arc[inlineprompt.Resource]
	min_lines                  int  = 1
	max_lines                  int  = 8
	soft_wrap_editor_width     bool = true
	show_cursor_when_unfocused bool
	placeholder                string
	set_text                   bool
	text                       string
	context_menu_override      bool
	min_entries_visible        int = 12
	max_entries_visible        int = 12
}

pub enum EditorEvent {
	edited
	blurred
	other
}

pub enum ContextMenuKind {
	none
	completions
	other
}

pub struct MenuState implements Copy {
pub:
	kind    ContextMenuKind
	visible bool
}

pub struct OffsetRange implements Copy {
pub:
	start int
	end   int
}

pub struct CreaseMetadata implements IClone {
pub:
	label     string
	icon_path string
}

pub struct SnapshotCrease implements IClone {
pub:
	id       u64
	range    OffsetRange
	metadata []CreaseMetadata
}

pub struct EditorSnapshot implements IClone {
pub:
	text          string
	cursor_offset int
	menu_kind     ContextMenuKind
	menu_visible  bool
	max_row       u32
	creases       []SnapshotCrease
}

pub struct MentionEntry {
pub:
	id    u64
	value arc.Arc[inlineprompt.Resource]
}

pub struct MessageCrease implements IClone {
pub:
	range     OffsetRange
	icon_path string
	label     string
}

pub enum AnchorBias {
	after
	before
}

pub struct Anchor implements Copy {
pub:
	token u64
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct Crease implements IClone {
pub:
	entity arc.Arc[inlineprompt.Resource]
}

pub enum PromptEventKind {
	start_requested
	stop_requested
	confirm_requested
	cancel_requested
	resized
}

pub struct PromptEditorEvent implements Copy {
pub:
	kind            PromptEventKind
	execute         bool
	height_in_lines u8
}

pub enum PromptContextType {
	file
	symbol
	thread
	fetch
	skill
}

pub struct AvailableCommand implements IClone {
pub:
	name string
}

pub enum GenerationMode {
	generate
	transform
}

pub enum Rating {
	positive
	negative
}

pub struct TelemetryEvent {
pub:
	name                string
	session_id          string
	kind                string
	phase               string
	model               string
	model_provider      string
	language_name       OptionalText
	rating              Rating
	prompt              string
	completion          OptionalText
	selected_text       OptionalText
	use_streaming_tools bool
}

pub struct Toast {
pub:
	message           string
	notification_kind string = 'InlinePromptRating'
	autohide          bool   = true
	copy_uuid         OptionalText
	copy_label        string
}

pub enum ActionKind {
	none
	paste
	confirm
	secondary_confirm
	cancel
	move_up
	move_down
	thumbs_up
	thumbs_down
	cycle_prev
	cycle_next
	toggle_model_selector
	cycle_favorite_models
	trigger_completion
	start
	stop
	accept
	execute
	close
}

pub struct Action {
pub:
	kind  ActionKind
	focus []arc.Arc[inlineprompt.Resource]
}

pub enum Color {
	default_color
	muted
	disabled
	error
	info
	border
	border_variant
	editor_background
	editor_foreground
	text
	selection
}

pub enum ElementKind {
	empty
	vertical
	horizontal
	with_rem
	label
	icon
	icon_button
	button
	editor
	markdown
	native
}

pub struct Style implements Copy {
pub:
	width_full                bool
	height_full               bool
	flex_1                    bool
	flex_row                  bool
	flex_shrink_zero          bool
	items_center              bool
	justify_center            bool
	justify_between           bool
	min_width_zero            bool
	gap                       f32
	pad                       f32
	pad_left                  f32
	pad_top                   f32
	pad_bottom                f32
	pad_right_px              f32
	pad_top_px                f32
	pad_bottom_px             f32
	width_px                  f32
	rem_size_px               f32
	border_y                  int
	border_top                int
	border_left               int
	border_color              Color
	background                Color
	small                     bool
	xsmall                    bool
	square                    bool
	block_mouse_except_scroll bool
}

pub struct FontSpec implements IClone {
pub:
	family    string
	fallbacks []string
	features  []string
}

pub struct ThemeSnapshot implements IClone {
pub:
	ui_font            FontSpec
	buffer_font        FontSpec
	ui_font_size       f32
	buffer_font_size   f32
	buffer_line_height f32
	syntax             arc.Arc[inlineprompt.Resource]
	local_player       arc.Arc[inlineprompt.Resource]
}

pub struct TextStyle implements IClone {
pub:
	font                 FontSpec
	color                Color
	font_size            f32
	relative_line_height f32
}

pub struct MarkdownStyle {
pub:
	base_text_style                TextStyle
	syntax                         arc.Arc[inlineprompt.Resource]
	selection_color                Color
	heading_sizes                  []f32
	inline_code_font               FontSpec
	inline_code_background         Color
	inline_code_background_opacity f32
}

pub struct EditorStyle {
pub:
	background   Color
	local_player arc.Arc[inlineprompt.Resource]
	syntax       arc.Arc[inlineprompt.Resource]
	text         TextStyle
}

pub struct Element {
pub:
	kind                 ElementKind
	id                   string
	text                 string
	icon                 string
	color                Color
	style                Style
	tooltip              string
	tooltip_meta         OptionalText
	tooltip_action       string
	disabled             bool
	key_context          string
	owner                []arc.Weak[inlineprompt.Resource]
	resources            []arc.Arc[inlineprompt.Resource]
	children             []Element
	action               Action
	actions              []ActionKind
	capture_actions      []ActionKind
	markdown_styles      []MarkdownStyle
	editor_styles        []EditorStyle
	resolve_agent_images bool
}
