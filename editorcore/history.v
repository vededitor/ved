// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

pub struct ChangeLocation implements IClone {
pub mut:
	current  ?[]Anchor
	original []Anchor
}

pub fn (c &ChangeLocation) locations() []Anchor {
	if current := c.current { return current.clone() }
	return c.original.clone()
}

pub struct ChangeList implements IClone {
pub mut:
	changes  []ChangeLocation
	position ?int
}

pub fn ChangeList.new_list() ChangeList { return ChangeList{} }

pub fn (mut list ChangeList) next_change(count int, direction Direction) ?[]Anchor {
	if list.changes.len == 0 { return none }
	previous := list.position or { list.changes.len }
	position := if direction == .prev {
		int_max(0, previous - count)
	} else {
		int_min(previous + count, list.changes.len - 1)
	}
	list.position = position
	if position < 0 || position >= list.changes.len { return none }
	return list.changes[position].locations()
}

pub fn (mut list ChangeList) push_to_change_list(positions []Anchor, group bool) {
	list.position = none
	if group && list.changes.len > 0 {
		list.changes[list.changes.len - 1].current = positions.clone()
	} else {
		list.changes << ChangeLocation{ original: positions.clone() }
	}
}

pub fn (list &ChangeList) last() ?[]Anchor {
	if list.changes.len == 0 { return none }
	return list.changes.last().locations()
}

pub fn (list &ChangeList) last_before_grouping() ?[]Anchor {
	if list.changes.len == 0 { return none }
	return list.changes.last().original.clone()
}

pub fn (mut list ChangeList) invert_last_group() {
	if list.changes.len == 0 { return }
	i := list.changes.len - 1
	entry := list.changes[i].clone()
	if current := entry.current {
		list.changes[i].current = entry.original.clone()
		list.changes[i].original = current.clone()
	}
}

pub struct AddSelectionsGroup implements IClone {
pub mut:
	above       bool
	stack       []int
	goal_source ?AnchorRange
}

pub struct AddSelectionsState implements IClone {
pub mut:
	groups         []AddSelectionsGroup
	skip_soft_wrap bool
}

pub struct SelectNextState implements IClone {
pub mut:
	query    []string
	wordwise bool
	done     bool
}

pub fn (s &SelectNextState) debug_string() string {
	return 'SelectNextState { wordwise: ${s.wordwise}, done: ${s.done} }'
}

pub struct SelectionHistoryEntry implements IClone {
pub mut:
	selections           []Selection
	select_next_state    ?SelectNextState
	select_prev_state    ?SelectNextState
	add_selections_state ?AddSelectionsState
}

pub enum SelectionHistoryMode {
	normal
	undoing
	redoing
	skipping
}

pub struct SelectionEffects implements IClone {
pub mut:
	nav_history ?bool
	completions bool        = true
	scroll      ?Autoscroll = Autoscroll{}
	from_search bool
	unfold      bool
}

pub fn SelectionEffects.default_effects() SelectionEffects { return SelectionEffects{} }

pub fn (effects &SelectionEffects) with_unfold() SelectionEffects {
	mut result := effects.clone()
	result.unfold = true
	return result
}

pub fn SelectionEffects.with_scroll(scroll Autoscroll) SelectionEffects {
	return SelectionEffects{ scroll: scroll.clone() }
}

pub fn SelectionEffects.no_scroll() SelectionEffects { return SelectionEffects{ scroll: none } }

pub fn (effects &SelectionEffects) with_completions(value bool) SelectionEffects {
	mut result := effects.clone()
	result.completions = value
	return result
}

pub fn (effects &SelectionEffects) with_nav_history(value bool) SelectionEffects {
	mut result := effects.clone()
	result.nav_history = value
	return result
}

pub fn (effects &SelectionEffects) with_from_search(value bool) SelectionEffects {
	mut result := effects.clone()
	result.from_search = value
	return result
}

pub struct DeferredSelectionEffectsState implements IClone {
pub mut:
	changed             bool
	effects             SelectionEffects
	old_cursor_position Anchor
	history_entry       SelectionHistoryEntry
}

pub struct TransactionSelections implements IClone {
pub mut:
	undo                      []Selection
	redo                      ?[]Selection
	undo_add_selections_state ?AddSelectionsState
	redo_add_selections_state ?AddSelectionsState
}

pub struct SelectionHistory implements IClone {
pub mut:
	selections_by_transaction map[u64]TransactionSelections
	mode                      SelectionHistoryMode
	undo_stack                []SelectionHistoryEntry
	redo_stack                []SelectionHistoryEntry
}

