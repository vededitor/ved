// SPDX-License-Identifier: GPL-3.0-or-later
// Ownership translation of conversation_view/thread_search_bar.rs.
module threadsearchbar

import sync.arc

/// Debounce for streaming thread updates, which can fire once per streamed
/// chunk. Query edits are handled immediately instead (see the query editor
/// subscription in `ThreadSearchBar::new`).
pub const search_update_debounce_ms = 150

pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) @[required]
mut:
	released bool
}

pub fn (mut lease NativeLease) drop() {
	if !lease.released {
		lease.released = true
		lease.release(lease.id)
	}
}

pub struct EntityData {
pub:
	resource NativeLease @[required]
}

pub struct Entity implements Owned, IClone {
	owner arc.Arc[EntityData] @[required]
}

pub fn entity(resource NativeLease) Entity {
	return Entity{ owner: arc.new(EntityData{ resource: resource }) }
}

pub fn (value &Entity) clone() Entity { return Entity{ owner: value.owner.clone() } }

pub fn (value &Entity) id() u64 { return value.owner.get().resource.id }

pub fn (value &'a Entity) borrowed_resource['a]() &'a NativeLease {
	return &value.owner.get().resource
}

pub fn (value &Entity) downgrade() WeakEntity {
	return WeakEntity{ id: value.id(), owner: value.owner.downgrade() }
}

pub struct WeakEntity implements Owned, IClone {
pub:
	id    u64
	owner arc.Weak[EntityData] @[required]
}

pub fn (value &WeakEntity) clone() WeakEntity {
	return WeakEntity{ id: value.id, owner: value.owner.clone() }
}

pub fn (value &WeakEntity) upgrade() ?Entity {
	strong := value.owner.upgrade() or { return none }
	return Entity{ owner: strong }
}

pub struct Range implements Copy {
pub:
	start int
	end   int
}

pub enum Bias {
	before
	after
}

// Imported multibuffer anchors preserve Min/Excerpt/Max, path identity, and
// optional diff-base anchors; these are native values, never plain byte offsets.
pub enum AnchorKind {
	min
	excerpt
	max
}

pub struct TextAnchor implements Copy {
pub:
	buffer_id          u64
	timestamp_replica  u16
	timestamp_sequence u32
	offset             u32
	bias               Bias
}

