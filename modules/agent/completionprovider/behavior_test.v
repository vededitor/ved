// SPDX-License-Identifier: GPL-3.0-or-later
// Focused regression checks for the translated production decisions and ownership.
// vtest vflags: -ownership -enable-globals
module completionprovider

import sync.arc
import math

struct FakeData {
mut:
	string_results []StringMatch
	last_query     string
	deferred       []Deferred
	line_counts    []int
}

__global (
	cp_data           FakeData
	cp_handle_drops   int
	cp_weak_drops     int
	cp_native_alive   bool
	cp_generation     u64
	cp_task_cancels   int
	cp_task_releases  int
	cp_last_limit     int
	cp_pending        bool
	cp_notifications  int
	cp_confirms       int
	cp_local          int
	cp_crease_count   int
	cp_terminal_count int
	cp_current_line   bool
)

fn fake_release(_ u64, _ HandleKind, _ u64, _ u64) { cp_handle_drops++ }

fn fake_downgrade(_ u64, _ HandleKind, id NativeIdentity) u64 {
	return id.id * 1000 + id.generation
}

fn fake_upgrade(_ u64, _ HandleKind, token u64) ?NativeIdentity {
	if !cp_native_alive || token % 1000 != cp_generation { return none }
	return NativeIdentity{ id: token / 1000, generation: cp_generation }
}

fn fake_weak_release(_ u64, _ HandleKind, _ u64) { cp_weak_drops++ }

fn fake_task_release(_ u64, _ TaskKind, _ u64, cancel bool) {
	cp_task_releases++
	if cancel { cp_task_cancels++ }
}

fn fake_modes(_ u64) []PromptContextType {
	return [.file, .symbol, .thread, .skill, .fetch, .diagnostics, .branch_diff]
}

fn fake_notify(_ u64) { cp_notifications++ }

fn fake_confirm(_ u64) { cp_confirms++ }

fn fake_local(_ u64, _ PromptLocalCommand) { cp_local++ }

fn fake_commands(_ u64) []AvailableCommand {
	return [AvailableCommand{ name: 'compact', category: .native },
		AvailableCommand{ name: 'deploy', requires_argument: true, source: some_text('mcp'), category: .mcp }]
}

fn fake_skills(_ u64) []AvailableSkill {
	return [AvailableSkill{ name: 'skill', description: 'description', source: 'root', skill_file_path: '/skills/SKILL.md' }]
}

fn fake_locals(_ u64) []PromptLocalCommand { return [.thumbs_up] }

fn fake_defer(_ u64, value Deferred) ! { cp_data.deferred << value }

fn fake_link(_ u64, uri &MentionUri) !string { return '[${uri.name}](mention:${uri.kind})' }

fn fake_uri(_ u64, uri &MentionUri) !string { return 'mention:${uri.kind}' }

fn fake_icon_path(_ u64, name string) !string { return name }

fn fake_icon(_ u64, uri &MentionUri) !string { return 'icon-${uri.kind}' }

fn fake_name(_ u64, uri &MentionUri) !string {
	return if uri.kind == .terminal_selection {
		'Terminal (${uri.line_count} lines)'
	} else {
		uri.name.clone()
	}
}

fn fake_parse_url(_ u64, url &string) !string {
	if !url.starts_with('https://') { return error('no scheme') }
	return url.clone()
}

fn fake_absolute(_ u64, _ &Handle, path &ProjectPath) !OptionalText {
	return some_text('/root/${path.path}')
}

fn fake_sessions(_ u64) ![]ThreadMetadata {
	return [
		ThreadMetadata{ session_id: 'old', title: some_text('old'), agent_id: 'zed', updated_at: 1 },
		ThreadMetadata{ session_id: 'archived', agent_id: 'zed', archived: true, updated_at: 9 },
		ThreadMetadata{ session_id: 'foreign', agent_id: 'other', updated_at: 9 },
		ThreadMetadata{ session_id: 'new', agent_id: 'zed', updated_at: 3 },
	]
}

