// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/vim/src/normal/substitute.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module vimsubstitute

pub enum Mode { normal visual visual_line visual_block insert }
pub enum MotionKind { exclusive linewise }
pub struct Point implements Copy { pub: row int column int }
pub struct Selection implements Copy {
pub:
	start Point
	end Point
	goal int
}
pub struct Edit implements Copy { pub: start Point end Point }

// The sibling editor owns display mapping, motion implementations and editing.
// UI2's window/event context is supplied by the host; no Rust UI is instantiated.
pub interface LinkedEdits {
mut:
	apply()
}
pub interface SubstitutionHost {
	mode() Mode
	selections() []Selection
	buffer_selections() []Selection
	expand_right(selection Selection, count ?int) Selection
	move_left(point Point) Point
	expand_current_line(selection Selection) Selection
	first_non_whitespace(selection Selection) ?Point
	linked_edits(replacement &string) LinkedEdits
mut:
	start_recording()
	take_count() ?int
	take_forced_motion()
	store_visual_marks()
	set_clip_at_line_ends(value bool)
	begin_transaction()
	set_selections(selections []Selection)
	copy_selections_content(kind MotionKind)
	edit(edits []Edit, replacement &string)
	end_transaction()
	switch_mode(mode Mode, preserve_selection bool)
}
pub type ActionHandler = fn (mut SubstitutionHost)
pub interface ActionRegistry {
mut:
	register_action(name string, handler ActionHandler)
}

pub fn register(mut registry ActionRegistry) {
	// Substitutes characters in the current selection.
	registry.register_action('vim::Substitute', on_substitute)
	// Substitutes the entire line.
	registry.register_action('vim::SubstituteLine', on_substitute_line)
}

pub fn on_substitute(mut host SubstitutionHost) {
	host.start_recording()
	count := host.take_count()
	host.take_forced_motion()
	substitute(count, host.mode() == .visual_line, mut host)
}

pub fn on_substitute_line(mut host SubstitutionHost) {
	host.start_recording()
	if host.mode() in [.visual_block, .visual] { host.switch_mode(.visual_line, false) }
	count := host.take_count()
	host.take_forced_motion()
	substitute(count, true, mut host)
}

pub fn substitute(count ?int, line_mode bool, mut host SubstitutionHost) {
	host.store_visual_marks()
	host.set_clip_at_line_ends(false)
	host.begin_transaction()
	originals := host.selections()
	mut adjusted := []Selection{cap: originals.len}
	for original in originals {
		mut selection := original
		if selection.start == selection.end { selection = host.expand_right(selection, count) }
		if line_mode {
			// A visual selection may include the newline at the end of its
			// line. Exclude that newline before expanding the current line.
			if selection.start != selection.end && selection.end.column == 0 {
				selection = Selection{...selection, end: host.move_left(selection.end)}
			}
			selection = host.expand_current_line(selection)
			if point := host.first_non_whitespace(selection) {
				selection = Selection{...selection, start: point}
			}
		}
		adjusted << selection
	}
	host.set_selections(adjusted)
	kind := if line_mode { MotionKind.linewise } else { MotionKind.exclusive }
	host.copy_selections_content(kind)
	empty := ''
	mut linked := host.linked_edits(&empty)
	selected := host.buffer_selections()
	mut edits := []Edit{cap: selected.len}
	for selection in selected { edits << Edit{selection.start, selection.end} }
	host.edit(edits, &empty)
	linked.apply()
	host.end_transaction()
	host.switch_mode(.insert, true)
}