pub struct Anchor implements Copy {
pub:
	kind             AnchorKind = .excerpt
	text_anchor      TextAnchor
	path_index       u64
	diff_base_anchor ?TextAnchor
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct Snapshot implements Owned, IClone {
pub:
	owner Entity @[required]
	text  string
}

pub enum TargetKind {
	markdown
	editor
}

/// Search hits can be painted on either markdown or past-message editors.
pub struct MatchTarget implements Owned, IClone {
pub:
	kind         TargetKind
	entity       WeakEntity @[required]
	anchor_range AnchorRange
	local_index  int
}

pub fn (target &MatchTarget) entity_id() u64 { return target.entity.id }

/// Index of this hit within its painted entity (markdown- or editor-local).
pub fn (target &MatchTarget) match_ix() int { return target.local_index }

pub struct ThreadMatch implements Owned, IClone {
pub:
	entry_ix     int
	target       MatchTarget @[required]
	source_range Range
}

pub struct MatchKey implements Copy {
pub:
	entry_ix     int
	entity_id    u64
	source_range Range
}

/// Stable identity used to re-locate the active match across a rescan.
pub fn (mat &ThreadMatch) key() MatchKey {
	return MatchKey{ entry_ix: mat.entry_ix, entity_id: mat.target.entity_id(), source_range: mat.source_range }
}

pub struct SearchTarget implements Owned {
pub:
	kind     TargetKind
	entry_ix int
	entity   Entity @[required]
	source   string
pub mut:
	snapshot ?Snapshot
}

struct MarkdownBatch {
mut:
	items []Entity
}

struct ScannedBatch {
mut:
	targets []ScannedTarget
}

pub struct ScannedTarget implements Owned {
pub:
	kind          TargetKind
	entry_ix      int
	entity        Entity @[required]
	ranges        []Range
	anchor_ranges []AnchorRange
}

pub struct Options implements Copy {
pub mut:
	case_sensitive bool
	whole_word     bool
	regex          bool
}

pub struct QueryRequest implements Owned {
pub:
	text               string
	whole_word         bool
	case_sensitive     bool
	regex              bool
	include_ignored    bool
	one_match_per_line bool
	files_to_include   []string
	files_to_exclude   []string
	match_full_paths   bool
	buffers            ?[]Entity
}

pub struct SearchQuery implements Owned {
pub:
	resource Entity @[required]
}

pub struct QueryBuild implements Owned {
pub:
	query ?arc.Arc[SearchQuery]
	error ?string
}

pub enum EntryKind {
	user_message
	session_message
	assistant_message
	tool_call
	context_compaction
	elicitation
}

pub struct Chunk implements Owned, IClone {
pub:
	thought   bool
	expanded  bool
	markdowns []Entity
}

pub struct PatchHunk implements Owned, IClone {
pub:
	buffer Entity @[required]
	editor ?Entity
}

pub struct PatchFile implements Owned, IClone {
pub:
	hunks []PatchHunk
}

pub enum ToolContentKind {
	markdown
	diff_patch
	other
}

pub struct ToolContent implements Owned, IClone {
pub:
	kind     ToolContentKind
	markdown ?Entity
	files    []PatchFile
}

pub struct Compaction implements Owned, IClone {
pub:
	summary []Entity
	error   ?Entity
}

// A snapshot of imported thread/view-state data. The source-local visibility and
// traversal decisions remain in collect_markdowns and update_matches.
pub struct Entry implements Owned, IClone {
pub:
	kind                 EntryKind
	user_editor          ?Entity
	is_subagent_card     bool
	markdowns            []Entity
	chunks               []Chunk
	tool_label           ?Entity
	tool_content_visible bool
	tool_contents        []ToolContent
	compaction           Compaction
	compaction_expanded  bool
}

pub struct ActivationCallback implements Owned {
pub:
	resource NativeLease   @[required]
	invoke   fn (u64, int) @[required]
}

pub struct Cleanup implements Owned {
pub:
	context        NativeLease   @[required]
	clear_markdown fn (u64, u64) @[required]
	clear_editor   fn (u64, u64) @[required]
}

pub struct Lifetime {}

pub struct ScanTask implements Owned {
pub:
	query          arc.Arc[SearchQuery] @[required]
	targets        []SearchTarget
	previous_key   ?MatchKey
	previous_index ?int
	generation     u64
	bar            arc.Weak[Lifetime] @[required]
}

pub struct ScanResult implements Owned {
pub:
	bar            arc.Weak[Lifetime] @[required]
	scanned        []ScannedTarget
	previous_key   ?MatchKey
	previous_index ?int
	generation     u64
}

pub struct PatchSubscription implements Owned {
pub:
	buffer_id u64
	lease     NativeLease @[required]
}

pub enum EditorEvent {
	edited
	buffer_edited
	other
}

pub enum ThreadEvent {
	new_entry
	entry_updated
	entries_removed
	other
}

pub enum BufferEvent {
	edited
	other
}

pub enum Action {
	/// Closes the thread search bar.
	dismiss
	/// Selects the next thread search match.
	next_match
	/// Selects the previous thread search match.
	previous_match
	case_sensitive
	whole_word
	regex
	focus_search
}

pub struct QueryEditor {
pub:
	entity Entity @[required]
	focus  Entity @[required]
}

pub interface ScanHost {
mut:
	search_str(query &SearchQuery, source &string) []Range
	anchor_before(snapshot &Snapshot, offset int) Anchor
	anchor_after(snapshot &Snapshot, offset int) Anchor
}

pub interface Host {
mut:
	new_query_editor(placeholder string) QueryEditor
	subscribe_query(editor &Entity) NativeLease
	subscribe_thread(thread_entity &Entity) NativeLease
	cleanup_bridge() Cleanup
	query_text(editor &Entity) string
	focus(handle &Entity)
	is_focused(handle &Entity) bool
	select_all(editor &Entity)
	compile_query(request QueryRequest) !SearchQuery
	entries(thread_entity &Entity, view_state &Entity) &[]Entry
	editor_snapshot(editor &Entity) Snapshot
	markdown_source(markdown &Entity) string
	subscribe_patch(buffer &Entity) NativeLease
	spawn_debounce(delay_ms int, bar arc.Weak[Lifetime]) NativeLease
	spawn_scan(task ScanTask) NativeLease
	set_markdown_highlights(markdown &Entity, ranges []Range, active ?int)
	set_markdown_active(markdown &Entity, active ?int)
	scroll_markdown(markdown &Entity, source_index int)
	paint_editor(editor &Entity, ranges []AnchorRange, active ?int)
	select_editor(editor &Entity, range AnchorRange, autoscroll_fit bool, from_search bool)
	notify()
	emit_dismissed()
	dispatch_action(action Action)
	theme() Theme
}

pub struct PaintedState implements Owned, Drop {
	cleanup Cleanup @[required]
mut:
	markdowns []WeakEntity
	editors   []WeakEntity
}

pub struct ThreadSearchBar implements Owned {
	query_editor      Entity                      @[required]
	query_focus       Entity                      @[required]
	source_thread     Entity                      @[required]
	entry_view_state  Entity                      @[required]
	on_activate_match arc.Arc[ActivationCallback] @[required]
	lifetime          arc.Arc[Lifetime]           @[required]
mut:
	painted             PaintedState @[required]
	options             Options
	matches             []ThreadMatch
	active_match        ?int
	query_error         bool
	query_error_message ?string
	is_active           bool
	update_task         ?NativeLease
	search_task         ?NativeLease
	subscriptions       []NativeLease
	patch_subscriptions []PatchSubscription
	generation          u64
}

pub fn (hunk &PatchHunk) editor_owner() ?Entity {
	value := hunk.editor or { return none }
	return value
}

pub fn (content &ToolContent) markdown_owner() ?Entity {
	value := content.markdown or { return none }
	return value
}

pub fn (entry &Entry) label_owner() ?Entity {
	value := entry.tool_label or { return none }
	return value
}

pub fn (compaction &Compaction) error_owner() ?Entity {
	value := compaction.error or { return none }
	return value
}

fn (target &SearchTarget) snapshot_owner() ?Snapshot {
	value := target.snapshot or { return none }
	return value
}

fn (mut target SearchTarget) release_resources() {
	target.entity.owner.drop()
	target.snapshot = none
}
