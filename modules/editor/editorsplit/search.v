// SPDX-License-Identifier: GPL-3.0-or-later
module editorsplit

import modules.text.multibuffer
import sync.arc

pub fn (editor &SplittableEditor) search_token() SearchToken { return SearchToken{value: u64(editor.focused_side())} }

pub fn (editor &'a SplittableEditor) editor_for_token['a](token SearchToken) EditorRef['a] {
	if token.value == u64(SplitSide.left) { return editor.lhs_editor() }
	return editor.rhs_editor()
}

fn (editor &SplittableEditor) handle_for_token(token SearchToken) ?&NativeHandle {
	if token.value == u64(SplitSide.left) {
		if editor.lhs.len == 0 { return none }
		return &editor.lhs[0].editor
	}
	return &editor.rhs
}

pub fn (editor &SplittableEditor) clear_matches() ! {
	editor.host.command(&editor.rhs, HostCall{kind: .clear_matches})!
	if editor.lhs.len > 0 { editor.host.command(&editor.lhs[0].editor, HostCall{kind: .clear_matches})! }
}

pub fn (editor &SplittableEditor) update_matches(matches &[]multibuffer.AnchorRange, active ?int, token SearchToken) ! {
	target := editor.handle_for_token(token) or { return }
	editor.host.command(target, HostCall{kind: .update_matches, matches: matches.clone(), active_index: active, search_token: token})!
}

pub fn (mut editor SplittableEditor) search_bar_visibility_changed(visible bool) ! {
	if visible {
		side := editor.focused_side()
		editor.searched_side = side
		match side {
			.left { editor.host.command(&editor.rhs, HostCall{kind: .clear_matches})! }
			.right { if editor.lhs.len > 0 { editor.host.command(&editor.lhs[0].editor, HostCall{kind: .clear_matches})! } }
		}
	} else { editor.searched_side = none }
}

pub fn (editor &SplittableEditor) query_suggestion(seed ?SeedQuery) !string {
	return editor.host.request(editor.focused_handle(), HostCall{kind: .query_suggestion, seed_query: seed}, .text)!.text
}

pub fn (editor &SplittableEditor) activate_match(index int, matches &[]multibuffer.AnchorRange, token SearchToken) ! {
	target := editor.handle_for_token(token) or { return }
	editor.host.command(target, HostCall{kind: .activate_match, integer: index, matches: matches.clone(), search_token: token})!
}

pub fn (editor &SplittableEditor) select_matches(matches &[]multibuffer.AnchorRange, token SearchToken) ! {
	target := editor.handle_for_token(token) or { return }
	editor.host.command(target, HostCall{kind: .select_matches, matches: matches.clone(), search_token: token})!
}

pub fn (editor &SplittableEditor) replace(identifier multibuffer.AnchorRange, query &SearchQuery, token SearchToken) ! {
	target := editor.handle_for_token(token) or { return }
	editor.host.command(target, HostCall{kind: .replace, matches: [identifier], query: query.clone(), search_token: token})!
}

pub fn (editor &SplittableEditor) find_matches(query arc.Arc[SearchQuery]) !SearchTask {
	task := editor.host.handle(editor.focused_handle(), HostCall{kind: .find_matches, shared_query: query})!
	return SearchTask{task: task}
}

// The source task captures a weak editor and an owning Arc<Query>. Beginning
// the continuation later must not keep the editor alive just to start a search.
pub struct PendingTokenSearch implements Owned, Drop {
	host Host
	editor WeakHandle
	query arc.Arc[SearchQuery]
pub:
	token SearchToken
}

pub struct StartedTokenSearch {
mut:
	tasks []SearchTask
pub:
	immediate ?SearchResult
}

pub fn (started &StartedTokenSearch) has_task() bool { return started.tasks.len > 0 }

// A private zero-or-one array makes taking the task an explicit move from
// owned storage. An immutable field read must never duplicate a task owner.
pub fn (mut started StartedTokenSearch) take_task() ?SearchTask {
	if started.tasks.len == 0 { return none }
	task := started.tasks.pop()
	return task
}

pub fn (editor &SplittableEditor) find_matches_with_token(query arc.Arc[SearchQuery]) PendingTokenSearch {
	return PendingTokenSearch{host: editor.host, editor: editor.focused_handle().downgrade(), query: query, token: editor.search_token()}
}

pub fn (pending PendingTokenSearch) start() !StartedTokenSearch {
	mut captured := pending
	defer { captured.drop() }
	mut editor := captured.editor.upgrade() or { return StartedTokenSearch{immediate: SearchResult{token: captured.token}} }
	defer { editor.drop() }
	task := captured.host.handle(&editor, HostCall{kind: .find_matches, shared_query: captured.query.clone()})!
	return StartedTokenSearch{tasks: [SearchTask{task: task, token: captured.token, with_token: true}]}
}

pub fn (task SearchTask) complete(matches []multibuffer.AnchorRange, host &Host) !SearchResult {
	mut captured := task
	defer { captured.drop() }
	host.command(&captured.task, HostCall{kind: .finish_task})!
	return SearchResult{matches: matches, token: captured.token}
}

@[markused]
fn (mut pending PendingTokenSearch) drop() {
	pending.editor.drop()
	pending.query.drop()
}

@[markused]
fn (mut task SearchTask) drop() { task.task.drop() }

pub struct OptionalIndex { pub: value ?int }

pub fn (editor &SplittableEditor) active_match_index(direction SearchDirection, matches &[]multibuffer.AnchorRange, token SearchToken) !OptionalIndex {
	target := editor.handle_for_token(token) or { return OptionalIndex{} }
	return OptionalIndex{value: editor.host.request(target, HostCall{kind: .active_match_index, search_direction: direction, matches: matches.clone(), search_token: token}, .optional_index)!.index}
}
