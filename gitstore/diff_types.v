// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

pub enum GitDiffBaseSetting {
	head
	default_branch
}

pub enum DiffKindTag {
	unstaged
	staged
	uncommitted
	since_oid
}

pub struct DiffKind implements IClone {
pub mut:
	kind DiffKindTag
	oid  ?string
}

pub fn (kind &DiffKind) key(buffer_id u64) string {
	return '${buffer_id}:${kind.kind}:${kind.oid or { '<empty>' }}'
}

pub enum DiffBasesChangeKind {
	set_index
	set_head
	set_each
	set_both
}

pub struct DiffBasesChange implements IClone {
pub mut:
	kind  DiffBasesChangeKind
	index ?string
	head  ?string
}

pub struct UpdateDiffBases implements IClone {
pub mut:
	buffer_id  u64
	project_id u64
	// The native proto enum value is supplied with its named semantic mode.
	mode           string
	staged_text    ?string
	committed_text ?string
}

pub struct SharedDiffs {
pub mut:
	unstaged    ?u64
	uncommitted ?u64
}

pub struct DisplayDiff implements IClone {
pub mut:
	buffers ?u64
	refresh ?u64
}

pub struct DisplayDiffBuffers implements IClone {
pub mut:
	id             u64
	repository_id  u64
	base_ref       string
	statuses       map[string]FileStatus
	status_entries ?[]StatusEntry
	// Present entry with present=false means a file added since the base.
	base_oids map[string]OptionalText
}

// Buffer anchors are native comparable positions in one captured snapshot.
// Their concrete offsets are UTF-8 bytes, never character counts.
pub struct ByteRange {
pub mut:
	start int
	end   int
}

pub struct DiffHunk implements IClone {
pub mut:
	buffer_range         ByteRange
	diff_base_byte_range ByteRange
	secondary_status     string
}

pub enum PendingSense {
	suppress
	set_secondary_status
}

pub struct PendingHunk implements IClone {
pub mut:
	buffer_range         ByteRange
	diff_base_byte_range ByteRange
	version              map[u64]u64
	sense                PendingSense
	stage                bool
}

pub struct IndexEdit implements IClone {
pub mut:
	range       ByteRange
	replacement string
}

pub struct IndexEditsResult implements IClone {
pub mut:
	edits   ?[]IndexEdit
	pending []PendingHunk
}

pub struct NativeBufferDiff implements IClone {
pub mut:
	id               u64
	alive            bool = true
	buffer_id        u64
	base_buffer_id   u64
	secondary_diff   ?u64
	snapshot_id      u64
	snapshot_payload string
	base_text        ?string
	base_text_exists bool
	pending_hunks    []PendingHunk
	operations       ?GitDiffOperations
}

// BufferDiff's hunk intersection/projection algorithms are in another module.
// Samples refer to an exact native snapshot and captured buffer version.
pub struct HunkQuerySample implements IClone {
pub mut:
	diff_id     u64
	snapshot_id u64
	buffer_id   u64
	version     map[u64]u64
	range       ByteRange
	raw         bool
	hunks       []DiffHunk
	base_range  ?ByteRange
}

pub struct IndexEditsSample implements IClone {
pub mut:
	kind              string
	diff_id           u64
	snapshot_id       u64
	secondary_diff_id u64
	buffer_id         u64
	version           map[u64]u64
	hunks             []DiffHunk
	file_exists       bool
	result            IndexEditsResult
}

pub struct NativeConflictSet implements IClone {
pub mut:
	id               u64
	buffer_id        u64
	alive            bool = true
	has_conflict     bool
	snapshot_payload string
	changed_range    ?ByteRange
}

pub struct NativeConflictUpdate implements IClone {
pub mut:
	snapshot_payload string
	changed_range    ?ByteRange
}

pub struct NativeEditedBuffer implements IClone {
pub mut:
	token    u64
	snapshot BufferSnapshot
}

pub struct NativeBufferEditPlan implements IClone {
pub mut:
	payload string
}

pub struct NativeDiffUpdate implements IClone {
pub mut:
	snapshot_id      u64
	snapshot_payload string
	base_snapshot    BufferSnapshot
	base_text_exists bool
	changed_range    ?ByteRange
}

pub struct NativeDiffUpdateInput implements IClone {
pub mut:
	diff_id       u64
	buffer        BufferSnapshot
	base_snapshot BufferSnapshot
	base_text     ?string
}

pub struct OidDiffRecalculation implements IClone {
pub mut:
	oid            ?string
	diff_id        u64
	base_buffer_id u64
	base_text      ?string
}

pub struct DiffRecalculation implements IClone {
pub mut:
	generation             u64
	phase                  string
	request_id             u64
	buffer                 BufferSnapshot
	language               ?string
	language_registry      ?u64
	unstaged               ?u64
	staged                 ?u64
	uncommitted            ?u64
	head                   ?string
	index                  ?string
	head_buffer            ?u64
	index_buffer           ?u64
	index_language_enabled bool
	index_changed          bool
	head_changed           bool
	language_changed       bool
	previous_write_count   u64
	index_matches_head     bool
	oids                   []OidDiffRecalculation
	oid_index              int
	index_snapshot         ?BufferSnapshot
	head_snapshot          ?BufferSnapshot
	edited_index           ?NativeEditedBuffer
	edited_head            ?NativeEditedBuffer
	unstaged_update        ?NativeDiffUpdate
	staged_update          ?NativeDiffUpdate
	uncommitted_update     ?NativeDiffUpdate
	edit_plan              ?NativeBufferEditPlan
}

