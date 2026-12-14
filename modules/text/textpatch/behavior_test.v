module textpatch

fn edit(a int, b int, c int, d int) Edit[int] {
	return Edit[int]{Range[int]{a, b}, Range[int]{c, d}}
}

fn check_compose(old []Edit[int], newer []Edit[int], expected []Edit[int]) {
	patch := new[int](old, compare_int)
	ops := integer_arithmetic()
	composed := patch.compose[int, int](newer, &ops)
	assert composed.edits[int]() == expected
}

fn test_source_disjoint_compositions() {
	check_compose([edit(1, 3, 1, 4)], [edit(0, 0, 0, 4)], [edit(0, 0, 0, 4), edit(1, 3, 5, 8)])
	check_compose([edit(1, 3, 1, 4)], [edit(5, 9, 5, 7)], [edit(1, 3, 1, 4), edit(4, 8, 5, 7)])
}

fn test_source_overlapping_compositions() {
	check_compose([edit(1, 3, 1, 4)], [edit(3, 5, 3, 6)], [edit(1, 4, 1, 6)])
	check_compose([edit(1, 3, 1, 4), edit(8, 12, 9, 11)], [edit(0, 0, 0, 4), edit(3, 10, 7, 9)], [
		edit(0, 0, 0, 4),
		edit(1, 12, 5, 10),
	])
}

fn test_source_multiple_overlaps_and_touching_boundaries() {
	check_compose([edit(0, 0, 0, 3)], [edit(0, 0, 0, 1), edit(1, 2, 2, 2)], [edit(0, 0, 0, 3)])
	check_compose([edit(2, 3, 2, 4)], [edit(0, 2, 0, 1), edit(3, 3, 2, 5)], [edit(0, 3, 0, 6)])
	check_compose([edit(0, 0, 0, 2)], [edit(0, 0, 0, 2), edit(2, 5, 4, 4)], [edit(0, 3, 0, 4)])
	check_compose([edit(2, 3, 2, 4), edit(7, 7, 8, 11)], [edit(2, 3, 2, 2), edit(4, 4, 3, 4)], [
		edit(2, 3, 2, 4),
		edit(7, 7, 8, 11),
	])
}

fn test_old_to_new_and_inclusive_touch() {
	patch := new[int]([edit(2, 4, 2, 4), edit(7, 8, 7, 11)], compare_int)
	ops := integer_arithmetic()
	for old, expected in [0, 1, 2, 2, 4, 5, 6, 7, 11, 12] {
		assert patch.old_to_new[int, int](old, &ops) == expected
	}
	assert patch.edit_for_old_position[int, int](1, &ops) == edit(1, 1, 1, 1)
	assert patch.edit_for_old_position[int, int](4, &ops) == edit(2, 4, 2, 4)
	assert patch.edit_for_old_position[int, int](8, &ops) == edit(7, 8, 7, 11)
	assert patch.edit_for_old_position[int, int](9, &ops) == edit(9, 9, 12, 12)
}

fn keep_and_extend(mut value Edit[int]) bool {
	value.new.end++
	return value.old.start != 7
}

fn test_push_empty_merge_invert_retain_iterators() {
	mut patch := empty[int](compare_int)
	assert patch.is_empty[int]()
	patch.push(edit(1, 1, 1, 1))
	assert patch.is_empty[int]()
	patch.push_maybe_empty(edit(1, 1, 1, 1))
	patch.push(edit(1, 3, 1, 4))
	patch.push(edit(7, 8, 8, 9))
	assert patch.edits[int]() == [edit(1, 3, 1, 4), edit(7, 8, 8, 9)]
	patch.retain_mut(keep_and_extend)
	assert patch.edits[int]() == [edit(1, 3, 1, 5)]
	patch.invert[int]()
	assert patch.iter_mut[int]() == [edit(1, 5, 1, 3)]
	assert patch.iter[int]() == [edit(1, 5, 1, 3)]
	owned := into_iter[int](patch.clone[int]())
	assert owned == [edit(1, 5, 1, 3)]
	inner := into_inner[int](patch.clone[int]())
	assert inner == owned
	patch.clear[int]()
	assert patch.is_empty[int]()
}

fn apply_edits(original &[]u8, edits &[]Edit[int], new_text &[]u8) []u8 {
	mut output := []u8{}
	mut previous := 0
	for value in edits {
		output << original[previous..value.old.start]
		output << new_text[value.new.start..value.new.end]
		previous = value.old.end
	}
	output << original[previous..]
	return output
}

struct Rng {
mut:
	state u64
}

fn next_random(mut rng Rng, bound int) int {
	rng.state = rng.state * u64(6364136223846793005) + 1
	return int((rng.state >> 32) % u64(bound))
}

fn test_composition_matches_sequential_edits_property() {
	ops := integer_arithmetic()
	mut rng := Rng{91}
	for _ in 0 .. 120 {
		original := []u8{len: 20, init: u8(index + 97)}
		mut current := original.clone()
		mut combined := empty[int](compare_int)
		for generation in 0 .. 18 {
			start := next_random(mut rng, current.len + 1)
			end := start + next_random(mut rng, current.len - start + 1)
			length := next_random(mut rng, 5)
			mut next := current[..start].clone()
			next << []u8{len: length, init: u8(65 + generation)}
			next << current[end..]
			new_edit := edit(start, end, start, start + length)
			combined = combined.compose[int, int]([new_edit], &ops)
			current = next.clone()
			changes := combined.edits[int]()
			actual := apply_edits(&original, &changes, &current)
			assert actual == current
		}
	}
}

struct Position {
	value int
}

struct Delta {
	amount int
}

fn position_compare(a Position, b Position) int { return compare_int(a.value, b.value) }

fn delta_compare(a Delta, b Delta) int { return compare_int(a.amount, b.amount) }

fn position_add(a Position, b Delta) Position { return Position{a.value + b.amount} }

fn position_sub(a Position, b Position) Delta { return Delta{a.value - b.value} }

fn test_distinct_coordinate_and_delta_types() {
	ops := Arithmetic[Position, Delta]{ zero: Position{}, add: position_add, sub: position_sub, compare_delta: delta_compare }
	patch := new[Position]([Edit[Position]{Range[Position]{Position{2}, Position{4}}, Range[Position]{Position{2}, Position{7}}}], position_compare)
	assert patch.old_to_new[Position, Delta](Position{5}, &ops).value == 8
	result := patch.compose[Position, Delta]([]Edit[Position]{}, &ops)
	assert result.edits[Position]() == patch.edits[Position]()
}
