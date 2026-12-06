// SPDX-License-Identifier: GPL-3.0-or-later
module threadswitcher

import sync.arc

fn clone_texts(values &[]arc.Arc[string]) []arc.Arc[string] {
	mut result := []arc.Arc[string]{}
	for i in 0 .. (*values).len { result << (*values)[i].clone() }
	return result
}

fn clone_worktrees(values &[]WorktreeInfo) []WorktreeInfo {
	mut result := []WorktreeInfo{}
	for i in 0 .. (*values).len { result << (*values)[i].clone() }
	return result
}

pub fn (entry &Entry) clone() Entry {
	return match entry {
		ThreadEntry {
			ThreadEntry{ title_value: entry.title_value.clone(), icon_value: entry.icon_value, external_svg: clone_texts(&entry.external_svg), status_value: entry.status_value, metadata: entry.metadata.clone(), workspace: entry.workspace.clone(), project: clone_texts(&entry.project), worktree_values: clone_worktrees(&entry.worktree_values), stats: entry.stats, draft: entry.draft, title_generating: entry.title_generating, notified_value: entry.notified_value, timestamp_value: entry.timestamp_value.clone() }
		}
		TerminalEntry {
			TerminalEntry{ metadata: entry.metadata.clone(), workspace: entry.workspace.clone(), project: clone_texts(&entry.project), worktree_values: clone_worktrees(&entry.worktree_values), notified_value: entry.notified_value, timestamp_value: entry.timestamp_value.clone() }
		}
	}
}

pub fn (entry &Entry) selection() Selection {
	return match entry {
		ThreadEntry {
			ThreadSelection{ metadata: entry.metadata.clone(), workspace: entry.workspace.clone() }
		}
		TerminalEntry {
			TerminalSelection{ metadata: entry.metadata.clone(), workspace: entry.workspace.clone() }
		}
	}
}

pub fn (entry &Entry) element_id() string {
	return match entry {
		ThreadEntry { 'thread-switcher-thread-${entry.metadata.get().id_debug()}' }
		TerminalEntry { 'thread-switcher-terminal-${entry.metadata.get().id_text()}' }
	}
}

pub fn (entry &Entry) title() !arc.Arc[string] {
	match entry {
		ThreadEntry { return entry.title_value.clone() }
		TerminalEntry { return entry.metadata.get().display_title()! }
	}
}

pub fn (entry &Entry) icon() IconName {
	return match entry {
		ThreadEntry {
			if entry.draft {
				IconName{ kind: .circle }
			} else {
				IconName{ kind: entry.icon_value.kind, native_id: entry.icon_value.native_id }
			}
		}
		TerminalEntry { IconName{ kind: .terminal } }
	}
}

pub fn (entry &Entry) icon_from_external_svg() ?arc.Arc[string] {
	match entry {
		ThreadEntry {
			if !entry.draft && entry.external_svg.len > 0 { return entry.external_svg[0].clone() }
		}
		TerminalEntry {}
	}
	return none
}

pub fn (entry &Entry) status() AgentThreadStatus {
	return match entry {
		ThreadEntry { entry.status_value }
		TerminalEntry { AgentThreadStatus.completed }
	}
}

pub fn (entry &Entry) project_name() ?arc.Arc[string] {
	match entry {
		ThreadEntry {
			if entry.project.len > 0 { return entry.project[0].clone() }
		}
		TerminalEntry {
			if entry.project.len > 0 { return entry.project[0].clone() }
		}
	}
	return none
}

pub fn (entry &Entry) worktrees() []WorktreeInfo {
	return match entry {
		ThreadEntry { clone_worktrees(&entry.worktree_values) }
		TerminalEntry { clone_worktrees(&entry.worktree_values) }
	}
}

pub fn (entry &Entry) timestamp() arc.Arc[string] {
	return match entry {
		ThreadEntry { entry.timestamp_value.clone() }
		TerminalEntry { entry.timestamp_value.clone() }
	}
}

