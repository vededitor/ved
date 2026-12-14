// SPDX-License-Identifier: GPL-3.0-or-later
module keymapeditor

pub const no_action_arguments_text = '<no arguments>'
pub const columns = 6

// settings::KeybindSource's precedence and display order.
pub enum KeybindSource {
	user
	vim
	base
	defaults
	unknown
}

pub enum FilterState {
	all
	conflicts
}

pub struct SearchMode {
pub:
	keystroke bool
	exact     bool
}

pub struct SourceFilters {
pub mut:
	user         bool = true
	zed_defaults bool = true
	vim_defaults bool = true
}

pub struct Modifiers {
pub:
	control  bool
	alt      bool
	shift    bool
	platform bool
	function bool
}

pub struct Keystroke implements IClone {
pub mut:
	key          string
	modifiers    Modifiers
	key_char     string
	has_key_char bool
}

pub struct Point {
pub:
	x f32
	y f32
}

pub enum ScrollStrategy {
	top
	center
}

pub enum PredicateKind {
	identifier
	equal
	not_equal
	descendant
	negate
	conjunction
	disjunction
}

pub struct PredicateNode implements IClone {
pub:
	kind  PredicateKind
	name  string
	other string
	left  int = -1
	right int = -1
}

// An owning arena replaces recursive Box nodes. No node reference escapes a call.
pub struct Predicate implements IClone {
pub:
	nodes []PredicateNode
	root  int
}

pub struct ParsedContext implements IClone {
pub:
	present   bool
	predicate Predicate
}

pub struct ActionMapping implements IClone {
pub:
	keystrokes  []Keystroke
	context     string
	has_context bool
}

pub struct ConflictOrigin implements Copy {
pub:
	override_source   KeybindSource
	overridden_source KeybindSource
	has_overridden    bool
	index             int
}

pub struct KeybindConflict {
pub:
	first_conflict_index      int
	remaining_conflict_amount int
}

pub struct ConflictGroup implements IClone {
pub:
	keystrokes []Keystroke
	context    ParsedContext
pub mut:
	origins []ConflictOrigin
}

pub struct ConflictState implements IClone {
pub:
	conflicts          []?ConflictOrigin
	groups             []ConflictGroup
	has_user_conflicts bool
}

pub struct SyntaxHighlightedText implements Owned, IClone {
pub:
	text     string
	language NativeHandle
}

pub struct KeybindContextString implements Owned, IClone {
pub:
	local_context bool
	text          string
	languages     []NativeHandle
}

pub struct KeyBinding implements IClone {
pub:
	keystrokes []Keystroke
	source     KeybindSource
}

pub struct KeybindInformation implements Owned, IClone {
pub:
	keystroke_text       string
	binding              KeyBinding
	context              KeybindContextString
	source               KeybindSource
	is_no_action         bool
	is_unbound_by_unbind bool
}

pub struct ActionInformation implements Owned, IClone {
pub:
	name              string
	humanized_name    string
	arguments         []SyntaxHighlightedText
	documentation     string
	has_documentation bool
	has_schema        bool
}

pub struct ProcessedBinding implements Owned, IClone {
pub:
	mapped      bool
	info        KeybindInformation
	action_info ActionInformation
}

pub struct BindingSelection implements Owned {
pub:
	present bool
	index   int
	value   ProcessedBinding
}

pub struct NativeBinding implements IClone {
pub:
	keystrokes    []Keystroke
	source        KeybindSource = .unknown
	context       string
	has_context   bool
	action_name   string
	arguments     string
	has_arguments bool
	no_action     bool
	unbind        bool
	unbind_action string
}

pub struct ActionSpec implements IClone {
pub:
	name              string
	humanized_name    string
	documentation     string
	has_documentation bool
	has_schema        bool
}

pub struct Catalog implements Owned, IClone {
pub:
	bindings       []NativeBinding
	actions        []ActionSpec
	no_action_name string
	languages      []NativeHandle
}

pub struct StringCandidate implements IClone {
pub:
	id   int
	text string
}

pub struct StringMatch implements IClone {
pub:
	candidate_id int
	score        f64
	positions    []int
	text         string
}

