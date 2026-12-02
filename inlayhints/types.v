// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of Zed inlays/inlay_hints.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module inlayhints

import sync.arc

pub enum Bias {
	left
	right
}

pub enum HintKind {
	unspecified
	type_hint
	parameter
}

pub enum ResolveState {
	unresolved
	resolving
	resolved
}

pub enum InvalidationKind {
	none
	buffer_edited
	refresh_requested
}

pub enum RefreshKind {
	modifiers_changed
	toggle
	settings_change
	new_lines_shown
	buffer_edited
	server_removed
	language_server_registered
	refresh_requested
	buffers_removed
}

pub enum MarkupKind {
	plain_text
	markdown
}

// Anchors are opaque sibling text/multi_buffer identities. Their resolution and
// bias conversion are delegated to the same snapshot, never guessed from bytes.
pub struct Anchor implements Copy {
pub:
	buffer_id u64
	identity  u64
	bias      Bias
}

pub struct AnchorRange implements Copy {
pub:
	start Anchor
	end   Anchor
}

pub struct RowRange implements Copy {
pub:
	start u32
	end   u32
}

pub struct DisplayPoint implements Copy {
pub:
	row    u32
	column u32
}

pub struct MousePoint implements Copy {
pub:
	x f32
	y f32
}

pub struct Modifiers implements Copy {
pub:
	secondary bool
	shift     bool
}

pub struct ResolvedAnchor implements Copy {
pub:
	buffer_id      u64
	offset         u64
	display_offset u64
}

pub struct AnchorResult implements Copy {
pub:
	valid  bool
	anchor Anchor
}

pub struct OffsetRange implements Copy {
pub:
	start u64
	end   u64
}

pub struct InlayHighlight implements Copy {
pub:
	inlay          u64
	inlay_position Anchor
	range          OffsetRange
}

pub struct Version implements IClone {
pub:
	counters map[u64]u64
}

pub fn (v &Version) observed_all(other &Version) bool {
	for replica, counter in other.counters { if v.counters[replica] < counter { return false } }
	return true
}

pub fn (v &Version) changed_since(other &Version) bool {
	for replica, counter in v.counters { if counter > other.counters[replica] { return true } }
	return false
}

pub struct InlayHintSettings implements IClone {
pub:
	enabled            bool
	edit_debounce_ms   u64
	scroll_debounce_ms u64
	allowed_kinds      []HintKind
}

pub struct Tooltip implements IClone {
pub:
	text string
	kind MarkupKind
}

pub struct Command implements IClone {
pub:
	name      string
	arguments string
}

pub struct HintCommand implements IClone {
pub:
	server_id u64
	command   Command
}

pub struct HintLocation implements IClone {
pub:
	server_id u64
	uri       string
	range     OffsetRange
}

pub struct LabelPart implements IClone {
pub:
	value    string
	tooltip  ?Tooltip
	command  ?HintCommand
	location ?HintLocation
}

pub struct TextEdit implements IClone {
pub:
	range AnchorRange
	text  string
}

pub struct TextEdits implements IClone {
pub:
	buffer_version Version
	edits          []TextEdit
}

pub struct InlayHint implements IClone {
pub:
	label           string
	label_parts     []LabelPart
	has_label_parts bool
	tooltip         ?Tooltip
	padding_left    bool
	padding_right   bool
	kind            HintKind
	resolve_state   ResolveState
	text_edits      ?TextEdits
pub mut:
	position Anchor
}

pub fn (h &InlayHint) text() string {
	if !h.has_label_parts { return h.label.clone() }
	mut result := ''
	for part in h.label_parts { result += part.value }
	return result
}

pub fn (h &InlayHint) has_text_edits() bool {
	if edits := h.text_edits { return edits.edits.len > 0 }
	return false
}

pub struct Inlay implements IClone {
pub:
	id      u64
	is_hint bool = true
	text    string
pub mut:
	position Anchor
}

pub struct HintTarget implements Copy {
pub:
	buffer_id u64
	hint_id   u64
	position  Anchor
}

pub struct CodeAction implements IClone {
pub:
	server_id u64
	range     AnchorRange
	command   Command
	resolved  bool = true
}

pub struct HoveredInlayHintCommand implements IClone {
pub:
	highlight InlayHighlight
	buffer_id u64
	action    CodeAction
}

pub struct HoverPayload implements IClone {
pub:
	tooltip   Tooltip
	highlight InlayHighlight
}

pub struct GlyphHint implements IClone {
pub:
	hint   Inlay
	offset u64
}

pub struct Selection implements Copy {
pub:
	start        u64
	end          u64
	start_anchor Anchor
	end_anchor   Anchor
}

pub struct BufferSnapshot implements IClone {
pub:
	id           u64
	version      Version
	language_id  ?u64
	read_only    bool
	lsp_relevant bool = true
	registered   bool = true
}

pub struct VisibleRange implements Copy {
pub:
	buffer_id u64
	start     u64
	end       u64
}

pub struct Snapshot implements IClone {
pub:
	buffers                    []BufferSnapshot
	inlays                     []Inlay
	selections                 []Selection
	visible_ranges             []VisibleRange
	edit_count                 u64
	line_mode                  bool
	scroll_x                   f64
	scroll_y                   f64
	lsp_data_enabled           bool = true
	read_only                  bool
	project_present            bool = true
	semantics_provider_present bool = true
	pending_nonempty_selection bool
}

