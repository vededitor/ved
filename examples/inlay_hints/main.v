// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.editor.inlayhints as ih

struct Harness {
mut:
	snapshot          ih.Snapshot
	cached            map[u64]ih.InlayHint
	first_ready       bool
	second_ready      bool
	timer_ready       bool
	no_queries        bool
	query_calls       int
	transaction_count int
	finalizations     int
	released          []u64
	cancelled         []u64
	notifies          int
	actions           int
}

__global harness = Harness{}
__global host_releases int

fn release_host(_ u64) {
	host_releases++
}

fn snapshot(_ u64, _ u64) ih.Snapshot { return harness.snapshot.clone() }

fn resolve_anchor(_ u64, _ &ih.Snapshot, a &ih.Anchor) ?ih.ResolvedAnchor {
	return ih.ResolvedAnchor{ buffer_id: a.buffer_id, offset: a.identity, display_offset: a.identity }
}

fn bias_right(_ u64, _ &ih.Snapshot, a &ih.Anchor) ih.Anchor {
	return ih.Anchor{ buffer_id: a.buffer_id, identity: a.identity, bias: .right }
}

fn compare_anchors(_ u64, _ &ih.Snapshot, a &ih.Anchor, b &ih.Anchor) int {
	if a.identity < b.identity { return -1 }
	if a.identity > b.identity { return 1 }
	if a.bias == b.bias { return 0 }
	return if a.bias == .left { -1 } else { 1 }
}

fn anchor_at(_ u64, _ &ih.Snapshot, buffer u64, offset u64, bias ih.Bias) ih.Anchor {
	return ih.Anchor{ buffer_id: if buffer == 0 { u64(1) } else { buffer }, identity: offset, bias: bias }
}

fn visible_anchors(_ u64, _ &ih.Snapshot, anchors &[]ih.Anchor) []ih.AnchorResult {
	mut result := []ih.AnchorResult{}
	for anchor in anchors { result << ih.AnchorResult{ valid: true, anchor: anchor } }
	return result
}

fn visible(_ u64, s &ih.Snapshot, id u64, _ ih.Anchor) bool {
	for hint in s.inlays { if hint.id == id { return true } }
	return false
}

fn splice(_ u64, _ u64, remove &[]u64, insert &[]ih.Inlay) {
	mut current := []ih.Inlay{}
	for hint in harness.snapshot.inlays { if hint.id !in remove { current << hint.clone() } }
	for hint in insert { current << hint.clone() }
	base := harness.snapshot.clone()
	harness.snapshot = ih.Snapshot{ ...base, inlays: current }
}

fn cached(_ u64, _ u64, id u64) ?ih.InlayHint {
	if hint := harness.cached[id] { return hint.clone() }
	return none
}

fn resolved(_ u64, _ u64, id u64) ?ih.ResolveReply {
	if hint := harness.cached[id] { return ih.ResolveReply{ hint: hint.clone() } }
	return none
}

fn applicable(_ u64, _ u64, _ &[]ih.AnchorRange) []ih.RowRange {
	return [ih.RowRange{ start: 0, end: 10 }, ih.RowRange{ start: 10, end: 20 }]
}

fn query(_ u64, _ &ih.QueryRequest) []ih.NativeChunkTask {
	harness.query_calls++
	if harness.no_queries { return []ih.NativeChunkTask{} }
	return [
		ih.NativeChunkTask{ range: ih.RowRange{ start: 0, end: 10 }, task: ih.NativeTask{ id: 101 } },
		ih.NativeChunkTask{ range: ih.RowRange{ start: 10, end: 20 }, task: ih.NativeTask{ id: 102 } },
	]
}

fn timer(_ u64, ms u64) ih.NativeTask {
	assert ms == 25
	return ih.NativeTask{ id: 200 }
}

fn ready(_ u64, id u64) bool {
	assert id == 200
	return harness.timer_ready
}

fn hint(id u64, label string, bias ih.Bias) ih.FetchedHint {
	return ih.FetchedHint{
		id:     id
		hint:   ih.InlayHint{
			label:         label
			kind:          .type_hint
			resolve_state: .resolved
			position:      ih.Anchor{ buffer_id: 1, identity: 5, bias: bias }
		}
		offset: 5
	}
}

fn poll_chunk(_ u64, id u64) ih.ChunkPoll {
	if id == 101 {
		if !harness.first_ready { return ih.ChunkPoll{} }
		return ih.ChunkPoll{ ready: true, result: ih.ChunkResult{ servers: [ih.HintServerResult{ server_id: 1, hints: [hint(101, 'first', .right)] }] } }
	}
	if !harness.second_ready { return ih.ChunkPoll{} }
	return ih.ChunkPoll{ ready: true, result: ih.ChunkResult{ servers: [ih.HintServerResult{ server_id: 2, hints: [hint(102, 'second', .right)] }] } }
}

