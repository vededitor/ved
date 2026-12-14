// Zed crates/vim/src/change_list.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1170.
module vimchangelist

pub enum Direction { prev next }
pub enum Mode { insert other }
pub struct Point { pub: row u32; column u32 }
pub struct Anchor { pub: id u64 }
pub struct Selection { pub: head Point }
pub struct Range { pub: start Point; end Point }
pub struct ChangeListOlder {}
pub struct ChangeListNewer {}
// Navigates to an older position in the change list.
pub const older_action = 'vim::ChangeListOlder'
// Navigates to a newer position in the change list.
pub const newer_action = 'vim::ChangeListNewer'

// The editor entity and action dispatcher supply these sibling operations.
// Arrays are owned snapshots; no borrowed editor data survives a mutation.
pub interface Host {
	anchor_to_display(anchor Anchor) Point
	adjusted_selections() []Selection
	buffer_id() u64
	last_change() ?[]Anchor
	saturating_left(point Point) Point
	display_to_anchor_left(point Point) Anchor
mut:
	register_action(action &string, direction Direction)
	take_count() ?usize
	take_forced_motion()
	next_change(count usize, direction Direction) ?[]Anchor
	select_display_ranges(ranges []Range)
	push_to_change_list(pop_state bool, positions []Anchor)
	set_mark(name &string, positions []Anchor, buffer u64)
}
pub fn register(mut host Host) {
	host.register_action(&older_action, .prev)
	host.register_action(&newer_action, .next)
}
pub fn move_to_change(direction Direction, mut host Host) {
	count := host.take_count() or { usize(1) }
	host.take_forced_motion()
	selections := host.next_change(count, direction) or { return }
	mut ranges := []Range{cap: selections.len}
	for anchor in selections {
		point := host.anchor_to_display(anchor)
		ranges << Range{start: point, end: point}
	}
	host.select_display_ranges(ranges)
}
pub fn push_to_change_list(mode Mode, mut host Host) {
	selections := host.adjusted_selections()
	buffer := host.buffer_id()
	mut pop_state := false
	if previous := host.last_change() {
		pop_state = previous.len == selections.len
		if pop_state {
			for ix, p in previous {
				if host.anchor_to_display(p).row != selections[ix].head.row { pop_state = false; break }
			}
		}
	}
	mut positions := []Anchor{cap: selections.len}
	for selection in selections {
		point := if mode == .insert { host.saturating_left(selection.head) } else { selection.head }
		positions << host.display_to_anchor_left(point)
	}
	host.push_to_change_list(pop_state, positions.clone())
	mark := '.'
	host.set_mark(&mark, positions, buffer)
}
