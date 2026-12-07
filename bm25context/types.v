module bm25context

import sync.arc

pub const query_line_count = 20
pub const edit_history_query_entry_count = 8
pub const chunk_line_count = 40
pub const chunk_overlap_line_count = 10
pub const chunk_count = 12
pub const max_chunks_per_file = 3
pub const max_file_bytes = u64(1000000)
pub const k1 = 1.2
pub const b = 0.75

pub struct RowRange {
pub:
 start int
 end int
}
pub struct Point {
pub:
 row u32
 column u32
}
// Sibling text::Anchor values are resolved to snapshot points by the adapter.
// Bias is preserved for anchors produced at the expanded range boundaries.
pub enum Bias { before after }
pub struct Anchor {
pub:
 point Point
 bias Bias
}
pub struct AnchorRange {
pub:
 start Anchor
 end Anchor
}
pub struct Candidate implements Owned {
pub:
 path string
 row_range RowRange
 order int
}
pub struct Query implements Owned {
pub:
 worktree_abs_path string
 worktree_root_name string
 active_path string
 cursor_excerpt string
 edit_history_excerpts []string
}
pub struct Document implements Owned {
pub:
 relative_path string
 row_range RowRange
 term_frequencies map[string]int
 len int
}
pub struct IndexStats {
pub mut:
 candidate_file_count int
 indexed_file_count int
 indexed_bytes u64
 document_count int
 term_count int
}
pub struct Index implements Owned, Drop {
mut:
 documents []Document
 document_frequencies map[string]int
 average_document_len f64
 stats IndexStats
 released bool
}
pub fn (mut index Index) drop() {
 if index.released { return }
 index.released = true
 unsafe { index.documents.free(); index.document_frequencies.free() }
}
pub fn (index &Index) statistics() IndexStats { return index.stats }
pub fn (index &'a Index) document['a](position int) &'a Document {
 return &index.documents[position]
}
pub struct ScoredDocument {
pub:
 document_index int
 score f64
}
pub struct DocumentsForFile implements Owned {
pub:
 documents []Document
 byte_len u64
}
pub struct FileMetadata {
pub:
 is_symlink bool
 is_file bool
 byte_len u64
}
pub struct CommandOutput implements Owned {
pub:
 succeeded bool
 status string
 stdout string
 stderr string
}
// Native I/O and scheduling are external; all indexing/scoring algorithms live
// in this module. Arguments borrow, and returned command/file data are owned.
pub interface DiskApi {
mut:
 run_git_ls_files(path &string) !CommandOutput
 metadata(path &string) !FileMetadata
 read_utf8(path &string) !string
 monotonic_nanos() u64
 debug(message &string)
}
pub struct ProjectSnapshot implements Owned {
pub:
 is_local bool
 worktrees []WorktreeSnapshot
}
pub struct WorktreeSnapshot implements Owned {
pub:
 id u64
 is_local bool
 absolute_path string
 root_name string
}
pub struct BufferFile implements Owned {
pub:
 worktree_id u64
 path string
}
pub struct BufferSnapshot implements Owned {
pub:
 text string
 file ?BufferFile
}
pub struct EditHistoryEntry {
pub:
 buffer Entity
 edited_range AnchorRange
}
pub struct DiskJob implements Owned {
pub:
 query Query
 next_order int
}
pub fn disk_job(query Query, next_order int) DiskJob { return DiskJob{query, next_order} }
pub fn (job DiskJob) execute(mut disk DiskApi) ![]Candidate {
 return collect_bm25_context_from_disk(job.query, job.next_order, mut disk)
}
pub interface ContextApi {
mut:
 read_project(project_id u64) ?ProjectSnapshot
 read_buffer(buffer_id u64) ?BufferSnapshot
 background(job DiskJob) ![]Candidate
 debug(message &string)
}

// The missing GPUI Entity stores its native identity in an actual shared owner.
// Raw release callbacks must be named/noncapturing and keep native dependencies
// alive independently. Synthetic entities own only their identity.
pub struct EntityData implements Owned, Drop {
 id u64
 release fn (u64) = release_synthetic
}
pub struct Entity implements Owned, Drop {
mut:
 owner arc.Arc[EntityData]
}
fn release_synthetic(_ u64) {}
pub fn entity(id u64) Entity { return Entity{owner:arc.new(EntityData{id:id})} }
@[unsafe]
pub fn native_entity(id u64, release fn (u64)) Entity {
 return Entity{owner:arc.new(EntityData{id:id,release:release})}
}
pub fn (value &Entity) id() u64 { return value.owner.get().id }
pub fn (value &Entity) clone() Entity { return Entity{owner:value.owner.clone()} }
pub fn (value &Entity) strong_count() u64 { return value.owner.strong_count() }
pub fn (value &Entity) downgrade() arc.Weak[EntityData] { return value.owner.downgrade() }
pub fn (mut value Entity) drop() { value.owner.drop() }
fn (mut value EntityData) drop() { value.release(value.id) }
