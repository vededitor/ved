// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffer

// Coordinates deliberately keep source units in their names at native boundaries.
// Arrays implement the ordered SumTree contract locally; no tree operations are native effects.
pub enum Bias {
	left
	right
}

pub enum Capability {
	read_write
	read_only
}

pub enum AnchorKind {
	normal
	min
	max
}

pub enum DiffStatusKind {
	added
	modified
	deleted
}

pub enum DiffSecondaryStatus {
	none
	has_secondary_hunk
	secondary_hunk_missing
}

pub enum ExpandExcerptDirection {
	up
	down
	up_and_down
}

pub enum EditSource {
	user
	autoindent
	reload
	remote
}

pub enum AutoindentKind {
	none
	each_line
	block
}

pub enum AutoIndentExclusion {
	preceding_line
	following_line
}

pub enum EventKind {
	buffer_ranges_updated
	buffers_removed
	buffers_edited
	diff_hunks_toggled
	edited
	transaction_undone
	reloaded
	capability_changed
	language_changed
	settings_changed
	reparsed
	saved
	file_handle_changed
	dirty_changed
	diagnostics_updated
	buffer_diff_changed
}

pub enum BufferEventKind {
	edited
	dirty_changed
	saved
	file_handle_changed
	reloaded
	language_changed
	settings_changed
	reparsed
	diagnostics_updated
	capability_changed
	operation
	reload_needed
}

pub struct Point {
pub mut:
	row    int
	column int
}

pub struct PointUtf16 {
pub mut:
	row    int
	column int
}

pub struct OffsetRange {
pub mut:
	start int
	end   int
}

pub struct PointRange {
pub mut:
	start Point
	end   Point
}

pub struct TextAnchor {
pub:
	buffer_id u64
	offset    int
	version   u64
	bias      Bias
	kind      AnchorKind
}

pub struct TextAnchorRange {
pub mut:
	start TextAnchor
	end   TextAnchor
}

pub struct Anchor {
pub:
	kind             AnchorKind
	path             u64
	text_anchor      TextAnchor
	diff_base_anchor ?TextAnchor
}

pub struct AnchorRange {
pub mut:
	start Anchor
	end   Anchor
}

pub struct ExcerptRange {
pub mut:
	context TextAnchorRange
	primary TextAnchorRange
}

pub struct ExcerptPointRange {
pub mut:
	context PointRange
	primary PointRange
}

pub struct PathKey implements IClone {
pub:
	sort_key string
	order    u64
	minimum  bool
}

pub struct MBTextSummary {
pub mut:
	len                 int
	chars               int
	len_utf16           int
	lines               Point
	first_line_chars    int
	last_line_chars     int
	last_line_len_utf16 int
	longest_row         int
	longest_row_chars   int
}

pub struct BufferStatus {
pub:
	is_dirty         bool
	has_deleted_file bool
	has_conflict     bool
}

pub struct BufferStatusCounts {
pub mut:
	dirty        int
	deleted_file int
	conflict     int
}

pub struct TextEdit {
pub mut:
	old OffsetRange
	new OffsetRange
}

// A native buffer supplies the same revision and edit facts used by its stable anchors.
pub struct BufferRevision implements IClone {
pub:
	version u64
	edits   []TextEdit
}

pub struct BufferSnapshot implements IClone {
pub:
	id                          u64
	text                        string
	version                     u64
	non_text_state_update_count int
	capability                  Capability
	status                      BufferStatus
	file                        ?File
	metadata                    BufferMetadata
	revisions                   []BufferRevision
	preserve_preview            bool
	chunk_provider              fn (&BufferSnapshot, OffsetRange, LanguageAwareStyling) []Chunk = default_buffer_chunks
	edits_since_provider        fn (&BufferSnapshot, u64, TextAnchorRange) []TextEdit           = missing_buffer_edits_since
}

pub struct BufferStateSnapshot implements IClone {
pub:
	path_key        PathKey
	path_key_index  u64
	buffer_snapshot BufferSnapshot
	status          BufferStatus
}

pub struct BufferStateSnapshots implements IClone {
pub mut:
	snapshots     map[u64]BufferStateSnapshot
	status_counts BufferStatusCounts
}

