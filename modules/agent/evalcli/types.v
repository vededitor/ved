// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/eval_cli/src/main.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
//! Headless CLI binary for running Zed's agent in evaluation/benchmark environments.
//!
//! Designed to work inside containerized environments (like Harbor/termbench) where:
//! - The repository is already checked out at the working directory
//! - The model API key is provided via environment variables
//! - Results are written to an output directory (default: `/logs/agent/`)
//!
//! ## Usage
//!
//! ```text
//! eval-cli --workdir /testbed --model anthropic/claude-sonnet-4-6-latest \
//!          --instruction "Fix the bug described in..." --timeout 600
//! ```
//!
//! ## Output
//!
//! Writes to `--output-dir` (default `/logs/agent/`):
//!   - `result.json`  — structured result with status, timing, token usage,
//!     step count, and tool-call counts (total and per tool)
//!   - `thread.md`    — full conversation as markdown
//!   - `thread.json`  — raw thread state as JSON
//!
//! ## Exit codes
//!
//! | Code | Meaning |
//! |------|---------|
//! | 0    | Agent finished |
//! | 1    | Error (model/auth/runtime failure) |
//! | 2    | Timeout |
//! | 3    | Interrupted (SIGTERM/SIGINT) |
module evalcli

import sync.arc
import modules.project.lsplogstore as native

pub const exit_ok = 0
pub const exit_error = 1
pub const exit_timeout = 2
pub const exit_interrupted = 3
pub const model_discovery_timeout_ms = i64(30_000)
pub const model_discovery_poll_interval_ms = u64(100)
/// Name of the env var carrying a JSON object to merge into
/// `language_models.openai_compatible` user settings before model discovery, in
/// the same shape as Zed's `openai_compatible` settings key (provider id ->
/// `{ "api_url": ..., "available_models": [...] }`). Lets zed-eval route the
/// agent itself through an OpenAI-compatible endpoint (e.g. Baseten) that isn't
/// one of Zed's built-in providers, without hardcoding it into eval-cli.
pub const openai_compatible_providers_env = 'ZED_OPENAI_COMPATIBLE_PROVIDERS'
/// Name of the env var carrying a JSON array to merge into
/// `language_models.anthropic.available_models` user settings before model
/// discovery, in the same shape as Zed's `anthropic.available_models` settings
/// key (a list of `{ "name": ..., "max_tokens": ..., ... }` entries). Lets
/// zed-eval run models that exist on the Anthropic API for the configured
/// key (e.g. early-access-program models) but aren't returned by the live
/// `/v1/models` listing, without hardcoding them into eval-cli.
pub const anthropic_available_models_env = 'ZED_ANTHROPIC_AVAILABLE_MODELS'

pub struct Args implements IClone {
pub mut:
	/// Output current environment variables as JSON to stdout.
	/// Used internally by Zed's shell environment capture.
	printenv bool
	/// Path to the repository working directory. Defaults to the current directory.
	workdir string = '.'
	/// Instruction/prompt text. If omitted, read from stdin.
	instruction ?string
	/// File containing additional instruction text appended after the task prompt.
	instruction_suffix_file ?string
	/// Language model to use, in `provider/model` format.
	model string = 'anthropic/claude-sonnet-4-6-latest'
	/// Maximum wall-clock time in seconds for the agent run.
	timeout ?u64
	/// Directory for output artifacts (result.json, thread.md, thread.json).
	output_dir string = '.'
	/// Disable staff mode (staff mode is enabled by default).
	no_staff bool
	/// Reasoning effort level for models that support thinking (low, medium, high).
	/// Defaults to "high" for thinking-capable models.
	reasoning_effort ?string
	/// Enable or disable extended thinking. Defaults to model auto-detection if omitted.
	thinking ?bool
}

pub enum OutcomeKind {
	completed
	timeout
	interrupted
	failed
}

pub struct AgentOutcome implements IClone {
pub:
	kind          OutcomeKind
	seconds       u64
	error_message string
}

