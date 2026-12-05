// SPDX-License-Identifier: GPL-3.0-or-later
module threadsearchbar

import sync.arc

pub fn new_bar(thread_entity Entity, entry_view_state Entity, on_activate_match arc.Arc[ActivationCallback], mut host Host) ThreadSearchBar {
	query := host.new_query_editor('Search this thread…')
	editor_subscription := host.subscribe_query(&query.entity)
	thread_subscription := host.subscribe_thread(&thread_entity)
	return ThreadSearchBar{
		query_editor:      query.entity.clone()
		query_focus:       query.focus.clone()
		source_thread:     thread_entity
		entry_view_state:  entry_view_state
		on_activate_match: on_activate_match
		painted:           PaintedState{ cleanup: host.cleanup_bridge() }
		lifetime:          arc.new(Lifetime{})
		subscriptions:     [
			editor_subscription,
			thread_subscription,
		]
	}
}

pub fn (bar &ThreadSearchBar) focus_handle() Entity { return bar.query_focus.clone() }

pub fn (mut bar ThreadSearchBar) query_event(event EditorEvent, mut host Host) {
	if event in [.edited, .buffer_edited] {
		// Re-scan immediately so typing feels responsive
		bar.update_task = none
		bar.update_matches(mut host)
	}
}

pub fn (mut bar ThreadSearchBar) thread_event(event ThreadEvent, mut host Host) {
	if bar.is_active && event in [.new_entry, .entry_updated, .entries_removed] {
		bar.schedule_update_matches(mut host)
	}
}

pub fn (mut bar ThreadSearchBar) patch_buffer_event(event BufferEvent, mut host Host) {
	if bar.is_active && event == .edited { bar.schedule_update_matches(mut host) }
}

pub fn (mut bar ThreadSearchBar) focus_and_refresh(mut host Host) {
	bar.is_active = true
	bar.focus_query_and_select_all(mut host)
	bar.update_matches(mut host)
}

pub fn (bar &ThreadSearchBar) focus_query_and_select_all(mut host Host) {
	host.focus(&bar.query_focus)
	host.select_all(&bar.query_editor)
}

pub fn (mut bar ThreadSearchBar) schedule_update_matches(mut host Host) {
	bar.update_task = host.spawn_debounce(search_update_debounce_ms, bar.lifetime.downgrade())
}

pub fn (mut bar ThreadSearchBar) debounce_fired(mut host Host) { bar.update_matches(mut host) }

pub fn (bar &ThreadSearchBar) active_match_text(mut host Host) ?string {
	if host.query_text(&bar.query_editor).len == 0 { return none }
	if index := bar.active_match { return '${index + 1}/${bar.matches.len}' }
	return '0/${bar.matches.len}'
}

pub fn (bar &ThreadSearchBar) current_query(mut host Host) string {
	return host.query_text(&bar.query_editor)
}

pub fn (bar &ThreadSearchBar) build_query(mut host Host) QueryBuild {
	text := bar.current_query(mut host)
	if text.len == 0 { return QueryBuild{} }
	query := host.compile_query(QueryRequest{ text: text, whole_word: bar.options.whole_word, case_sensitive: bar.options.case_sensitive, regex: bar.options.regex, include_ignored: false, one_match_per_line: false, files_to_include: []string{}, files_to_exclude: []string{}, match_full_paths: false, buffers: none }) or { return QueryBuild{ error: err.msg() } }
	return QueryBuild{ query: arc.new(query) }
}