fn release_task(_ u64, id u64, cancel bool) {
	harness.released << id
	if cancel { harness.cancelled << id }
}

fn selection_buffers(_ u64, _ &ih.Snapshot, _ ih.Selection) []u64 { return [u64(1)] }

fn finalize(_ u64, _ u64) { harness.finalizations++ }

fn edit(_ u64, _ u64, _ u64, edits &[]ih.TextEdit) {
	assert edits.len == 1
	assert edits[0].text == 'replacement'
	harness.transaction_count++
}

fn glyph(_ u64, s &ih.Snapshot, p ih.DisplayPoint) ?ih.GlyphHint {
	if s.inlays.len == 0 || p.row != 0 || p.column >= u32(s.inlays[0].text.len) { return none }
	return ih.GlyphHint{ hint: s.inlays[0].clone(), offset: p.column }
}

fn no_ui(_ u64, _ u64) {}

fn no_hover(_ u64, _ u64, _ ?ih.MousePoint) {}

fn hover(_ u64, _ u64, _ &ih.HoverPayload) ?ih.NativeTask { return none }

fn notify(_ u64, _ u64) { harness.notifies++ }

fn action(_ u64, _ u64, a &ih.CodeAction, confirm bool) {
	assert a.command.name == 'command'
	assert confirm
	harness.actions++
}

fn settings() ih.InlayHintSettings {
	return ih.InlayHintSettings{
		enabled:       true
		allowed_kinds: [
			ih.HintKind.unspecified,
			.type_hint,
		]
	}
}

fn host() ih.Host {
	return ih.new_host(1, ih.NativeApi{
		snapshot:             snapshot
		resolve_anchor:       resolve_anchor
		bias_right:           bias_right
		compare_anchors:      compare_anchors
		anchor_at:            anchor_at
		visible_anchors:      visible_anchors
		is_inlay_visible:     visible
		splice_inlays:        splice
		cached_hint:          cached
		resolve_hint:         resolved
		applicable_chunks:    applicable
		query_hints:          query
		poll_chunk:           poll_chunk
		release_task:         release_task
		start_timer:          timer
		task_ready:           ready
		selection_buffers:    selection_buffers
		finalize_transaction: finalize
		transact_edits:       edit
		glyph_hint:           glyph
		hide_hovered_link:    no_ui
		hover_none:           no_hover
		hover_inlay:          hover
		notify:               notify
		apply_code_action:    action
		release:              release_host
	})
}

fn reset() {
	harness = Harness{
		snapshot: ih.Snapshot{
			buffers:        [ih.BufferSnapshot{
				id:      1
				version: ih.Version{
					counters: {
						u64(1): u64(1)
					}
				}
			}]
			visible_ranges: [ih.VisibleRange{ buffer_id: 1, start: 0, end: 20 }]
			selections:     [ih.Selection{ start: 0, end: 10, start_anchor: ih.Anchor{ buffer_id: 1 }, end_anchor: ih.Anchor{ buffer_id: 1, identity: 10, bias: .right } }]
		}
	}
}

fn check_settings() {
	mut data := ih.LspInlayHintData.new(settings())
	assert data.should_show()
	assert data.modifiers_override(true) == ?bool(false)
	assert data.should_refresh() && !data.should_show()
	assert data.modifiers_override(true) == none
	assert data.modifiers_override(false) == ?bool(true)
	assert data.toggle(false)
	unchanged := settings()
	result := data.update_settings(&unchanged, &[]ih.Inlay{})
	assert !result.continue_refresh && !data.enabled
	off := ih.InlayHintSettings{ allowed_kinds: [ih.HintKind.type_hint] }
	data.update_settings(&off, &[]ih.Inlay{})
	on := settings()
	next := data.update_settings(&on, &[]ih.Inlay{})
	assert next.continue_refresh && data.enabled
	data.added_hints[3] = .parameter
	visible_hints := [ih.Inlay{ id: 3, text: 'parameter' }]
	less := ih.InlayHintSettings{ enabled: true, allowed_kinds: [ih.HintKind.type_hint] }
	update := data.update_settings(&less, &visible_hints)
	assert update.continue_refresh && update.splice.to_remove == [u64(3)]
	println('settings: manual toggles, modifier XOR and allowed-kind splices')
}

