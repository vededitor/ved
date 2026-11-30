// SPDX-License-Identifier: Apache-2.0
module gpuilist

pub fn example_summary() string {
	state := new_state(8, .top, 40)
	apply_uniform_item_height(&state, 20)
	scroll_to(&state, ListOffset{ item_ix: 2 })
	splice(&state, IndexRange{ end: 1 }, 3)
	apply_uniform_item_height(&state, 20)
	scroll_by(&state, 15)
	before := logical_scroll_top(&state)
	set_follow_mode(&state, .tail)
	return 'gpuilist: ${item_count(&state)} items; splice-preserved anchor ${before.item_ix}+${before.offset_in_item}px; tail=${is_following_tail(&state)}'
}
