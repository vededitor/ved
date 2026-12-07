// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/edit_prediction/src/mercury.rs.
module mercuryprediction

import sync
import sync.arc

pub const mercury_api_url = 'https://api.inceptionlabs.ai/v1/edit/completions'
pub const mercury_credentials_url = mercury_api_url
pub const mercury_token_env_var = 'MERCURY_AI_TOKEN'
pub const feedback_api_url = 'https://api-feedback.inceptionlabs.ai/feedback'

struct MutexOwner implements Drop {
mut:
	mutex &sync.Mutex = sync.new_mutex()
}

fn (mut owner MutexOwner) drop() {
	owner.mutex.destroy()
	unsafe { free(owner.mutex) }
}

pub struct ApiKeyState {
mut:
	guard MutexOwner
	keys []string
}

// All copies of the GPUI entity share this cell. Immutable reads return owned
// key copies; mutation is confined to the mutex-protected interior.
pub fn set_api_key(entity &arc.Arc[ApiKeyState], key &string) {
	mut state := unsafe { entity.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	state.keys.clear()
	state.keys << key.clone()
}

pub fn clear_api_key(entity &arc.Arc[ApiKeyState]) {
	mut state := unsafe { entity.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	state.keys.clear()
}

pub fn api_key(entity &arc.Arc[ApiKeyState]) ?string {
	mut state := unsafe { entity.get() }
	state.guard.mutex.lock()
	defer { state.guard.mutex.unlock() }
	if state.keys.len > 0 { return state.keys[0].clone() }
	return none
}

pub struct App {
mut:
	global_key []arc.Arc[ApiKeyState]
}

pub struct Mercury {
pub:
	api_token arc.Arc[ApiKeyState]
	payment_required_error arc.Atomic[bool]
}

pub interface CredentialsProvider {
	// May start a retained background load; existing cached keys remain usable.
	load_cached(entity arc.Arc[ApiKeyState], url &string, environment &string) !
}

pub struct ByteRange {
pub:
	start int
	end int
}

pub struct CursorExcerpt {
pub:
	start_row u32
	end_row u32
	offset_range ByteRange
	cursor_offset int
}

pub struct Snapshot {
pub:
	text arc.Arc[string]
	file_path ?string
	version u64
}

pub struct Buffer {
pub:
	id u64
}

pub struct Edit implements IClone {
pub:
	range ByteRange
	text string
}

pub struct RelatedExcerpt implements IClone {
pub:
	text string
	start_row u32
	end_row u32
}

pub struct RelatedFile implements IClone {
pub:
	path string
	excerpts []RelatedExcerpt
}

// Event internals belong to zeta_prompt; the host renders the original event.
pub struct Event implements IClone {
pub:
	serialized string
}

pub struct PromptInput {
pub:
	events []Event
	related_files []RelatedFile
	cursor_path arc.Arc[string]
	cursor_excerpt arc.Arc[string]
	cursor_offset_in_excerpt int
	excerpt_start_row u32
	editable_350 ByteRange
	syntax_ranges []ByteRange
	active_buffer_diagnostics []string
	in_open_source_repo bool
	can_collect_data bool
	repo_url ?string
}

pub struct ModelInput {
pub:
	buffer arc.Arc[Buffer]
	snapshot Snapshot
	position int
	events []Event
	related_files []RelatedFile
	debug bool
	trigger string
}

pub enum DebugKind { started finished }

pub struct DebugEvent {
pub:
	kind DebugKind
	buffer arc.Weak[Buffer]
	text string
	position int
}

pub struct HttpRequest {
pub:
	url string
	method string = 'POST'
	headers map[string]string
	body string
}

pub struct HttpResponse {
pub:
	status int
	body []u8
}

pub interface HttpClient {
	send(request HttpRequest) !HttpResponse
}

pub struct SharedHttpClient {
pub:
	client HttpClient
}

pub struct CompletionMessage {
pub:
	content ?string
}

pub struct CompletionChoice {
pub:
	message CompletionMessage
}

pub struct CompletionResponse {
pub:
	id string
	choices []CompletionChoice
}

// GPUI snapshot coordinates, cursor excerpt algorithms, Zeta diff algorithms,
// event serialization, debug delivery and notification are sibling boundaries.
pub interface Services {
mut:
	now_ns() u64
	compute_cursor_excerpt(snapshot &Snapshot, position int) !CursorExcerpt
	filter_redundant_excerpts(files []RelatedFile, path &string, start_row u32, end_row u32) []RelatedFile
	compute_syntax_ranges(snapshot &Snapshot, position int, excerpt ByteRange) []ByteRange
	compute_legacy_editable_range(excerpt &string, cursor_offset int, syntax &[]ByteRange) ByteRange
	write_event(event &Event) string
	text_from_response(response CompletionResponse) ?string
	compute_edits(old_text string, new_text &string, start int, snapshot &Snapshot) []Edit
	anchor_range_inside(snapshot &Snapshot, range ByteRange) ByteRange
	debug_event(event DebugEvent)
	notify()
}

pub struct PredictionTask {
	input ModelInput
	api_token string
	http arc.Arc[SharedHttpClient]
	payment_required arc.Atomic[bool]
	request_start u64
}

pub struct PredictionResult {
pub:
	id string
	buffer arc.Arc[Buffer]
	old_snapshot Snapshot
	edits []Edit
	inputs PromptInput
	editable_range ByteRange
	trigger string
	elapsed_ns u64
}

pub struct MercuryPaymentRequiredError {
	message string
}

pub fn (failure &MercuryPaymentRequiredError) msg() string { return failure.message.clone() }
pub fn (failure &MercuryPaymentRequiredError) code() int { return 402 }

pub struct MercuryPredictionError {
	message string
	payment_required bool
}

pub fn (failure &MercuryPredictionError) msg() string { return failure.message.clone() }
pub fn (failure &MercuryPredictionError) code() int { return if failure.payment_required { 402 } else { 0 } }

pub enum MercuryUserAction { accept reject ignore }
pub enum RejectReason { rejected discarded other }

pub struct FeedbackRequest {
pub:
	request_id string
	provider_name string = 'zed'
	user_action string
	provider_version string
}

pub struct FeedbackTask {
	request FeedbackRequest
	http arc.Arc[SharedHttpClient]
}

pub interface FeedbackExecutor {
mut:
	spawn(task FeedbackTask)
	debug(message &string)
}
