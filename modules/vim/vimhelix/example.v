// SPDX-License-Identifier: GPL-3.0-or-later
module vimhelix

import modules.vim.vimmotion as motion

pub fn example_summary() string {
	mut vim := new_vim(new_editor('αlpha beta gamma'.to_owned(), [Selection{}], motion.SnapshotOptions{ clip_at_line_ends: false }), Host{}, SearchAdapter{})
	helix_normal_motion(mut vim, motion.Motion{ kind: .next_word_start }, none)
	candidates := collect_jump_candidates(&vim.editor.snapshot, 0, vim.editor.snapshot.text.len, &HelixJumpSkipData{})
	ordered := order_jump_candidates(candidates, vim.editor.snapshot.to_offset(selection_head(&vim.editor.selections[0]), .left))
	label := jump_label_for_index(1)
	return 'vimhelix: selected ${vim.editor.selections[0].end.column} UTF-8 bytes; ${ordered.len} jump targets; second label ${label[0]}${label[1]}'
}
