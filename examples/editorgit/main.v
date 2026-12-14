// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.editor.editorgit

fn main() {
	println(editorgit.example_summary())
	status := editorgit.HunkStatus{ secondary: .no_secondary }
	assert editorgit.render_hunk_as_staged(status)
	comment := editorgit.stored_review_comment_new(0, 'Review the selected hunk', editorgit.AnchorRange{})
	assert !comment.is_editing
}
