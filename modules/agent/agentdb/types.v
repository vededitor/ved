// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/agent/src/db.rs, rank 251.
module agentdb

import modules.agent.agentsandbox
import modules.llm.languagemodelcore as modelcore
import modules.llm.providers.openaiclient as wire
import sync.arc

pub const db_thread_version = '0.3.0'
pub const shared_thread_version = '1.0.0'

/// Serialized form of the sandbox permissions the user granted "for the rest of
/// this thread" (the "Allow for this thread" prompt option). Stored inside the
/// thread blob; round-trips with [`crate::sandboxing::ThreadSandboxGrants`].
/// Paths granted write access, each paired with the canonical
/// (symlink-resolved) target established when the grant was approved; each
/// covers its whole subtree. Legacy rows stored a bare path string per
/// entry, which still deserializes (as a grant with no resolved canonical)
/// via [`settings::GrantedWritePath`]'s string-or-object format.
/// Host patterns granted network access, in canonical string form (e.g.
/// `github.com`, `*.npmjs.org`). Parsed back into patterns on load.
/// Whether arbitrary-host network access was granted.
/// Whether unrestricted filesystem writes (the broad escape hatch) were
/// granted.
/// Whether the model-requested fully-unsandboxed escape was granted.
/// Whether running commands unsandboxed was allowed because the OS sandbox
/// could not be created (the fallback prompt's "for this thread" option).
pub type DbSandboxGrants = agentsandbox.DbSandboxGrants
pub type TokenUsage = modelcore.TokenUsage
pub type JsonValue = wire.JsonValue

pub struct DateTime implements Copy {
pub:
	seconds     i64
	nanoseconds u32
}

pub struct PathList implements IClone {
pub:
	paths []string
}

pub struct SerializedPathList {
pub:
	paths string
	order string
}

pub struct SerializedScrollPosition implements Copy {
pub:
	item_ix        u64
	offset_in_item f32
}

pub struct SubagentContext implements IClone {
pub:
	parent_thread_id string
	data             JsonValue
}

pub struct ProjectSnapshot {
pub:
	data JsonValue
}

pub struct DbThreadMetadata {
pub:
	id                string
	parent_session_id ?string
	title             modelcore.SharedString @[required]
	updated_at        DateTime
	created_at        ?DateTime
	/// The workspace folder paths this thread was created against, sorted
	/// lexicographically. Used for grouping threads by project in the sidebar.
	folder_paths PathList
}

pub struct AgentSessionInfo {
pub:
	session_id string
	work_dirs  ?PathList
	title      ?modelcore.SharedString
	updated_at ?DateTime
	created_at ?DateTime
	meta       ?JsonValue
}

pub fn session_info_from_metadata(meta &DbThreadMetadata) AgentSessionInfo {
	return AgentSessionInfo{ session_id: meta.id.clone(), work_dirs: meta.folder_paths.clone(), title: meta.title.clone(), updated_at: meta.updated_at, created_at: meta.created_at }
}

pub enum MessageRole {
	user
	assistant
	system
}

pub enum ContentKind {
	text
	thinking
	redacted_thinking
	tool_use
	native
}

pub struct MessageContent implements IClone {
pub:
	kind              ContentKind
	text              string
	signature         ?string
	data              string
	tool_id           string
	tool_name         string
	raw_input         string
	input             JsonValue
	is_input_complete bool
	thought_signature ?string
}

pub struct ToolResult implements IClone {
pub:
	tool_use_id string
	tool_name   string
	is_error    bool
	content     []JsonValue
	output      ?JsonValue
}

// Imported variants not built by migration retain their full native JSON value.
pub struct DbMessage {
pub:
	role              MessageRole
	user_id           string
	content           []MessageContent
	tool_results      []ToolResult
	reasoning_details ?JsonValue
	native            ?JsonValue
}

pub struct DbThread {
pub:
	title            modelcore.SharedString @[required]
	messages         []arc.Arc[DbMessage]
	updated_at       DateTime
	detailed_summary []modelcore.SharedString
	// Zero-or-one Arc carrier preserves the source Option owner explicitly.
	initial_project_snapshot                    []arc.Arc[ProjectSnapshot]
	cumulative_token_usage                      TokenUsage
	request_token_usage                         map[string]TokenUsage
	model                                       ?JsonValue
	profile                                     ?string
	subagent_context                            ?SubagentContext
	speed                                       ?string
	thinking_enabled                            bool
	thinking_effort                             ?string
	thread_only                                 bool
	profile_downgraded_for_restricted_workspace bool
	draft_prompt                                ?[]JsonValue
	ui_scroll_position                          ?SerializedScrollPosition
	sandboxed_terminal_temp_dir                 ?string
	/// Sandbox escalations the user approved "for the rest of this thread".
	/// Persisted so reopening a thread keeps its grants. See
	/// [`crate::sandboxing::ThreadSandboxGrants`].
	sandbox_grants DbSandboxGrants
}

