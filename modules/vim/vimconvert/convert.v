module vimconvert

import modules.vim.vimchange as vc
import sync.arc

pub enum ConvertTarget { lower_case upper_case opposite_case rot13 rot47 }

fn editor_target(target ConvertTarget) vc.ConvertTarget {
	return match target {
		.lower_case { vc.ConvertTarget.lower_case }
		.upper_case { vc.ConvertTarget.upper_case }
		.opposite_case { vc.ConvertTarget.opposite_case }
		.rot13 { vc.ConvertTarget.rot13 }
		.rot47 { vc.ConvertTarget.rot47 }
	}
}

// Rust char case conversion is Unicode-aware and may expand one scalar to many.
// The typed std-character adapter preserves that contract, including the source
// toolchain's Unicode version; no ASCII approximation is substituted.
pub interface UnicodeCase {
	is_lowercase(ch rune) bool
	to_uppercase(ch rune) []rune
	to_lowercase(ch rune) []rune
}

pub struct CaseMapper implements Owned, IClone {
	native arc.Arc[UnicodeCase] @[required]
}

pub fn case_mapper(native UnicodeCase) CaseMapper { return CaseMapper{native: arc.new(native)} }

pub fn convert_motion(mut vim vc.Vim, motion vc.Motion, times ?u64, forced_motion bool, target ConvertTarget, mut cx vc.Context) {
	cx.app.stop_recording()
	if mut editor := cx.app.update_editor() {
		editor.set_clip_at_line_ends(false)
		details := editor.text_layout_details()
		editor.begin_transaction()
		mut starts := map[u64]vc.Anchor{}
		snapshot := editor.snapshot()
		mut selections := editor.selections()
		for mut selection in selections {
			starts[selection.id] = snapshot.anchor(selection.head(), .left)
			cx.motions.expand_selection(&motion, &snapshot, mut selection, times, &details, forced_motion)
		}
		editor.change_selections(selections, .no_scroll)
		editor.convert(editor_target(target))
		updated_snapshot := editor.snapshot()
		mut cursors := editor.selections()
		for mut selection in cursors {
			if selection.id !in starts { panic('missing original selection anchor') }
			anchor := starts[selection.id].clone()
			starts.delete(selection.id)
			selection.collapse_to(updated_snapshot.anchor_to_display(&anchor), vc.SelectionGoal{})
		}
		editor.change_selections(cursors, .no_scroll)
		editor.end_transaction()
		editor.set_clip_at_line_ends(true)
		drop_owned(editor)
	}
}

pub fn convert_object(mut vim vc.Vim, object vc.Object, around bool, target ConvertTarget, times ?u64, mut cx vc.Context) {
	cx.app.stop_recording()
	if mut editor := cx.app.update_editor() {
		editor.begin_transaction()
		editor.set_clip_at_line_ends(false)
		mut positions := map[u64]vc.Anchor{}
		snapshot := editor.snapshot()
		mut selections := editor.selections()
		for mut selection in selections {
			cx.objects.expand_selection(&object, &snapshot, mut selection, around, times)
			positions[selection.id] = snapshot.anchor(selection.start, .left)
		}
		editor.change_selections(selections, .no_scroll)
		editor.convert(editor_target(target))
		updated_snapshot := editor.snapshot()
		mut cursors := editor.selections()
		for mut selection in cursors {
			if selection.id !in positions { panic('missing original selection anchor') }
			anchor := positions[selection.id].clone()
			positions.delete(selection.id)
			selection.collapse_to(updated_snapshot.anchor_to_display(&anchor), vc.SelectionGoal{})
		}
		editor.change_selections(cursors, .no_scroll)
		editor.set_clip_at_line_ends(true)
		editor.end_transaction()
		drop_owned(editor)
	}
}