pub fn (mut bar ThreadSearchBar) update_matches(mut host Host) {
	previous_index := bar.active_match
	mut previous_key := ?MatchKey(none)
	if index := bar.active_match {
		if index >= 0 && index < bar.matches.len { previous_key = bar.matches[index].key() }
	}
	built := bar.build_query(mut host)
	bar.query_error = bar.current_query(mut host).len != 0 && built.query == none
	bar.query_error_message = if message := built.error { ?string(message.clone()) } else { none }
	query := built.query or {
		bar.patch_subscriptions.clear()
		bar.clear_results()
		host.notify()
		return
	}
	mut targets := []SearchTarget{}
	mut patch_buffers := []Entity{}
	entries := host.entries(&bar.source_thread, &bar.entry_view_state)
	for entry_ix in 0 .. entries.len {
		entry := &(*entries)[entry_ix]
		if entry.kind == .user_message {
			// Past user messages render through `MessageEditor`, not markdown.
			editor := entry.user_editor or { continue }
			snapshot := host.editor_snapshot(&editor)
			targets << SearchTarget{ kind: .editor, entry_ix: entry_ix, entity: editor, snapshot: snapshot }
			continue
		}
		// Drawn as the subagent's card, which does not show the message.
		if entry.kind == .session_message && entry.is_subagent_card { continue }
		mut markdowns := MarkdownBatch{ items: collect_markdowns(entry_ix, entry) }
		for markdowns.items.len > 0 {
			markdown := markdowns.items.pop_left()
			source := host.markdown_source(&markdown)
			targets << SearchTarget{ kind: .markdown, entry_ix: entry_ix, entity: markdown, source: source }
		}
		if entry.kind == .tool_call && entry.tool_content_visible {
			for content_ix in 0 .. entry.tool_contents.len {
				content := &entry.tool_contents[content_ix]
				if content.kind != .diff_patch { continue }
				for file_ix in 0 .. content.files.len {
					file := &content.files[file_ix]
					for hunk_ix in 0 .. file.hunks.len {
						hunk := &file.hunks[hunk_ix]
						if editor := hunk.editor_owner() {
							patch_buffers << hunk.buffer.clone()
							snapshot := host.editor_snapshot(&editor)
							targets << SearchTarget{ kind: .editor, entry_ix: entry_ix, entity: editor, snapshot: snapshot }
						}
					}
				}
			}
		}
	}
	// Move retained subscriptions by draining; duplicate patch buffers subscribe
	// once, and subscriptions absent from the new target set drop immediately.
	mut retained := []PatchSubscription{}
	mut ids := []u64{}
	for buffer_ix in 0 .. patch_buffers.len {
		if patch_buffers[buffer_ix].id() !in ids { ids << patch_buffers[buffer_ix].id() }
	}
	for bar.patch_subscriptions.len > 0 {
		mut subscription := bar.patch_subscriptions.pop()
		if subscription.buffer_id in ids {
			retained << subscription
		} else {
			subscription.lease.drop()
		}
	}
	for patch_buffers.len > 0 {
		mut buffer := patch_buffers.pop_left()
		mut found := false
		for existing in 0 .. retained.len {
			if retained[existing].buffer_id == buffer.id() {
				found = true
				break
			}
		}
		if !found {
			retained << PatchSubscription{ buffer_id: buffer.id(), lease: host.subscribe_patch(&buffer) }
		}
		buffer.owner.drop()
	}
	bar.patch_subscriptions = retained
	if targets.len == 0 {
		bar.clear_results()
		host.notify()
		return
	}
	bar.generation++
	bar.search_task = host.spawn_scan(ScanTask{ query: query, targets: targets, previous_key: previous_key, previous_index: previous_index, generation: bar.generation, bar: bar.lifetime.downgrade() })
}

pub fn (task ScanTask) run(mut host ScanHost) ScanResult {
	mut scanned := []ScannedTarget{}
	mut owned := task
	for owned.targets.len > 0 {
		mut target := owned.targets.pop_left()
		if target.kind == .editor {
			mut snapshot := target.snapshot_owner() or {
				target.release_resources()
				continue
			}
			ranges := host.search_str(owned.query.get(), &snapshot.text)
			if ranges.len == 0 {
				snapshot.owner.owner.drop()
				target.release_resources()
				continue
			}
			mut anchors := []AnchorRange{}
			for range in ranges {
				anchors << AnchorRange{ start: host.anchor_before(&snapshot, range.start), end: host.anchor_after(&snapshot, range.end) }
			}
			scanned << ScannedTarget{ kind: .editor, entry_ix: target.entry_ix, entity: target.entity.clone(), ranges: ranges, anchor_ranges: anchors }
			snapshot.owner.owner.drop()
		} else {
			ranges := host.search_str(owned.query.get(), &target.source)
			if ranges.len == 0 {
				target.release_resources()
				continue
			}
			scanned << ScannedTarget{ kind: .markdown, entry_ix: target.entry_ix, entity: target.entity.clone(), ranges: ranges }
		}
		target.release_resources()
	}
	result := ScanResult{ bar: owned.bar.clone(), scanned: scanned, previous_key: owned.previous_key, previous_index: owned.previous_index, generation: owned.generation }
	owned.query.drop()
	owned.bar.drop()
	return result
}

