// Zed crates/util/src/disambiguate.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1104.
module disambiguatedetails

// Computes the minimum detail level needed for each item so that no two items
// share the same description. Items whose descriptions are unique at level 0
// stay at 0; items that collide get their detail level incremented until either
// the collision is resolved or increasing the level no longer changes the
// description (preventing infinite loops for truly identical items).
//
// The get_description closure must return a sequence that eventually reaches
// a "fixed point" where increasing detail no longer changes the output. If
// an item reaches its fixed point, it is assumed it will no longer change and
// will no longer be checked for collisions.
// V's equality comparison replaces the Rust HashMap key bound; items are borrowed,
// descriptions are moved into the local array, and detail storage is returned.
pub fn compute_disambiguation_details[T,D](items &[]T, get_description fn (&T, usize) D, equals fn (&D, &D) bool) []usize {
	mut details := []usize{len: items.len}
	mut descriptions := []D{cap: items.len}
	for i in 0 .. items.len {
		descriptions << get_description(&(*items)[i], 0)
	}
	for {
		mut active := []bool{len: items.len}
		for i in 0 .. items.len {
			if details[i] > 0 {
				new_description := get_description(&(*items)[i], details[i])
				if equals(&new_description, &descriptions[i]) { continue }
				descriptions[i] = new_description
			}
			active[i] = true
		}
		mut collisions := []bool{len: items.len}
		for i in 0 .. items.len {
			if !active[i] { continue }
			for j in i + 1 .. items.len {
				if active[j] && equals(&descriptions[i], &descriptions[j]) {
					collisions[i] = true
					collisions[j] = true
				}
			}
		}
		mut any_collisions := false
		for i, collision in collisions {
			if collision {
				any_collisions = true
				details[i]++
			}
		}
		if !any_collisions { break }
	}
	return details
}
