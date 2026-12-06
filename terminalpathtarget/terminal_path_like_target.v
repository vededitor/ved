// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/terminal_view/src/terminal_path_like_target.rs.
module terminalpathtarget

import sync.arc

pub fn hover_path_like_target(workspace &arc.Weak[Workspace], hovered_word HoveredWord, path_like_target &PathLikeTarget, cx &Context) HoverTask {
	return possible_hover_target(workspace, hovered_word, path_like_target, cx)
}

pub fn possible_hover_target(workspace &arc.Weak[Workspace], hovered_word HoveredWord, path_like_target &PathLikeTarget, cx &Context) HoverTask {
	file_to_open_task := cx.services.get().host().resolve_open_target(ResolveRequest{
		workspace: workspace.clone()
		matching:  .heuristic
		path:      path_like_target.clone()
	})
	return cx.services.get().host().spawn_hover(HoverWork{
		terminal:   cx.terminal.clone()
		word:       hovered_word
		resolution: file_to_open_task
	})
}

pub fn open_path_like_target(workspace &arc.Weak[Workspace], terminal_view &TerminalView, path_like_target &PathLikeTarget, window &Window, cx &Context) {
	task := possibly_open_target(workspace, terminal_view, path_like_target, window, cx)
	cx.services.get().host().detach_and_log_err(task)
}

pub fn possibly_open_target(workspace &arc.Weak[Workspace], terminal_view &TerminalView, path_like_target &PathLikeTarget, window &Window, cx &Context) OpenTask {
	if !terminal_view.has_hover() { return ready_open_task() }
	return cx.services.get().host().spawn_open(window, OpenWork{
		workspace: workspace.clone()
		terminal:  cx.terminal.clone()
		services:  cx.services.clone()
		path:      path_like_target.clone()
	})
}