pub struct Excerpt implements IClone {
pub:
	path_key             PathKey
	path_key_index       u64
	buffer_id            u64
	range                ExcerptRange
	max_buffer_row       int
	text_summary         MBTextSummary
	has_trailing_newline bool
}

pub struct ExcerptSummary implements IClone {
pub mut:
	path_key           PathKey
	path_key_index     ?u64
	max_anchor         ?TextAnchor
	widest_line_number int
	text               MBTextSummary
	count              int
}

pub struct DiffHunkStatus {
pub:
	kind      DiffStatusKind
	secondary DiffSecondaryStatus
}

pub struct DiffHunk implements IClone {
pub:
	range                PointRange
	buffer_range         TextAnchorRange
	diff_base_byte_range OffsetRange
	secondary_status     DiffSecondaryStatus
	base_word_diffs      []OffsetRange
	buffer_word_diffs    []TextAnchorRange
}

pub struct BufferDiffSnapshot implements IClone {
pub:
	id           u64
	buffer_id    u64
	base_text    BufferSnapshot
	hunks        []DiffHunk
	added_rows   int
	removed_rows int
}

pub struct DiffStateSnapshot implements IClone {
pub:
	buffer_id   u64
	diff        BufferDiffSnapshot
	main_buffer ?BufferSnapshot
}

pub struct DiffStateSummary {
pub mut:
	max_buffer_id ?u64
	added_rows    int
	removed_rows  int
}

pub struct DiffTransformHunkInfo {
pub:
	buffer_id             u64
	hunk_start_anchor     TextAnchor
	hunk_secondary_status DiffSecondaryStatus
	is_logically_deleted  bool
	excerpt_end           Anchor
}

pub enum DiffTransformKind {
	buffer_content
	deleted_hunk
}

pub struct DiffTransform {
pub mut:
	kind                 DiffTransformKind
	text_summary         MBTextSummary
	inserted_hunk_info   ?DiffTransformHunkInfo
	buffer_id            u64
	deleted_hunk_info    DiffTransformHunkInfo
	base_text_byte_range OffsetRange
	has_trailing_newline bool
}

pub struct DiffTransformSummary {
pub mut:
	input  MBTextSummary
	output MBTextSummary
}

pub enum TraceKind {
	recompute_diff_transform
	previously_expanded_hunk
	skip_hunk_before_excerpt
	expand_hunk
}

pub struct TraceEvent implements IClone {
pub:
	kind          TraceKind
	source_line   int
	message       string
	old_range     OffsetRange
	new_range     OffsetRange
	input_offset  int
	output_offset int
	hunk_range    OffsetRange
}

pub struct MultiBufferSnapshot implements IClone {
pub mut:
	excerpts                      []Excerpt
	buffers                       BufferStateSnapshots
	path_keys                     []PathKey
	diffs                         []DiffStateSnapshot
	diff_transforms               []DiffTransform
	non_text_state_update_count   int
	edit_count                    int
	has_inverted_diff             bool
	singleton                     bool
	trailing_excerpt_update_count int
	all_diff_hunks_expanded       bool
	show_deleted_hunks            bool
	use_extended_diff_range       bool
	show_headers                  bool
	grapheme_counter              fn (string) int = missing_grapheme_counter
	trace_sink                    ?fn (TraceEvent)
}

pub struct MultiBufferDiffHunk implements IClone {
pub:
	row_range            OffsetRange
	buffer_id            u64
	buffer_range         TextAnchorRange
	diff_base_byte_range OffsetRange
	status               DiffHunkStatus
	word_diffs           []OffsetRange
	excerpt_range        ExcerptRange
	multi_buffer_range   AnchorRange
}

pub struct ExcerptBoundaryInfo {
pub:
	start_anchor Anchor
	range        ExcerptRange
	end_row      int
}

pub struct ExcerptBoundary {
pub:
	prev ?ExcerptBoundaryInfo
	next ExcerptBoundaryInfo
	row  int
}

pub struct ExpandInfo {
pub:
	direction    ExpandExcerptDirection
	start_anchor Anchor
}

pub struct RowInfo {
pub:
	buffer_id          ?u64
	buffer_row         ?int
	multibuffer_row    ?int
	diff_status        ?DiffHunkStatus
	expand_info        ?ExpandInfo
	wrapped_buffer_row ?int
}

