// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/agent/src/tools/edit_session.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module editsession

import sync.arc
import modules.project.lsplogstore as native
import modules.agent.streamingeditparser as parser
import modules.agent.streamingfuzzymatcher as fuzzy
import modules.text.streamingdiff as diff

pub enum Mode {
	write
	edit
}

pub enum PollState {
	pending
	ready
}

pub enum Bias {
	before
	after
	maximum
}

pub enum BufferLogKind {
	created
	read
	edited
}

pub enum DirtyDecision {
	save
	discard
	keep
}

pub enum PathStyle {
	unix
	windows
}

pub type Edit = parser.Edit
pub type PartialEdit = parser.PartialEdit

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct Entry {
pub:
	is_file bool
	is_dir  bool
}

pub struct Anchor {
pub:
	buffer_id u64
	version   u64
	offset    int
	bias      Bias
}

pub struct AnchorRange {
pub:
	start Anchor
	end   Anchor
}

pub struct BufferEdit implements IClone {
pub:
	range AnchorRange
	text  string
}

pub struct Snapshot implements IClone {
pub:
	buffer_id u64
	version   u64
	text      string
}

pub fn (snapshot &Snapshot) anchor(offset int, bias Bias) Anchor {
	assert offset >= 0 && offset <= snapshot.text.len
	return Anchor{ buffer_id: snapshot.buffer_id, version: snapshot.version, offset: offset, bias: bias }
}

pub fn (snapshot &Snapshot) range(start int, end int, inside bool) AnchorRange {
	return AnchorRange{
		start: snapshot.anchor(start, if inside { Bias.after } else { Bias.before })
		end:   snapshot.anchor(end, if inside { Bias.before } else { Bias.after })
	}
}

pub fn (snapshot &Snapshot) row(offset int) u32 {
	assert offset >= 0 && offset <= snapshot.text.len
	mut value := u32(0)
	for i in 0 .. offset { if snapshot.text[i] == `\n` { value++ } }
	return value
}

fn (snapshot &Snapshot) line(row u32) string {
	mut current := u32(0)
	mut start := 0
	for i in 0 .. snapshot.text.len {
		if snapshot.text[i] == `\n` {
			if current == row { return snapshot.text[start..i].clone() }
			current++
			start = i + 1
		}
	}
	return if current == row { snapshot.text[start..].clone() } else { '' }
}

fn (snapshot &Snapshot) fuzzy_snapshot() fuzzy.TextBufferSnapshot {
	return fuzzy.TextBufferSnapshot{ text: snapshot.text.clone(), version: snapshot.version }
}

pub struct DiskState {
pub:
	mtime ?i64
	dirty bool
}

pub struct PermissionOutcome {
pub:
	id         string
	allow_once bool
}

pub struct EditSessionContext {
pub:
	project           native.Entity     @[required]
	thread_handle     native.WeakEntity @[required]
	action_log        native.Entity     @[required]
	language_registry native.Entity     @[required]
}

pub fn new_context(project native.Entity, thread_handle native.WeakEntity, action_log native.Entity, language_registry native.Entity) arc.Arc[EditSessionContext] {
	return arc.new(EditSessionContext{ project: project, thread_handle: thread_handle, action_log: action_log, language_registry: language_registry })
}

pub struct FinalizedDiff {
pub:
	path              string
	old_text          string
	new_text          string
	language_registry native.Entity @[required]
}

pub struct EditSession {
pub:
	abs_path   string
	input_path string
	buffer     native.Entity               @[required]
	old_text   arc.Arc[string]             @[required]
	diff       native.Entity               @[required]
	context    arc.Arc[EditSessionContext] @[required]
mut:
	parser              parser.StreamingParser
	pipeline            Pipeline
	finalize_diff_guard native.Entity @[required]
}

pub struct WritePipeline {
pub mut:
	content_written bool
}

pub struct EditPipeline {
pub mut:
	file_changed_since_last_read bool
mut:
	matcher   []fuzzy.StreamingFuzzyMatcher
	streaming []StreamingEdit
}

struct StreamingEdit {
mut:
	streaming_diff         diff.StreamingDiff
	edit_cursor            int
	reindenter             Reindenter
	original_snapshot      Snapshot
	strip_trailing_newline bool
}

pub type Pipeline = EditPipeline | WritePipeline

pub fn new_pipeline(mode Mode, file_changed_since_last_read bool) Pipeline {
	return if mode == .write {
		Pipeline(WritePipeline{})
	} else {
		Pipeline(EditPipeline{ file_changed_since_last_read: file_changed_since_last_read })
	}
}

pub struct ResolvedMatch {
pub:
	search_match fuzzy.SearchMatch
	is_exact     bool
}

pub struct SessionCompleted {
pub mut:
	session []EditSession
}

pub struct SessionFailed {
pub:
	error_message string
pub mut:
	session []EditSession
}

pub type SessionResult = SessionCompleted | SessionFailed
