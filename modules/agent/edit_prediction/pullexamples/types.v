// SPDX-License-Identifier: GPL-3.0-or-later
// crates/edit_prediction_cli/src/pull_examples.rs, pinned source 1ee5d079.
module pullexamples

import modules.llm.chatcompletion
import sync.arc

pub const snowflake_success_code = '090001'
pub const snowflake_async_in_progress_code = '333334'
pub const snowflake_timeout_code = '000630'
pub const poll_interval_ms = u64(2000)
pub const partition_fetch_max_retries = 3
pub const partition_fetch_retry_delays_ms = [u64(500), 1000, 2000]!

pub struct MinCaptureVersion {
pub:
	major u32
	minor u32
	patch u32
}

pub enum Rating {
	positive
	negative
}

pub enum QueryKind {
	rejected
	accepted
	requested
	captured
	settled
	rated
}

pub struct RejectedInput implements IClone {
pub:
	explicit  bool
	timestamp string
}

pub struct RatedInput implements IClone {
pub:
	timestamp string
	rating    ?Rating
}

pub struct SnowflakeStatementResponse implements IClone {
pub:
	data                 [][]chatcompletion.JsonValue
	result_set_meta_data ?SnowflakeResultSetMetaData
	code                 ?string
	message              ?string
	statement_handle     ?string
}

pub struct SnowflakeResultSetMetaData implements IClone {
pub:
	row_type       []SnowflakeColumnMeta
	num_rows       ?i64
	partition_info []SnowflakePartitionInfo
}

pub struct SnowflakeColumnMeta implements IClone {
pub:
	name string
}

pub struct SnowflakePartitionInfo {}

pub struct SnowflakeConfig implements Owned {
pub:
	token    string
	base_url string
	role     ?string
}

pub struct QueryRetryState implements IClone {
pub mut:
	resume_after    string
	remaining_limit ?u64
	offset          u64
}

pub struct HttpRequest implements Owned {
pub:
	method  string
	url     string
	headers map[string]string
	body    string
}

pub struct HttpResponse implements IClone {
pub:
	status           int
	content_encoding ?string
	body             string
	// Native readers preserve their error chain in this message. The read
	// context is added here, so retry classification remains source-local.
	read_error ?string
}

// All shared HTTP/executor state is kept alive by a real Arc. send() and wait()
// are completion boundaries: a native adapter may drive its async executor
// until completion, while callers borrow the runtime for the entire operation.
pub struct Runtime implements IClone {
	resource arc.Arc[pullexamples.RuntimeResource]
}

pub struct RuntimeResource implements Drop {
pub:
	id  u64
	api RuntimeApi
}

pub fn new_runtime(id u64, api RuntimeApi) Runtime {
	return Runtime{ resource: arc.new(RuntimeResource{ id: id, api: api }) }
}

pub fn (runtime &Runtime) clone() Runtime { return Runtime{ resource: runtime.resource.clone() } }

pub fn (mut resource RuntimeResource) drop() { (resource.api.release)(resource.id) }

pub struct ByteRange {
pub:
	start int
	end   int
}

pub struct ExcerptRanges implements IClone {
pub:
	editable_350 ByteRange
	// Other format-specific ranges remain owned for the external selector.
	serialized chatcompletion.JsonValue
}

// Sibling Zeta2PromptInput DTO. Immutable Arc<str>/Arc<Path> payloads are
// shared; JSON retains every field not directly inspected in this source.
pub struct PromptInput implements IClone {
pub:
	cursor_path              arc.Arc[string]
	cursor_excerpt           arc.Arc[string]
	cursor_offset_in_excerpt int
	excerpt_ranges           ExcerptRanges
	events                   []chatcompletion.JsonValue
	serialized               chatcompletion.JsonValue
}

pub struct RequestedFormat implements IClone {
pub:
	name string
}

pub struct TelemetrySource implements IClone {
pub:
	request_id       string
	device_id        string
	time             string
	rejection_reason string
	was_shown        bool
}

pub struct HumanFeedback implements IClone {
pub:
	message string
}

pub struct ExampleSpec implements IClone {
pub mut:
	name                                   string
	repository_url                         string
	revision                               string
	tags                                   []string
	reasoning                              ?string
	uncommitted_diff                       string
	recently_opened_files                  []chatcompletion.JsonValue
	recently_viewed_files                  []chatcompletion.JsonValue
	uncommitted_diff_contains_edit_history bool
	cursor_path                            string
	cursor_position                        string
	edit_history                           string
	expected_patches                       []string
	rejected_patch                         ?string
	telemetry                              ?TelemetrySource
	human_feedback                         []HumanFeedback
	rating                                 ?Rating
	// Native ExampleSpec decoders retain any future/sibling fields here.
	serialized chatcompletion.JsonValue
}

pub struct PredictionProvider implements IClone {
pub:
	serialized chatcompletion.JsonValue
}