pub struct ProcessedBindings implements Owned {
pub:
	bindings   []ProcessedBinding
	candidates []StringCandidate
	schemas    []string
}

pub struct HumanizedActionNameCache implements IClone {
pub:
	names map[string]string
}

pub enum PreviousEditKind {
	scroll
	binding
}

pub struct PreviousEdit implements IClone {
pub:
	kind        PreviousEditKind
	mapping     ActionMapping
	action_name string
	fallback    Point
}

pub enum Action {
	edit_binding
	create_binding
	open_create_keybinding_modal
	delete_binding
	copy_action
	copy_context
	toggle_conflict_filter
	toggle_no_action_bindings
	toggle_keystroke_search
	toggle_exact_keystroke_matching
	show_matching_keybinds
	toggle_user
	toggle_defaults
	toggle_vim
	select_next
	select_previous
	select_first
	select_last
	focus_search
	open_keymap_file
	confirm
	cancel
	focus_next
	focus_previous
	show_matching_bindings
}

pub enum RequestKind {
	setup_temp_directory
	load_catalog
	fuzzy_match
	telemetry_timer
	create_arguments_buffer
	save_binding
	remove_binding
	context_language
	load_json_language
	load_context_language
}

pub struct Request implements Owned, IClone {
pub:
	kind              RequestKind
	target            WeakHandle
	workspace         WeakHandle
	owners            []NativeHandle
	delay_ms          int
	action_query      string
	keystroke_query   []Keystroke
	exact             bool
	candidates        []StringCandidate
	binding           ProcessedBinding
	mapping           ActionMapping
	arguments         string
	has_arguments     bool
	create            bool
	path              string
	file_name         string
	detached          bool = true
	restore_selection bool
	scroll_after      bool
	aliases           map[string]string
	platform          string
pub mut:
	token  u64
	leases []NativeHandle
}

pub struct RequestBatch implements Owned {
pub mut:
	values []Request
}

pub enum EffectKind {
	dispatch_action
	stop_propagation
	notify
	global_changed
	register_actions
	register_item
	activate_item
	add_item
	clear_input
	focus
	select_all
	scroll
	set_scroll_offset
	start_recording
	stop_recording
	clear_keystrokes
	set_keystrokes
	clipboard
	telemetry
	dismiss_modal
	status_toast
	configure_editor
	configure_context_input
	context_menu
	log_error
}

pub struct Effect implements Owned, IClone {
pub:
	kind                EffectKind
	target              u64
	index               int
	strategy            ScrollStrategy
	point               Point
	text                string
	detail              string
	value               bool
	actions             []Action
	keystrokes          []Keystroke
	context_completions []string
	owners              []NativeHandle
	weak_owners         []WeakHandle
pub mut:
	dispatched bool
}

pub struct EffectBatch implements Owned {
pub:
	values []Effect
}

pub struct NativeResources implements Owned {
pub:
	identity     NativeHandle
	focus        NativeHandle
	filter       NativeHandle
	keystrokes   NativeHandle
	table        NativeHandle
	columns      NativeHandle
	subscription NativeHandle
}

pub struct Observer implements Owned {
pub:
	started_ms i64
	lease      NativeHandle
}

pub struct KeymapEditor implements Owned {
pub:
	identity  NativeHandle
	workspace WeakHandle
	host      Host
pub mut:
	resources               []NativeHandle
	focus                   NativeHandle
	filter_input            NativeHandle
	keystroke_input         NativeHandle
	table                   NativeHandle
	widths                  NativeHandle
	keybindings             []ProcessedBinding
	conflicts               ConflictState
	filter_state            FilterState
	source_filters          SourceFilters
	show_no_action_bindings bool = true
	search_mode             SearchMode
	action_query            string
	keystroke_query         []Keystroke
	candidates              []StringCandidate
	matches                 []StringMatch
	selected_index          ?int
	context_menus           []MenuModel
	previous_edits          []PreviousEdit
	names                   HumanizedActionNameCache
	show_hover_menus        bool = true
	actions_with_schemas    []string
	actions                 []ActionSpec
	no_action_name          string
	temp_worktrees          []NativeHandle
	temp_dirs               []NativeHandle
	temp_path               string
	requests                []Request
	effects                 []Effect
	observers               []Observer
	next_token              u64
	latest_query            u64
	latest_catalog          u64
	scroll_offset           Point
}