pub struct LanguageAwareStyling {
pub:
	tree_sitter bool
	diagnostics bool
}

pub struct Chunk implements IClone {
pub mut:
	text          string
	chars         []bool
	tabs          []bool
	newlines      []bool
	style_id      u64
	diagnostic_id u64
}

pub struct MultiBufferRegion {
pub:
	buffer_id            u64
	excerpt_index        int
	transform_index      int
	is_main_buffer       bool
	diff_hunk_status     ?DiffHunkStatus
	buffer_range         OffsetRange
	range                OffsetRange
	has_trailing_newline bool
}

pub struct MultiBufferCursor[^a] {
	snapshot &^a MultiBufferSnapshot
pub mut:
	excerpt_index   int
	transform_index int
	cached_region   ?MultiBufferRegion
}

pub struct MultiBufferRows[^a] {
	snapshot &^a MultiBufferSnapshot
mut:
	point        Point
	is_empty     bool
	is_singleton bool
	cursor       MultiBufferCursor[^a]
}

pub struct MultiBufferChunks[^a] {
	snapshot &^a MultiBufferSnapshot
mut:
	range                OffsetRange
	excerpt_offset_range OffsetRange
	cursor               MultiBufferCursor[^a]
	language_aware       LanguageAwareStyling
}

pub struct ReversedMultiBufferChunks[^a] {
	snapshot &^a MultiBufferSnapshot
mut:
	cursor MultiBufferCursor[^a]
	start  int
	offset int
}

pub struct MultiBufferBytes[^a] {
mut:
	range  OffsetRange
	chunks MultiBufferChunks[^a]
	chunk  []u8
}

pub struct ReversedMultiBufferBytes[^a] {
mut:
	range  OffsetRange
	chunks ReversedMultiBufferChunks[^a]
	chunk  []u8
}

pub struct ExcerptChunks {
mut:
	chunks     []Chunk
	index      int
	end        Anchor
	has_footer bool
}

pub struct BufferRangeResult {
pub mut:
	buffer_id           u64
	range               OffsetRange
	excerpt_range       ExcerptRange
	deleted_hunk_anchor ?Anchor
	excerpt_index       int
}

pub struct BufferPosition {
pub:
	buffer_id u64
	offset    int
}

pub struct BufferPoint {
pub:
	buffer_id u64
	point     Point
}

pub struct BufferAnchor {
pub:
	buffer_id u64
	anchor    TextAnchor
}

// Owner-level location queries return Rust's (Entity<Buffer>, coordinate)
// pair: the result owns a shared native handle as well as its coordinate.
pub struct OwnedBufferPosition implements Owned {
pub:
	buffer    StrongHandle
	buffer_id u64
	offset    int
}

pub struct OwnedBufferPoint implements Owned {
pub:
	buffer    StrongHandle
	buffer_id u64
	point     Point
}

pub struct OwnedBufferAnchor implements Owned {
pub:
	buffer    StrongHandle
	buffer_id u64
	anchor    TextAnchor
}

pub struct BufferAnchorRange {
pub:
	buffer_id u64
	range     TextAnchorRange
}

pub struct BufferEdit implements IClone {
pub mut:
	range                  OffsetRange
	new_text               string
	is_insertion           bool
	original_indent_column ?int
}

pub struct EditInput implements IClone {
pub:
	range    OffsetRange
	new_text string
}

pub struct AutoindentMode implements IClone {
pub:
	kind                    AutoindentKind
	original_indent_columns []?int
}

pub enum DiffChangeType {
	buffer_edited
	diff_updated
	expand_or_collapse_hunks
}

pub struct DiffChangeKind {
pub:
	kind         DiffChangeType
	base_changed bool
	expand       bool
}

pub struct InsertedHunkEnd {
pub:
	offset int
	hunk   DiffTransformHunkInfo
}

pub struct ExpandRange {
pub:
	range      PointRange
	end_anchor ?Anchor
}

pub struct Event implements IClone {
pub:
	kind           EventKind
	buffer_id      u64
	buffer_ids     []u64
	path_key       PathKey
	ranges         []ExcerptRange
	edited_buffer  ?u64
	source         EditSource
	transaction_id u64
	has_language   bool
}

pub struct BufferEvent {
pub:
	kind         BufferEventKind
	source       EditSource
	has_language bool
}
