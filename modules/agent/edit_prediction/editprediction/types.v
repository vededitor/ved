// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

import modules.text.bufferdiff as text

pub const event_count_max = 10
pub const recent_path_count_max = 20
pub const change_grouping_line_span = u32(8)
pub const edit_history_diff_size_limit = u64(6144)
pub const collaborator_edit_locality_context_tokens = 512
pub const git_changed_file_sets_commit_limit = 100
pub const last_change_grouping_time_ns = u64(1_000_000_000)
pub const legacy_consent_key = 'zed_predict_data_collection_choice'
pub const reject_request_debounce_ns = u64(15_000_000_000)
pub const request_timeout_backoff_ns = u64(10_000_000_000)
pub const settled_ttl_ns = u64(300_000_000_000)
pub const settled_quiescence_ns = u64(10_000_000_000)
pub const capture_max_future_events = 4
pub const settled_max_editable_region_bytes = u64(4096)
pub const throttle_timeout_ns = u64(300_000_000)

pub struct OptionalString implements IClone {
pub:
	present bool
	value   string
}

pub fn some_string(value string) OptionalString {
	return OptionalString{ present: true, value: value }
}

pub struct Duration implements Copy {
pub:
	seconds     u64
	nanoseconds u32
}

pub enum ModelKind {
	zeta
	fim
	sweep_prompt
	mercury
}

pub struct EditPredictionModel implements IClone {
pub:
	kind       ModelKind
	fim_format string
}

pub struct Zeta2RawConfig implements IClone {
pub:
	model_id    OptionalString
	environment OptionalString
	format      string
}

pub enum Provider {
	zed
	mercury
	ollama
	open_ai
	copilot
	codestral
	none
}

pub enum DataCollectionChoice {
	default_choice
	enabled
	disabled
}

