module highlightstree

import sync.arc

// Opens the highlights tree view for the current file.
pub fn init(mut app App) {
	app.operations << Operation{ kind: 'observe-new-workspace' }
	app.operations << Operation{ kind: 'register-open-highlights-tree-split-right' }
}

pub struct HighlightsTreeView implements Owned, Drop {
pub:
	id u64
mut:
	workspace_handle     arc.Weak[Workspace]
	editors              []arc.Arc[Editor]
	syntax_theme         arc.Arc[SyntaxTheme]
	cached_entries       []HighlightEntry
	display_items        []DisplayItem
	selected_item_ix     ?int
	hovered_item_ix      ?int
	is_singleton         bool = true
	show_text_highlights bool = true
	show_syntax_tokens   bool = true
	show_semantic_tokens bool = true
	skip_next_scroll     bool
	refresh_generation   u64
	refresh_due          ?i64
	last_scroll          ?int
}

pub struct RefreshJob {
pub:
	generation u64
	input      HighlightRefreshInput
}

pub fn new_view(workspace arc.Weak[Workspace], active_editor ?&arc.Arc[Editor], theme arc.Arc[SyntaxTheme], id u64, now i64, mut app App) HighlightsTreeView {
	mut view := HighlightsTreeView{ id: id, workspace_handle: workspace, syntax_theme: theme }
	view.handle_item_updated(active_editor, false, now, mut app)
	app.operations << Operation{ kind: 'subscribe-workspace-events', entity_id: id }
	return view
}

pub fn (view &'a HighlightsTreeView) entries['a]() &'a []HighlightEntry {
	return &view.cached_entries
}

pub fn (view &'a HighlightsTreeView) items['a]() &'a []DisplayItem { return &view.display_items }

pub fn (view &HighlightsTreeView) selected() ?int { return view.selected_item_ix }

pub fn (view &HighlightsTreeView) scrolled_to() ?int { return view.last_scroll }

pub fn (mut view HighlightsTreeView) handle_item_updated(active_editor ?&arc.Arc[Editor], active_is_self bool, now i64, mut app App) {
	if active_is_self { return }
	if editor := active_editor {
		if old := view.editor_handle() {
			if old.get().id == editor.get().id { return }
		}
		view.set_editor(editor.clone(), now, mut app)
	} else {
		view.clear(mut app)
	}
}

pub fn (mut view HighlightsTreeView) handle_item_removed(item_id u64, mut app App) {
	if editor := view.editor_handle() {
		if editor.get().id == item_id { view.clear(mut app) }
	}
}

pub fn (mut view HighlightsTreeView) clear(mut app App) {
	view.refresh_generation++
	view.refresh_due = none
	view.cached_entries.clear()
	view.display_items.clear()
	view.selected_item_ix = none
	view.hovered_item_ix = none
	if editor := view.editor_handle() { clear_editor_highlights(editor.get().id, view.id, mut app) }
	view.editors.clear()
	app.notify(view.id)
}

pub fn (mut view HighlightsTreeView) set_editor(editor arc.Arc[Editor], now i64, mut app App) {
	if old := view.editor_handle() {
		if old.get().id == editor.get().id { return }
		clear_editor_highlights(old.get().id, view.id, mut app)
	}
	app.operations << Operation{ kind: 'subscribe-editor-reparsed-and-selections', entity_id: editor.get().id }
	view.editors = [editor]
	view.cached_entries.clear()
	view.display_items.clear()
	view.selected_item_ix = none
	view.hovered_item_ix = none
	view.schedule_refresh_highlights(now)
	app.notify(view.id)
}

pub fn (mut view HighlightsTreeView) schedule_refresh_highlights(now i64) {
	view.refresh_generation++
	view.refresh_due = now + 30
}

pub fn (view &HighlightsTreeView) highlight_refresh_input() ?HighlightRefreshInput {
	editor_handle := view.editor_handle() or { return none }
	editor := editor_handle.get()
	if !editor.has_project { return none }
	mut text := []arc.Arc[TextHighlight]{}
	for highlight in editor.text_highlights { text << arc.new(highlight.clone()) }
	mut semantic := []SemanticHighlightEntry{}
	for token in editor.semantic_tokens {
		if !token.has_stylizer { continue }
		mut theme_key := ?string(none)
		for rule in token.rules {
			mut matches := true
			for modifier in rule.modifiers {
				if modifier !in token.modifiers {
					matches = false
					break
				}
			}
			if !matches { continue }
			for style_name in rule.styles {
				if view.syntax_theme.get().style_named(&style_name) {
					theme_key = style_name.clone()
					break
				}
			}
		}
		semantic << SemanticHighlightEntry{ range: token.range, style: token.style, category: HighlightCategory{ kind: .semantic, token_type: token.token_type, token_modifiers: token.modifier_label, theme_key: theme_key } }
	}
	return HighlightRefreshInput{ snapshot: editor.snapshot.clone(), text_highlights: text, semantic_highlights: semantic, syntax_theme: view.syntax_theme.clone() }
}

