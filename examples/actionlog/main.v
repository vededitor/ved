// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.text.actionlog

fn main() {
	old_text := 'first\noriginal\nlast\n'.to_owned()
	current := 'FIRST\nagent\nlast\n'.to_owned()
	pending := [actionlog.RowEdit{ old: actionlog.RowRange{1, 2}, new: actionlog.RowRange{1, 2} }]
	user_edits := [actionlog.RowEdit{ old: actionlog.RowRange{0, 1}, new: actionlog.RowRange{0, 1} }]
	rebased := actionlog.apply_non_conflicting_edits(&pending, user_edits, old_text, &current)
	assert rebased.changed
	assert rebased.text == 'FIRST\noriginal\nlast\n'
	println('Independent user edit retained; agent hunk still awaits review.')
}