pub enum PredictionMode {
	eager
	subtle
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

pub enum EditorTrigger {
	diagnostic_navigation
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

pub enum RejectReason {
	canceled
	empty
	interpolated_empty
	interpolate_failed
	patch_apply_failed
	replaced
	current_preferred
	discarded
	rejected
}

pub enum ShownWith {
	inline_completion
	jump
	other
}

pub enum Rating {
	positive
	negative
}

pub struct Settings implements IClone {
pub mut:
	provider          Provider = .zed
	disable_ai        bool
	data_collection   DataCollectionChoice
	provider_explicit bool
	mode              PredictionMode
}

pub struct UserState implements IClone {
pub mut:
	present                            bool
	staff                              bool
	organization_id                    OptionalString
	organization_configuration_present bool
	feedback_enabled                   bool = true
	no_active_subscription             bool
	excluded_from_plan                 bool
	has_credentials                    bool
	usage                              []Usage
}

pub struct Usage implements Copy {
pub:
	amount u64
	limit  ?u64
}

pub struct File implements IClone {
pub:
	worktree_id   u64
	relative_path string
	full_path     string
	path_valid    bool = true
	local         bool = true
	private       bool
	owners        NativeOwners
}

pub struct Buffer implements IClone {
pub:
	entity_id u64
	text      text.TextSnapshot
	file      []File
	owners    NativeOwners
}

pub struct Repository implements IClone {
pub:
	path         string
	origin_url   OptionalString
	upstream_url OptionalString
	head_sha     OptionalString
	owners       NativeOwners
}

pub struct ProjectSnapshot implements IClone {
pub:
	filesystem     NativeOwners
	entity_id      u64
	active_entry   ?u64
	entries        []ProjectEntry
	opened_buffers []Buffer
	worktree_ids   []u64
	repositories   []RepositoryEntry
	node_runtime   NativeOwners
	owners         NativeOwners
}

pub struct ProjectEntry implements IClone {
pub:
	id   u64
	path ProjectPath
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct RepositoryEntry implements IClone {
pub:
	path       ProjectPath
	repository Repository
}

pub struct RecentFile implements IClone {
pub mut:
	path            string
	cursor_position ?u64
}

pub struct RelatedFile implements IClone {
pub mut:
	path                string
	max_row             u32
	excerpts            []RelatedExcerpt
	in_open_source_repo bool
	buffer              []Buffer
}

pub struct RelatedExcerpt implements IClone {
pub:
	rows           text.RowRange
	text           string
	order          u64
	context_source string = 'lsp'
}

pub struct Event implements IClone {
pub:
	path                string
	old_path            string
	diff                string
	old_range           text.ByteRange
	new_range           text.ByteRange
	predicted           bool
	in_open_source_repo bool
}

pub struct StoredEvent implements IClone {
pub:
	event                SharedEvent
	old_snapshot         text.TextSnapshot
	new_snapshot_version text.Version
	total_edit_range     text.AnchorRange
	file_context         []FileContextRef
}

pub struct StoredEvents implements Owned, IClone {
pub mut:
	values []StoredEvent
}

pub struct GitChangedFileSets implements IClone {
pub:
	sets [][]string
}

pub struct StoredFileContext implements IClone {
pub mut:
	uncommitted_diff           NativeOwners
	git_changed_file_sets      []GitChangedFileSets
	git_changed_file_sets_task []SharedTask
}

pub struct FileContextEntry implements IClone {
pub:
	path    ProjectPath
	id      u64
	context WeakFileContext
}

pub struct LicenseWatcher implements IClone {
pub:
	worktree_id u64
	open_source bool
	owners      NativeOwners
}

pub struct RegisteredBuffer implements IClone {
pub mut:
	entity_id     u64
	file          []File
	snapshot      text.TextSnapshot
	last_position ?text.Anchor
	subscriptions NativeOwners
}

pub struct LastEvent implements IClone {
pub mut:
	sequence                       u64
	old_snapshot                   text.TextSnapshot
	new_snapshot                   text.TextSnapshot
	old_file                       []File
	new_file                       []File
	latest_edit_range              text.AnchorRange
	total_edit_range               text.AnchorRange
	total_edit_range_at_last_pause ?text.AnchorRange
	predicted                      bool
	after_pause_snapshot           []text.TextSnapshot
	last_edit_at                   ?u64
	file_context                   []FileContextRef
}

pub struct LastEvents implements Owned {
pub mut:
	values []LastEvent
}

pub struct PromptHistoryBoundary implements IClone {
pub:
	first_event_sequence u64
	snapshot             []text.TextSnapshot
}

pub struct CaptureSample implements IClone {
pub mut:
	context                       SharedTask
	editable_path                 string
	editable_offset_range         text.ByteRange
	next_edit_cursor_offset       ?u64
	future_edit_history_events    []SharedEvent
	navigation_history            []RecentFile
	edit_events_before_quiescence u64
	prompt_history_boundary       []PromptHistoryBoundary
}

pub struct PendingPredictionCapture implements IClone {
pub mut:
	request_id             string
	buffer_id              u64
	editable_range         text.AnchorRange
	before_text            string
	predicted_text         string
	ts_error_count_before  u64
	ts_error_count_after   u64
	organization_id        OptionalString
	can_collect_data       bool
	is_in_open_source_repo bool
	sample                 []CaptureSample
	model_version          OptionalString
	enqueued_at            u64
	last_edit_at           u64
	e2e_latency            Duration
}

pub struct Edit implements IClone {
pub:
	range text.AnchorRange
	text  string
}

pub struct EditList implements Owned, IClone {
pub:
	present bool
	values  []Edit
}

pub struct EditPrediction implements IClone {
pub:
	id              string
	buffer          Buffer
	snapshot        text.TextSnapshot
	edits           []Edit
	cursor_position ?text.Anchor
	cursor_offset   u64 // Offset into the inserted text from the cursor anchor.
	editable_range  ?text.AnchorRange
	preview_text    text.TextSnapshot
	inputs_json     string
	inputs_error    OptionalString
	model_version   OptionalString
	trigger         Trigger
}

// A prediction response that was returned from the provider, whether it was ultimately valid or not.
pub struct PredictionResult implements IClone {
pub:
	prediction    EditPrediction
	reject_reason ?RejectReason
	e2e_latency   Duration
}

pub struct CurrentPrediction implements IClone {
pub mut:
	requested_by u64
	prediction   EditPrediction
	was_shown    bool
	shown_with   ?ShownWith
	e2e_latency  Duration
}

pub enum PredictionAtKind {
	local
	jump
}

pub struct BufferPrediction implements IClone {
pub:
	kind       PredictionAtKind
	prediction EditPrediction
}

pub struct PredictionsAt implements Owned {
pub:
	values []BufferPrediction
}

pub struct RequestMetadata implements IClone {
pub:
	request_id    string
	model_version OptionalString
}

pub struct RefreshStamp implements Copy {
pub:
	buffer_id u64
	at        u64
}

pub enum RefreshPhase {
	debounce
	throttle
	requesting
	finished
}

pub struct PendingPrediction implements IClone {
pub mut:
	throttle_entity         u64
	id                      u64
	buffer                  Buffer
	project                 NativeOwners
	position                text.Anchor
	trigger                 Trigger
	drop_on_cancel          bool
	phase                   RefreshPhase
	wake_at                 u64
	last_refresh_at_enqueue ?RefreshStamp
	task                    []SharedTask
	request                 []RequestContinuation
	completed               []RequestMetadata
}

pub struct ProjectState implements Owned, IClone {
pub mut:
	id                    u64
	project               []WeakHandle
	events                []StoredEvent
	last_event            []LastEvent
	next_event_sequence   u64
	recently_viewed_files []RecentFile
	recently_opened_files []RecentFile
	registered_buffers    []RegisteredBuffer
	file_contexts         []FileContextEntry
	current_prediction    []CurrentPrediction
	last_edit_source      OptionalString
	next_pending_id       u64
	pending_predictions   []PendingPrediction
	pending_captures      []PendingPredictionCapture
	debug_channel         NativeOwners
	last_refresh          ?RefreshStamp
	cancelled_ids         []u64
	excerpt_store         NativeOwners
	license_watchers      []LicenseWatcher
	subscriptions         NativeOwners
	copilot               NativeOwners
}

pub struct DebugMetadata implements IClone {
pub:
	label string
	value string
}

pub enum DebugKind {
	context_started
	context_finished
	prediction_started
	prediction_finished
}

pub struct DebugEvent implements IClone {
pub:
	kind       DebugKind
	project_id u64
	timestamp  u64
	metadata   []DebugMetadata
	buffer     []WeakHandle
	position   text.Anchor
	text       OptionalString
}

pub struct EditHistoryContextEntry implements IClone {
pub:
	buffer Buffer
	range  text.AnchorRange
}

pub struct ModelInput implements IClone {
pub:
	project                 NativeOwners
	buffer                  Buffer
	snapshot                text.TextSnapshot
	position                text.Anchor
	events                  []SharedEvent
	stored_events           []StoredEvent
	related_files           []RelatedFile
	editable_context        []SharedTask
	mode                    PredictionMode
	trigger                 Trigger
	diagnostic_search_range text.PointRange
	debug_channel           NativeOwners
	can_collect_data        bool
	is_open_source          bool
	allow_jump              bool
}

pub struct CapturedContext implements IClone {
pub:
	repository_url          OptionalString
	revision                OptionalString
	uncommitted_diff        OptionalString
	buffer_diagnostics_json []string
	editable_context        []RelatedFile
}

pub struct KeptRate implements Copy {
pub:
	candidate_new     u64
	reference_new     u64
	candidate_deleted u64
	reference_deleted u64
	kept              u64
	correctly_deleted u64
	discarded         u64
	context           u64
	kept_rate         f64
	recall_rate       f64
}

pub struct EditPredictionStore implements Owned {
pub mut:
	identity                       NativeOwners
	client                         NativeOwners
	user_store                     NativeOwners
	llm_token                      NativeOwners
	credentials                    NativeOwners
	mercury                        NativeOwners
	fetch_experiments_task         []HttpTask
	user_store_subscription        NativeOwners
	projects                       []ProjectState
	update_required                bool
	model                          EditPredictionModel
	raw_config                     []Zeta2RawConfig
	request_backoff_until          ?u64
	preferred_experiment           OptionalString
	available_experiments          []string
	legacy_data_collection_enabled bool
	rejection_worker               RejectionWorker
	settlement_worker              SettlementWorker
	rateable_predictions           []EditPrediction
	rated_predictions              []string
	detached_predictions           []DetachedPrediction
	feedback_tasks                 []FeedbackTask
	next_file_context_id           u64  = 1
	user_observer_pending          bool = true
}