pub struct TokenUsage {
pub:
	input_tokens                u64
	output_tokens               u64
	cache_creation_input_tokens u64
	cache_read_input_tokens     u64
}

/// Per-run statistics collected from the finished thread, written into
/// `result.json` so the post-hoc report can compute success-conditioned metrics.
pub struct RunStats implements IClone {
pub:
	token_usage     ?TokenUsage
	step_count      ?u64
	tool_call_count ?u64
	tool_calls      ?map[string]u64
}

pub struct EvalResult implements IClone {
pub:
	status                      string
	error_message               ?string
	duration_secs               f64
	timeout_secs                ?u64
	model                       string
	input_tokens                ?u64
	output_tokens               ?u64
	cache_creation_input_tokens ?u64
	cache_read_input_tokens     ?u64
	/// Number of agent (assistant) turns, i.e. model round-trips in the agentic
	/// loop. Reported as "steps" by the eval harness.
	step_count ?u64
	/// Total number of tool calls across all steps.
	tool_call_count ?u64
	/// Tool calls broken down by tool name.
	tool_calls ?map[string]u64
}

pub struct Termination implements IClone {
	flag arc.Atomic[bool] @[required]
}

pub fn new_termination() Termination { return Termination{ flag: arc.new_atomic(false) } }

pub fn (value &Termination) clone() Termination { return Termination{ flag: value.flag.clone() } }

pub fn (value &Termination) terminate() { value.flag.store(true) }

pub fn (value &Termination) requested() bool { return value.flag.load() }

pub struct SelectedModel implements IClone {
pub:
	provider string
	model    string
}

pub struct Provider implements IClone {
pub:
	id            string
	authenticated bool
}

pub struct Model implements IClone {
pub:
	provider          string
	id                string
	supports_thinking bool
	native_owner      native.Entity @[required]
}

pub fn (model &Model) clone() Model {
	return Model{ provider: model.provider.clone(), id: model.id.clone(), supports_thinking: model.supports_thinking, native_owner: model.native_owner.clone() }
}

pub fn (model &'a Model) native['a]() &'a native.NativeLease { return model.native_owner.lease() }

pub enum PollState {
	pending
	ready
}

pub struct NativePoll {
pub:
	state         PollState
	error_message string
pub mut:
	values []native.Entity
}

pub enum StopKind {
	completed
	error
	max_tokens
	other
}

pub struct SendPoll {
pub:
	state         PollState
	error_message string
	stop_kind     StopKind
	stop_error    ?string
	stop_debug    string
}

pub struct RequestContent implements IClone {
pub:
	tool_use  bool
	tool_name string
}

pub struct RequestMessage implements IClone {
pub:
	content []RequestContent
}

pub struct DbMessage implements IClone {
pub:
	is_agent bool
	requests []RequestMessage
}

pub struct DbSnapshot {
pub:
	owner                  native.Entity @[required]
	messages               []DbMessage
	cumulative_token_usage TokenUsage
}

pub struct DbPoll {
pub:
	state PollState
pub mut:
	values []DbSnapshot
}

pub enum EntryKind {
	assistant_message
	tool_call
	other
}

pub enum ToolStatus {
	completed
	failed
	rejected
	canceled
	other
}

pub struct AssistantChunk implements IClone {
pub:
	message   bool
	markdowns []string
}

pub struct ThreadEntry implements IClone {
pub:
	kind        EntryKind
	chunks      []AssistantChunk
	tool_name   ?string
	tool_status ToolStatus
}

pub enum AcpEventKind {
	new_entry
	entry_updated
	stopped
	error
	retry
	subagent_spawned
	other
}

pub struct AcpEvent {
pub:
	kind   AcpEventKind
	index  int
	detail string
}

pub struct ThreadEventHandler {
pub:
	thread_handle native.WeakEntity @[required]
}

pub struct ModelWait {
pub:
	selected SelectedModel
pub mut:
	started_at    ?i64
	timers        []native.Entity
	done          bool
	error_message string
}