pub fn (s &Snapshot) buffer(id u64) ?BufferSnapshot {
	for b in s.buffers { if b.id == id { return b.clone() } }
	return none
}

pub struct InvalidationStrategy implements Copy {
pub:
	kind      InvalidationKind
	server_id u64
}

pub fn (s InvalidationStrategy) should_invalidate() bool { return s.kind != .none }

pub struct InlayHintRefreshReason implements IClone {
pub:
	kind            RefreshKind
	enabled         bool
	settings        InlayHintSettings
	buffer_id       u64
	server_id       u64
	buffers_removed []u64
}

pub struct InlaySplice implements IClone {
pub mut:
	to_remove []u64
	to_insert []Inlay
}

pub struct SettingsUpdate implements IClone {
pub:
	continue_refresh bool
	splice           InlaySplice
}

pub struct VisibleExcerpts implements IClone {
pub mut:
	ranges         []AnchorRange
	buffer_version Version
	buffer_id      u64
}

pub struct KnownChunks implements IClone {
pub:
	version Version
	chunks  []RowRange
}

pub struct FetchedHint implements IClone {
pub:
	server_id u64
	id        u64
	offset    u64
pub mut:
	hint InlayHint
}

pub struct DisplayedHint implements IClone {
pub:
	inlay  Inlay
	bias   Bias
	offset u64
}

pub struct HintServerResult implements IClone {
pub:
	server_id u64
	hints     []FetchedHint
}

pub struct ChunkResult implements IClone {
pub:
	range         RowRange
	failed        bool
	error_message string
	servers       []HintServerResult
	order         int
}

pub struct QueryRequest implements IClone {
pub:
	invalidation InvalidationStrategy
	excerpts     VisibleExcerpts
	known_chunks ?KnownChunks
}

pub struct NativeTask implements Copy {
pub:
	id             u64
	cancel_on_drop bool = true
}

pub struct NativeChunkTask implements Copy {
pub:
	range RowRange
	task  NativeTask
}

pub struct ChunkPoll implements IClone {
pub:
	ready  bool
	result ChunkResult
}

pub struct ResolveReply implements IClone {
pub:
	resolving bool
	task      NativeTask
	hint      ?InlayHint
}

pub struct ResolvePoll implements IClone {
pub:
	ready bool
	hint  ?InlayHint
}

pub struct Host implements Owned, Drop {
	core arc.Arc[HostCore]
}

struct HostCore implements Drop {
	id  u64
	api NativeApi
}

pub struct TaskLease implements Owned, Drop {
	host   Host
	native NativeTask
pub mut:
	complete bool
mut:
	released bool
}

pub struct Completion implements Owned, Drop {
	state arc.Atomic[int]
}

pub fn (c &Completion) clone() Completion { return Completion{ state: c.state.clone() } }

pub fn (c &Completion) status() int { return c.state.load() }

@[markused]
pub fn (mut c Completion) drop() { c.state.drop() }

struct ChunkTask implements Owned {
	range RowRange
	order int
mut:
	task TaskLease
}

struct RefreshSender implements Owned, Drop {
	completion Completion
mut:
	closed bool
}

struct HintRefreshTask implements Owned {
	finished          RefreshSender
	buffer_id         u64
	invalidation      InvalidationStrategy
	query_version     Version
	applicable_chunks []RowRange
mut:
	excerpts     VisibleExcerpts
	known_chunks ?KnownChunks
	timer        []TaskLease
	started      bool
	queries      []ChunkTask
	results      []ChunkResult
}

struct PendingHintTextEdit implements Owned {
	target               HintTarget
	remaining            []HintTarget
	clicked_label_offset ?u64
mut:
	resolve TaskLease
}

struct ClickedHint implements IClone {
	target HintTarget
	offset u64
	text   string
}

struct PendingRefreshAcceptance implements Owned {
	buffer_ids   []u64
	edit_count   u64
	selections   []Selection
	line_mode    bool
	clicked_hint ?ClickedHint
mut:
	refreshes []Completion
}

struct HoverWork implements Owned {
	hint_id   u64
	buffer_id u64
	glyph     ?DisplayPoint
	mouse     ?MousePoint
	scroll_x  f64
	scroll_y  f64
mut:
	resolve TaskLease
}

pub struct ChunkTracking implements IClone {
pub mut:
	buffer_id u64
	version   Version
	chunks    []RowRange
}

pub struct LspInlayHintData implements Owned {
pub mut:
	enabled                      bool
	modifiers_overridden         bool
	enabled_in_settings          bool
	allowed_hint_kinds           []HintKind
	invalidate_debounce          ?u64
	append_debounce              ?u64
	hint_chunk_fetching          []ChunkTracking
	invalidate_hints_for_buffers []u64
	added_hints                  map[u64]HintKind
mut:
	hint_refresh_tasks         []HintRefreshTask
	hovered_command            []HoveredInlayHintCommand
	pending_text_edit          []PendingHintTextEdit
	pending_refresh_acceptance []PendingRefreshAcceptance
}

pub struct Editor implements Owned {
pub:
	id   u64
	host Host
pub mut:
	has_cache             bool = true
	cache                 LspInlayHintData
	inline_values_enabled bool
mut:
	hover_work  []HoverWork
	hover_tasks []TaskLease
}

pub fn new_editor(id u64, host Host, settings InlayHintSettings) Editor {
	$if !ownership ? {
		$compile_error('inlayhints requires V -ownership')
	}
	return Editor{ id: id, host: host, cache: LspInlayHintData.new(settings) }
}