pub fn (mut bar ThreadSearchBar) apply_delivery(result ScanResult, mut host Host) {
	mut live := result.bar.upgrade() or { return }
	if !arc.ptr_eq(&live, &bar.lifetime) || result.generation != bar.generation {
		live.drop()
		return
	}
	live.drop()
	bar.apply_search_results(result.scanned, result.previous_key, result.previous_index, mut host)
}

pub fn (mut bar ThreadSearchBar) apply_search_results(scanned []ScannedTarget, previous_key ?MatchKey, previous_index ?int, mut host Host) {
	bar.clear_match_highlights()
	bar.matches.clear()
	bar.active_match = none
	mut owned := ScannedBatch{ targets: scanned }
	for owned.targets.len > 0 {
		mut target := owned.targets.pop_left()
		weak := target.entity.downgrade()
		if target.kind == .editor {
			count := if target.ranges.len < target.anchor_ranges.len {
				target.ranges.len
			} else {
				target.anchor_ranges.len
			}
			for index in 0 .. count {
				bar.matches << ThreadMatch{ entry_ix: target.entry_ix, target: MatchTarget{ kind: .editor, entity: weak.clone(), anchor_range: target.anchor_ranges[index], local_index: index }, source_range: target.ranges[index] }
			}
			bar.painted.editors << weak
		} else {
			for index, range in target.ranges {
				bar.matches << ThreadMatch{ entry_ix: target.entry_ix, target: MatchTarget{ kind: .markdown, entity: weak.clone(), local_index: index }, source_range: range }
			}
			bar.painted.markdowns << weak
			host.set_markdown_highlights(&target.entity, target.ranges.clone(), none)
		}
		target.entity.owner.drop()
	}
	if bar.matches.len == 0 {
		host.notify()
		return
	}
	mut preserved := ?int(none)
	if key := previous_key {
		for index in 0 .. bar.matches.len {
			mat := &bar.matches[index]
			if mat.key() == key {
				preserved = index
				break
			}
		}
	}
	mut active := 0
	if index := previous_index {
		if index >= 0 && index < bar.matches.len { active = index }
	}
	if index := preserved { active = index }
	bar.activate_match(active, preserved == none, mut host)
}

pub fn (mut bar ThreadSearchBar) activate_match(index int, scroll_to_match bool, mut host Host) {
	if index < 0 || index >= bar.matches.len { return }
	entry_ix := bar.matches[index].entry_ix
	source_index := bar.matches[index].source_range.start
	target := bar.matches[index].target.clone()
	// Markdown and editor entity ids never collide, so the active hit is
	// simply the painted entity whose id equals the target's.
	target_entity := target.entity_id()
	target_index := target.match_ix()
	for weak_ix in 0 .. bar.painted.markdowns.len {
		weak := &bar.painted.markdowns[weak_ix]
		mut markdown := weak.upgrade() or { continue }
		{
			active := if weak.id == target_entity { ?int(target_index) } else { none }
			host.set_markdown_active(&markdown, active)
			if active != none && scroll_to_match { host.scroll_markdown(&markdown, source_index) }
		}
		markdown.owner.drop()
	}
	// Editor highlight colors are computed by index, so repaint on navigation.
	mut editor_ids := []u64{}
	for match_ix in 0 .. bar.matches.len {
		mat := &bar.matches[match_ix]
		if mat.target.kind == .editor && mat.target.entity_id() !in editor_ids {
			editor_ids << mat.target.entity_id()
		}
	}
	for id in editor_ids {
		mut ranges := []AnchorRange{}
		mut weak := ?WeakEntity(none)
		for match_ix in 0 .. bar.matches.len {
			mat := &bar.matches[match_ix]
			if mat.target.kind == .editor && mat.target.entity_id() == id {
				if weak == none { weak = mat.target.entity.clone() }
				ranges << mat.target.anchor_range
			}
		}
		handle := weak or { continue }
		mut editor := handle.upgrade() or { continue }
		host.paint_editor(&editor, ranges, if id == target_entity {
			?int(target_index)
		} else {
			none
		})
		editor.owner.drop()
	}
	if scroll_to_match && target.kind == .editor {
		if mut editor := target.entity.upgrade() {
			host.select_editor(&editor, target.anchor_range, true, true)
			editor.owner.drop()
		}
	}
	bar.active_match = index
	if scroll_to_match {
		callback := bar.on_activate_match.get()
		callback.invoke(callback.resource.id, entry_ix)
	}
	host.notify()
}

