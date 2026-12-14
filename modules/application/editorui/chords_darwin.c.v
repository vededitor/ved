// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.platform.native.editorplatform
import time

// Zed's macOS keymap binds two-keystroke sequences after Cmd+K. GPUI holds
// the first keystroke for up to a second. A second keystroke that ends a
// binding runs it; any other dispatches on its own, and the lone Cmd+K,
// which nothing binds, is dropped.
const chord_timeout_ns = i64(time.second)

// chord_key handles Cmd+K and the keystroke after it, reporting whether it
// took the key. The bindings work from the editor, as Zed's Editor, Pane
// and Workspace contexts do there.
fn (mut editor Editor) chord_key(key u64, modifiers u32) !bool {
	if editor.prompt != .none || editor.project.focused { 
		editor.pending_chord_at = 0
		return false
	}
	now := time.sys_mono_now()
	if editor.pending_chord_at != 0 {
		started := editor.pending_chord_at
		editor.pending_chord_at = 0
		if now - started <= chord_timeout_ns {
			if command := cmd_k_binding(key, modifiers) {
				editor.run_command(command)!
				return true
			}
		}
		return false
	}
	if key == `k` && modifiers == editorplatform.mod_super {
		editor.pending_chord_at = now
		return true
	}
	return false
}

// cmd_k_binding is the command a keystroke after Cmd+K runs, from Zed's
// default macOS keymap, for the commands zed.v has.
fn cmd_k_binding(key u64, modifiers u32) ?EditorCommand {
	cmd := editorplatform.mod_super
	return match true {
		modifiers == 0 && key == `e` { EditorCommand.close_tabs_to_left }
		modifiers == 0 && key == `t` { .close_tabs_to_right }
		modifiers == 0 && key == `u` { .close_clean_tabs }
		modifiers == 0 && key == `w` { .close_all_tabs }
		modifiers == 0 && key == `z` { .toggle_wrap }
		modifiers == 0 && key == `r` { .reveal_in_finder }
		modifiers == 0 && key == `p` { .copy_path }
		modifiers == 0 && key == `m` { .select_language }
		modifiers == cmd && key == `l` { .toggle_fold }
		modifiers == cmd && key == `j` { .unfold_all }
		modifiers == cmd && key == `0` { .fold_all }
		modifiers == cmd && key >= `1` && key <= `9` { unsafe { EditorCommand(int(EditorCommand.fold_at_level_1) + int(key - `1`)) } }
		modifiers == cmd && key == `/` { .toggle_block_comment }
		modifiers == cmd && key == `[` { .fold_recursive }
		(modifiers == 0 || modifiers == cmd) && key == `q` { .rewrap }
		modifiers == cmd && key == `]` { .unfold_recursive }
		modifiers == cmd && key == `d` { .select_next_replacing_newest }
		else { none }
	}
}