pub fn (entry &Entry) is_draft() bool {
	return match entry {
		ThreadEntry { entry.draft }
		TerminalEntry { false }
	}
}

pub fn (entry &Entry) is_title_generating() bool {
	return match entry {
		ThreadEntry { entry.title_generating }
		TerminalEntry { false }
	}
}

pub fn (entry &Entry) notified() bool {
	return match entry {
		ThreadEntry { entry.notified_value }
		TerminalEntry { entry.notified_value }
	}
}

pub fn (entry &Entry) diff_stats() DiffStats {
	return match entry {
		ThreadEntry {
			DiffStats{ lines_added: entry.stats.lines_added, lines_removed: entry.stats.lines_removed }
		}
		TerminalEntry { DiffStats{} }
	}
}

struct SwitcherState implements Drop {
	focus   arc.Arc[FocusState]
	entries []Entry
	scroll  arc.Arc[ScrollState]
mut:
	selected_index uint
	init_modifiers ?Modifiers
	effects        []Effect
}

pub struct ThreadSwitcher implements Drop {
	core arc.Arc[SwitcherState]
}

pub fn (mut view ThreadSwitcher) drop() { view.core.drop() }

pub fn new_thread_switcher(entries []Entry, select_last bool, modifiers Modifiers, focus arc.Arc[FocusState]) ThreadSwitcher {
	count := uint(entries.len)
	selected := if count == 0 {
		uint(0)
	} else if select_last {
		count - 1
	} else {
		if count > 1 { uint(1) } else { uint(0) }
	}
	mut initial := ?Modifiers(none)
	if modifiers.modified() { initial = modifiers }
	state := arc.new(SwitcherState{ focus: focus, entries: entries, selected_index: selected, init_modifiers: initial, scroll: arc.new(ScrollState{ item: arc.new_atomic(selected), calls: arc.new_atomic(uint(1)) }) })
	mut current := unsafe { state.get() }
	if selected < count {
		current.effects << Effect{ kind: .preview, selections: [current.entries[selected].selection()] }
	}
	return ThreadSwitcher{ core: state }
}

pub fn (view &'a ThreadSwitcher) selected_entry['a]() ?&'a Entry {
	state := view.core.get()
	if state.selected_index >= uint(state.entries.len) { return none }
	return &state.entries[state.selected_index]
}

pub fn (view &ThreadSwitcher) selected_index() uint { return view.core.get().selected_index }

pub fn (view &ThreadSwitcher) take_effects() []Effect {
	mut state := unsafe { view.core.get() }
	mut result := []Effect{}
	for state.effects.len > 0 { result << state.effects.pop_left() }
	return result
}

fn scroll_to(state &SwitcherState, index uint) {
	state.scroll.get().item.store(index)
	state.scroll.get().calls.add(1)
}

fn emit_preview(mut state SwitcherState) {
	scroll_to(&state, state.selected_index)
	if state.selected_index < uint(state.entries.len) {
		state.effects << Effect{ kind: .preview, selections: [state.entries[state.selected_index].selection()] }
	}
}

pub fn (view &ThreadSwitcher) select_next() {
	mut state := unsafe { view.core.get() }
	if state.entries.len == 0 { return }
	state.selected_index = (state.selected_index + 1) % uint(state.entries.len)
	emit_preview(mut state)
	state.effects << Effect{ kind: .notify }
}

pub fn (view &ThreadSwitcher) select_previous() {
	mut state := unsafe { view.core.get() }
	if state.entries.len == 0 { return }
	if state.selected_index == 0 {
		state.selected_index = uint(state.entries.len) - 1
	} else {
		state.selected_index--
	}
	emit_preview(mut state)
	state.effects << Effect{ kind: .notify }
}

pub fn (view &ThreadSwitcher) select_first() { view.select_index(0) }

pub fn (view &ThreadSwitcher) select_last() {
	count := view.core.get().entries.len
	view.select_index(if count == 0 { uint(0) } else { uint(count - 1) })
}

