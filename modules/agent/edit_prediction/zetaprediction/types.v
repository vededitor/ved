// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/edit_prediction/src/zeta.rs.
module zetaprediction

import sync.arc

pub interface NativeRelease {
mut:
	release(id u64)
	drop()
}

pub struct NativeHandle implements Drop {
pub:
	id u64
mut:
	releases []NativeRelease
	dropped  bool
}

pub fn native_handle(id u64, release NativeRelease) arc.Arc[NativeHandle] {
	return arc.new(NativeHandle{ id: id, releases: [release] })
}

fn (mut handle NativeHandle) drop() {
	if handle.dropped { return }
	handle.dropped = true
	for handle.releases.len > 0 {
		mut release := handle.releases.pop()
		release.release(handle.id)
		drop_owned(release)
	}
	unsafe { handle.releases.free() }
}

pub struct ByteRange {
pub mut:
	start int
	end   int
}

pub struct Point {
pub:
	row    u32
	column u32
}

pub struct PointRange {
pub:
	start Point
	end   Point
}

pub fn (value &Point) copy() Point { return Point{ row: value.row, column: value.column } }

pub fn (value &PointRange) copy() PointRange {
	return PointRange{ start: value.start.copy(), end: value.end.copy() }
}

pub fn (value &ByteRange) copy() ByteRange {
	return ByteRange{ start: value.start, end: value.end }
}

pub enum Bias {
	left
	right
}

pub struct Anchor {
pub:
	snapshot_id u64
	offset      int
	bias        Bias
}

pub fn (value &Anchor) copy() Anchor {
	return Anchor{ snapshot_id: value.snapshot_id, offset: value.offset, bias: value.bias }
}

pub struct AnchorRange {
pub:
	start Anchor
	end   Anchor
}

pub struct PredictedCursorPosition {
pub:
	anchor                  Anchor
	offset_within_insertion int
}

pub struct Edit {
pub:
	range AnchorRange
	text  arc.Arc[string]
}

pub struct RawEdit {
pub:
	range ByteRange
	text  string
}

pub struct DiagnosticEntry {
pub:
	range    PointRange
	severity int
	message  string
}

pub struct Snapshot {
pub:
	id          u64
	buffer_id   u64
	file_path   ?string
	text        string
	diagnostics []DiagnosticEntry
}

pub struct ActiveBufferDiagnostic {
pub:
	severity                    ?int
	message                     string
	snippet                     string
	snippet_buffer_row_range    ByteRange
	diagnostic_range_in_snippet ByteRange
}

pub struct SyntaxRanges {
pub:
	encoded string
}

pub struct ExcerptRanges {
pub:
	editable_350             ByteRange
	editable_350_context_150 ByteRange
	encoded_fields           string
}

pub struct CursorExcerpt {
pub:
	points        PointRange
	offsets       ByteRange
	cursor_offset int
}

pub enum ContextSource {
	lsp
	imported
}

pub struct RelatedExcerpt {
pub:
	text           string
	encoded_fields string
pub mut:
	context_source ContextSource
}

pub struct RelatedFile {
pub:
	path           string
	encoded_fields string
pub mut:
	excerpts []RelatedExcerpt
}

pub struct Event {
pub:
	encoded string
}

pub struct EditableContext {
pub:
	encoded string
}

pub struct Zeta2PromptInput {
pub:
	cursor_path               arc.Arc[string]
	cursor_excerpt            arc.Arc[string]
	cursor_offset_in_excerpt  int
	excerpt_start_row         ?u32
	events                    []arc.Arc[Event]
	related_files             ?[]RelatedFile
	active_buffer_diagnostics []ActiveBufferDiagnostic
	excerpt_ranges            ExcerptRanges
	syntax_ranges             ?SyntaxRanges
	in_open_source_repo       bool
	can_collect_data          bool
	repo_url                  ?string
}

pub struct Zeta3PromptInput {
pub:
	cursor_path               arc.Arc[string]
	cursor_position           Point
	events                    []arc.Arc[Event]
	editable_context          EditableContext
	syntax_ranges             SyntaxRanges
	active_buffer_diagnostics []ActiveBufferDiagnostic
	in_open_source_repo       bool
	can_collect_data          bool
	repo_url                  ?string
}

pub type PredictionInputs = Zeta2PromptInput | Zeta3PromptInput

pub struct ParsedOutput {
pub:
	new_editable_region                  string
	range_in_excerpt                     ByteRange
	cursor_offset_in_new_editable_region ?int
}

pub enum Provider {
	cloud
	ollama
	open_ai_compatible
	imported
}

pub enum ZetaVersion {
	zeta1
	zeta2
	zeta2_1
}

pub enum PromptFormatKind {
	zeta
	infer
	imported
}

pub struct ZetaFormat {
pub:
	name string
}

pub struct CustomSettings {
pub:
	prompt_format     PromptFormatKind
	zeta_version      ZetaVersion
	model             string
	max_output_tokens u64
	encoded_fields    string
}

pub struct Settings {
pub:
	provider               Provider
	ollama                 ?CustomSettings
	open_ai_compatible_api ?CustomSettings
}

pub struct RawConfig {
pub:
	format      ZetaFormat
	model_id    ?string
	environment ?string
}

pub struct Usage {
pub:
	encoded string
}

pub enum FailureKind {
	other
	cloud_timeout
	update_required
}

pub struct ApiFailure {
pub:
	kind       FailureKind
	message    string
	error_code int
}

pub fn (failure ApiFailure) msg() string { return failure.message.clone() }

pub fn (failure ApiFailure) code() int { return failure.error_code }

pub struct ApiResponse[T] {
pub:
	data    T
	usage   ?Usage
	failure ?ApiFailure
}

pub struct UpdateRequiredError {
pub:
	message string
}

pub enum ErrorSeverity {
	critical
}

pub struct ErrorAction {
pub:
	label string
	url   string
}

pub fn (value &UpdateRequiredError) primary_message() string { return value.message.clone() }

pub fn (_ &UpdateRequiredError) severity() ErrorSeverity { return .critical }

pub fn (_ &UpdateRequiredError) primary_action() ErrorAction {
	return ErrorAction{ label: 'Update Zed', url: 'https://zed.dev/releases' }
}

fn clone_optional[T](value ?T) ?T {
	if value != none { return value.clone() }
	return none
}

fn min(a int, b int) int { return if a < b { a } else { b } }

fn max(a int, b int) int { return if a > b { a } else { b } }