pub enum RunStage {
	discover
	setup
	worktree
	scan
	output_worktree
	output_scan
	session
	race
	cancel
	stats
	write_outputs
	done
}

pub struct AgentRun {
pub:
	app_state          native.Entity @[required]
	termination        Termination   @[required]
	workdir            string
	instruction        string
	model_name         string
	timeout            ?u64
	thinking_override  ?bool
	reasoning_effort   ?string
	output_dir         ?string
	openai_override    ?string
	anthropic_override ?string
pub mut:
	selected          SelectedModel
	wait              ModelWait
	stage             RunStage
	project           []native.Entity
	worktree          []native.Entity
	output_worktree   []native.Entity
	agent             []native.Entity
	connection        []native.Entity
	acp_thread        []native.Entity
	thread_handle     []native.Entity
	subscription      []native.Entity
	native_tasks      []native.Entity
	send_tasks        []native.Entity
	timeout_timers    []native.Entity
	signal_timers     []native.Entity
	outcome           AgentOutcome
	stats             RunStats
	cancel_for_signal bool
	done              bool
}

pub enum AppStage {
	openai_settings
	anthropic_settings
	authenticate
	await_auth
	run
	done
}

pub struct ApplicationTask {
pub:
	args        Args
	termination Termination @[required]
pub mut:
	app_state          []native.Entity
	workdir            string
	output_dir         string
	instruction        string
	openai_override    ?string
	anthropic_override ?string
	stage              AppStage
	auth_tasks         []native.Entity
	auth_done          []bool
	runs               []AgentRun
	started_at         i64
	exit_code          int
	done               bool
}

// Host is the required adapter for missing GPUI, filesystem, settings, language
// model, agent and ACP modules. Pending task handles own their native future and
// cancel it when their final Arc owner is dropped. Settings updates must flush
// GPUI global observer effects before the next ApplicationTask/AgentRun poll.
pub interface Host {
mut:
	print_env()
	init_logger()
	install_signal_handler(termination Termination) !
	read_stdin() !string
	read_file(path &string) !string
	canonicalize(path &string) !string
	create_dir_all(path &string) !
	write_file(path &string, text &string) !
	env(name &string) ?string
	headless_init() native.Entity
	set_staff(staff bool)
	update_flags(staff bool, flags []string)
	set_user_settings(settings &string) !
	providers() []Provider
	available_models() []Model
	start_authentication(provider_id &string) native.Entity
	poll_authentication(task &native.Entity) PollState
	set_default_model(model Model)
	now_ms() i64
	now_ns() i64
	start_timer(milliseconds u64) native.Entity
	start_timeout(seconds u64) native.Entity
	poll_timer(timer &native.Entity) PollState
	create_project(app_state &native.Entity, init_worktree_trust bool) native.Entity
	create_worktree(project &native.Entity, path &string, visible bool) native.Entity
	poll_native(task &native.Entity) NativePoll
	is_local_worktree(worktree &native.Entity) bool
	scan_complete(worktree &native.Entity) native.Entity
	create_agent(app_state &native.Entity) native.Entity
	create_connection(agent &native.Entity) native.Entity
	new_session(connection &native.Entity, project &native.Entity, workdir &string) native.Entity
	subscribe_thread(thread_handle &native.Entity, handler ThreadEventHandler) native.Entity
	send_and_wait(connection &native.Entity, thread_handle &native.Entity, instruction string) native.Entity
	poll_send(task &native.Entity) SendPoll
	cancel_thread(thread_handle &native.Entity) native.Entity
	thread_for_session(connection &native.Entity, thread_handle &native.Entity) ?native.Entity
	to_db(thread_handle &native.Entity) native.Entity
	poll_db(task &native.Entity) DbPoll
	serialize_db(snapshot &DbSnapshot) !string
	to_markdown(thread_handle &native.Entity) string
	acp_usage(thread_handle &native.Entity) ?TokenUsage
	entries(thread_handle &native.Entity) []ThreadEntry
	stderr(text &string, newline bool)
	quit(exit_code int)
}
