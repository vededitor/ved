// SPDX-License-Identifier: GPL-3.0-or-later
module bufferdiagnostics

import sync.arc

pub enum Severity {
	error
	warning
	information
	hint
}

pub enum Capability {
	read_write
	read_only
}

pub struct Point {
pub:
	row    u32
	column u32
}

pub struct PointRange {
pub:
	start Point
	end   Point
}

pub struct Anchor {
pub:
	id u64
}

pub struct AnchorRange {
pub:
	start Anchor
	end   Anchor
}

pub struct DiagnosticEntry implements IClone {
pub:
	range      AnchorRange
	severity   Severity
	group_id   u64
	is_primary bool
	message    string
}

pub struct DiagnosticBlock implements IClone {
pub:
	initial_range PointRange
	markdown      string
}

pub struct ExcerptRange {
pub:
	context PointRange
	primary PointRange
}

pub struct Summary {
pub:
	error_count   int
	warning_count int
}

pub struct EntityIdentity {
pub:
	id       u64
	lifetime Lease
}

pub struct SnapshotData {
pub:
	id        u64
	remote_id u64
	max_point Point
	payload   string
}

pub type Snapshot = arc.Arc[SnapshotData]
pub type Release = fn (u64)

pub struct Lease implements Drop {
pub:
	id      u64
	release Release = missing_release
}

pub fn (mut lease Lease) drop() { if lease.id != 0 { lease.release(lease.id) } }

fn missing_release(_ u64) { panic('native GPUI release/cancellation adapter is not connected') }

// Typed imported GPUI/editor/project/multibuffer boundary. A native bridge
// dispatches commands and owns native entities; source-local decisions stay V.
pub enum Operation {
	message_equal
	subscribe_project
	focus_handle
	subscribe_focus
	create_multibuffer
	create_editor
	configure_editor
	subscribe_editor
	summary
	schedule_update
	snapshot
	diagnostics
	resolve_range
	render_group
	context_range
	remove_blocks
	set_excerpts
	anchor_in_buffer
	select_anchor
	focus_editor
	focus_container
	insert_blocks
	notify
	emit_editor_event
	register_action
	activate_item
	add_item
	project_items
	added_to_workspace
	deactivated
	flags
	project_diagnostics_running
	navigate
	reload
	save
	nav_history
	item_events
	open_path
	render_block
}

pub struct Command {
pub:
	op                         Operation
	project_id                 u64
	editor_id                  u64
	buffer_id                  u64
	path                       string
	flag                       bool
	severity                   Severity
	margin                     int
	set_vertical_margin        bool
	disable_inline_diagnostics bool
	all_diagnostics_active     bool
	set_max_severity           bool
	task_generation            u64
	snapshot                   ?Snapshot
	diagnostics                []DiagnosticEntry
	range                      AnchorRange
	point_range                PointRange
	context_lines              int
	blocks                     []BlockProperties
	block_ids                  []u64
	excerpts                   []ExcerptRange
	anchor                     Anchor
	data                       string
}

pub struct Reply {
pub:
	identity_id       u64
	id                u64
	lease             Lease
	summary           Summary
	snapshot          ?Snapshot
	diagnostics       []DiagnosticEntry
	diagnostic_blocks []DiagnosticBlock
	point_range       PointRange
	anchor            ?Anchor
	block_ids         []u64
	flag              bool
	conflict          bool
	deleted           bool
	dirty             bool
	capability        Capability
	project_items     []u64
	data              []string
}

pub interface Host {
mut:
	execute(command Command) !Reply
}

pub struct BlockProperties {
pub:
	placement Anchor
	height    int    = 1
	style     string = 'Flex'
	priority  int    = 1
	block     DiagnosticBlock
	editor    arc.Weak[EntityIdentity]
}

pub fn (block &BlockProperties) render(mut host Host) ! {
	owner := block.editor.upgrade() or { return }
	host.execute(Command{ op: .render_block, editor_id: owner.get().id, data: block.block.markdown.clone() })!
}

pub struct BufferDiagnosticsEditor {
	project      arc.Arc[EntityIdentity]
	identity     arc.Arc[EntityIdentity]
	editor       arc.Arc[EntityIdentity]
	multibuffer  arc.Arc[EntityIdentity]
	buffer       []arc.Arc[EntityIdentity]
	project_path string
	focus_id     u64
	subscription Lease
mut:
	diagnostics              []DiagnosticEntry
	blocks                   []u64
	excerpts                 []ExcerptRange
	summary_value            Summary
	include_warnings_value   bool
	update_tasks             []Lease
	generation               u64
	container_focused        bool
	editor_focused           bool
	disk_diagnostics_running bool
}

fn call(mut host Host, command Command) Reply { return host.execute(command) or { panic(err) } }

fn point_cmp(a Point, b Point) int {
	if a.row != b.row { return if a.row < b.row { -1 } else { 1 } }
	return if a.column < b.column {
		-1
	} else if a.column > b.column {
		1
	} else {
		0
	}
}

fn excerpt_cmp(a ExcerptRange, b ExcerptRange) int {
	for pair in [point_cmp(a.context.start, b.context.start), point_cmp(a.context.end, b.context.end),
		point_cmp(a.primary.start, b.primary.start), point_cmp(a.primary.end, b.primary.end)] {
		if pair != 0 { return pair }
	}
	return 1
}

fn mini(a int, b int) int { return if a < b { a } else { b } }
