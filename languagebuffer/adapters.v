// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

pub enum HistoryKind { start end push push_empty finalize group forget get merge undo undo_transaction undo_to undo_operations redo redo_to subscribe wait_edits wait_anchors wait_version give_up }
pub struct UndoCount {
pub:
	timestamp Timestamp
	count u32
}
pub struct HistoryRequest implements IClone {
pub:
	kind HistoryKind
	now_us u64
	id Timestamp
	destination Timestamp
	transaction ?Transaction
	edit_ids []Timestamp
	anchors []Anchor
	version Version
	undo_counts []UndoCount
}
pub struct HistoryResponse implements IClone {
pub:
	id ?Timestamp
	transaction ?Transaction
	start_version ?Version
	operations []TextOperation
	resource ?SharedResource
}
pub struct TextAdapters {
pub:
	create fn (u32,u64,string,LineEnding,bool) !TextState = missing_text_create
	edit fn (mut TextState, []TextEdit) !TextOperation = missing_text_edit
	apply fn (mut TextState, []TextOperation) ! = missing_text_apply
	history fn (mut TextState, HistoryRequest) !HistoryResponse = missing_text_history
	branch fn (&TextState) !TextState = missing_text_branch
	edited_snapshot fn (&TextState, []TextEdit) !EditedTextSnapshot = missing_edited_snapshot
	fast_forward fn (mut TextState, EditedTextSnapshot) ! = missing_fast_forward
}

pub struct ParseInput implements IClone {
pub:
	text TextSnapshot
	syntax SyntaxSnapshot
	language Language
	registry ?LanguageRegistry
	file ?FileHandle
	timeout_us ?u64
}
pub struct ParseResult implements IClone {
pub:
	complete bool
	syntax SyntaxSnapshot
}
pub struct RowChunkResult implements IClone {
pub:
	chunks []RowChunk
	max_bytes_to_query int
}
pub struct SnapshotAdapters {
pub:
	yield_now fn () = missing_executor_yield
	interpolate fn (&SyntaxSnapshot,&TextSnapshot) SyntaxSnapshot = missing_interpolate
	parse fn (ParseInput) !ParseResult = missing_parse
	row_chunks fn (&TextSnapshot,u32) RowChunkResult = missing_row_chunks
	settings fn (&BufferSnapshot,?int) LanguageSettings = missing_snapshot_settings
	regex_match fn (&string,&string) bool = missing_regex_match
	runnables fn (&BufferSnapshot,OffsetRange) []RunnableRange = missing_runnables
	unified_diff fn (&string,&string,u32,u32) string = missing_unified_diff
}
pub struct DecodeRequest implements IClone {
pub:
	bytes []u8
	target_encoding string
	force_non_unicode bool
}
pub struct DecodedText implements IClone {
pub:
	text string
	encoding string
	// Byte-header classification is from file_content::decode_byte_header.
	binary bool
}
pub struct NormalizedText implements IClone {
pub:
	text string
	line_ending LineEnding
}
pub struct NativeAdapters {
pub:
	text TextAdapters
	snapshot SnapshotAdapters
	settings_available bool
	resolve_settings fn (&Buffer) LanguageSettings = missing_buffer_settings
	decode fn (DecodeRequest) !DecodedText = missing_decode
	text_diff fn (&string,&string) []TextEdit = missing_text_diff
	normalize fn (&string) NormalizedText = missing_normalize
	try_autoindent fn (&AutoindentPlan,u64) ?map[u32]IndentSize = missing_autoindent_executor
	subscribe_settings fn (u64) SharedResource = missing_settings_subscription
	subscribe_base fn (u64,u64) SharedResource = missing_base_subscription
	cancel_task fn (u64) = missing_cancel_task
	now fn () u64 = missing_now
}