// The external executor owns this job while computing entries. Generations implement
// cancellation of the replaced Task and prevent an old job from updating a new editor.
pub fn (mut view HighlightsTreeView) take_refresh_job(now i64) ?RefreshJob {
	due := view.refresh_due or { return none }
	if now < due { return none }
	view.refresh_due = none
	input := view.highlight_refresh_input() or { return none }
	return RefreshJob{view.refresh_generation, input}
}

pub fn (mut view HighlightsTreeView) complete_refresh(generation u64, entries []HighlightEntry, mut app App) {
	if generation != view.refresh_generation { return }
	view.apply_highlight_refresh(entries, mut app)
}

pub fn (mut view HighlightsTreeView) apply_highlight_refresh(entries []HighlightEntry, mut app App) {
	editor := view.editor_handle() or { return }
	snapshot := editor.get().snapshot.clone()
	cursor := editor.get().cursor
	view.is_singleton = snapshot.singleton
	view.cached_entries = entries
	view.hovered_item_ix = none
	view.rebuild_display_items(&snapshot)
	should_scroll := !view.skip_next_scroll
	view.skip_next_scroll = false
	view.update_selection_for_cursor(cursor, &snapshot, should_scroll)
	view.sync_editor_highlight_for_selected_entry(mut app)
	app.notify(view.id)
}

pub fn (mut view HighlightsTreeView) rebuild_display_items(snapshot &Snapshot) {
	view.display_items.clear()
	mut last_end := ?Anchor(none)
	for index, entry in view.cached_entries {
		if !view.should_show_entry(&entry) { continue }
		if !view.is_singleton {
			changed := if end := last_end {
				!snapshot.contains(AnchorRange{end, entry.range.start})
			} else {
				true
			}
			if changed {
				last_end = entry.range.end
				view.display_items << DisplayItem{ separator: true, label: excerpt_label_for(&entry, snapshot) }
			}
		}
		view.display_items << DisplayItem{ entry_ix: index }
	}
}

pub fn (view &HighlightsTreeView) should_show_entry(entry &HighlightEntry) bool {
	return match entry.category.kind {
		.text { view.show_text_highlights }
		.syntax { view.show_syntax_tokens }
		.semantic { view.show_semantic_tokens }
	}
}

pub fn (mut view HighlightsTreeView) update_selection_from_editor(mut app App) {
	editor := view.editor_handle() or { return }
	if view.skip_next_scroll {
		view.skip_next_scroll = false
		view.sync_editor_highlight_for_selected_entry(mut app)
		return
	}
	snapshot := editor.get().snapshot.clone()
	changed := view.update_selection_for_cursor(editor.get().cursor, &snapshot, true)
	view.sync_editor_highlight_for_selected_entry(mut app)
	if changed { app.notify(view.id) }
}

pub fn (mut view HighlightsTreeView) update_selection_for_cursor(cursor Anchor, snapshot &Snapshot, should_scroll bool) bool {
	mut valid := false
	for excerpt in snapshot.excerpts {
		if excerpt.id == cursor.excerpt_id && excerpt.buffer_id == cursor.buffer_id {
			valid = cursor.valid
			break
		}
	}
	if !valid {
		changed := view.selected_item_ix != none
		view.selected_item_ix = none
		return changed
	}
	mut best := ?int(none)
	mut display_index := -1
	mut best_rows := int(0x7fffffff)
	mut best_columns := int(0x7fffffff)
	for ix, item in view.display_items {
		if item.separator { continue }
		entry := &view.cached_entries[item.entry_ix]
		if entry.buffer_id != cursor.buffer_id || compare_point(entry.buffer_point_range.start, cursor.point) > 0 || compare_point(cursor.point, entry.buffer_point_range.end) >= 0 {
			continue
		}
		rows := int_max(0, entry.buffer_point_range.end.row - entry.buffer_point_range.start.row)
		columns := int_max(0, entry.buffer_point_range.end.column - entry.buffer_point_range.start.column)
		if rows < best_rows || (rows == best_rows && columns < best_columns) {
			best = item.entry_ix
			display_index = ix
			best_rows = rows
			best_columns = columns
		}
	}
	changed := view.selected_item_ix != best
	view.selected_item_ix = best
	if should_scroll && display_index >= 0 {
		view.last_scroll = display_index
		return true
	}
	return changed
}

pub fn (view &HighlightsTreeView) update_editor_with_range_for_entry(index int, mut app App, callback fn (u64, AnchorRange, u64, mut App)) bool {
	editor := view.editor_handle() or { return false }
	if index < 0 || index >= view.cached_entries.len { return false }
	callback(editor.get().id, view.cached_entries[index].range, view.id, mut app)
	return true
}

