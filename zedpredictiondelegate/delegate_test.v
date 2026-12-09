// vtest vflags: -ownership
module zedpredictiondelegate

import sync.arc

fn test_closest_range_uses_endpoint_distance_and_stops_at_gaps() {
	rows := [RowRange{start: 1, end: 1}, RowRange{start: 5, end: 6}, RowRange{start: 7, end: 7}, RowRange{start: 8, end: 8}]
	starts := [u32(1), 5, 7, 8]
	window := closest_edit_window(&rows, &starts, 6)?
	assert window == EditWindow{start: 1, end: 3}
	// The final range is adjacent to its neighbour, but two rows from the chosen
	// range; the source does not chain adjacency through that neighbour.
	tie_rows := [RowRange{start: 3, end: 3}, RowRange{start: 7, end: 7}]
	tie_starts := [u32(3), 7]
	assert closest_edit_window(&tie_rows, &tie_starts, 5)? == EditWindow{start: 0, end: 1}
	assert closest_edit_window(&[]RowRange{}, &[]u32{}, 0) == none
}

fn expired_entity() arc.Weak[EntityIdentity] {
	entity := new_entity(42)
	copy := entity.clone()
	assert copy.id() == 42
	return entity.downgrade()
}

fn test_entity_clones_share_real_lifetime() {
	weak := expired_entity()
	assert weak.upgrade() == none
	assert name() == 'zed-predict'
	assert show_predictions_in_menu() && show_tab_accept_marker()
	edit := new_edit(EditRange{start: Anchor{id: 1}, end: Anchor{id: 2}}, 'owned edit'.to_owned())
	copy := edit.clone()
	assert arc.ptr_eq(&edit.replacement, &copy.replacement)
	assert *copy.replacement.get() == 'owned edit'
}

fn native_preview_clone(counter arc.Atomic[int]) EditPreview {
	release := fn [counter] (_ u64) { counter.add(1) }
	entity := new_native_entity(99, release)
	original := EditPreview{owners: [entity], text: 'owned preview'.to_owned()}
	return original.clone()
}

fn cloned_native_suggestion(counter arc.Atomic[int]) Suggestion {
	original := EditPrediction{kind: .local, edit_previews: [native_preview_clone(counter)]}
	copy := original.clone()
	return Suggestion{predictions: [copy]}
}

fn borrow_cloned_native_suggestion(counter arc.Atomic[int]) arc.Weak[EntityIdentity] {
	suggestion := cloned_native_suggestion(counter.clone())
	assert counter.load() == 0
	prediction := &suggestion.predictions[0]
	preview := &prediction.edit_previews[0]
	assert preview.owners[0].id() == 99
	weak := preview.owners[0].downgrade()
	strong := weak.upgrade() or { panic('native preview was released before its suggestion') }
	assert strong.strong_count() == 2
	return weak
}

fn test_native_preview_clones_keep_one_lease_until_suggestion_drop() {
	counter := arc.new_atomic(0)
	weak := borrow_cloned_native_suggestion(counter.clone())
	assert counter.load() == 1
	assert weak.upgrade() == none
}
