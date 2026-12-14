// Zed crates/vim/src/normal/toggle_comments.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1180.
module vimtogglecomments

pub struct Point { pub: row u32; column u32 }
pub struct Anchor { pub: id u64 }
pub struct Selection { pub: id u64; head Point }
pub struct Motion { pub: id u32 }
pub struct TextObject { pub: id u32 }
pub struct Layout { pub: id u64 }
pub enum SelectionGoal { none }

// Missing editor/Vim operations, to be supplied by the V UI editor host.
// A transaction is exclusive; the snapshot is replaced after each mutation.
pub interface EditorHost {
	selections() []Selection
	layout_details() Layout
	anchor_right(point Point) Anchor
	display_point(anchor Anchor) Point
mut:
	stop_recording()
	begin_transaction()
	end_transaction()
	set_clip_at_line_ends(enabled bool)
	expand_motion(id u64, motion Motion, times ?usize, layout Layout, forced bool)
	expand_object(id u64, object TextObject, around bool, times ?usize)
	toggle_comments()
	toggle_block_comments()
	collapse_to(id u64, point Point, goal SelectionGoal)
}
fn toggle_motion(motion Motion, times ?usize, forced_motion bool, block bool, mut host EditorHost) {
	host.stop_recording()
	layout := host.layout_details()
	host.begin_transaction()
	defer { host.end_transaction() }
	if block { host.set_clip_at_line_ends(false) }
	mut selection_starts := map[u64]Anchor{}
	for selection in host.selections() {
		selection_starts[selection.id] = host.anchor_right(selection.head)
		host.expand_motion(selection.id, motion, times, layout, forced_motion)
	}
	if block {
		host.toggle_block_comments()
		host.set_clip_at_line_ends(true)
	} else { host.toggle_comments() }
	for selection in host.selections() {
		anchor := selection_starts[selection.id] or { panic('selection start missing') }
		selection_starts.delete(selection.id)
		point := host.display_point(anchor)
		host.collapse_to(selection.id, point, .none)
	}
}
fn toggle_object(object TextObject, around bool, times ?usize, block bool, mut host EditorHost) {
	host.stop_recording()
	host.begin_transaction()
	defer { host.end_transaction() }
	if block { host.set_clip_at_line_ends(false) }
	mut original_positions := map[u64]Anchor{}
	for selection in host.selections() {
		original_positions[selection.id] = host.anchor_right(selection.head)
		host.expand_object(selection.id, object, around, times)
	}
	if block {
		host.toggle_block_comments()
		host.set_clip_at_line_ends(true)
	} else { host.toggle_comments() }
	for selection in host.selections() {
		anchor := original_positions[selection.id] or { panic('original position missing') }
		original_positions.delete(selection.id)
		point := host.display_point(anchor)
		host.collapse_to(selection.id, point, .none)
	}
}
pub fn toggle_comments_motion(motion Motion, times ?usize, forced_motion bool, mut host EditorHost) {
	toggle_motion(motion, times, forced_motion, false, mut host)
}
pub fn toggle_comments_object(object TextObject, around bool, times ?usize, mut host EditorHost) {
	toggle_object(object, around, times, false, mut host)
}
pub fn toggle_block_comments_motion(motion Motion, times ?usize, forced_motion bool, mut host EditorHost) {
	toggle_motion(motion, times, forced_motion, true, mut host)
}
pub fn toggle_block_comments_object(object TextObject, around bool, times ?usize, mut host EditorHost) {
	toggle_object(object, around, times, true, mut host)
}
