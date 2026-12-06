module vimchange

pub fn (mut vim Vim) change_motion(motion Motion, times ?u64, forced_motion bool, mut cx Context) {
	// Some motions ignore failure when switching to normal mode
	mut motion_kind := ?MotionKind(none)
	if motion.kind in [.left, .right, .end_of_line, .wrapping_left, .start_of_line] { motion_kind = .exclusive }
	if mut editor := cx.app.update_editor() {
		details := editor.text_layout_details()
		editor.begin_transaction()
		// We are swapping to insert mode anyway. Just set the line end clipping behavior now
		editor.set_clip_at_line_ends(false)
		snapshot := editor.snapshot()
		mut selections := editor.selections()
		for mut selection in selections {
			mut kind := ?MotionKind(none)
			if motion.kind in [.next_word_start, .next_subword_start] {
				kind = expand_changed_word_selection(&snapshot, mut selection, times, motion.ignore_punctuation, &details, motion.kind == .next_subword_start, motion.kind != .next_word_start, &cx.motions)
			} else {
				kind = cx.motions.expand_selection(&motion, &snapshot, mut selection, times, &details, forced_motion)
				if motion.kind in [.current_line, .down, .up] {
					mut offset := snapshot.to_offset(selection.start, .left)
					classifier := snapshot.char_classifier_at(snapshot.to_point(selection.start))
					for entry in snapshot.chars_at(offset) {
						if entry.ch == `\n` || !classifier.is_whitespace(entry.ch) { break }
						offset = entry.offset + rune_byte_len(entry.ch)
					}
					selection.start = snapshot.offset_to_display(offset)
				}
			}
			if found := kind { if motion_kind == none { motion_kind = found } }
		}
		editor.change_selections(selections, .default_effects)
		if kind := motion_kind {
			editor.copy_selections_content(kind)
			editor.delete_selections_with_linked_edits()
			editor.refresh_edit_prediction(true, false, .buffer_edit)
		}
		editor.end_transaction()
		drop_owned(editor)
	}
	vim.switch_mode(if motion_kind != none { .insert } else { .normal }, false, mut cx)
}

pub fn (mut vim Vim) change_object(object Object, around bool, times ?u64, mut cx Context) {
	mut objects_found := false
	if mut editor := cx.app.update_editor() {
		// We are swapping to insert mode anyway. Just set the line end clipping behavior now
		editor.set_clip_at_line_ends(false)
		editor.begin_transaction()
		snapshot := editor.snapshot()
		mut selections := editor.selections()
		for mut selection in selections {
			found := cx.objects.expand_selection(&object, &snapshot, mut selection, around, times)
			objects_found = objects_found || found
		}
		editor.change_selections(selections, .default_effects)
		if objects_found {
			kind := if cx.objects.target_visual_mode(&object, vim.mode, around) == .visual_line { MotionKind.linewise } else { MotionKind.exclusive }
			editor.copy_selections_content(kind)
			editor.delete_selections_with_linked_edits()
			editor.refresh_edit_prediction(true, false, .buffer_edit)
		}
		editor.end_transaction()
		drop_owned(editor)
	}
	vim.switch_mode(if objects_found { .insert } else { .normal }, false, mut cx)
}

// From the docs https://vimdoc.sourceforge.net/htmldoc/motion.html
// Special case: "cw" and "cW" are treated like "ce" and "cE" if the cursor is
// on a non-blank.  This is because "cw" is interpreted as change-word, and a
// word does not include the following white space.  {Vi: "cw" when on a blank
// followed by other blanks changes only the first blank; this is probably a
// bug, because "dw" deletes all the blanks}
pub fn expand_changed_word_selection(snapshot &Snapshot, mut selection Selection, times ?u64, ignore_punctuation bool, details &TextLayoutDetails, use_subword bool, always_advance bool, motions &MotionService) ?MotionKind {
	classifier := snapshot.char_classifier_at(snapshot.to_point(selection.start))
	chars := snapshot.chars_at(snapshot.to_offset(selection.head(), .left))
	is_in_word := chars.len > 0 && !classifier.is_whitespace(chars[0].ch)
	if is_in_word {
		next_chars := snapshot.chars_at(snapshot.to_offset(motions.next_char(snapshot, selection.end, false), .left))
		if next_chars.len > 0 && next_chars[0].ch != ` ` {
			selection.end = advance_end(snapshot, selection.end, ignore_punctuation, 1, use_subword, always_advance, motions)
		}
		if count := times {
			if count > 1 { selection.end = advance_end(snapshot, selection.end, ignore_punctuation, count - 1, use_subword, true, motions) }
		}
		selection.end = motions.next_char(snapshot, selection.end, false)
		return .inclusive
	}
	motion := Motion{kind: if use_subword { .next_subword_start } else { .next_word_start }, ignore_punctuation: ignore_punctuation}
	return motions.expand_selection(&motion, snapshot, mut selection, times, details, false)
}

fn advance_end(snapshot &Snapshot, point DisplayPoint, ignore_punctuation bool, times u64, use_subword bool, always_advance bool, motions &MotionService) DisplayPoint {
	if use_subword { return motions.next_subword_end(snapshot, point, ignore_punctuation, times, false) }
	return motions.next_word_end(snapshot, point, ignore_punctuation, times, false, always_advance)
}
