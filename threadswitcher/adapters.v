// SPDX-License-Identifier: GPL-3.0-or-later
module threadswitcher

import sync.arc

pub enum AgentThreadStatus {
	completed
	unconfirmed
	running
	waiting_for_confirmation
	error
}

pub enum IconKind {
	native
	circle
	terminal
}

pub struct IconName implements Copy {
pub:
	kind      IconKind
	native_id u32
}

pub struct DiffStats implements Copy {
pub:
	lines_added   u64
	lines_removed u64
}

pub struct Modifiers implements Copy {
pub:
	bits u32
}

pub fn (modifiers Modifiers) modified() bool { return modifiers.bits != 0 }

pub fn (modifiers Modifiers) is_subset_of(other Modifiers) bool {
	return (modifiers.bits & other.bits) == modifiers.bits
}

pub struct FocusState implements Owned {
pub:
	id u64
}

pub struct Workspace implements Owned {
pub:
	id u64
}

pub struct WorktreeData {
pub:
	worktree_name       string
	branch_name         string
	full_path           string
	highlight_positions []uint
	linked              bool
}

pub struct WorktreeInfo implements Drop {
pub:
	data arc.Arc[WorktreeData]
}

pub fn (info &WorktreeInfo) clone() WorktreeInfo { return WorktreeInfo{ data: info.data.clone() } }

// The sibling metadata implementations remain opaque and are retained in full.
// A native bridge supplies their real ID formatting and terminal title logic.
pub interface ThreadMetadata {
	id_debug() string
}

pub interface TerminalMetadata {
	id_text() string
	display_title() !arc.Arc[string]
}

pub struct MissingThreadMetadata {}

pub fn (_ &MissingThreadMetadata) id_debug() string { panic('thread metadata adapter unavailable') }

pub struct MissingTerminalMetadata {}

pub fn (_ &MissingTerminalMetadata) id_text() string {
	panic('terminal metadata adapter unavailable')
}

pub fn (_ &MissingTerminalMetadata) display_title() !arc.Arc[string] {
	return error('terminal display_title adapter unavailable')
}

pub struct ThreadEntry implements Drop {
pub:
	title_value      arc.Arc[string]
	icon_value       IconName
	external_svg     []arc.Arc[string]
	status_value     AgentThreadStatus
	metadata         arc.Arc[ThreadMetadata]
	workspace        arc.Arc[Workspace]
	project          []arc.Arc[string]
	worktree_values  []WorktreeInfo
	stats            DiffStats
	draft            bool
	title_generating bool
	notified_value   bool
	timestamp_value  arc.Arc[string]
}

pub struct TerminalEntry implements Drop {
pub:
	metadata        arc.Arc[TerminalMetadata]
	workspace       arc.Arc[Workspace]
	project         []arc.Arc[string]
	worktree_values []WorktreeInfo
	notified_value  bool
	timestamp_value arc.Arc[string]
}

pub type Entry = ThreadEntry | TerminalEntry

pub struct ThreadSelection {
pub:
	metadata  arc.Arc[ThreadMetadata]
	workspace arc.Arc[Workspace]
}

pub struct TerminalSelection {
pub:
	metadata  arc.Arc[TerminalMetadata]
	workspace arc.Arc[Workspace]
}

pub type Selection = ThreadSelection | TerminalSelection

pub enum EffectKind {
	preview
	confirmed
	dismissed
	dismiss_event
	dispatch_confirm
	notify
}

pub struct Effect {
pub:
	kind       EffectKind
	selections []Selection
}

pub struct ScrollState implements Drop {
pub:
	item  arc.Atomic[uint]
	calls arc.Atomic[uint]
}

pub struct Theme implements Copy {
pub:
	muted_icon_opacity     f32
	elevated_surface_color u32
}

pub struct RenderRow {
pub:
	id                 string
	title              arc.Arc[string]
	icon               IconName
	draft_icon_opacity ?f32
	status             AgentThreadStatus
	external_svg       []arc.Arc[string]
	project            []arc.Arc[string]
	worktrees          []WorktreeInfo
	timestamp          arc.Arc[string]
	title_generating   bool
	notified           bool
	added              ?uint
	removed            ?uint
	selected           bool
	rounded            bool
	base_background    u32
	binding            RowBinding
}

pub struct RenderTree {
pub:
	key_context string = 'ThreadSwitcher'
	styles      []string
	width_px    f32    = 440
	list_id     string = 'thread-switcher-list'
	list_styles []string
	focus       arc.Arc[FocusState]
	scroll      arc.Arc[ScrollState]
	rows        []RenderRow
	binding     ActionBinding
	focus_out   FocusOutBinding
}

pub interface Host {
	render(tree RenderTree) !
}

pub struct MissingHost {}

pub fn (_ &MissingHost) render(_ RenderTree) ! {
	return error('GPUI ThreadItem, modal and focus-listener renderer unavailable')
}

pub fn (mut info WorktreeInfo) drop() { info.data.drop() }

pub fn (mut scroll ScrollState) drop() {
	scroll.item.drop()
	scroll.calls.drop()
}

pub fn (mut entry ThreadEntry) drop() {
	entry.title_value.drop()
	entry.metadata.drop()
	entry.workspace.drop()
	entry.timestamp_value.drop()
	for entry.external_svg.len > 0 {
		mut value := entry.external_svg.pop()
		value.drop()
	}
	for entry.project.len > 0 {
		mut value := entry.project.pop()
		value.drop()
	}
	for entry.worktree_values.len > 0 {
		mut value := entry.worktree_values.pop()
		value.drop()
	}
	unsafe {
		entry.external_svg.free()
		entry.project.free()
		entry.worktree_values.free()
	}
}

pub fn (mut entry TerminalEntry) drop() {
	entry.metadata.drop()
	entry.workspace.drop()
	entry.timestamp_value.drop()
	for entry.project.len > 0 {
		mut value := entry.project.pop()
		value.drop()
	}
	for entry.worktree_values.len > 0 {
		mut value := entry.worktree_values.pop()
		value.drop()
	}
	unsafe {
		entry.project.free()
		entry.worktree_values.free()
	}
}