fn fake_mentions(_ u64, _ &Handle) ![]MentionUri {
	return [MentionUri{ kind: .file, absolute_path: '/root/already' }]
}

fn fake_workspace(_ u64, workspace &Handle) !WorkspaceSnapshot {
	owner := workspace.core.get()
	visible := Worktree{
		id:        1
		root_name: 'visible'
		entries:   [
			WorktreeEntry{ path: 'file' },
			WorktreeEntry{ path: 'ignored', ignored: true },
		]
	}
	hidden := Worktree{ id: 2, root_name: 'hidden' }
	other := Worktree{ id: 3, root_name: 'other' }
	return WorkspaceSnapshot{
		project:           adopt(owner.host.clone(), .project, 40)
		visible_worktrees: [
			visible.clone(),
			other.clone(),
		]
		worktrees:         [visible.clone(), hidden.clone(), other.clone()]
		history:           [
			HistoryEntry{ path: ProjectPath{ worktree_id: 1, path: 'already' }, absolute_path: some_text('/root/already') },
			HistoryEntry{ path: ProjectPath{ worktree_id: 2, path: 'hidden-file' } },
			HistoryEntry{ path: ProjectPath{ worktree_id: 9, path: 'missing' } },
			HistoryEntry{ path: ProjectPath{ worktree_id: 1, path: 'file' } },
		]
		diagnostics:       DiagnosticSummary{ error_count: 1, warning_count: 2 }
	}
}

fn fake_strings(_ u64, candidates &[]StringCandidate, query &string, case_sensitive bool, smart bool, limit int, _ &arc.Atomic[bool]) !u64 {
	assert !case_sensitive && smart
	cp_last_limit = limit
	cp_data.last_query = query.clone()
	cp_data.string_results = []StringMatch{}
	for candidate in *candidates {
		if query.len == 0 || candidate.text.contains(*query) {
			if cp_data.string_results.len < limit {
				cp_data.string_results << StringMatch{ candidate_id: candidate.id, score: f64(candidate.id + 1), positions: [0] }
			}
		}
	}
	return 17
}

fn fake_string_poll(_ u64, _ u64) !StringPoll {
	if cp_pending {
		cp_pending = false
		return StringPoll{}
	}
	return StringPoll{ kind: .ready, matches: cp_data.string_results.clone() }
}

fn fake_symbols_start(_ u64, _ &Handle, _ &string) !u64 { return 33 }

fn fake_symbols_poll(_ u64, _ u64) !SymbolPoll {
	return SymbolPoll{
		kind:    .ready
		symbols: [
			Symbol{ name: 'external', label: plain_label('target'), in_project: false },
			Symbol{ name: 'visible', label: plain_label('target'), in_project: true, entry_exists: true },
			Symbol{ name: 'ignored', label: plain_label('target'), in_project: true, entry_exists: true, entry_ignored: true },
		]
	}
}

fn fake_prefix(_ u64, _ &Handle, _ Anchor) !LinePrefix {
	return LinePrefix{ present: true, text: '/compact', column: 8 }
}

fn fake_buffer_anchor(_ u64, _ &Handle, offset int, bias Bias) !Anchor {
	return Anchor{ offset: offset, bias: bias }
}

fn fake_branch_start(_ u64, _ &Handle, refresh bool) !u64 {
	assert refresh
	return 42
}

fn fake_branch_poll(_ u64, _ u64) !BranchPoll {
	return BranchPoll{ kind: .ready, base_ref: some_text('main') }
}

fn fake_anchor_excerpt(_ u64, _ &Handle, _ Anchor) !NumberResult {
	return NumberResult{ found: true, value: 10 }
}

fn fake_anchor_after(_ u64, _ &Handle, offset int) !Anchor {
	return Anchor{ offset: offset, bias: .after }
}

