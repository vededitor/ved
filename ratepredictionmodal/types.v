module ratepredictionmodal

import sync.arc

pub const feature_flag_name = 'predict-edits-rate-completions'

pub struct Resource implements Drop {
pub:
	id      u64
	release fn (u64) = noop_release
}

fn noop_release(_ u64) {}

@[markused]
pub fn (mut value Resource) drop() { value.release(value.id) }

pub fn resource(id u64) arc.Arc[Resource] { return arc.new(Resource{ id: id }) }

pub struct Point {
pub:
	row    int
	column int
}

pub struct Range {
pub:
	start int
	end   int
}

pub struct PointRange {
pub:
	start Point
	end   Point
}

pub struct Snapshot {
pub:
	text     string
	path     ?string
	language string
}

pub fn snapshot(text string, path ?string) arc.Arc[Snapshot] {
	return arc.new(Snapshot{ text: text, path: path })
}

pub struct Edit implements IClone {
pub:
	range Range
	text  string
}

pub struct CursorPosition {
pub:
	anchor int
	offset int
}

pub enum ContextSource {
	current_file
	other
}

pub struct RelatedExcerpt implements IClone {
pub:
	text           string
	row_range      Range
	context_source ContextSource
}

pub struct RelatedFile implements IClone {
pub:
	path     string
	excerpts []RelatedExcerpt
}

pub enum InputVersion {
	v2
	v3
}

pub struct Inputs implements IClone {
pub:
	version InputVersion
	// Event bodies are produced by the external zeta_prompt::write_event adapter.
	events          []string
	related_files   []RelatedFile
	cursor_path     string
	cursor_excerpt  string
	cursor_offset   int
	cursor_position Point
}

pub enum Trigger {
	testing
	diagnostics
	diagnostic_navigation
	cli
	explicit
	buffer_edit
	lsp_completion_accepted
	prediction_accepted
	prediction_partially_accepted
	editor_created
	provider_changed
	user_info_changed
	vim_mode_changed
	settings_changed
	other
}

pub struct Prediction {
pub:
	id              string
	snapshot        arc.Arc[Snapshot]
	buffer          arc.Arc[Snapshot]
	inputs          arc.Arc[Inputs]
	edits           []Edit
	editable_range  ?Range
	cursor_position ?CursorPosition
	trigger         Trigger
}

pub fn (p &Prediction) clone() Prediction {
	return Prediction{ id: p.id.clone(), snapshot: p.snapshot.clone(), buffer: p.buffer.clone(), inputs: p.inputs.clone(), edits: p.edits.clone(), editable_range: p.editable_range, cursor_position: p.cursor_position, trigger: p.trigger }
}

pub enum Rating {
	positive
	negative
}

pub struct RatingRecord implements IClone {
pub:
	prediction_id  string
	rating         Rating
	feedback       string
	expected_patch ?string
}

pub struct Store {
pub:
	identity arc.Arc[Resource]
pub mut:
	predictions []Prediction
	ratings     []RatingRecord
}

pub fn (store &Store) is_rated(id &string) bool {
	for rating in store.ratings { if rating.prediction_id == *id { return true } }
	return false
}

pub enum RatePredictionView {
	suggested_edits
	raw_input
}

pub fn (view RatePredictionView) name() string {
	return match view {
		.suggested_edits { 'Suggested Edits' }
		.raw_input { 'Recorded Events & Input' }
	}
}

/// Rates the active completion with a thumbs up.
/// Rates the active completion with a thumbs down.
/// Navigates to the next edit in the completion history.
/// Navigates to the previous edit in the completion history.
/// Focuses on the completions list.
/// Previews the selected completion.
pub enum Action {
	dismiss
	confirm
	previous
	previous_edit
	next
	next_edit
	first
	last
	thumbs_up
	thumbs_down
	focus_predictions
	preview
	suggested_edits
	raw_input
	choose_failure
	choose_prediction
}

pub enum Operation {
	try_global
	new_focus
	resolve_anchors
	toggle_modal
	telemetry
	observe
	new_editor
	new_buffer
	new_diff
	new_markdown
	subscribe_buffer
	configure_editor
	set_base_text
	set_excerpts
	add_diff
	splice_inlays
	rate_prediction
	focus
	set_language
}

pub struct EditorConfig {
pub:
	read_only                  bool
	multiline                  bool
	expand_all_hunks           bool
	disable_inline_diagnostics bool
	disable_gutter             bool
	disable_code_actions       bool
	disable_runnables          bool
	disable_bookmarks          bool
	disable_breakpoints        bool
	disable_wrap_guides        bool
	disable_edit_predictions   bool
	disable_line_numbers       bool
	disable_indent_guides      bool
	disable_scrollbars         bool
	disable_minimap            bool
	wrap_editor_width          bool
	feedback_completions       bool
	placeholder                string
}

pub struct Inlay implements IClone {
pub:
	id             int
	kind           string
	position       int
	label          string
	parameter_hint bool
	resolved       bool
}