pub struct SharedThread {
pub:
	title      modelcore.SharedString @[required]
	messages   []arc.Arc[DbMessage]
	updated_at DateTime
	model      ?JsonValue
	version    string
}

pub enum LegacySegmentKind {
	text
	thinking
	redacted_thinking
}

pub struct LegacySegment implements IClone {
pub:
	kind      LegacySegmentKind
	text      string
	signature ?string
	data      string
}

pub struct LegacyToolUse implements IClone {
pub:
	id    string
	name  string
	input JsonValue
}

pub struct LegacyToolResult implements IClone {
pub:
	tool_use_id string
	is_error    bool
	content     JsonValue
	output      ?JsonValue
}

pub struct LegacyMessage implements IClone {
pub:
	role         MessageRole
	segments     []LegacySegment
	context      string
	tool_uses    []LegacyToolUse
	tool_results []LegacyToolResult
}

pub enum SummaryState {
	not_generated
	generating
	generated
}

pub struct LegacyThread {
pub:
	summary                  modelcore.SharedString @[required]
	messages                 []LegacyMessage
	updated_at               DateTime
	summary_state            SummaryState
	detailed_summary         []modelcore.SharedString
	initial_project_snapshot []arc.Arc[ProjectSnapshot]
	cumulative_token_usage   TokenUsage
	request_token_usage      []TokenUsage
	model                    ?JsonValue
	profile                  ?string
}

pub enum DataType {
	json
	zstd
}

pub struct SqlNull {}

pub type SqlValue = SqlNull | string | []u8

@[noinit]
pub struct NativeConnection implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

@[markused]
fn (mut value NativeConnection) drop() { value.release(value.id) }

pub fn native_connection(id u64, release fn (u64)) arc.Arc[NativeConnection] {
	return arc.new(NativeConnection{ id: id, release: release })
}

@[noinit]
pub struct NativeExecutor implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

@[markused]
fn (mut value NativeExecutor) drop() { value.release(value.id) }

pub fn native_executor(id u64, release fn (u64)) arc.Arc[NativeExecutor] {
	return arc.new(NativeExecutor{ id: id, release: release })
}

@[noinit]
pub struct NativeTask implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

@[markused]
fn (mut value NativeTask) drop() { value.release(value.id) }

pub fn native_task(id u64, release fn (u64)) arc.Arc[NativeTask] {
	return arc.new(NativeTask{ id: id, release: release })
}

@[noinit]
pub struct Statement implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
mut:
	released bool
}

@[markused]
fn (mut value Statement) drop() {
	if value.released { return }
	value.released = true
	value.release(value.id)
}

pub fn statement(id u64, release fn (u64)) Statement {
	return Statement{ id: id, release: release }
}

@[noinit]
pub struct ConnectionGuard implements Drop {
pub:
	id     u64
	unlock fn (u64) @[required]
mut:
	released bool
}

@[markused]
fn (mut value ConnectionGuard) drop() {
	if value.released { return }
	value.released = true
	value.unlock(value.id)
}

pub fn connection_guard(id u64, unlock fn (u64)) ConnectionGuard {
	return ConnectionGuard{ id: id, unlock: unlock }
}

pub struct MetadataRow {
pub:
	id                 string
	parent_id          ?string
	folder_paths       ?string
	folder_paths_order ?string
	summary            string
	updated_at         string
	created_at         ?string
}

pub struct BlobRow {
pub:
	data_type string
	data      []u8
}

pub enum RemoveDirectoryResult {
	removed
	not_found
}

pub fn (value &JsonValue) clone() JsonValue {
	raw := value.to_json()
	return wire.json_value(&raw) or { panic(err) }
}

// A scoped byte owner prevents buffers borrowed by native codecs from escaping
// cleanup; the codec contract forbids retaining the borrowed buffer.
struct CodecBytes implements Drop {
mut:
	data     []u8
	released bool
}

@[markused]
fn (mut bytes CodecBytes) drop() {
	if bytes.released { return }
	bytes.released = true
	unsafe { bytes.data.free() }
}