pub fn (mut history SelectionHistory) insert_transaction(id u64, selections []Selection, add_state ?AddSelectionsState, mut cx EditorContext) {
	if selections.len == 0 {
		cx.errors << 'SelectionHistory::insert_transaction called with empty selections'
		return
	}
	history.selections_by_transaction[id] = TransactionSelections{ undo: selections.clone(), undo_add_selections_state: add_state }
}

pub fn (history &SelectionHistory) transaction(id u64) ?TransactionSelections {
	if entry := history.selections_by_transaction[id] { return entry.clone() }
	return none
}

// Rust's mutable map reference is an explicit owned edit followed by writeback in
// V. This avoids retaining a pointer across hash-map growth under -ownership.
pub fn (history &SelectionHistory) transaction_mut(id u64) ?TransactionSelections {
	return history.transaction(id)
}

pub fn (mut history SelectionHistory) update_transaction(id u64, entry TransactionSelections) {
	history.selections_by_transaction[id] = entry.clone()
}

pub fn (mut history SelectionHistory) push(entry SelectionHistoryEntry) {
	if entry.selections.len == 0 { return }
	match history.mode {
		.normal {
			history.push_undo(entry)
			history.redo_stack.clear()
		}
		.undoing { history.push_redo(entry) }
		.redoing { history.push_undo(entry) }
		.skipping {}
	}
}

pub fn (mut history SelectionHistory) push_undo(entry SelectionHistoryEntry) {
	if history.undo_stack.len == 0 || history.undo_stack.last().selections != entry.selections {
		history.undo_stack << entry.clone()
		if history.undo_stack.len > max_selection_history_len { history.undo_stack.delete(0) }
	}
}

pub fn (mut history SelectionHistory) push_redo(entry SelectionHistoryEntry) {
	if history.redo_stack.len == 0 || history.redo_stack.last().selections != entry.selections {
		history.redo_stack << entry.clone()
		if history.redo_stack.len > max_selection_history_len { history.redo_stack.delete(0) }
	}
}

pub struct RowHighlightOptions {
pub mut:
	autoscroll     bool
	include_gutter bool = true
}

pub fn RowHighlightOptions.default_options() RowHighlightOptions { return RowHighlightOptions{} }

pub enum SelectSyntaxNodeScrollBehavior {
	cursor_top
	fit_selection
	cursor_bottom
}

pub struct SelectSyntaxNodeHistoryState implements IClone {
pub mut:
	selections                    []Selection
	scroll_behavior               SelectSyntaxNodeScrollBehavior
	was_newest_selection_reversed bool
}

pub struct SelectSyntaxNodeHistory implements IClone {
pub mut:
	stack            []SelectSyntaxNodeHistoryState
	disable_clearing bool
}

pub fn (mut history SelectSyntaxNodeHistory) try_clear() {
	if !history.disable_clearing { history.stack.clear() }
}

pub fn (mut history SelectSyntaxNodeHistory) push(state SelectSyntaxNodeHistoryState) {
	history.stack << state.clone()
}

pub fn (mut history SelectSyntaxNodeHistory) pop() ?SelectSyntaxNodeHistoryState {
	if history.stack.len == 0 { return none }
	return history.stack.pop()
}

// Snippets are the only InvalidationRegion implementation in this Rust file.
// Keeping an owned concrete stack preserves its generic algorithm and avoids
// trait-object aliasing when the active snippet is popped during invalidation.
pub struct InvalidationStack implements IClone {
pub mut:
	regions []StateSnippetState
}

pub fn InvalidationStack.default_stack() InvalidationStack { return InvalidationStack{} }

pub fn (stack &InvalidationStack) values() []StateSnippetState { return stack.regions.clone() }

pub fn (mut stack InvalidationStack) replace_values(regions []StateSnippetState) {
	stack.regions = regions.clone()
}

pub fn (state &StateSnippetState) invalidation_ranges() []AnchorRange {
	if state.active_index < 0 || state.active_index >= state.ranges.len { return []AnchorRange{} }
	return state.ranges[state.active_index].clone()
}

pub fn (mut stack InvalidationStack) invalidate(selections []Selection, buffer &BufferSnapshot) {
	for stack.regions.len > 0 {
		ranges := stack.regions.last().invalidation_ranges()
		mut inside := selections.len == ranges.len
		if inside {
			for i, s in selections {
				head := buffer.resolve_anchor(s.head())
				r := ranges[i]
				if head < buffer.resolve_anchor(r.start) || head > buffer.resolve_anchor(r.end) {
					inside = false
					break
				}
			}
		}
		if inside { break }
		stack.regions.delete(stack.regions.len - 1)
	}
}
