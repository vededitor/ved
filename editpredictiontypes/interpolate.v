// SPDX-License-Identifier: GPL-3.0-or-later
module editpredictiontypes

pub struct UserEdit implements Copy { pub: old OffsetRange new_ OffsetRange }

// The text module supplies anchor resolution and version history. All edit
// matching/interpolation remains source-local below; the adapter only reads
// immutable snapshots, exactly like the original BufferSnapshot methods.
pub interface SnapshotReader {
	version() u64
	anchor_offset(anchor Anchor) uint
	edits_since(version u64) []UserEdit
	text_for_range(range OffsetRange) string
	anchor_after(offset uint) Anchor
}

// Returns edits updated based on user edits since the old snapshot. None is returned if any user
// edit is not a prefix of a predicted insertion.
struct PlannedEdit implements Copy {
	model_index int
	suffix_start int = -1
	anchor Anchor
}
struct InterpolationPlan { valid bool edits []PlannedEdit }

// This owning vector runs every element destructor on scope exit. The latest
// compiler does not yet recursively drop an unwrapped optional []T result.
pub struct PredictedEdits implements Owned, Drop {
pub mut:
	items []PredictedEdit
}
pub fn (mut edits PredictedEdits) drop() { edits.items.clear() }
pub fn interpolate_edits(old_snapshot &SnapshotReader, new_snapshot &SnapshotReader, current_edits &[]PredictedEdit) ?PredictedEdits {
	plan := plan_interpolation(old_snapshot, new_snapshot, current_edits)
	if !plan.valid { return none }
	return PredictedEdits{items: materialize_interpolation(&plan, current_edits)}
}
fn materialize_interpolation(plan &InterpolationPlan, current_edits &[]PredictedEdit) []PredictedEdit {
	mut result := []PredictedEdit{}
	for edit in plan.edits {
		if edit.suffix_start >= 0 {
			text := (*current_edits)[edit.model_index].new_text.value.get()
			result << PredictedEdit{range: AnchorRange{edit.anchor, edit.anchor}, new_text: new_shared_text((*text)[edit.suffix_start..].clone())}
		} else { result << (*current_edits)[edit.model_index].clone() }
	}
	return result
}
fn plan_interpolation(old_snapshot &SnapshotReader, new_snapshot &SnapshotReader, current_edits &[]PredictedEdit) InterpolationPlan {
	mut edits := []PlannedEdit{}
	mut model_index := 0
	mut valid := true
	for user_edit in new_snapshot.edits_since(old_snapshot.version()) {
		mut matched := false
		for model_index < current_edits.len {
			model_range := (*current_edits)[model_index].range
			if old_snapshot.anchor_offset(model_range.end) < user_edit.old.start {
				edits << PlannedEdit{model_index: model_index}
				model_index++
			} else { break }
		}
		if model_index < current_edits.len {
			model_range := (*current_edits)[model_index].range
			model_offsets := OffsetRange{old_snapshot.anchor_offset(model_range.start), old_snapshot.anchor_offset(model_range.end)}
			if user_edit.old == model_offsets {
				user_new_text := new_snapshot.text_for_range(user_edit.new_)
				model_new_text := (*current_edits)[model_index].new_text.value.get()
				if model_new_text.starts_with(user_new_text) {
					if user_new_text.len < model_new_text.len {
						anchor := old_snapshot.anchor_after(user_edit.old.end)
						edits << PlannedEdit{model_index: model_index, suffix_start: user_new_text.len, anchor: anchor}
					}
					model_index++
					matched = true
				}
			}
		}
		if !matched { valid = false; break }
	}
	if valid {
		for model_index < current_edits.len { edits << PlannedEdit{model_index: model_index}; model_index++ }
	}
	return InterpolationPlan{valid: valid, edits: edits}
}