pub fn (mut bar ThreadSearchBar) select_next_match(mut host Host) {
	if bar.matches.len == 0 { return }
	next := if index := bar.active_match { (index + 1) % bar.matches.len } else { 0 }
	bar.activate_match(next, true, mut host)
}

pub fn (mut bar ThreadSearchBar) select_prev_match(mut host Host) {
	if bar.matches.len == 0 { return }
	previous := if index := bar.active_match {
		if index == 0 { bar.matches.len - 1 } else { index - 1 }
	} else {
		bar.matches.len - 1
	}
	bar.activate_match(previous, true, mut host)
}

pub fn (mut bar ThreadSearchBar) dismiss(mut host Host) {
	bar.clear_highlights(mut host)
	host.emit_dismissed()
}

pub fn (mut bar ThreadSearchBar) clear_highlights(mut host Host) {
	bar.clear_highlights_impl()
	host.notify()
}

pub fn (mut bar ThreadSearchBar) clear_highlights_impl() {
	bar.clear_results()
	bar.patch_subscriptions.clear()
	bar.is_active = false
	bar.update_task = none
}

/// Drops all painted highlights, recorded matches, and any in-flight scan.
pub fn (mut bar ThreadSearchBar) clear_results() {
	bar.clear_match_highlights()
	bar.matches.clear()
	bar.active_match = none
	bar.search_task = none
	bar.generation++
}

pub fn (mut bar ThreadSearchBar) clear_match_highlights() { bar.painted.clear() }

fn (mut painted PaintedState) clear() {
	for painted.markdowns.len > 0 {
		weak := painted.markdowns.pop_left()
		mut live_entity := weak.upgrade() or { continue }
		painted.cleanup.clear_markdown(painted.cleanup.context.id, live_entity.id())
		live_entity.owner.drop()
	}
	for painted.editors.len > 0 {
		weak := painted.editors.pop_left()
		mut live_entity := weak.upgrade() or { continue }
		painted.cleanup.clear_editor(painted.cleanup.context.id, live_entity.id())
		live_entity.owner.drop()
	}
}

fn (mut painted PaintedState) drop() {
	painted.clear()
	// A custom Drop owns its fields' destruction. The arrays are drained above.
	unsafe {
		painted.markdowns.free()
		painted.editors.free()
	}
	painted.cleanup.context.drop()
}

pub fn (mut bar ThreadSearchBar) toggle_case_sensitive(mut host Host) {
	bar.options.case_sensitive = !bar.options.case_sensitive
	bar.update_matches(mut host)
}

pub fn (mut bar ThreadSearchBar) toggle_whole_word(mut host Host) {
	bar.options.whole_word = !bar.options.whole_word
	bar.update_matches(mut host)
}

pub fn (mut bar ThreadSearchBar) toggle_regex(mut host Host) {
	bar.options.regex = !bar.options.regex
	bar.update_matches(mut host)
}

pub fn (bar &ThreadSearchBar) focus_search(mut host Host) {
	bar.focus_query_and_select_all(mut host)
}

pub fn collect_markdowns(_ int, entry &Entry) []Entity {
	mut out := []Entity{}
	match entry.kind {
		.user_message, .elicitation {}
		.session_message {
			for index in 0 .. entry.markdowns.len { out << entry.markdowns[index].clone() }
		}
		.assistant_message {
			for index in 0 .. entry.chunks.len {
				chunk := &entry.chunks[index]
				if !chunk.thought || chunk.expanded {
					for md_ix in 0 .. chunk.markdowns.len { out << chunk.markdowns[md_ix].clone() }
				}
			}
		}
		.tool_call {
			if label := entry.label_owner() { out << label }
			if entry.tool_content_visible {
				for content_ix in 0 .. entry.tool_contents.len {
					content := &entry.tool_contents[content_ix]
					if markdown := content.markdown_owner() { out << markdown }
				}
			}
		}
		.context_compaction {
			return compaction_markdowns(&entry.compaction, entry.compaction_expanded)
		}
	}
	return out
}

pub fn compaction_markdowns(compaction &Compaction, is_expanded bool) []Entity {
	mut out := []Entity{}
	if is_expanded {
		for index in 0 .. compaction.summary.len { out << compaction.summary[index].clone() }
		if error := compaction.error_owner() { out << error }
	}
	return out
}

// The renderer invokes this local callback for each BufferSearchHighlights
// range, using the two imported theme colors.
pub fn editor_highlight_color(active ?int, index int, active_background Hsla, match_background Hsla) Hsla {
	return if active == ?int(index) { active_background } else { match_background }
}
