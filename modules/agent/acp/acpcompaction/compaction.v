// Port of crates/acp_thread/src/compaction.rs (Zed rank 1264).
module acpcompaction

import modules.agent.acp.acpcontent

pub enum CompactionState {
	in_progress
	completed
	failed
	cancelled
	other
	unsupported
}

pub struct CompactionStatus {
pub:
	state CompactionState
	other string
}

pub enum SummaryKind {
	undefined
	null_value
	value
}

pub struct SummaryV1 {
pub:
	kind SummaryKind
	blocks []acpcontent.ContentBlockV1
}

pub struct SummaryV2 {
pub:
	kind SummaryKind
	blocks []acpcontent.ContentBlockV2
}

pub struct CompactionUpdateV1 {
pub:
	compaction_id string
	status CompactionStatus
	summary SummaryV1
	error_value ?acpcontent.JsonValue
	meta ?acpcontent.JsonValue
}

pub struct CompactionUpdateV2 {
pub:
	compaction_id string
	status CompactionStatus
	summary SummaryV2
	error_value ?acpcontent.JsonValue
	meta ?acpcontent.JsonValue
}

pub struct CompactionSummaryChunkV1 {
pub:
	compaction_id string
	content acpcontent.ContentBlockV1
	meta ?acpcontent.JsonValue
}

pub struct CompactionSummaryChunkV2 {
pub:
	compaction_id string
	content acpcontent.ContentBlockV2
	meta ?acpcontent.JsonValue
}

// Consume the incoming update. Its identifier, error and metadata transfer
// to the output, while content blocks are converted by the existing module.
pub fn update_from_v1(update CompactionUpdateV1) !CompactionUpdateV2 {
	if update.status.state == .unsupported {
		return error('unsupported compaction status')
	}
	mut blocks := []acpcontent.ContentBlockV2{}
	if update.summary.kind == .value {
		for block in update.summary.blocks {
			blocks << acpcontent.from_v1(block)!
		}
	}
	return CompactionUpdateV2{
		compaction_id: update.compaction_id
		status: update.status
		summary: SummaryV2{kind: update.summary.kind, blocks: blocks}
		error_value: update.error_value
		meta: update.meta
	}
}

pub fn summary_chunk_from_v1(chunk CompactionSummaryChunkV1) !CompactionSummaryChunkV2 {
	content := acpcontent.from_v1(chunk.content)!
	return CompactionSummaryChunkV2{
		compaction_id: chunk.compaction_id
		content: content
		meta: chunk.meta
	}
}