fn check_normalization_and_dedup() {
	reset()
	base := harness.snapshot.clone()
	harness.snapshot = ih.Snapshot{ ...base, inlays: [ih.Inlay{ id: 10, text: 'same', position: ih.Anchor{ buffer_id: 1, identity: 5, bias: .left } }] }
	mut editor := ih.new_editor(1, host(), settings())
	editor.cache.added_hints[10] = .type_hint
	hidden := ih.FetchedHint{ id: 40, hint: ih.InlayHint{ label: 'visible', kind: .parameter, position: ih.Anchor{ buffer_id: 1, identity: 5, bias: .left } } }
	visible_hint := ih.FetchedHint{ id: 50, hint: ih.InlayHint{ label: 'visible', kind: .type_hint, position: ih.Anchor{ buffer_id: 1, identity: 5, bias: .left } } }
	results := [ih.ChunkResult{
		range:   ih.RowRange{ start: 0, end: 10 }
		servers: [
			ih.HintServerResult{ server_id: 2, hints: [hint(20, 'same', .right),
				hint(30, 'new', .left)] },
			ih.HintServerResult{ server_id: 1, hints: [hint(10, 'same', .left), hidden] },
			ih.HintServerResult{ server_id: 3, hints: [visible_hint] },
		]
	}]
	version := ih.Version{
		counters: {
			u64(1): u64(1)
		}
	}
	editor.apply_fetched_hints(1, &version, ih.InvalidationStrategy{}, &results)
	assert harness.snapshot.inlays.len == 3
	assert harness.snapshot.inlays[0].id == 10
	assert harness.snapshot.inlays[1].id == 30
	assert harness.snapshot.inlays[2].id == 50
	for inlay in harness.snapshot.inlays {
		assert inlay.position.bias == .right
	}
	assert 20 !in editor.cache.added_hints
	assert 40 !in editor.cache.added_hints
	assert editor.cache.added_hints[10] == .type_hint
	assert editor.cache.added_hints[50] == .type_hint
	editor.cache.hint_chunk_fetching = [ih.ChunkTracking{
		buffer_id: 1
		version:   version.clone()
		chunks:    [
			ih.RowRange{ start: 0, end: 10 },
			ih.RowRange{ start: 10, end: 20 },
		]
	}]
	empty := [ih.ChunkResult{ range: ih.RowRange{ start: 0, end: 10 } }]
	editor.apply_fetched_hints(1, &version, ih.InvalidationStrategy{ kind: .buffer_edited }, &empty)
	assert editor.cache.hint_chunk_fetching[0].chunks.len == 0
	assert harness.snapshot.inlays.len == 0
	println('cache: mixed-bias rebias, stable cross-server dedup, hidden kinds and invalidation races')
}

fn check_refresh_ownership_and_order() {
	reset()
	harness.second_ready = true
	mut editor := ih.new_editor(1, host(), settings())
	editor.refresh_inlay_hints(ih.InlayHintRefreshReason{ kind: .new_lines_shown })
	completions := editor.cache.pending_refreshes(&[u64(1)])
	assert completions.len == 1 && completions[0].status() == 0
	editor.poll_tasks()
	assert harness.snapshot.inlays.len == 0
	assert harness.query_calls == 1
	harness.first_ready = true
	editor.poll_tasks()
	assert completions[0].status() == 1
	assert harness.snapshot.inlays.len == 2
	assert harness.snapshot.inlays[0].id == 101
	assert harness.snapshot.inlays[1].id == 102
	assert harness.released.len == 2 && harness.cancelled.len == 0
	println('refresh: out-of-order native completion preserves join_all order and releases both leases')
}

fn check_cancel() {
	reset()
	mut editor := ih.new_editor(1, host(), settings())
	editor.refresh_inlay_hints(ih.InlayHintRefreshReason{ kind: .new_lines_shown })
	completions := editor.cache.pending_refreshes(&[u64(1)])
	editor.poll_tasks()
	editor.cache.clear()
	assert completions[0].status() == -1
	assert harness.cancelled.len == 2
	println('cancellation: cache clear cancels unique futures and closes shared completion receivers')
}

fn check_debounce_and_empty_query() {
	reset()
	harness.no_queries = true
	mut editor := ih.new_editor(1, host(), ih.InlayHintSettings{ enabled: true, scroll_debounce_ms: 25, allowed_kinds: [ih.HintKind.type_hint] })
	editor.refresh_inlay_hints(ih.InlayHintRefreshReason{ kind: .new_lines_shown })
	completions := editor.cache.pending_refreshes(&[u64(1)])
	editor.poll_tasks()
	assert harness.query_calls == 0
	harness.timer_ready = true
	editor.poll_tasks()
	assert harness.query_calls == 1
	assert completions[0].status() == -1
	assert editor.cache.hint_chunk_fetching[0].chunks.len == 0
	assert harness.released == [u64(200)] && harness.cancelled.len == 0
	println('debounce: timer gates queries; absent query tasks clear markers and close the completion receiver')
}

