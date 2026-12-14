// SPDX-License-Identifier: GPL-3.0-or-later
module editorlspext

import sync.arc
import time

// Explicit dependency placeholders for the editor, project, task resolver and
// UI2 task executor. A real host implements the same typed methods and retains
// each entity until the synchronous call or suspended operation completes.
pub struct MissingHost {}

pub fn (_ MissingHost) anchor_to_buffer_anchor(_ Anchor) ?Anchor { return none }
pub fn (_ MissingHost) buffer_for_id(_ u64) ?arc.Arc[Buffer] { return none }
pub fn (_ MissingHost) language_at(_ &Buffer, _ Anchor) ?arc.Arc[Language] { return none }
pub fn (_ MissingHost) language_server_id(_ &Buffer, _ &string) ?u64 { return none }
pub fn (_ MissingHost) worktree_root(_ &Buffer) ?string { return none }
pub fn (_ MissingHost) buffer_environment(_ &Buffer, _ u64) ?map[string]string { return none }
pub fn (_ MissingHost) now_millis() u64 { return u64(time.sys_mono_now() / 1_000_000) }
pub fn (_ MissingHost) source_id_base(_ &TaskSourceKind) string { return ''.to_owned() }
pub fn (_ MissingHost) request_runnables(_ arc.Arc[Buffer], _ u64, _ ?Anchor, _ u64) ![]Runnable {
	return error('Project::request_lsp(GetLspRunnables) adapter is not connected')
}
pub fn (_ MissingHost) resolve_task(_ &string, _ &string, _ &TaskContext) ?ResolvedTask { return none }
pub fn (_ MissingHost) log_timeout() {}
pub fn (_ MissingHost) log_request_error(_ string) {}

// This concrete entry instantiates every generic production operation even
// when the native UI2/editor host has not been linked yet.
pub fn placeholder_tasks(sources &[]TaskSource) []TaskGroup {
	mut host := MissingHost{}
	return lsp_tasks(sources, ?Anchor(none), mut host)
}

pub fn placeholder_find(editor &EditorSelection, name string) ?ServerMatch {
	mut host := MissingHost{}
	return find_specific_language_server_in_selection(editor, mut host, fn (_ &Language) bool {
		return true
	}, name)
}
