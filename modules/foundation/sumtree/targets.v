module sumtree

import sync.arc

struct TargetState[C, D, E] implements Owned {
	value   E
	compare fn (&E, &D, &C) int @[required]
}

// Rust's arbitrary SeekTarget implementation is an explicitly owned state plus
// a typed static callback. Keeping captured owners out of a function-pointer
// field lets the concrete ArcSlot destructor release them deterministically.
pub fn new_seek_target[C, D, E](value E, compare fn (&E, &D, &C) int) SeekTarget[C, D] {
	box := &ArcBox[TargetState[C, D, E]]{ value: arc.new(TargetState[C, D, E]{ value: value, compare: compare }) }
	return SeekTarget[C, D]{ slot: ArcSlot{ pointer: box, release: release_arc[TargetState[C, D, E]] }, compare: compare_target_state[C, D, E] }
}

fn compare_target_state[C, D, E](pointer voidptr, position &D, cx &C) int {
	box := unsafe { &ArcBox[TargetState[C,D,E]](pointer) }
	state := box.value.get()
	return state.compare(&state.value, position, cx)
}
