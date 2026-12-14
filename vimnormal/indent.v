// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/vim/src/indent.rs.
module vimnormal

pub fn register_indent(mut vim Vim) ! {
	vim.call(Command{
		kind: .register_actions
		actions: [
			/// Increases indentation of selected lines.
			Action.indent,
			/// Decreases indentation of selected lines.
			.outdent,
			/// Automatically adjusts indentation based on syntax.
			.auto_indent,
		]
	})!
}

fn (mut vim Vim) indent_action(dir IndentDirection) ! {
	vim.call(Command{ kind: .record_current_action })!
	count := (vim.count()!).value or { u64(1) }
	vim.forced()!
	vim.call(Command{ kind: .store_visual_marks })!
	vim.indent_transaction(Command{ kind: .indent_selection, indent: dir }, count)!
	if vim.state.mode.is_visual() { vim.switch_mode(.normal, true)! }
}

pub fn (mut vim Vim) indent_motion(motion Motion, times ?u64, forced_motion bool, dir IndentDirection) ! {
	vim.indent_transaction(Command{
		indent: dir
		kind: .expand_indent_motion
		motion: motion
		count: times
		forced_motion: forced_motion
		effects: SelectionEffects{ no_scroll: true }
	}, 1)!
}

pub fn (mut vim Vim) indent_object(object Object, around bool, dir IndentDirection, times ?u64) ! {
	vim.indent_transaction(Command{
		indent: dir
		kind: .expand_indent_object
		object: object
		around: around
		count: times
		effects: SelectionEffects{ no_scroll: true }
	}, 1)!
}

// Operators count the extent of the selection. Direct actions repeat the edit.
fn (mut vim Vim) indent_transaction(target Command, repeats u64) ! {
	if target.kind != .indent_selection {
		vim.call(Command{ kind: .stop_recording })!
	}
	tx := vim.call(Command{ kind: .begin_transaction })!
	end := Command{ kind: .end_transaction, transaction: tx.transaction }
	vim.indent_selections(&target, repeats) or {
		vim.call(end)!
		return err
	}
	vim.call(end)!
}

fn (mut vim Vim) indent_selections(target &Command, repeats u64) ! {
	dir := target.indent
	operator := target.kind != .indent_selection
	positions := vim.selection_anchors(operator)!
	if operator {
		vim.editor.command(vim.editor.resource.get(), mut vim.state, target)!
	}
	for _ in 0 .. repeats {
		vim.call(Command{ kind: .indent_selection, indent: dir })!
	}
	if operator || dir == .auto || !(vim.call(Command{ kind: .helix_enabled })!).flag {
		vim.restore_cursors(positions, SelectionEffects{ no_scroll: operator })!
	}
}