fn missing_file_text(_ &FileData) !string { return error('languagebuffer: missing LocalFile.load adapter') }
fn missing_file_bytes(_ &FileData) ![]u8 { return error('languagebuffer: missing LocalFile.load_bytes adapter') }
fn missing_text_create(_ u32,_ u64,_ string,_ LineEnding,_ bool) !TextState { return error('languagebuffer: missing text::Buffer constructor') }
fn missing_text_edit(mut _state TextState,_ []TextEdit) !TextOperation { return error('languagebuffer: missing text::Buffer.edit adapter') }
fn missing_text_apply(mut _state TextState,_ []TextOperation) ! { return error('languagebuffer: missing text::Buffer.apply_ops adapter') }
fn missing_text_history(mut _state TextState,_ HistoryRequest) !HistoryResponse { return error('languagebuffer: missing text::Buffer history adapter') }
fn missing_text_branch(_ &TextState) !TextState { return error('languagebuffer: missing text::Buffer.branch adapter') }
fn missing_edited_snapshot(_ &TextState,_ []TextEdit) !EditedTextSnapshot { return error('languagebuffer: missing text::Buffer.snapshot_with_edits adapter') }
fn missing_fast_forward(mut _state TextState,_ EditedTextSnapshot) ! { return error('languagebuffer: missing text::Buffer.fast_forward adapter') }
fn missing_anchor_offset(_ &TextSnapshot,_ Anchor) int { panic('languagebuffer: missing text anchor resolution') }
fn missing_make_anchor(_ &TextSnapshot,_ int,_ Bias) Anchor { panic('languagebuffer: missing text anchor construction') }
fn missing_can_resolve(_ &TextSnapshot,_ Anchor) bool { panic('languagebuffer: missing text anchor availability') }
fn missing_edits_since(_ &TextSnapshot,_ &Version) []EditDelta { panic('languagebuffer: missing text edit history') }
fn missing_queries(syntax &SyntaxSnapshot,_ &TextSnapshot,_ OffsetRange,_ QueryKind,_ QueryOptions) []SyntaxMatch {
	if syntax.layers.len == 0 { return []SyntaxMatch{} }
	panic('languagebuffer: missing SyntaxMap.matches query adapter')
}
fn missing_captures(syntax &SyntaxSnapshot,_ &TextSnapshot,_ OffsetRange,_ QueryKind) []SyntaxCapture {
	if syntax.layers.len == 0 { return []SyntaxCapture{} }
	panic('languagebuffer: missing SyntaxMap.captures query adapter')
}
fn missing_interpolate(syntax &SyntaxSnapshot,_ &TextSnapshot) SyntaxSnapshot {
	if syntax.layers.len == 0 { return syntax.clone() }
	panic('languagebuffer: missing SyntaxMap.interpolate adapter')
}
fn missing_parse(_ ParseInput) !ParseResult { return error('languagebuffer: missing SyntaxSnapshot.reparse adapter') }
fn missing_row_chunks(_ &TextSnapshot,_ u32) RowChunkResult { panic('languagebuffer: missing row_chunk::RowChunks adapter') }
fn missing_snapshot_settings(_ &BufferSnapshot,_ ?int) LanguageSettings { panic('languagebuffer: missing LanguageSettings::for_buffer_snapshot') }
fn missing_regex_match(_ &string,_ &string) bool { panic('languagebuffer: missing language regex adapter') }
fn missing_runnables(_ &BufferSnapshot,_ OffsetRange) []RunnableRange { panic('languagebuffer: missing runnable::runnable_ranges adapter') }
fn missing_unified_diff(_ &string,_ &string,_ u32,_ u32) string { panic('languagebuffer: missing unified_diff_with_offsets adapter') }
fn missing_buffer_settings(_ &Buffer) LanguageSettings { panic('languagebuffer: missing LanguageSettings::resolve_uncached') }
fn missing_decode(_ DecodeRequest) !DecodedText { return error('languagebuffer: missing encoding_rs decoder and byte-header classifier') }
fn missing_text_diff(_ &string,_ &string) []TextEdit { panic('languagebuffer: missing text_diff adapter') }
fn missing_normalize(_ &string) NormalizedText { panic('languagebuffer: missing text::LineEnding detection/normalization adapter') }
fn missing_autoindent_executor(_ &AutoindentPlan,_ u64) ?map[u32]IndentSize { panic('languagebuffer: missing foreground executor timeout adapter') }
fn missing_settings_subscription(_ u64) SharedResource { panic('languagebuffer: missing SettingsStore observation adapter') }
fn missing_base_subscription(_ u64,_ u64) SharedResource { panic('languagebuffer: missing base-buffer subscription adapter') }
fn missing_cancel_task(_ u64) { panic('languagebuffer: missing native task cancellation adapter') }
fn missing_now() u64 { panic('languagebuffer: missing monotonic clock adapter') }

fn missing_executor_yield(){panic('languagebuffer: missing cooperative executor yield adapter')}