pub fn (view &ThreadSwitcher) emit_preview() {
	mut state := unsafe { view.core.get() }
	emit_preview(mut state)
}

pub fn (view &ThreadSwitcher) confirm() { view.confirm_selected() }

pub fn (view &ThreadSwitcher) confirm_selected() {
	mut state := unsafe { view.core.get() }
	confirm_selected(mut state)
}

fn confirm_selected(mut state SwitcherState) {
	if state.selected_index < uint(state.entries.len) {
		state.effects << Effect{ kind: .confirmed, selections: [state.entries[state.selected_index].selection()] }
	}
	state.effects << Effect{ kind: .dismiss_event }
}

pub fn (view &ThreadSwitcher) select_and_confirm(index uint) {
	mut state := unsafe { view.core.get() }
	select_and_confirm(mut state, index)
}

fn select_and_confirm(mut state SwitcherState, index uint) {
	if index < uint(state.entries.len) {
		state.selected_index = index
		confirm_selected(mut state)
	}
}

pub fn (view &ThreadSwitcher) select_index(index uint) {
	mut state := unsafe { view.core.get() }
	select_index(mut state, index)
}

fn select_index(mut state SwitcherState, index uint) {
	if index >= uint(state.entries.len) || index == state.selected_index { return }
	state.selected_index = index
	scroll_to(&state, index)
	emit_preview(mut state)
	state.effects << Effect{ kind: .notify }
}

pub fn (view &ThreadSwitcher) cancel() {
	mut state := unsafe { view.core.get() }
	dismiss(mut state)
}

fn dismiss(mut state SwitcherState) {
	state.effects << Effect{ kind: .dismissed }
	state.effects << Effect{ kind: .dismiss_event }
}

pub fn (view &ThreadSwitcher) toggle(select_last bool) {
	if select_last { view.select_previous() } else { view.select_next() }
}

pub fn (view &ThreadSwitcher) handle_modifiers_changed(modifiers Modifiers) {
	mut state := unsafe { view.core.get() }
	initial := state.init_modifiers or { return }
	if !modifiers.modified() || !initial.is_subset_of(modifiers) {
		state.init_modifiers = none
		state.effects << Effect{ kind: if state.entries.len == 0 {
			EffectKind.dismiss_event
		} else {
			EffectKind.dispatch_confirm
		} }
	}
}

pub fn (view &ThreadSwitcher) focus_handle() arc.Arc[FocusState] {
	return view.core.get().focus.clone()
}

pub struct FocusOutBinding implements Drop {
	owner arc.Weak[SwitcherState]
}

pub fn (binding &FocusOutBinding) invoke() bool {
	owner := binding.owner.upgrade() or { return false }
	mut state := unsafe { owner.get() }
	dismiss(mut state)
	return true
}

pub struct RowBinding implements Drop {
	owner arc.Weak[SwitcherState]
	index uint
}

pub fn (binding &RowBinding) hover(hovered bool) bool {
	owner := binding.owner.upgrade() or { return false }
	if hovered {
		mut state := unsafe { owner.get() }
		select_index(mut state, binding.index)
	}
	return true
}

pub fn (binding &RowBinding) click() bool {
	owner := binding.owner.upgrade() or { return false }
	mut state := unsafe { owner.get() }
	select_and_confirm(mut state, binding.index)
	return true
}

pub enum ActionKind {
	confirm
	cancel
	toggle
	select_next
	select_previous
	select_first
	select_last
}

pub struct ActionBinding implements Drop {
	owner arc.Weak[SwitcherState]
}

pub fn (binding &ActionBinding) invoke(action ActionKind, select_last bool) bool {
	owner := binding.owner.upgrade() or { return false }
	view := ThreadSwitcher{ core: owner }
	match action {
		.confirm { view.confirm() }
		.cancel { view.cancel() }
		.toggle { view.toggle(select_last) }
		.select_next { view.select_next() }
		.select_previous { view.select_previous() }
		.select_first { view.select_first() }
		.select_last { view.select_last() }
	}
	return true
}

