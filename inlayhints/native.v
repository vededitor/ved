// SPDX-License-Identifier: GPL-3.0-or-later
module inlayhints

import sync.arc

// GPUI, LSP, CRDT and other editor-module calls are explicit dependency seams.
// Returned task IDs are leases, not detached numeric resource aliases. The
// implementation below owns them until completion or cancellation; release_task
// must release precisely this lease, preserving any other shared native owner.
pub struct NativeApi {
pub:
	snapshot               fn (u64, u64) Snapshot                        = missing_snapshot
	settings_at            fn (u64, &Snapshot, Anchor) InlayHintSettings = missing_settings
	resolve_anchor         fn (u64, &Snapshot, &Anchor) ?ResolvedAnchor  = missing_anchor
	bias_right             fn (u64, &Snapshot, &Anchor) Anchor           = missing_bias
	compare_anchors        fn (u64, &Snapshot, &Anchor, &Anchor) int     = missing_compare
	anchor_at              fn (u64, &Snapshot, u64, u64, Bias) Anchor    = missing_anchor_at
	visible_anchors        fn (u64, &Snapshot, &[]Anchor) []AnchorResult = missing_visible_anchors
	glyph_hint             fn (u64, &Snapshot, DisplayPoint) ?GlyphHint  = missing_glyph
	is_inlay_visible       fn (u64, &Snapshot, u64, Anchor) bool         = missing_visible
	selection_buffers      fn (u64, &Snapshot, Selection) []u64          = missing_selection_buffers
	supports_inlay_hints   fn (u64, u64) bool                        = missing_support
	cached_hint            fn (u64, u64, u64) ?InlayHint             = missing_cached
	resolve_hint           fn (u64, u64, u64) ?ResolveReply          = missing_resolve
	poll_resolve           fn (u64, u64) ResolvePoll                 = missing_poll_resolve
	invalidate_inlay_hints fn (u64, &[]u64)                          = missing_invalidate
	applicable_chunks      fn (u64, u64, &[]AnchorRange) []RowRange  = missing_chunks
	query_hints            fn (u64, &QueryRequest) []NativeChunkTask = missing_query
	poll_chunk             fn (u64, u64) ChunkPoll                   = missing_poll_chunk
	start_timer            fn (u64, u64) NativeTask                  = missing_timer
	task_ready             fn (u64, u64) bool                        = missing_ready
	release_task           fn (u64, u64, bool)                       = no_task_release
	splice_inlays          fn (u64, u64, &[]u64, &[]Inlay)           = missing_splice
	refresh_inline_values  fn (u64, u64, bool)                       = missing_inline
	finalize_transaction   fn (u64, u64)                                                  = missing_finalize
	transact_edits         fn (u64, u64, u64, &[]TextEdit)                                = missing_edit
	apply_code_action      fn (u64, u64, &CodeAction, bool)                               = missing_action
	hide_hovered_link      fn (u64, u64)                                                  = missing_hide
	hover_none             fn (u64, u64, ?MousePoint)                                     = missing_hover_none
	hover_inlay            fn (u64, u64, &HoverPayload) ?NativeTask                       = missing_hover
	show_link_definition   fn (u64, u64, bool, &InlayHighlight, &HintLocation, &Snapshot) = missing_link
	window_modifiers       fn (u64, u64) Modifiers = missing_modifiers
	notify                 fn (u64, u64)           = missing_notify
	log_error              fn (u64, &string)       = default_log
	release                fn (u64)                = no_release
}

pub fn new_host(id u64, api NativeApi) Host {
	return Host{ core: arc.new(HostCore{ id: id, api: api }) }
}

pub fn (h &Host) clone() Host { return Host{ core: h.core.clone() } }

pub fn (h &Host) strong_count() u64 { return h.core.strong_count() }

@[markused]
pub fn (mut h Host) drop() { h.core.drop() }

@[markused]
fn (mut h HostCore) drop() { h.api.release(h.id) }

pub fn (h &Host) snapshot(editor u64) Snapshot {
	c := h.core.get()
	return c.api.snapshot(c.id, editor)
}

fn (h &Host) resolve_anchor(s &Snapshot, a &Anchor) ?ResolvedAnchor {
	c := h.core.get()
	return c.api.resolve_anchor(c.id, s, a)
}

fn (h &Host) bias_right(s &Snapshot, a &Anchor) Anchor {
	c := h.core.get()
	return c.api.bias_right(c.id, s, a)
}

fn (h &Host) visible(s &Snapshot, id u64, a Anchor) bool {
	c := h.core.get()
	return c.api.is_inlay_visible(c.id, s, id, a)
}

fn (h &Host) glyph(s &Snapshot, p DisplayPoint) ?GlyphHint {
	c := h.core.get()
	return c.api.glyph_hint(c.id, s, p)
}

fn (h &Host) cached(buffer u64, id u64) ?InlayHint {
	c := h.core.get()
	return c.api.cached_hint(c.id, buffer, id)
}

fn (h &Host) resolve(buffer u64, id u64) ?ResolveReply {
	c := h.core.get()
	return c.api.resolve_hint(c.id, buffer, id)
}

fn (h &Host) log(message &string) {
	c := h.core.get()
	c.api.log_error(c.id, message)
}

fn task_lease(h &Host, n NativeTask) TaskLease {
	assert n.id != 0, 'native task leases require a nonzero identity'
	return TaskLease{ host: h.clone(), native: n }
}