pub struct Request {
pub:
	operation    Operation
	entity       u64
	other_entity u64
	text         string
	other        string
	flag         bool
	config       EditorConfig
	ranges       []PointRange
	inlays       []Inlay
	rating       ?Rating
	patch        ?string
}

pub struct Reply {
pub:
	handles []arc.Arc[Resource]
	text    string
	flag    bool
}

pub struct Preview {
pub:
	text          string
	visible_range ?PointRange
}

pub interface Host {
mut:
	invoke(request Request) !Reply
	build_result(prediction &Prediction) !Preview
	anchor_to_result(prediction &Prediction, anchor int) int
	unified_diff(before &string, after &string) !string
	current_editable_text(prediction &Prediction, range Range) !string
}

pub struct PlaceholderHost {}

pub fn (mut host PlaceholderHost) invoke(request Request) !Reply {
	return error('ratepredictionmodal external dependency ${request.operation} is not connected')
}

pub fn (mut host PlaceholderHost) build_result(_ &Prediction) !Preview {
	return error('EditPreview.build_result_buffer is not connected')
}

pub fn (mut host PlaceholderHost) anchor_to_result(_ &Prediction, _ int) int {
	panic('EditPreview.anchor_to_offset_in_result is not connected')
}

pub fn (mut host PlaceholderHost) unified_diff(_ &string, _ &string) !string {
	return error('language.unified_diff is not connected')
}

pub fn (mut host PlaceholderHost) current_editable_text(_ &Prediction, _ Range) !string {
	return error('BufferSnapshot.text_for_range is not connected')
}

fn allocate(request Request, mut host Host) !arc.Arc[Resource] {
	mut reply := host.invoke(request)!
	if reply.handles.len == 0 { return error('native adapter returned no entity') }
	return reply.handles.pop()
}

pub struct DiffTask {
pub:
	diff     arc.Arc[Resource]
	new_text string
	old_text string
}

pub fn (task &DiffTask) run(mut host Host) ! {
	host.invoke(Request{ operation: .set_base_text, entity: task.diff.get().id, text: task.old_text.clone(), other: task.new_text.clone() })!
}

pub struct ExpectedBufferSubscription {
pub:
	owner    arc.Arc[Resource]
	diff     arc.Arc[Resource]
	original arc.Arc[Snapshot]
}

pub struct ActivePrediction {
pub:
	prediction          Prediction
	feedback_editor     arc.Arc[Resource]
	expected_buffer     arc.Arc[Resource]
	expected_editor     arc.Arc[Resource]
	formatted_inputs    arc.Arc[Resource]
	subscription        ExpectedBufferSubscription
	predicted_diff_task DiffTask
pub mut:
	expected_diff_task DiffTask
	feedback           string
	expected_text      string
}

pub struct RatePredictionsModal {
pub:
	ep_store          arc.Arc[Resource]
	language_registry arc.Arc[Resource]
	diff_editor       arc.Arc[Resource]
	identity          arc.Arc[Resource]
	subscription      arc.Arc[Resource]
pub mut:
	active_prediction     []ActivePrediction
	selected_index        int
	current_view          RatePredictionView
	failure_menu_deployed bool
}

pub struct Context {
pub mut:
	dismissals    int
	notifications int
	focused       u64
}

pub struct Ui {
pub mut:
	kind        string
	id          string
	label       string
	icon        string
	color       string
	tooltip     string
	styles      []string
	children    []Ui
	actions     []Action
	selected    bool
	focused     bool
	disabled    bool
	entity      u64
	index       int
	width       f32
	weak        []arc.Weak[Resource]
	predictions []Prediction
	height      f32
}

pub struct Theme {
pub:
	buffer_font      string
	buffer_font_size f32
	base_icon        string = 'ZedPredict'
}

pub struct FailureMode {
pub:
	key         string
	description string
}

pub const failure_modes = [
	FailureMode{'@location', 'Unexpected location'},
	FailureMode{'@malformed', 'Incomplete, cut off, or syntax error'},
	FailureMode{'@deleted', 'Deleted code that should be kept (use `@reverted` if it undid a recent edit)'},
	FailureMode{'@style', 'Wrong coding style or conventions'},
	FailureMode{'@repetitive', 'Repeated existing code'},
	FailureMode{'@hallucinated', 'Referenced non-existent symbols'},
	FailureMode{'@formatting', 'Wrong indentation or structure'},
	FailureMode{'@aggressive', 'Changed more than expected'},
	FailureMode{'@conservative', 'Too cautious, changed too little'},
	FailureMode{'@context', 'Ignored or misunderstood context'},
	FailureMode{'@reverted', 'Undid recent edits'},
	FailureMode{'@cursor_position', 'Cursor placed in unhelpful position'},
	FailureMode{'@whitespace', 'Unwanted whitespace or newline changes'},
]

pub struct TextBuffer {
pub mut:
	text string
}
