// SPDX-License-Identifier: GPL-3.0-or-later
module editorgitblame

import sync.arc

@[noinit]
pub struct NativeEntity implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

fn (mut entity NativeEntity) drop() { entity.release(entity.id) }

pub fn entity(id u64, release fn (u64)) arc.Arc[NativeEntity] {
	return arc.new(NativeEntity{ id: id, release: release })
}

pub struct RowRange implements Copy {
pub:
	start u32
	end   u32
}

pub struct OffsetRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct Edit implements Copy {
pub:
	old OffsetRange
	new OffsetRange
}

pub struct RowEdit implements Copy {
pub mut:
	old RowRange
	new RowRange
}

pub struct BlameEntry implements IClone {
pub:
	sha                  string
	range                RowRange
	original_line_number u32
	author               ?string
	author_mail          ?string
	author_time          ?i64
	author_tz            ?string
	committer_name       ?string
	committer_email      ?string
	committer_time       ?i64
	committer_tz         ?string
	summary              ?string
	previous             ?string
	filename             string
	boundary             bool
}

pub struct Blame implements IClone {
pub:
	entries   []BlameEntry
	messages  map[string]string
	tag_names map[string][]string
}

pub struct ParsedCommitMessage implements IClone {
pub:
	sha     string
	message string
	// The imported parser's rich native metadata is preserved opaquely.
	parsed_payload string
}

pub struct RemoteUrl {
pub:
	value ?string
}

fn (url &RemoteUrl) copy() ?string {
	if value := url.value { return value.clone() }
	return none
}

pub struct BufferSnapshot implements IClone {
pub:
	remote_id u64
	text      string
}

pub fn (snapshot &BufferSnapshot) max_row() u32 {
	mut row := u32(0)
	for value in snapshot.text.bytes() { if value == `\n` { row++ } }
	return row
}

pub fn (snapshot &BufferSnapshot) offset_to_point(offset u64) Point {
	assert offset <= u64(snapshot.text.len)
	mut row := u32(0)
	mut column := u32(0)
	for index in 0 .. int(offset) {
		if snapshot.text[index] == `\n` {
			row++
			column = 0
		} else {
			column++
		}
	}
	return Point{ row: row, column: column }
}

pub fn (snapshot &BufferSnapshot) line_len(row u32) u32 {
	mut current := u32(0)
	mut length := u32(0)
	for value in snapshot.text.bytes() {
		if value == `\n` {
			if current == row { return length }
			current++
			length = 0
		} else {
			length++
		}
	}
	return length
}

pub struct RowInfo implements Copy {
pub:
	buffer_id  ?u64
	buffer_row ?u32
}

pub struct BlameRow {
pub:
	buffer_id u64
	entry     BlameEntry
}

pub struct StaticBufferBlame {
pub:
	buffer arc.Arc[NativeEntity]
	blame  Blame
}

pub enum ResponseKind {
	blame
	empty
	failure
}

pub struct BlameResponse implements IClone {
pub:
	kind          ResponseKind
	blame         Blame
	error_message string
}

pub enum SubscriptionKind {
	multibuffer
	project
	git_store
}

pub enum MultiBufferEvent {
	dirty_changed
	ranges_updated
	buffers_edited
	other
}

pub enum GitStoreEvent {
	repository_updated
	repository_added
	repository_removed
	other
}

// Required external GPUI/project, executor, Git and parser services. Resource
// hooks release entities, cancel pending tasks, or unsubscribe observers.
pub interface Host {
mut:
	new_owner() arc.Arc[NativeEntity]
	subscribe(kind SubscriptionKind, source u64, target arc.Weak[NativeEntity]) arc.Arc[NativeEntity]
	git_store(project u64) arc.Arc[NativeEntity]
	multibuffer_dirty(multibuffer u64) bool
	singleton_entry_id(multibuffer u64) ?u64
	all_buffer_ids(multibuffer u64) []u64
	buffer(multibuffer u64, id u64) ?arc.Arc[NativeEntity]
	snapshot(buffer u64) BufferSnapshot
	subscribe_buffer(buffer u64) arc.Arc[NativeEntity]
	consume_edits(subscription u64) []Edit
	repository(project u64, buffer_id u64) ?arc.Arc[NativeEntity]
	default_remote_url(repository u64) ?string
	provider_registry() arc.Arc[NativeEntity]
	parse_commit_message(sha string, message string, remote_url ?string, registry arc.Arc[NativeEntity]) ParsedCommitMessage
	schedule_generation(target arc.Weak[NativeEntity]) arc.Arc[NativeEntity]
	begin_blame(project u64, buffer u64) arc.Arc[NativeEntity]
	poll_blame(request u64) ?BlameResponse
	schedule_timer(milliseconds u64, target arc.Weak[NativeEntity]) arc.Arc[NativeEntity]
	notify()
	debug(message &string)
	report_errors(project u64, message &string, user_triggered bool, notification_id &string)
}

pub const max_relative_timestamp = '2 years, 11 months ago'
pub const regenerate_on_edit_debounce_interval_ms = u64(2000)

pub struct RenderRequest {
pub:
	entry             BlameEntry
	details           ?ParsedCommitMessage
	tags              []string
	repository        arc.Arc[NativeEntity]
	workspace         arc.Weak[NativeEntity]
	editor            ?arc.Arc[NativeEntity]
	markdown          ?arc.Arc[NativeEntity]
	style_payload     string
	scroll_handle     u64
	max_author_length int
	color             [4]f32
}

pub interface BlameRenderer {
	max_author_length() int
	max_timestamp_width() int
	blame_entry_non_text_width() f32
	render_blame_entry(request RenderRequest) ?arc.Arc[NativeEntity]
	render_inline_blame_entry(entry BlameEntry) ?arc.Arc[NativeEntity]
	render_blame_entry_popover(request RenderRequest) ?arc.Arc[NativeEntity]
	open_blame_commit(entry BlameEntry, repository arc.Arc[NativeEntity], workspace arc.Weak[NativeEntity])
	open_blame_revision(path string, sha string, repository arc.Arc[NativeEntity], workspace arc.Weak[NativeEntity])
}

pub struct NullBlameRenderer {}

pub fn (_ &NullBlameRenderer) max_author_length() int { return 0 }

pub fn (_ &NullBlameRenderer) max_timestamp_width() int { return max_relative_timestamp.len }

pub fn (_ &NullBlameRenderer) blame_entry_non_text_width() f32 { return 0 }

pub fn (_ &NullBlameRenderer) render_blame_entry(_ RenderRequest) ?arc.Arc[NativeEntity] {
	return none
}

pub fn (_ &NullBlameRenderer) render_inline_blame_entry(_ BlameEntry) ?arc.Arc[NativeEntity] {
	return none
}

pub fn (_ &NullBlameRenderer) render_blame_entry_popover(_ RenderRequest) ?arc.Arc[NativeEntity] {
	return none
}

pub fn (_ &NullBlameRenderer) open_blame_commit(_ BlameEntry, _ arc.Arc[NativeEntity], _ arc.Weak[NativeEntity]) {}

pub fn (_ &NullBlameRenderer) open_blame_revision(_ string, _ string, _ arc.Arc[NativeEntity], _ arc.Weak[NativeEntity]) {}

pub struct RendererOwner {
pub:
	renderer BlameRenderer
}

pub struct GlobalBlameRenderer {
pub:
	renderer arc.Arc[RendererOwner]
}