pub fn (binding &ActionBinding) modifiers_changed(modifiers Modifiers) bool {
	owner := binding.owner.upgrade() or { return false }
	view := ThreadSwitcher{ core: owner }
	view.handle_modifiers_changed(modifiers)
	return true
}

pub fn (view &ThreadSwitcher) render(theme &Theme) !RenderTree {
	state := view.core.get()
	mut rows := []RenderRow{}
	for index in 0 .. state.entries.len {
		entry := &state.entries[index]
		stats := entry.diff_stats()
		mut external_svg := []arc.Arc[string]{}
		if icon := entry.icon_from_external_svg() { external_svg << icon }
		mut project := []arc.Arc[string]{}
		if name := entry.project_name() { project << name }
		// TODO: This is not properly propagating to the tread item.
		rows << RenderRow{ id: entry.element_id(), title: entry.title()!, icon: entry.icon(), draft_icon_opacity: if entry.is_draft() {
			?f32(theme.muted_icon_opacity * 0.2)
		} else {
			none
		}, status: entry.status(), external_svg: external_svg, project: project, worktrees: entry.worktrees(), timestamp: entry.timestamp(), title_generating: entry.is_title_generating(), notified: entry.notified(), added: if stats.lines_added > 0 {
			?uint(stats.lines_added)
		} else {
			none
		}, removed: if stats.lines_removed > 0 { ?uint(stats.lines_removed) } else { none }, selected: uint(index) == state.selected_index, rounded: true, base_background: theme.elevated_surface_color, binding: RowBinding{ owner: view.core.downgrade(), index: uint(index) } }
	}
	return RenderTree{ styles: ['v_flex', 'p_1p5', 'elevation_3', 'vertical_scrollbar'], list_styles: [
		'v_flex',
		'gap_0p5',
		'max_h_128',
		'overflow_y_scroll',
		'track_scroll',
	], focus: state.focus.clone(), scroll: state.scroll.clone(), rows: rows, binding: ActionBinding{ owner: view.core.downgrade() }, focus_out: FocusOutBinding{ owner: view.core.downgrade() } }
}

fn (mut state SwitcherState) drop() {
	state.focus.drop()
	state.scroll.drop()
	for state.entries.len > 0 { drop_owned(state.entries.pop()) }
	for state.effects.len > 0 { drop_owned(state.effects.pop()) }
	unsafe {
		state.entries.free()
		state.effects.free()
	}
}

pub fn (mut binding FocusOutBinding) drop() { binding.owner.drop() }

pub fn (mut binding RowBinding) drop() { binding.owner.drop() }

pub fn (mut binding ActionBinding) drop() { binding.owner.drop() }

pub fn (entry &ThreadEntry) clone() ThreadEntry {
	return ThreadEntry{ title_value: entry.title_value.clone(), icon_value: entry.icon_value, external_svg: clone_texts(&entry.external_svg), status_value: entry.status_value, metadata: entry.metadata.clone(), workspace: entry.workspace.clone(), project: clone_texts(&entry.project), worktree_values: clone_worktrees(&entry.worktree_values), stats: entry.stats, draft: entry.draft, title_generating: entry.title_generating, notified_value: entry.notified_value, timestamp_value: entry.timestamp_value.clone() }
}

pub fn (entry &TerminalEntry) clone() TerminalEntry {
	return TerminalEntry{ metadata: entry.metadata.clone(), workspace: entry.workspace.clone(), project: clone_texts(&entry.project), worktree_values: clone_worktrees(&entry.worktree_values), notified_value: entry.notified_value, timestamp_value: entry.timestamp_value.clone() }
}

pub fn (selection &Selection) clone() Selection {
	return match selection {
		ThreadSelection {
			ThreadSelection{ metadata: selection.metadata.clone(), workspace: selection.workspace.clone() }
		}
		TerminalSelection {
			TerminalSelection{ metadata: selection.metadata.clone(), workspace: selection.workspace.clone() }
		}
	}
}