pub struct ExamplePrediction implements IClone {
pub:
	provider           PredictionProvider
	actual_output      string
	actual_patch       ?string
	actual_cursor      ?chatcompletion.JsonValue
	error              ?string
	cumulative_logprob ?f64
	avg_logprob        ?f64
}

pub struct ExamplePrompt implements IClone {
pub:
	input           string
	expected_output ?string
	rejected_output ?string
	prefill         ?string
	provider        PredictionProvider
}

pub struct Example implements IClone {
pub mut:
	spec          ExampleSpec
	zed_version   ?string
	prompt_inputs ?PromptInput
	prompt        ?ExamplePrompt
	predictions   []ExamplePrediction
	score         []chatcompletion.JsonValue
	qa            []chatcompletion.JsonValue
	state         ?chatcompletion.JsonValue
}

pub struct RejectionInfo implements IClone {
pub:
	reason    string
	was_shown bool
}

pub struct RuntimeApi {
pub:
	unicode_lowercase         fn (u64, &string) string                             = missing_unicode_lowercase
	release                   fn (u64)                                             = missing_release
	send                      fn (u64, &HttpRequest) !HttpResponse                 = missing_send
	wait                      fn (u64, u64)                                        = missing_wait
	environment               fn (u64, &string) !string                            = missing_environment
	gunzip                    fn (u64, &string) !string                            = missing_gunzip
	start_progress            fn (u64, &string) u64                                = missing_progress_start
	substatus                 fn (u64, u64, &string)                               = missing_progress
	info                      fn (u64, u64, &string)                               = missing_progress
	warn                      fn (u64, &string)                                    = missing_warn
	decode_prompt_input       fn (u64, &chatcompletion.JsonValue) !PromptInput     = missing_prompt_input
	decode_example_spec       fn (u64, &chatcompletion.JsonValue) !ExampleSpec     = missing_example_spec
	example_from_markdown     fn (u64, &string) !ExampleSpec                       = missing_markdown
	parse_format              fn (u64, &string) !RequestedFormat                   = missing_format
	excerpt_range_for_format  fn (u64, &RequestedFormat, &ExcerptRanges) ByteRange = missing_excerpt_range
	write_event               fn (u64, &chatcompletion.JsonValue) string           = missing_write_event
	unified_diff_with_offsets fn (u64, &string, &string, u32, u32) string          = missing_unified_diff
	default_provider          fn (u64) PredictionProvider = missing_provider
}

fn missing_release(_ u64) { panic('pullexamples: connect runtime release') }

fn missing_send(_ u64, _ &HttpRequest) !HttpResponse {
	return error('pullexamples: connect HTTP client')
}

fn missing_wait(_ u64, _ u64) { panic('pullexamples: connect background executor timer') }

fn missing_environment(_ u64, _ &string) !string {
	return error('pullexamples: connect process environment')
}

fn missing_gunzip(_ u64, _ &string) !string { return error('pullexamples: connect gzip decoder') }

fn missing_progress_start(_ u64, _ &string) u64 {
	panic('pullexamples: connect progress.start(PullExamples)')
}

fn missing_progress(_ u64, _ u64, _ &string) { panic('pullexamples: connect progress status') }

fn missing_warn(_ u64, _ &string) { panic('pullexamples: connect logger') }

fn missing_prompt_input(_ u64, _ &chatcompletion.JsonValue) !PromptInput {
	return error('pullexamples: connect Zeta2PromptInput deserializer')
}

fn missing_example_spec(_ u64, _ &chatcompletion.JsonValue) !ExampleSpec {
	return error('pullexamples: connect ExampleSpec deserializer')
}

fn missing_markdown(_ u64, _ &string) !ExampleSpec {
	return error('pullexamples: connect ExampleSpec.from_markdown')
}

fn missing_format(_ u64, _ &string) !RequestedFormat {
	return error('pullexamples: connect ZetaFormat.parse')
}

fn missing_excerpt_range(_ u64, _ &RequestedFormat, _ &ExcerptRanges) ByteRange {
	panic('pullexamples: connect excerpt_range_for_format')
}

fn missing_write_event(_ u64, _ &chatcompletion.JsonValue) string {
	panic('pullexamples: connect zeta_prompt.write_event')
}

fn missing_unified_diff(_ u64, _ &string, _ &string, _ u32, _ u32) string {
	panic('pullexamples: connect language.unified_diff_with_offsets')
}

fn missing_provider(_ u64) PredictionProvider {
	panic('pullexamples: connect PredictionProvider.default')
}

fn (runtime &Runtime) set_substatus(step u64, text string) {
	r := runtime.resource.get()
	(r.api.substatus)(r.id, step, &text)
}

fn (runtime &Runtime) set_info(step u64, text string) {
	r := runtime.resource.get()
	(r.api.info)(r.id, step, &text)
}

fn (runtime &Runtime) warn(text string) {
	r := runtime.resource.get()
	(r.api.warn)(r.id, &text)
}

fn missing_unicode_lowercase(_ u64, _ &string) string {
	panic('pullexamples: connect full Unicode String.to_lowercase')
}