@[markused]
pub fn (mut t TaskLease) drop() {
	if t.released { return }
	t.released = true
	if t.native.id == 0 {
		t.host.drop()
		return
	}
	c := t.host.core.get()
	c.api.release_task(c.id, t.native.id, t.native.cancel_on_drop && !t.complete)
	t.host.drop()
}

@[markused]
fn (mut sender RefreshSender) drop() {
	if sender.closed { return }
	sender.closed = true
	if sender.completion.status() == 0 { sender.completion.state.store(-1) }
	sender.completion.drop()
}

fn new_sender() RefreshSender {
	return RefreshSender{ completion: Completion{ state: arc.new_atomic(0) } }
}

// Explicit close covers compiler versions that omit a popped aggregate's drop
// when another branch moves it back into its queue. Idempotent child drops also
// make this safe when the compiler emits the automatic scope cleanup.
fn (mut work HintRefreshTask) close() {
	work.finished.drop()
	work.timer.clear()
	work.queries.clear()
	work.results.clear()
}

fn (h &Host) compare(s &Snapshot, a &Anchor, b &Anchor) int {
	c := h.core.get()
	return c.api.compare_anchors(c.id, s, a, b)
}

fn missing_snapshot(_ u64, _ u64) Snapshot { panic('missing Editor.snapshot adapter') }

fn missing_settings(_ u64, _ &Snapshot, _ Anchor) InlayHintSettings {
	panic('missing language_settings_at adapter')
}

fn missing_anchor(_ u64, _ &Snapshot, _ &Anchor) ?ResolvedAnchor {
	panic('missing CRDT anchor resolution adapter')
}

fn missing_bias(_ u64, _ &Snapshot, _ &Anchor) Anchor {
	panic('missing CRDT anchor bias_right adapter')
}

fn missing_compare(_ u64, _ &Snapshot, _ &Anchor, _ &Anchor) int {
	panic('missing CRDT anchor ordering adapter')
}

fn missing_anchor_at(_ u64, _ &Snapshot, _ u64, _ u64, _ Bias) Anchor {
	panic('missing snapshot anchor_before/after adapter')
}

fn missing_visible_anchors(_ u64, _ &Snapshot, _ &[]Anchor) []AnchorResult {
	panic('missing text_anchors_to_visible_anchors adapter')
}

fn missing_glyph(_ u64, _ &Snapshot, _ DisplayPoint) ?GlyphHint {
	panic('missing EditorSnapshot.inlay_hint_at adapter')
}

fn missing_visible(_ u64, _ &Snapshot, _ u64, _ Anchor) bool {
	panic('missing DisplaySnapshot.is_inlay_visible adapter')
}

fn missing_selection_buffers(_ u64, _ &Snapshot, _ Selection) []u64 {
	panic('missing range_to_buffer_ranges adapter')
}

fn missing_support(_ u64, _ u64) bool {
	panic('missing semantics provider supports_inlay_hints adapter')
}

fn missing_cached(_ u64, _ u64, _ u64) ?InlayHint {
	panic('missing LspStore.cached_inlay_hint adapter')
}

fn missing_resolve(_ u64, _ u64, _ u64) ?ResolveReply {
	panic('missing LspStore.resolved_hint adapter')
}

fn missing_poll_resolve(_ u64, _ u64) ResolvePoll {
	panic('missing shared hint resolve future adapter')
}

fn missing_invalidate(_ u64, _ &[]u64) {
	panic('missing semantics provider invalidate_inlay_hints adapter')
}

fn missing_chunks(_ u64, _ u64, _ &[]AnchorRange) []RowRange {
	panic('missing applicable_inlay_chunks adapter')
}

fn missing_query(_ u64, _ &QueryRequest) []NativeChunkTask {
	panic('missing semantics provider inlay_hints adapter')
}

fn missing_poll_chunk(_ u64, _ u64) ChunkPoll { panic('missing chunk future adapter') }

fn missing_timer(_ u64, _ u64) NativeTask { panic('missing background executor timer adapter') }

fn missing_ready(_ u64, _ u64) bool { panic('missing native task readiness adapter') }

fn missing_splice(_ u64, _ u64, _ &[]u64, _ &[]Inlay) {
	panic('missing Editor.splice_inlays adapter')
}

fn missing_inline(_ u64, _ u64, _ bool) { panic('missing Editor.refresh_inline_values adapter') }

fn missing_finalize(_ u64, _ u64) { panic('missing Editor.finalize_last_transaction adapter') }

fn missing_edit(_ u64, _ u64, _ u64, _ &[]TextEdit) {
	panic('missing Editor.transact/Buffer.edit adapter')
}

fn missing_action(_ u64, _ u64, _ &CodeAction, _ bool) {
	panic('missing Project.apply_code_action adapter')
}

fn missing_hide(_ u64, _ u64) { panic('missing Editor.hide_hovered_link adapter') }

fn missing_hover_none(_ u64, _ u64, _ ?MousePoint) {
	panic('missing hover_popover.hover_at adapter')
}

fn missing_hover(_ u64, _ u64, _ &HoverPayload) ?NativeTask {
	panic('missing hover_popover.hover_at_inlay adapter')
}

fn missing_link(_ u64, _ u64, _ bool, _ &InlayHighlight, _ &HintLocation, _ &Snapshot) {
	panic('missing show_link_definition adapter')
}

fn missing_modifiers(_ u64, _ u64) Modifiers { panic('missing Window.modifiers adapter') }

fn missing_notify(_ u64, _ u64) { panic('missing GPUI notify adapter') }

fn default_log(_ u64, message &string) { eprintln(*message) }

fn no_release(_ u64) {}

fn no_task_release(_ u64, _ u64, _ bool) { panic('missing native task lease release adapter') }