pub struct MenuEntry implements IClone {
pub:
	label     string
	action    Action
	disabled  bool
	checked   bool
	separator bool
	header    bool
}

pub struct MenuModel implements Owned, IClone {
pub:
	entries  []MenuEntry
	position Point
	owners   []NativeHandle
	target   WeakHandle
}

pub enum Icon {
	pencil
	warning
	info
	filter
	keyboard
	case_sensitive
	arrow_up_right
	check
}

pub enum RowButtonBehavior {
	disabled
	edit
	user_conflict
	overridden_matching
}

pub struct RowButton implements IClone {
pub:
	id            string
	icon          Icon
	warning       bool
	disabled      bool
	tooltip       string
	tooltip_meta  string
	visible_group string
	behavior      RowButtonBehavior
	compact       bool = true
	square        bool = true
}

pub struct RowRender implements IClone {
pub:
	index            int
	binding_index    int
	group            string
	action           string
	arguments        string
	context          string
	source           string
	keystrokes       []Keystroke
	vim              bool
	muted_action     bool
	muted_arguments  bool
	local_context    bool
	selected         bool
	interactive      bool
	error_background bool
	dimmed           bool
	action_tooltip   bool
	context_tooltip  bool
	has_schema       bool
	no_arguments     bool
	override_tooltip string
	documentation    string
	action_text      StyledText
	arguments_text   StyledText
	context_text     StyledText
	button           RowButton
	languages        []NativeHandle
}

pub struct EditorRender implements Owned {
pub:
	owner                     WeakHandle
	owners                    []NativeHandle
	rows                      []RowRender
	headers                   []string
	column_widths             []f64
	column_resizable          []bool
	filter                    MenuModel
	menus                     []MenuModel
	actions                   []Action
	no_matches                string
	show_keystroke_search     bool
	exact_match               bool
	key_context               []string
	include_platform_defaults bool = true
	styles                    map[string]string
}

pub enum Severity {
	warning
	error
}

pub struct InputError implements IClone {
pub:
	severity Severity
	content  string
}

pub struct FocusState implements Owned, IClone {
pub:
	handles []NativeHandle
}

pub struct ModalResources implements Owned {
pub:
	identity   NativeHandle
	keystrokes NativeHandle
	context    NativeHandle
	actions    []NativeHandle
	filesystem NativeHandle
	arguments  []ArgumentsEditor
}

pub struct Modal implements Owned {
pub:
	identity   NativeHandle
	parent     NativeHandle
	workspace  WeakHandle
	filesystem NativeHandle
	host       Host
pub mut:
	creating             bool
	editing              ProcessedBinding
	editing_index        int
	keystroke_input      NativeHandle
	context_input        NativeHandle
	action_inputs        []NativeHandle
	arguments_inputs     []ArgumentsEditor
	backing_owners       []NativeHandle
	languages            []NativeHandle
	contexts             []string
	action_names         map[string]string
	selected_action_name string
	has_selected_action  bool
	action_query         string
	context_query        string
	keystrokes           []Keystroke
	errors               []InputError
	focus                FocusState
	focused_id           u64
	completions_ids      []u64
	requests             []Request
	effects              []Effect
	next_token           u64
	dismissed            bool
}

pub struct ArgumentsEditor implements Owned, IClone {
pub:
	identity  NativeHandle
	focus     NativeHandle
	workspace WeakHandle
pub mut:
	editor           NativeHandle
	is_loading       bool = true
	text             string
	placeholder      string
	read_only        bool = true
	requests         []Request
	buffers          []NativeHandle
	projects         []NativeHandle
	languages        []NativeHandle
	effects          []Effect
	backup_temp_dirs []NativeHandle
}

pub struct ArgumentResources implements Owned {
pub:
	identity NativeHandle
	editor   NativeHandle
	focus    NativeHandle
}

