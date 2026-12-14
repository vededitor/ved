// SPDX-License-Identifier: Apache-2.0
module randomizedelementtree

fn rich_randomize_measured(mut rich RichLayout, mut rng OwnedRng) {
	rich.list_version += 1
	color := random_color(mut rng)
	choice := random_i32(mut rng, 0, 6)
	mut measured := MeasuredContent{ color: color }
	match choice {
		0, 1 {
			measured.kind = if choice == 0 { .keyed_leaf } else { .unkeyed_leaf }
			measured.width = random_f32(mut rng, 12, 96)
			measured.height = random_f32(mut rng, 10, 48)
		}
		2 {
			measured.kind = .uniform_list
			measured.item_count = random_usize_inclusive(mut rng, 0, 6)
			measured.item_width = random_f32(mut rng, 24, 80)
			measured.item_height = random_f32(mut rng, 10, 24)
			measured.scroll_offset = if random_bool(mut rng, 0.5) {
				random_f32(mut rng, 0, 48)
			} else {
				0
			}
		}
		3 {
			measured.kind = .list
			measured.item_count = random_usize_inclusive(mut rng, 0, 6)
			measured.scroll_index = if measured.item_count > 0 && random_bool(mut rng, 0.5) {
				random_usize(mut rng, 0, measured.item_count)
			} else {
				0
			}
			measured.item_width = random_f32(mut rng, 24, 80)
			measured.item_height = random_f32(mut rng, 10, 24)
		}
		else { measured = MeasuredContent{} }
	}
	rich.measured = measured
}

fn rich_mutate_measured(mut rich RichLayout, mut rng OwnedRng) {
	if random_bool(mut rng, 0.25) || rich.measured.kind == .none {
		rich_randomize_measured(mut rich, mut rng)
		return
	}
	match rich.measured.kind {
		.none {}
		.keyed_leaf, .unkeyed_leaf {
			match random_i32(mut rng, 0, 3) {
				0 { rich.measured.width = random_f32(mut rng, 12, 96) }
				1 { rich.measured.height = random_f32(mut rng, 10, 48) }
				else { rich.measured.color = random_color(mut rng) }
			}
		}
		.uniform_list {
			match random_i32(mut rng, 0, 5) {
				0 { rich.measured.item_count = random_usize_inclusive(mut rng, 0, 6) }
				1 { rich.measured.item_width = random_f32(mut rng, 24, 80) }
				2 { rich.measured.item_height = random_f32(mut rng, 10, 24) }
				3 {
					rich.measured.scroll_offset = random_f32(mut rng, 0, 48)
					rich.list_version += 1
				}
				else { rich.measured.color = random_color(mut rng) }
			}
		}
		.list {
			match random_i32(mut rng, 0, 5) {
				0 {
					rich.measured.item_count = random_usize_inclusive(mut rng, 0, 6)
					rich.measured.scroll_index = imin(rich.measured.scroll_index, imax(0, rich.measured.item_count - 1))
					rich.list_version += 1
				}
				1 {
					rich.measured.item_width = random_f32(mut rng, 24, 80)
					rich.list_version += 1
				}
				2 {
					rich.measured.item_height = random_f32(mut rng, 10, 24)
					rich.list_version += 1
				}
				3 {
					rich.measured.scroll_index = if rich.measured.item_count > 0 {
						random_usize(mut rng, 0, rich.measured.item_count)
					} else {
						0
					}
					rich.list_version += 1
				}
				else { rich.measured.color = random_color(mut rng) }
			}
		}
	}
}

fn rich_mutate_popup(mut rich RichLayout, mut rng OwnedRng) {
	if popup := rich.popup {
		if random_bool(mut rng, 0.75) {
			mut changed := popup
			popup_mutate(mut changed, mut rng)
			rich.popup = changed
		} else {
			rich.popup = none
		}
	} else {
		rich.popup = popup_random(mut rng)
	}
}

fn imin(a int, b int) int { return if a < b { a } else { b } }

fn imax(a int, b int) int { return if a > b { a } else { b } }

fn fmin(a f32, b f32) f32 { return if a < b { a } else { b } }