fn select_editor_range(editor u64, range AnchorRange, key u64, mut app App) {
	app.operations << Operation{ kind: 'select-range-autoscroll-newest', entity_id: editor, key: key, ranges: [AnchorRange{range.end, range.start}] }
}

fn highlight_editor_range(editor u64, range AnchorRange, key u64, mut app App) {
	set_editor_highlights(editor, key, [range], mut app)
}

pub fn set_editor_highlights(editor u64, key u64, ranges []AnchorRange, mut app App) {
	app.operations << Operation{ kind: 'highlight-background-editor-document-highlight-write', entity_id: editor, key: key, ranges: ranges }
}

pub fn (view &HighlightsTreeView) sync_editor_highlight_for_selected_entry(mut app App) {
	editor := view.editor_handle() or { return }
	if index := view.selected_item_ix {
		if index >= 0 && index < view.cached_entries.len {
			set_editor_highlights(editor.get().id, view.id, [view.cached_entries[index].range], mut app)
			return
		}
	}
	clear_editor_highlights(editor.get().id, view.id, mut app)
}

pub fn clear_editor_highlights(editor u64, key u64, mut app App) {
	app.operations << Operation{ kind: 'clear-background-highlights', entity_id: editor, key: key }
}

pub fn (mut view HighlightsTreeView) select_previous(mut app App) {
	view.move_selection(-1, mut app)
}

pub fn (mut view HighlightsTreeView) select_next(mut app App) { view.move_selection(1, mut app) }

pub fn (mut view HighlightsTreeView) move_selection(delta int, mut app App) {
	mut display_indices := []int{}
	mut entry_indices := []int{}
	for index, item in view.display_items {
		if !item.separator {
			display_indices << index
			entry_indices << item.entry_ix
		}
	}
	if entry_indices.len == 0 { return }
	mut current := 0
	if selected := view.selected_item_ix {
		for index, entry in entry_indices {
			if entry == selected {
				current = index
				break
			}
		}
	}
	next := int_max(0, int_min(entry_indices.len - 1, current + delta))
	view.selected_item_ix = entry_indices[next]
	view.skip_next_scroll = true
	view.last_scroll = display_indices[next]
	view.update_editor_with_range_for_entry(entry_indices[next], mut app, select_editor_range)
	app.notify(view.id)
}

pub fn (view &HighlightsTreeView) entry_count() int {
	mut count := 0
	for entry in view.cached_entries { if view.should_show_entry(&entry) { count++ } }
	return count
}

pub fn (view &HighlightsTreeView) focus_handle() u64 { return view.id }

pub fn to_item_events() []string { return []string{} }

pub fn (view &HighlightsTreeView) tab_content_text() string { return 'Highlights' }

pub fn (view &HighlightsTreeView) telemetry_event_text() ?string { return none }

pub fn (view &HighlightsTreeView) can_split() bool { return true }

pub fn (view &HighlightsTreeView) clone_on_split(id u64, now i64, mut app App) HighlightsTreeView {
	mut clone := new_view(view.workspace_handle.clone(), none, view.syntax_theme.clone(), id, now, mut app)
	clone.show_text_highlights = view.show_text_highlights
	clone.show_syntax_tokens = view.show_syntax_tokens
	clone.show_semantic_tokens = view.show_semantic_tokens
	if editor := view.editor_handle() { clone.set_editor(editor.clone(), now, mut app) }
	return clone
}

pub fn (view &HighlightsTreeView) on_removed(mut app App) {
	if editor := view.editor_handle() { clear_editor_highlights(editor.get().id, view.id, mut app) }
}

pub struct RefreshOutput {
pub:
	generation u64
	entries    []HighlightEntry
}

pub fn (job &RefreshJob) run() RefreshOutput {
	mut groups := []arc.Arc[TextHighlight]{}
	for i in 0 .. job.input.text_highlights.len { groups << job.input.text_highlights[i].clone() }
	input := HighlightRefreshInput{ snapshot: job.input.snapshot.clone(), text_highlights: groups, semantic_highlights: job.input.semantic_highlights.clone(), syntax_theme: job.input.syntax_theme.clone() }
	return RefreshOutput{ generation: job.generation, entries: build_highlight_entries(input) }
}

pub fn (mut view HighlightsTreeView) complete_job(output RefreshOutput, mut app App) {
	view.complete_refresh(output.generation, output.entries, mut app)
}

fn (view &'a HighlightsTreeView) editor_handle['a]() ?&'a arc.Arc[Editor] {
	if view.editors.len == 0 { return none }
	return &view.editors[0]
}

// Custom destruction binds returned entry/item borrows to this owner and releases
// the Arc/Weak handles and owned collections exactly once.
@[markused]
pub fn (mut view HighlightsTreeView) drop() {
	view.workspace_handle.drop()
	view.syntax_theme.drop()
	view.editors = []arc.Arc[Editor]{}
	view.cached_entries = []HighlightEntry{}
	view.display_items = []DisplayItem{}
}