pub struct BufferGitState implements IClone {
pub mut:
	unstaged_diff_id                         ?u64
	staged_diff_id                           ?u64
	staged_index_buffer_id                   ?u64
	uncommitted_diff_id                      ?u64
	oid_diffs                                map[string]u64
	oid_keys                                 map[string]OptionalText
	conflict_set                             ?u64
	recalculation                            ?DiffRecalculation
	recalculation_failure                    ?string
	recalculation_generation                 u64
	recalculating                            bool
	recalculation_waiters                    []u64
	conflict_request                         ?u64
	conflict_failure                         ?string
	conflict_generation                      u64
	conflict_waiters                         []u64
	language                                 ?string
	language_registry                        ?u64
	hunk_staging_operation_count             u64
	hunk_staging_operation_count_as_of_write u64
	head_text                                ?string
	index_text                               ?string
	// Rust Arc identity is represented separately from equal text contents.
	head_text_identity                 u64
	index_text_identity                u64
	next_text_identity                 u64 = 1
	pending_index_edits                ?[]IndexEdit
	oid_texts                          map[string]string
	head_text_buffer_id                ?u64
	index_text_buffer_id               ?u64
	index_text_buffer_language_enabled bool
	head_changed                       bool
	index_changed                      bool
	language_changed                   bool
}

pub struct OpenedDiff {
pub mut:
	diff_id         u64
	index_buffer_id ?u64
}

pub struct DiffOperation implements IClone {
pub mut:
	id                u64
	kind              string
	phase             string
	buffer_id         u64
	repository_id     u64
	diff_kind         DiffKind
	native_request    u64
	child_operation   u64
	diff_id           u64
	buffer            BufferSnapshot
	content           ?string
	change            ?DiffBasesChange
	result            ?OpenedDiff
	failure           ?string
	index_write_count u64
	finished          bool
	ranges            []ByteRange
}

pub struct OptionalText implements IClone {
pub mut:
	present bool
	value   string
}

pub struct OptionalBytes implements IClone {
pub mut:
	present bool
	value   []u8
}

pub enum DiffBaseLoadKind {
	committed
	staged
}

pub struct DiffBaseLoad implements IClone {
pub mut:
	buffer_id     u64
	repo_path     string
	kind          DiffBaseLoadKind
	completion_id u64
}

pub struct DiffBaseLoadResult implements IClone {
pub mut:
	change     ?DiffBasesChange
	index_text ?string
	failure    ?string
}

pub struct RevisionTexts implements IClone {
pub mut:
	values []OptionalBytes
}

pub struct RevisionGroupResult implements IClone {
pub mut:
	values  []OptionalBytes
	failure ?string
}

pub struct RevisionGroupsResult implements IClone {
pub mut:
	groups []RevisionGroupResult
}

pub struct RevisionGroupJob implements IClone {
pub mut:
	id               u64
	repository_id    u64
	backend_id       u64
	groups           [][]string
	separate_indices []int
	separate_groups  [][]string
	results          []RevisionGroupResult
	phase            string
	position         int
	native_request   u64
	finished         bool
}

pub struct DiffLoadFinish implements IClone {
pub mut:
	load           DiffBaseLoad
	result         RevisionGroupResult
	texts          []OptionalText
	position       int
	decode_request u64
}

pub struct DiffBaseLoadJob implements IClone {
pub mut:
	id             u64
	repository_id  u64
	backend_id     u64
	client_id      u64
	remote         bool
	project_id     u64
	loads          []DiffBaseLoad
	groups_id      u64
	groups_result  ?RevisionGroupsResult
	position       int
	native_request u64
	finished       bool
}

pub struct NativeDecodedGitText implements IClone {
pub mut:
	bytes     []u8
	text      string
	is_binary bool
	failure   ?string
}

pub struct DecodeGitTextJob implements IClone {
pub mut:
	bytes  []u8
	result ?NativeDecodedGitText
}

pub enum CommitFileStatus {
	added
	deleted
	modified
}

pub struct NativeCommitFile implements IClone {
pub mut:
	path        string
	old_content ?[]u8
	new_content ?[]u8
	is_binary   bool
}

pub struct NativeCommitDiff implements IClone {
pub mut:
	files               []NativeCommitFile
	is_shallow_boundary bool
}

pub struct CommitFile implements IClone {
pub mut:
	path      string
	old_text  ?string
	new_text  ?string
	is_binary bool
}

pub struct CommitDiff implements IClone {
pub mut:
	files               []CommitFile
	is_shallow_boundary bool
}

pub struct CommitDecodeJob implements IClone {
pub mut:
	id             u64
	native         NativeCommitDiff
	result         CommitDiff
	position       int
	side           int
	current        CommitFile
	native_request u64
	finished       bool
}

pub struct DiffHost implements IClone {
pub mut:
	diffs             map[u64]NativeBufferDiff
	conflicts         map[u64]NativeConflictSet
	display_buffers   map[u64]DisplayDiffBuffers
	hunk_queries      []HunkQuerySample
	index_edits       []IndexEditsSample
	pending_queries   map[string]u64
	completed_queries map[u64]bool
	revision_jobs     map[u64]RevisionGroupJob
	base_load_jobs    map[u64]DiffBaseLoadJob
	load_finishes     map[u64]DiffLoadFinish
	finished_loads    map[u64]DiffBaseLoadResult
	decode_jobs       map[u64]DecodeGitTextJob
	decode_keys       map[string]u64
	commit_decodes    map[u64]CommitDecodeJob
	index_files       map[u64]IndexTextFile
	recalc_groups     map[u64]BufferRecalcGroup
}

pub struct BufferRecalcGroup implements IClone {
pub mut:
	buffer_ids       []u64
	conflict_waiters []u64
}

pub struct GitDiffOperations {
pub mut:
	project_id u64
	kind       DiffKindTag
}