fn fake_insert_crease(_ u64, _ &Handle, uri &MentionUri, _ &string, _ &string, range AnchorRange) !NumberResult {
	assert range.start.offset == 10 + cp_crease_count * 9
	assert range.end.offset == range.start.offset + 8
	cp_data.line_counts << uri.line_count
	cp_crease_count++
	return NumberResult{ found: true, value: u64(cp_crease_count) }
}

fn fake_terminal_insert(_ u64, _ &Handle, _ u64, _ &MentionUri, _ &string) ! { cp_terminal_count++ }

fn fake_adjusted(_ u64, _ &Handle) ![]SelectionPoint {
	return [SelectionPoint{ start: Point{ row: 0 }, end: Point{ row: 0 } },
		SelectionPoint{ start: Point{ row: 0 }, end: Point{ row: 0 } },
		SelectionPoint{ start: Point{ row: 1 }, end: Point{ row: 1, column: 2 } },
		SelectionPoint{ start: Point{ row: 1 }, end: Point{ row: 1 } },
		SelectionPoint{ start: Point{ row: 2 }, end: Point{ row: 3 } }]
}

fn fake_buffer_location(_ u64, editor &Handle, point Point, bias Bias) !LocationResult {
	owner := editor.core.get()
	id := if point.row == 3 { u64(102) } else { u64(101) }
	return LocationResult{ found: true, value: BufferLocation{ buffer: adopt(owner.host.clone(), .buffer, id), point: point, anchor: Anchor{ buffer_id: id, offset: point.row * 10 + point.column, bias: bias } } }
}

fn fake_line_range(_ u64, _ &Handle, row int) !AnchorRange {
	assert row == 0
	cp_current_line = true
	return AnchorRange{ start: Anchor{ offset: 0, bias: .after }, end: Anchor{ offset: 8, bias: .before } }
}

fn fake_anchor_offset(_ u64, _ &Handle, anchor Anchor) !int { return anchor.offset }

fn fixture_host() Host {
	return new_host(1, NativeApi{ icon_path: fake_icon_path, release_handle: fake_release, downgrade_handle: fake_downgrade, upgrade_handle: fake_upgrade, release_weak: fake_weak_release, release_task: fake_task_release, workspace_snapshot: fake_workspace, sessions: fake_sessions, mentions: fake_mentions, start_strings: fake_strings, poll_strings: fake_string_poll, start_symbols: fake_symbols_start, poll_symbols: fake_symbols_poll, defer: fake_defer, mention_link: fake_link, mention_uri: fake_uri, mention_icon: fake_icon, mention_name: fake_name, parse_url: fake_parse_url, absolute_path: fake_absolute, buffer_line_prefix: fake_prefix, buffer_anchor_at: fake_buffer_anchor, start_branch: fake_branch_start, poll_branch: fake_branch_poll, anchor_in_excerpt: fake_anchor_excerpt, anchor_after: fake_anchor_after, insert_fold_crease: fake_insert_crease, insert_terminal_mention: fake_terminal_insert, adjusted_selections: fake_adjusted, buffer_location: fake_buffer_location, buffer_line_range: fake_line_range, anchor_offset: fake_anchor_offset })
}

fn fixture_provider(host &Host) PromptCompletionProvider {
	cp_native_alive = true
	cp_generation = 1
	editor := adopt_generation(host.clone(), .editor, NativeIdentity{ id: 10, generation: 1 })
	store := adopt_generation(host.clone(), .mention_set, NativeIdentity{ id: 20, generation: 1 })
	workspace := adopt_generation(host.clone(), .workspace, NativeIdentity{ id: 30, generation: 1 })
	source := new_delegate(1, DelegateApi{ supported_modes: fake_modes, available_commands: fake_commands, available_skills: fake_skills, available_local_commands: fake_locals, slash_autocomplete_invoked: fake_notify, confirm_command: fake_confirm, run_local_command: fake_local })
	return new_provider(host.clone(), source, editor.downgrade(), store, workspace.downgrade())
}