pub fn change_case(mut vim vc.Vim, unicode &CaseMapper, mut cx vc.Context) { manipulate_text(mut vim, .opposite_case, unicode, mut cx) }
pub fn convert_to_upper_case(mut vim vc.Vim, unicode &CaseMapper, mut cx vc.Context) { manipulate_text(mut vim, .upper_case, unicode, mut cx) }
pub fn convert_to_lower_case(mut vim vc.Vim, unicode &CaseMapper, mut cx vc.Context) { manipulate_text(mut vim, .lower_case, unicode, mut cx) }
pub fn convert_to_rot13(mut vim vc.Vim, unicode &CaseMapper, mut cx vc.Context) { manipulate_text(mut vim, .rot13, unicode, mut cx) }
pub fn convert_to_rot47(mut vim vc.Vim, unicode &CaseMapper, mut cx vc.Context) { manipulate_text(mut vim, .rot47, unicode, mut cx) }

pub fn transform_character(ch rune, target ConvertTarget, unicode &CaseMapper) []rune {
	match target {
		.lower_case { return unicode.native.get().to_lowercase(ch) }
		.upper_case { return unicode.native.get().to_uppercase(ch) }
		.opposite_case { return if unicode.native.get().is_lowercase(ch) { unicode.native.get().to_uppercase(ch) } else { unicode.native.get().to_lowercase(ch) } }
		.rot13 {
			if (ch >= `A` && ch <= `M`) || (ch >= `a` && ch <= `m`) { return [ch + 13] }
			if (ch >= `N` && ch <= `Z`) || (ch >= `n` && ch <= `z`) { return [ch - 13] }
			return [ch]
		}
		.rot47 {
			code := u32(ch)
			if code >= 33 && code <= 126 { return [rune(33 + ((code + 14) % 94))] }
			return [ch]
		}
	}
}

pub fn manipulate_text(mut vim vc.Vim, target ConvertTarget, unicode &CaseMapper, mut cx vc.Context) {
	cx.app.record_current_action()
	cx.app.store_visual_marks()
	count := u32(cx.app.take_count() or { u64(1) })
	cx.app.take_forced_motion()
	if mut editor := cx.app.update_editor() {
		mut ranges := []vc.PointRange{}
		mut cursors := []vc.PointRange{}
		snapshot := editor.snapshot()
		for selection in editor.adjusted_selections() {
			match vim.mode {
				.visual, .visual_line {
					ranges << vc.PointRange{start: selection.start, end: selection.end}
					cursors << vc.PointRange{start: selection.start, end: selection.start}
				}
				.visual_block {
					ranges << vc.PointRange{start: selection.start, end: selection.end}
					if cursors.len == 0 { cursors << vc.PointRange{start: selection.start, end: selection.start} }
				}
				.helix_normal, .helix_select {
					if selection.start == selection.end {
						// Handle empty selection by operating on single character
						start := selection.start
						end := snapshot.clip_point(vc.Point{row: start.row, column: start.column + 1}, .right)
						ranges << vc.PointRange{start: start, end: end}
						cursors << vc.PointRange{start: selection.start, end: selection.start}
					} else {
						ranges << vc.PointRange{start: selection.start, end: selection.end}
						cursors << vc.PointRange{start: selection.start, end: selection.end}
					}
				}
				.insert, .normal, .replace {
					start := selection.start
					mut end := start
					for _ in 0 .. count { end = snapshot.clip_point(vc.Point{row: end.row, column: end.column + 1}, .right) }
					ranges << vc.PointRange{start: start, end: end}
					if end.column == snapshot.line_len(end.row) && end.column > 0 { end = snapshot.clip_point(vc.Point{row: end.row, column: end.column - 1}, .left) }
					cursors << vc.PointRange{start: end, end: end}
				}
			}
		}
		editor.begin_transaction()
		for index := ranges.len - 1; index >= 0; index-- {
			range := ranges[index]
			current := editor.snapshot()
			text := current.text_for_range(range)
			mut transformed := []rune{}
			for ch in text.runes() { transformed << transform_character(ch, target, unicode) }
			editor.edit(range, transformed.string())
		}
		editor.select_ranges(cursors, .default_effects)
		editor.end_transaction()
		drop_owned(editor)
	}
	if vim.mode != .helix_normal { vim.switch_mode(.normal, true, mut cx) }
}