pub struct ArgumentsRender implements Owned {
pub:
	owners     []NativeHandle
	border     string
	loading    bool
	text_style map[string]string
	styles     map[string]string
}

pub struct ModalRender implements Owned {
pub:
	owner                     WeakHandle
	owners                    []NativeHandle
	title                     string
	documentation             string
	context                   []string
	include_platform_defaults bool = true
	matching_label            string
	matching_count            int
	show_action               bool
	show_arguments            bool
	errors                    []InputError
	actions                   []Action
	styles                    map[string]string
}

pub struct TextRun {
pub:
	length int
	style  int = -1
}

pub struct HighlightSpan {
pub:
	start int
	end   int
	style int
}

pub struct StyledText implements IClone {
pub:
	text  string
	runs  []TextRun
	muted bool
}

pub struct Completion implements IClone {
pub:
	start int
	end   int
	label string
	text  string
}

pub struct CompletionResponse implements IClone {
pub:
	completions []Completion
	incomplete  bool
}

pub enum BindingOperationKind {
	add
	replace
	remove
}

pub struct BindingTarget implements IClone {
pub:
	context       string
	has_context   bool
	keystrokes    []Keystroke
	action_name   string
	arguments     string
	has_arguments bool
}

pub struct BindingOperation implements Owned, IClone {
pub:
	kind          BindingOperationKind
	target        BindingTarget
	source        BindingTarget
	target_source KeybindSource
}

pub struct Telemetry implements IClone {
pub:
	new_keybinding     string
	removed_keybinding string
	source             string
}

pub struct TempBuffer implements Owned {
pub:
	buffer      NativeHandle
	backup_dirs []NativeHandle
	path        string
}

pub struct TemporaryDirectory implements Owned {
pub:
	owner NativeHandle
	path  string
}

pub struct SqlRequest implements Owned, IClone {
pub:
	sql          string
	workspace_id u64
	item_id      u64
	alive_items  []u64
}

pub struct KeymapEventChannel {
pub mut:
	installed bool
}

pub struct WorkspaceState implements Owned {
pub:
	identity NativeHandle
pub mut:
	editors      []KeymapEditor
	active_index ?int
}

pub struct ModalSelection implements Owned {
pub mut:
	values []Modal
}

pub struct BindingInformationList implements Owned {
pub:
	values []KeybindInformation
}

pub struct BindingContextList implements Owned {
pub:
	values []KeybindContextString
}

pub struct MutationContext implements Owned, IClone {
pub:
	filesystem         NativeHandle
	keyboard_mapper    NativeHandle
	deprecated_aliases map[string]string
	platform           string
}

pub struct RequestSelection implements Owned {
pub:
	values []Request
}

pub struct MatchBatch implements Owned {
pub:
	values []StringMatch
}

pub struct BackingResources implements Owned {
pub:
	worktree  NativeHandle
	directory NativeHandle
	path      string
}

pub struct AssetPaths implements Owned {
pub:
	defaults string
	vim      string
	bases    []string
}

pub struct MutationCompletion implements Owned {
pub:
	token          u64
	kind           RequestKind
	target         WeakHandle
	workspace      WeakHandle
	succeeded      bool
	message        string
	mapping        ActionMapping
	action_name    string
	humanized_name string
}

pub struct CatalogMetadata implements Owned, IClone {
pub:
	bindings       []NativeBinding
	actions        []ActionSpec
	no_action_name string
}

pub struct CatalogCompletion implements Owned {
pub:
	token   u64
	target  WeakHandle
	catalog Catalog
}

pub struct BackingCompletion implements Owned {
pub:
	token   u64
	target  WeakHandle
	backing BackingResources
}

pub struct ArgumentsCompletion implements Owned {
pub:
	token     u64
	target    WeakHandle
	succeeded bool
	message   string
	editors   []NativeHandle
	buffers   []TempBuffer
	projects  []NativeHandle
	languages []NativeHandle
}

pub struct ActionRegistryMetadata implements Owned {
pub:
	actions        []ActionSpec
	no_action_name string
}

pub struct ContextLanguageCompletion implements Owned {
pub:
	token    u64
	target   WeakHandle
	language NativeHandle
	contexts []string
}