fn test_parsing_boundaries_and_source_ranges() {
	modes := [PromptContextType.file, .symbol, .diagnostics]
	line := 'prefix [@file src/main.v extra'
	mention := parse_mention(&line, 10, &modes) or { panic('mention') }
	assert mention.mode.present && mention.mode.value == .file
	assert mention.argument.value == 'src/main.v'
	assert mention.source_range == OffsetRange{ start: 18, end: 34 }
	for invalid in ['x@file', '@ file', '@unknown word', 'email@host'] {
		assert parse_mention(&invalid, 0, &modes) == none
	}
	unicode := 'x\u2003/command\u00a0arg  '
	slash := parse_slash_command(&unicode, 4) or { panic('slash') }
	assert slash.command.value == 'command' && slash.argument.value == 'arg'
	bare := '/command '
	assert !(parse_slash_command(&bare, 0) or { panic('slash') }).argument.present
	precedence := '/test @file'
	assert (parse_prompt(&precedence, 0, &modes) or { panic('parse') }).kind == .mention
	assert session_title(&OptionalText{}) == 'New Agent Thread'
}

fn test_stable_relevance_grouping_and_labels() {
	items := [
		SlashCompletionCandidate{ kind: .command, command: AvailableCommand{ name: 'compact', category: .native } },
		SlashCompletionCandidate{ kind: .skill, skill: AvailableSkill{ name: 'skill-a' } },
		SlashCompletionCandidate{ kind: .command, command: AvailableCommand{ name: 'deploy', category: .mcp } },
		SlashCompletionCandidate{ kind: .skill, skill: AvailableSkill{ name: 'skill-b' } },
		SlashCompletionCandidate{ kind: .command, command: AvailableCommand{ name: 'native-b', category: .native } },
	]
	grouped := group_by_relevance(&items)
	mut names := []string{}
	for value in grouped { names << value.name() }
	assert names == ['compact', 'native-b', 'skill-a', 'skill-b', 'deploy']
	name := 'compact'
	origin := some_text('native')
	label := build_slash_item_label(&name, &origin, 7)
	assert label.text == 'compact native' && label.filter_range.end == 7
	assert label.highlights[0].range == OffsetRange{ start: 8, end: 14 }
	path := 'src/main.v'
	prefix := 'root'
	file, dir := extract_file_name_and_directory(&path, &prefix, .windows)
	assert file == 'main.v' && dir.value == 'root\\src\\'
	summary := DiagnosticSummary{ error_count: 1, warning_count: 2 }
	assert diagnostics_label(summary, true, true) == 'Diagnostics: 1 error and 2 warnings'
	assert diagnostics_submenu_label(summary, true, true) == '1 error & 2 warnings'
}

fn test_native_weak_independent_owner_generation_and_shared_drop() {
	cp_native_alive = true
	cp_generation = 1
	host := fixture_host()
	mut handle := adopt_generation(host.clone(), .editor, NativeIdentity{ id: 9, generation: 1 })
	mut alias := handle.clone()
	weak := handle.downgrade()
	before := cp_handle_drops
	handle.drop()
	assert cp_handle_drops == before
	alias.drop()
	assert cp_handle_drops == before + 1
	// The native app still owns the entity after every V strong wrapper drops.
	mut retained := weak.upgrade() or { panic('native owner must survive') }
	assert retained.id() == 9
	retained.drop()
	cp_native_alive = false
	assert weak.upgrade() == none
	cp_native_alive = true
	cp_generation = 2
	assert weak.upgrade() == none
}

