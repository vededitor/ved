// SPDX-License-Identifier: GPL-3.0-or-later
module editorcompletions

import sync.arc

pub enum Bias {
	left
	right
}

pub struct Anchor implements Copy {
pub:
	buffer_id  u64
	identity   u64
	excerpt_id u64
	offset     int
	bias       Bias
	diff_base  bool
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct ByteRange implements Copy {
pub:
	start int
	end   int
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct Selection implements Copy {
pub:
	id       u64
	start    Anchor
	end      Anchor
	reversed bool
	goal     ?int
}

pub fn (value &Selection) head() Anchor {
	return if value.reversed { value.start } else { value.end }
}

pub fn (value &Selection) range() AnchorRange { return AnchorRange{value.start, value.end} }

pub enum WordsCompletionMode {
	disabled
	enabled
	fallback
}

pub struct CompletionSettings implements Copy {
pub:
	words            WordsCompletionMode
	words_min_length int
}

pub struct LanguageSettings implements Copy {
pub:
	use_on_type_format            bool
	show_completions_on_input     bool = true
	show_completion_documentation bool
	completions                   CompletionSettings
}

pub struct EditorSettings implements Copy {
pub:
	show_signature_help_after_edits bool
	auto_signature_help             bool
	snippet_sort_order              int
}

pub struct SurroundingWord implements Copy {
pub:
	range   ByteRange
	is_word bool
}

pub struct MappedAnchor implements Owned {
pub:
	anchor   Anchor
	snapshot Snapshot
}

pub struct MappedRange implements Owned {
pub:
	range    AnchorRange
	snapshot Snapshot
}

pub struct VisibleRange implements Owned {
pub:
	snapshot      Snapshot
	offset_range  ByteRange
	excerpt_range AnchorRange
}

// The native immutable snapshot owns its rope/anchor mapping. All returned
// Snapshot values are independently owned; offsets and anchor ids are data.
pub interface NativeSnapshot {
	release()
	remote_id() u64
	offset(anchor Anchor) int
	anchor_before(anchor Anchor) Anchor
	anchor_at(offset int, bias Bias) Anchor
	bias_right(anchor Anchor) Anchor
	map_anchor(anchor Anchor) ?MappedAnchor
	map_range(range AnchorRange) ?MappedRange
	buffer_range_to_multi(range AnchorRange) ?AnchorRange
	range_to_buffer_ranges(range AnchorRange) []VisibleRange
	surrounding_word(anchor Anchor, completion_scope bool) SurroundingWord
	text(range ByteRange) string
	entire_text() string
	contains_str_at(offset int, text &string) bool
	point_at(anchor Anchor) Point
	max_point() Point
	clip_point(point Point, bias Bias) Point
	point_to_offset(point Point) int
	settings_at(anchor Anchor) LanguageSettings
	language_at(anchor Anchor) ?string
	completion_triggers() []string
}

pub enum CompletionIntent {
	complete
	complete_with_insert
	complete_with_replace
	compose
}

pub enum MenuSourceKind {
	normal
	words
	snippet_choices
	snippets_only
}

pub struct MenuSource implements Copy {
pub:
	kind             MenuSourceKind
	ignore_threshold bool
}

pub enum CompletionTriggerKind {
	invoked
	trigger_character
}

pub struct CompletionContext implements IClone {
pub:
	trigger_kind      CompletionTriggerKind
	trigger_character ?string
}

pub struct DisplayOptions implements Copy {
pub mut:
	dynamic_width bool
}

pub fn (mut value DisplayOptions) merge(other &DisplayOptions) {
	value.dynamic_width = value.dynamic_width && other.dynamic_width
}

pub struct LspCommand implements IClone {
pub:
	command   string
	title     string
	arguments []string
}

pub enum CompletionSourceKind {
	lsp
	dap
	custom
	buffer_word
}

pub struct CompletionSource implements IClone {
pub:
	kind         CompletionSourceKind
	server_id    uint
	resolved     bool
	word_range   ByteRange
	insert_range ?AnchorRange
	command      ?LspCommand
}

pub struct Completion implements IClone {
pub:
	replace_range             AnchorRange
	new_text                  string
	label                     SnippetCodeLabel
	source                    CompletionSource
	icon_path                 ?string
	icon_color                ?string
	documentation             ?SnippetDocumentation
	insert_text_mode          ?int
	confirm                   []Confirmation
	match_start               ?Anchor
	snippet_deduplication_key ?SnippetDeduplicationKey
	group                     ?string
	// Retains the full LSP snippet item, including UTF-16 insert/replace edits,
	// label details, sort text and documentation, for the native edit processor.
	snippet_details []SnippetCompletion
	// Other imported provider-specific metadata is an owned native payload.
	native []Entity
}

pub fn (value &Completion) clone() Completion {
	mut confirmations := []Confirmation{}
	for index in 0 .. value.confirm.len { confirmations << value.confirm[index].clone() }
	mut native := []Entity{}
	for index in 0 .. value.native.len { native << value.native[index].clone() }
	return Completion{ replace_range: value.replace_range, new_text: value.new_text.clone(), label: value.label.clone(), source: value.source.clone(), icon_path: value.icon_path, icon_color: value.icon_color, documentation: value.documentation, insert_text_mode: value.insert_text_mode, confirm: confirmations, match_start: value.match_start, snippet_deduplication_key: value.snippet_deduplication_key, group: value.group, snippet_details: value.snippet_details.clone(), native: native }
}

pub struct CompletionResponse implements Owned {
pub mut:
	completions     []Completion
	display_options DisplayOptions
	is_incomplete   bool
}

struct CompletionStorage implements Owned {
mut:
	values []Completion
}

pub struct CompletionList implements IClone, Drop {
mut:
	owner arc.Arc[CompletionStorage]
}

pub fn completion_list(values []Completion) CompletionList {
	return CompletionList{ owner: arc.new(CompletionStorage{ values: values }) }
}

pub fn (value &CompletionList) clone() CompletionList {
	return CompletionList{ owner: value.owner.clone() }
}

pub fn (value &'a CompletionList) borrow['a]() &'a []Completion { return &value.owner.get().values }

@[markused]
pub fn (mut value CompletionList) drop() { value.owner.drop() }

pub struct Word implements IClone {
pub:
	text  string
	range ByteRange
}

pub struct Transaction implements Copy {
pub:
	id u64
}

pub struct MenuEntry implements Copy {
pub:
	is_match     bool
	candidate_id int
}

pub struct MenuFilterResult implements Owned {
pub:
	entries       []MenuEntry
	selected_item int
	visible       bool
}

pub struct OperationOutput implements Owned {
pub mut:
	responses           []CompletionResponse
	words               []Word
	transaction         ?Transaction
	entries             []MenuEntry
	visible             bool
	resolved            bool
	project_transaction []Entity
}

// The optional imported parsed snippet uses zero-or-one owned array storage.
// Its native payload retains tabstops/choices and any parser-owned resources.
pub struct SnippetEdit implements IClone {
pub mut:
	text   string
	native []Entity
}

pub fn (value &SnippetEdit) clone() SnippetEdit {
	mut native := []Entity{}
	for index in 0 .. value.native.len { native << value.native[index].clone() }
	return SnippetEdit{ text: value.text.clone(), native: native }
}

pub struct CompletionEdit implements IClone {
pub:
	new_text      string
	snippets      []SnippetEdit
	replace_range AnchorRange
}

pub struct CodeAction implements IClone {
pub:
	server_id uint
	range     AnchorRange
	command   LspCommand
	resolved  bool
}

pub struct BufferFile implements Copy {
pub:
	project_file bool
	entry_id     ?u64
	worktree_id  u64
}

pub struct WorktreeEntry implements Copy {
pub:
	ignored bool
}

pub struct Menu implements Owned, IClone {
pub:
	id               u64
	source           MenuSource
	initial_position Anchor
	initial_query    ?string
	is_incomplete    bool
	buffer           Entity
	completions      CompletionList
	native           Entity
pub mut:
	entries       []MenuEntry
	selected_item int
	visible       bool
	filter_tasks  []arc.Arc[Task]
}

pub struct MenuInit implements Owned {
pub:
	id                 u64
	source             MenuSource
	sort_completions   bool
	show_documentation bool
	position           Anchor
	query              ?string
	is_incomplete      bool
	buffer             Entity
	completions        CompletionList
	previous_scroll    []Entity
	display_options    DisplayOptions
	snippet_sort_order int
	languages          []Entity
	language           ?string
}

pub struct TextLayoutDetails implements Owned {
pub:
	text_system            Entity
	editor_style           Entity
	rem_size               f32
	scroll_anchor          Entity
	visible_rows           ?f32
	vertical_scroll_margin f32
}

struct CompletionTask implements Owned {
	id u64
mut:
	task Task
}

struct EditorState implements Owned {
mut:
	api                                Api
	context                            Entity
	project                            []Entity
	provider                           []Provider
	style                              []Entity
	selections                         []Selection
	newest_selection_id                u64
	completion_menu                    []Menu
	code_actions                       []Entity
	completion_tasks                   []CompletionTask
	next_completion_id                 u64
	show_completions_on_input_override ?bool
	pending_rename                     bool
	read_only                          bool
	word_completions_enabled           bool = true
	edit_prediction_preview_active     bool
	show_predictions_in_menu           bool
	linked_edits_enabled               bool
	autoindent_mode                    ?int
}

pub struct Editor implements IClone, Drop {
mut:
	cell SharedCell[EditorState]
}

pub struct WeakEditor implements IClone, Drop {
mut:
	cell WeakCell[EditorState]
}

pub fn new_editor(api Api, context Entity, project []Entity, selections []Selection) Editor {
	newest := if selections.len > 0 { selections[selections.len - 1].id } else { u64(0) }
	return Editor{ cell: shared_cell(EditorState{ api: api, context: context, project: project, selections: selections, newest_selection_id: newest }) }
}

pub fn (value &Editor) clone() Editor { return Editor{ cell: value.cell.clone() } }

pub fn (value &Editor) downgrade() WeakEditor { return WeakEditor{ cell: value.cell.downgrade() } }

pub fn (value &WeakEditor) clone() WeakEditor { return WeakEditor{ cell: value.cell.clone() } }

pub fn (value &WeakEditor) upgrade() ?Editor {
	return Editor{ cell: value.cell.upgrade() or { return none } }
}

@[markused]
pub fn (mut value Editor) drop() { value.cell.drop() }

@[markused]
pub fn (mut value WeakEditor) drop() { value.cell.core.drop() }

fn (state &EditorState) newest_selection() ?Selection {
	for item in state.selections { if item.id == state.newest_selection_id { return item } }
	return none
}

pub enum EditorFlag {
	pending_rename
	read_only
	word_completions_enabled
	edit_prediction_preview_active
	show_predictions_in_menu
	linked_edits_enabled
}

pub fn (mut editor Editor) set_flag(flag EditorFlag, value bool) {
	mut guard := write_recover(&editor.cell)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	match flag {
		.pending_rename { state.pending_rename = value }
		.read_only { state.read_only = value }
		.word_completions_enabled { state.word_completions_enabled = value }
		.edit_prediction_preview_active { state.edit_prediction_preview_active = value }
		.show_predictions_in_menu { state.show_predictions_in_menu = value }
		.linked_edits_enabled { state.linked_edits_enabled = value }
	}
}

pub fn (mut editor Editor) set_selections(values []Selection, newest u64) {
	mut guard := write_recover(&editor.cell)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.selections = values
	state.newest_selection_id = newest
}

pub fn (editor &Editor) selections() []Selection {
	mut guard := read_recover(&editor.cell)
	defer { guard.drop() }
	return guard.get().selections.clone()
}

pub fn (mut editor Editor) install_menu(menu Menu) {
	mut guard := write_recover(&editor.cell)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.completion_menu = [menu]
	state.code_actions = []Entity{}
}

pub fn (editor &Editor) menu_id() ?u64 {
	mut guard := read_recover(&editor.cell)
	defer { guard.drop() }
	if guard.get().completion_menu.len == 0 { return none }
	return guard.get().completion_menu[0].id
}

pub interface MenuCallback[R] {
mut:
	with_menu(mut menu Menu) R
	without_menu() R
}

pub fn (value &Menu) clone() Menu {
	mut tasks := []arc.Arc[Task]{}
	for index in 0 .. value.filter_tasks.len { tasks << value.filter_tasks[index].clone() }
	return Menu{ id: value.id, source: value.source, initial_position: value.initial_position, initial_query: value.initial_query, is_incomplete: value.is_incomplete, buffer: value.buffer.clone(), completions: value.completions.clone(), native: value.native.clone(), entries: value.entries.clone(), selected_item: value.selected_item, visible: value.visible, filter_tasks: tasks }
}

pub fn (mut editor Editor) install_code_actions(menu Entity) {
	mut guard := write_recover(&editor.cell)
	defer { guard.drop() }
	mut state := unsafe { guard.get() }
	state.completion_menu = []Menu{}
	state.code_actions = [menu]
}