fn check_accept_after_refresh() {
	reset()
	mut cached_hint := hint(101, 'first', .right).hint.clone()
	base := cached_hint.clone()
	cached_hint = ih.InlayHint{
		...base
		text_edits: ih.TextEdits{
			buffer_version: ih.Version{
				counters: {
					u64(1): u64(1)
				}
			}
			edits:          [ih.TextEdit{ text: 'replacement' }]
		}
	}
	harness.cached[101] = cached_hint
	mut editor := ih.new_editor(1, host(), settings())
	editor.accept_inlay_hint()
	assert harness.transaction_count == 0
	harness.first_ready = true
	harness.second_ready = true
	editor.poll_tasks()
	assert harness.transaction_count == 1
	assert harness.finalizations == 2
	assert harness.snapshot.inlays.len == 1 && harness.snapshot.inlays[0].id == 102
	println('acceptance: waits for refresh, applies observed-version edit in its own transaction and removes the hint')
}

fn check_label_and_hover() {
	reset()
	parts := [ih.LabelPart{ value: 'é' },
		ih.LabelPart{ value: 'x', command: ih.HintCommand{ server_id: 1, command: ih.Command{ name: 'command' } } }]
	label := ih.InlayHint{
		has_label_parts: true
		label_parts:     parts
		padding_left:    true
		resolve_state:   .resolved
		position:        ih.Anchor{ buffer_id: 1, identity: 5, bias: .right }
	}
	assert !ih.label_part_has_command(&label, 0)
	assert !ih.label_part_has_command(&label, 2)
	assert ih.label_part_has_command(&label, 3)
	assert !ih.label_part_has_command(&label, 4)
	base := harness.snapshot.clone()
	harness.snapshot = ih.Snapshot{ ...base, inlays: [ih.Inlay{ id: 7, text: ' éx', position: label.position }] }
	harness.cached[7] = label.clone()
	mut editor := ih.new_editor(1, host(), settings())
	editor.cache.added_hints[7] = .unspecified
	s := harness.snapshot.clone()
	editor.update_inlay_link_and_hover_points(&s, ih.DisplayPoint{ column: 3 }, none, false, false)
	assert harness.notifies == 1
	assert editor.activate_hovered_inlay_hint_command(&s, ih.DisplayPoint{ column: 3 }, ih.DisplayPoint{ column: 3 })
	assert !editor.activate_hovered_inlay_hint_command(&s, ih.DisplayPoint{ column: 2 }, ih.DisplayPoint{ column: 3 })
	assert harness.actions == 1
	command_copy := editor.hovered_inlay_hint_command() or { panic('expected command snapshot') }
	editor.cache.clear()
	assert command_copy.action.command.name == 'command'
	println('hover: UTF-8 byte offsets, padding, command highlighting and matching mouse-down/up targets')
}

fn check_stale_acceptance() {
	reset()
	harness.cached[101] = ih.InlayHint{
		label:         'first'
		kind:          .type_hint
		resolve_state: .resolved
		position:      ih.Anchor{ buffer_id: 1, identity: 5, bias: .right }
		text_edits:    ih.TextEdits{
			buffer_version: ih.Version{
				counters: {
					u64(1): u64(1)
				}
			}
			edits:          [ih.TextEdit{ text: 'replacement' }]
		}
	}
	mut editor := ih.new_editor(1, host(), settings())
	editor.accept_inlay_hint()
	base := harness.snapshot.clone()
	harness.snapshot = ih.Snapshot{ ...base, edit_count: 1 }
	harness.first_ready = true
	harness.second_ready = true
	editor.poll_tasks()
	assert harness.transaction_count == 0
	assert harness.finalizations == 0
	println('acceptance race: an intervening edit cancels deferred acceptance')
}

fn main() {
	check_settings()
	check_normalization_and_dedup()
	check_refresh_ownership_and_order()
	check_cancel()
	check_debounce_and_empty_query()
	check_accept_after_refresh()
	check_stale_acceptance()
	check_label_and_hover()
	assert host_releases == 7
	println('shared hosts: all seven native contexts released after their final owners')
	println('inlayhints: all behavioral and resource-lifetime checks passed')
}