fn test_search_continuations_and_native_cancellation() {
	host := fixture_host()
	provider := fixture_provider(&host)
	mut slash := provider.search_slash_commands('') or { panic(err) }
	cp_pending = true
	assert (slash.poll() or { panic(err) }).kind == .pending
	result := slash.poll() or { panic(err) }
	assert result.kind == .ready && result.slash.len == 4
	assert cp_notifications > 0 && cp_last_limit == 100
	workspace := provider.workspace.upgrade() or { panic('workspace') }
	mut symbols := search_symbols(&host, 'namespace::target', arc.new_atomic(false), &workspace) or { panic(err) }
	matches := symbols.poll() or { panic(err) }
	assert matches.kind == .ready && matches.matches.len == 3
	assert matches.matches[0].symbol.symbol.name == 'visible'
	assert matches.matches[1].symbol.symbol.name == 'ignored'
	assert matches.matches[2].symbol.symbol.name == 'external'
	assert cp_data.last_query == 'target' && cp_last_limit == 99
	before := cp_task_cancels
	mut abandoned := new_native_task(host.clone(), .strings, 88)
	abandoned.drop()
	assert cp_task_cancels == before + 1
	mut files := search_files(&host, '', arc.new_atomic(false), &workspace) or { panic(err) }
	all := files.poll() or { panic(err) }
	assert all.matches[1].file.mat.path_prefix == 'hidden'
	assert all.matches.len == 5
	recent := provider.recent_context_picker_entries(&workspace) or { panic(err) }
	assert recent[0].file.mat.path_prefix == 'hidden'
	assert recent[0].file.mat.path == 'hidden-file'
	assert recent[2].session.session_id == 'new'
}

fn test_ordered_nan_symbol_comparison() {
	symbols := [Symbol{ label: plain_label('a') }, Symbol{ label: plain_label('b') }]
	a := StringMatch{ candidate_id: 0, score: math.nan() }
	b := StringMatch{ candidate_id: 1, score: 1 }
	assert symbol_match_before(&a, &b, &symbols)
	assert !symbol_match_before(&b, &a, &symbols)
}

fn test_completion_construction_callbacks_and_local_clear() {
	host := fixture_host()
	provider := fixture_provider(&host)
	buffer := adopt(host.clone(), .buffer, 101)
	mut task := provider.completions(&buffer, Anchor{}, Style{}) or { panic(err) }
	result := task.poll() or { panic(err) }
	assert result.responses.len == 1
	completion := &result.responses[0].completions[0]
	assert completion.new_text == '/compact '
	assert completion.icon_path.value == 'compact'
	assert (completion.group or { panic('group') }).key == 'commands'
	before := cp_confirms
	assert !(completion.confirm.invoke(&host, .complete) or { panic(err) })
	assert cp_confirms == before
	deferred := cp_data.deferred.pop()
	deferred.run(&host) or { panic(err) }
	assert cp_confirms == before + 1
	workspace := provider.workspace.upgrade() or { panic('workspace') }
	local := SlashCompletionCandidate{ kind: .local_command, local_command: .thumbs_up }
	local_result := task.slash_completion(&local, true) or { panic(err) }
	assert local_result.new_text == ''
	local_result.confirm.invoke(&host, .compose) or { panic(err) }
	compose := cp_data.deferred.pop()
	compose.run(&host) or { panic(err) }
	assert cp_local == 0
	diagnostics := provider.completion_for_diagnostics(AnchorRange{}, &workspace) or { panic(err) }
	assert diagnostics.len == 3
	assert diagnostics[0].label.text == '1 error'
	assert diagnostics[2].label.text == '1 error & 2 warnings'
}

fn test_editor_deduplication_and_terminal_capture_ranges() {
	host := fixture_host()
	provider := fixture_provider(&host)
	editor := provider.editor.upgrade() or { panic('editor') }
	selections := editor_selection_ranges(&host, &editor, true) or { panic(err) }
	assert selections.len == 2 && cp_current_line
	assert selections[0].range.end.offset == 8
	assert selections[1].range.start.offset == 10
	text, confirm := completion_text_for_terminal_selections(AnchorRange{}, provider.editor.clone(), provider.mention_set.downgrade(), [
		'one\ntwo\n',
		'three',
	])
	assert text == 'terminal terminal '
	confirm.invoke(&host, .complete) or { panic(err) }
	deferred := cp_data.deferred.pop()
	deferred.run(&host) or { panic(err) }
	assert cp_crease_count == 2 && cp_terminal_count == 2
	assert cp_data.line_counts == [2, 1]
}
