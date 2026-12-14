module predictionsynthesis

import modules.llm.providers.anthropicclient as wire
import crypto.sha256
import modules.agent.edit_prediction.editpredictionspec
import modules.agent.edit_prediction.predictionanthropic
import modules.agent.edit_prediction.predictionudiff
import sync.arc

#include "@VMODROOT/modules/agent/edit_prediction/predictionsynthesis/fixture.h"

fn C.synthesis_reset()
fn C.synthesis_release(u64)
fn C.synthesis_count(u64) u64
fn C.synthesis_update()
fn C.synthesis_updates() u64

fn fixture_release(id u64) { C.synthesis_release(id) }

fn fixture_status(owner &SynthesisResource, text &string) {
	assert owner.id >= 100
	_ = text.len
	C.synthesis_update()
}

fn fixture_info(owner &SynthesisResource, text &string, style InfoStyle) {
	assert owner.id >= 100
	_ = text.len
	_ = style
	C.synthesis_update()
}

fn fixture_diff(old &string, new &string) []predictionudiff.TextEdit {
	if *old == *new { return []predictionudiff.TextEdit{} }
	return [predictionudiff.TextEdit{ range: predictionudiff.ByteRange{ start: 0, end: old.len }, text: arc.new(new.clone()) }]
}

struct TestHost {
	MissingHost
mut:
	files          map[string]string
	git            map[string]string
	commands       [][]string
	repo_paths     map[string]string
	clone_failures map[string]string
	write_failures map[string]bool
	logs           []string
	labels         []string
	operations     []string
	symlink        bool
	total          u64
	finalized      bool
}

fn (host &TestHost) differ() predictionudiff.Differ {
	return predictionudiff.Differ{ callback: fixture_diff }
}

fn (mut host TestHost) read_text(path &string) !string {
	if value := host.files[*path] { return value.clone() }
	return error('missing file')
}

fn (mut host TestHost) write_text(path &string, text &string) ! {
	if *path in host.write_failures { return error('write failed: ${*path}') }
	host.files[*path] = text.clone()
	host.operations << 'write ${*path}'
}

fn (mut host TestHost) create_directory(path &string) ! { host.operations << 'mkdir ${*path}' }

fn (mut host TestHost) is_symlink(path &string) bool {
	_ = path.len
	return host.symlink
}

fn (mut host TestHost) remove_file(path &string) ! { host.operations << 'remove ${*path}' }

fn (mut host TestHost) symlink_directory(target &string, link &string) ! {
	host.operations << 'symlink ${*target} ${*link}'
}

fn (mut host TestHost) ensure_repo_cloned(url &string) !string {
	if failure := host.clone_failures[*url] { return error(failure) }
	return host.repo_paths[*url] or { '/repo'.to_owned() }
}

fn (mut host TestHost) run_git(path &string, args &[]string) !string {
	host.commands << args.clone()
	key := '${*path}|${args.join('|')}'
	if value := host.git[key] { return value.clone() }
	if args.len > 0 && (*args)[0] == 'log' { return '' }
	return error('missing git fixture: ${key}')
}

fn (mut host TestHost) local_timestamp(milliseconds bool) string {
	return if milliseconds { '2026-12-08--12-13-14.123' } else { '2026-12-08--12-13-14' }
}

fn (mut host TestHost) set_total_examples(total u64) { host.total = total }

fn (mut host TestHost) start_progress(label &string) StepProgress {
	host.labels << label.clone()
	return StepProgress{ owner: resource(u64(100 + host.labels.len), fixture_release), set_substatus: fixture_status, set_info: fixture_info }
}

fn (mut host TestHost) finalize_progress() {
	host.finalized = true
	host.operations << 'finalize'
}

fn (mut host TestHost) log(level &string, text &string) { host.logs << '${*level}: ${*text}' }

struct TestLlm {
	predictionanthropic.MissingHost
mut:
	responses []string
	prompts   []string
	opened    int
	index     int
	fail_at   int = -1
}

fn (mut llm TestLlm) new_http_client() !arc.Arc[predictionanthropic.ClientResource] {
	return predictionanthropic.resource(1, fixture_release)
}

fn (mut llm TestLlm) environment(name &string) ?string {
	assert *name == 'ANTHROPIC_API_KEY'
	return 'key'
}

fn (mut llm TestLlm) stream_open(http &predictionanthropic.ClientResource, url &string, key &string, request &wire.Request) !arc.Arc[predictionanthropic.ClientResource] {
	assert http.id == 1 && *url == predictionanthropic.api_url && *key == 'key'
	assert request.model == 'claude-sonnet-4-5' && request.max_tokens == 8192
	llm.prompts << request.messages[0].content[0].text.clone()
	llm.opened++
	llm.index = 0
	return predictionanthropic.resource(3, fixture_release)
}

fn (mut llm TestLlm) stream_next(stream &predictionanthropic.ClientResource) !predictionanthropic.StreamItem {
	assert stream.id == 3
	if llm.opened - 1 == llm.fail_at { return error('generation failed') }
	llm.index++
	if llm.index == 1 {
		return predictionanthropic.StreamItem{ event: wire.Event{ kind: .message_start, message: wire.Response{ id: 'r', role: .assistant } } }
	}
	if llm.index == 2 {
		return predictionanthropic.StreamItem{ event: wire.Event{ kind: .content_block_delta, delta: wire.ContentDelta{ kind: .text_delta, text: llm.responses[llm.opened - 1].clone() } } }
	}
	return predictionanthropic.StreamItem{ done: true }
}

struct TestScheduler {
mut:
	tasks            []RepoTask
	ids              []u64
	next_id          u64 = 10
	completion_order []string
	config_weak      []arc.Weak[SynthesizeConfig]
	client_weak      []arc.Weak[predictionanthropic.PlainLlmClient]
}

fn (mut scheduler TestScheduler) spawn(task RepoTask) RepoFuture {
	id := scheduler.next_id
	scheduler.next_id++
	scheduler.config_weak << task.config.downgrade()
	scheduler.client_weak << task.client.downgrade()
	scheduler.tasks << task
	scheduler.ids << id
	return RepoFuture{ owner: resource(id, fixture_release) }
}

fn (mut scheduler TestScheduler) next_completed(futures &[]RepoFuture, mut host Host, mut llm predictionanthropic.Host) RepoCompletion {
	assert futures.len == scheduler.tasks.len
	task := scheduler.tasks.pop()
	id := scheduler.ids.pop()
	scheduler.completion_order << task.repo_url.clone()
	return execute_repo_task(task, id, mut host, mut llm)
}

fn fixture_paths() Paths {
	return Paths{ state_file: '/state.json', failed_directory: '/failed', latest_failed_directory: '/latest_failed' }
}

fn fixture_commit(sha string) CommitInfo {
	return CommitInfo{ sha: sha, parent_sha: 'parent', message: 'Update consistent behavior', diff: '--- a/a.py\n+++ b/a.py\n' + '-old\n+new\n'.repeat(14), expanded_diff: 'expanded' }
}

fn response_text() string {
	return 'ANALYSIS:\nA coherent change\nNAME: Example\nEDIT_HISTORY:\n```diff\n--- a/other.py\n+++ b/other.py\n@@ -1 +1 @@\n-old\n+new\n```\nEXPECTED_PATCH:\n```diff\n--- a/a.py\n+++ b/a.py\n@@ -2 +2 @@\n-b\n+B\n```\n'
}

fn add_commit(mut host TestHost, commit &CommitInfo) {
	host.git['/repo|show|--format=|${commit.sha}'] = commit.diff.clone()
	host.git['/repo|show|-U30|--format=|${commit.sha}'] = commit.expanded_diff.clone()
	host.git['/repo|show|${commit.sha}^:a.py'] = 'a\nb\nc\n'
}

fn test_state_loading_roundtrip_take_merge_and_failed_input() {
	mut host := TestHost{}
	paths := fixture_paths()
	assert load(&paths, mut host).repositories.len == 0
	host.files[paths.state_file] = '{"repositories": {"repo":{"processed_commits":["a","a"],"examples_generated":2}}}'
	mut state := load(&paths, mut host)
	url := 'repo'
	a := 'a'
	b := 'b'
	mut repo := state.take_repo_state(&url)
	assert repo.is_processed(&a) && repo.processed_commits.len == 1 && state.repositories.len == 0
	repo.mark_processed(&b, 3)
	state.merge_repo_state(url.clone(), repo)
	state.save(&paths, mut host) or { panic(err) }
	loaded := load(&paths, mut host)
	assert loaded.repositories[url].examples_generated == 5 && loaded.repositories[url].processed_commits.len == 2
	text := host.files[paths.state_file]
	assert text.contains('\n')
	host.files[paths.state_file] = '{"repositories":{"bad":{}}}'
	assert load(&paths, mut host).repositories.len == 0
}

fn test_commit_filtering_names_truncation_and_git_parse() {
	url := 'https://example/repo.git.git'
	assert repo_name_from_url(&url) == 'repo'
	message := 'abcdefghijk\nignored'
	assert truncate_message(&message, 8) == 'abcde...'
	good := fixture_commit('12345678')
	assert !should_skip_commit(&good)
	assert should_skip_commit(&CommitInfo{ diff: '+short\n' })
	assert should_skip_commit(&CommitInfo{ diff: '+line\n'.repeat(1001) })
	assert is_non_code_commit(&CommitInfo{ diff: '--- a/README.md\n+++ b/README.md\n' })
	assert !is_non_code_commit(&CommitInfo{ diff: 'no headers' })
	assert is_rename_commit(&CommitInfo{ diff: 'similarity index 99%' })
	mut host := TestHost{}
	host.git['/repo|log|--no-merges|--skip=3|-2|--format=%H|%P|%s'] = 'malformed\nroot||root\n12345678|parent other|message|with pipes\n'
	path := '/repo'
	commits := list_commits(&path, 2, 3, mut host) or { panic(err) }
	assert commits.len == 1 && commits[0].parent_sha == 'parent' && commits[0].message == 'message|with pipes'
	assert commits[0].diff == '' && commits[0].expanded_diff == ''
}

fn test_prompt_exact_text_and_response_sections() {
	url := 'https://example/repo'
	commit := CommitInfo{ sha: '12345678', message: 'message {expanded_diff}', expanded_diff: 'diff body' }
	prompt := build_prompt(&url, &commit)
	assert sha256.hexhash(prompt) == '167f22d4806e740f1d8deae86b50eb16c874919138b11c828baa6bb67ab3b46e'
	text := response_text()
	parsed := parse_claude_response(&text) or { panic(err) }
	assert parsed.values.len == 1 && parsed.values[0].name == 'Example' && parsed.values[0].reasoning == 'A coherent change'
	assert parsed.values[0].edit_history_hunks.len == 1 && parsed.values[0].expected_patch_hunks.len == 1
	no_pattern := text + 'NO_PATTERN: dominates'
	assert parse_claude_response(&no_pattern) or { panic(err) }.values.len == 0
	missing := 'NAME: no blocks'
	parse_claude_response(&missing) or {
		assert err.msg() == 'Section EDIT_HISTORY: not found'
		return
	}
	assert false
}

fn test_hunk_splitting_file_filter_headers_and_rejection_format() {
	diff := '--- a/first.py\n+++ b/first.py\n@@ -1 +1 @@\n-a\n+b\n@@ -5 +5 @@\n-c\n+d\n--- a/second.py\n+++ b/second.py\n@@ -1 +1 @@\n-e\n+f\n'
	hunks := split_into_hunks(&diff)
	assert hunks.len == 3 && hunks[1].starts_with('--- a/first.py\n+++ b/first.py\n@@ -5')
	target := 'first.py'
	selected := extract_file_diff_from_combined(&diff, &target)
	assert selected.contains('-c') && !selected.contains('second.py')
	assert extract_file_from_hunk(&hunks[2]) or { panic('path') } == 'second.py'
	headerless := '@@ -1 +1 @@\n-a\n+b'
	assert ensure_diff_header(&headerless, &target).starts_with('--- a/first.py')
	parsed := ClaudeResponse{ name: 'name', reasoning: 'reason', edit_history_hunks: [hunks[0].clone()], expected_patch_hunks: [hunks[1].clone()] }
	reason := 'bad context'
	rejected := format_rejected_example(&parsed, &reason)
	assert rejected.starts_with('# Rejected Example\n\n') && rejected.ends_with('## Rejection Reason\n\nbad context\n')
}

fn test_cursor_context_byte_offsets_and_comment_prefixes() {
	text := 'zero\none\ntwo\nthree\néfour\nfive\nsix\nseven\neight\nnine\n'
	position := text.index('four') or { panic('offset') }
	excerpt, cursor := extract_cursor_excerpt(&text, position) or { panic(err) }
	assert excerpt == 'one\ntwo\nthree\néfour\nfive\nsix\nseven\neight'
	assert excerpt[cursor..].starts_with('four')
	for path, prefix in {
		'a.py':    '#'
		'a.sql':   '--'
		'a.clj':   ';'
		'a.erl':   '%'
		'a.rs':    '//'
		'unknown': '//'
	} {
		assert line_comment_prefix(&path) == prefix
	}
	empty := ''
	empty_excerpt, empty_cursor := extract_cursor_excerpt(&empty, 0) or { panic(err) }
	assert empty_excerpt == '' && empty_cursor == 0
}

fn test_build_example_validation_and_real_sibling_diff_and_formatting() {
	mut host := TestHost{}
	commit := fixture_commit('12345678')
	add_commit(mut host, &commit)
	url := 'https://example/repo'
	path := '/repo'
	text := response_text()
	parsed := parse_claude_response(&text) or { panic(err) }
	spec := build_example(&url, &commit, &path, &parsed.values[0], mut host) or { panic(err) }
	assert spec.repository_url == url && spec.revision == 'parent' && *spec.cursor_path.get() == 'a.py'
	assert spec.cursor_position.contains('# <${editpredictionspec.cursor_position_marker}')
	assert spec.reasoning or { panic('reason') }.starts_with('Source commit: 12345678 (')
	assert spec.expected_patches.len == 1 && spec.tags.len == 0 && !spec.uncommitted_diff_contains_edit_history
	empty := ClaudeResponse{}
	build_example(&url, &commit, &path, &empty, mut host) or {
		assert err.msg() == 'Expected exactly 1 expected patch hunk, got 0'
		return
	}
	assert false
}

fn test_repository_success_and_state_count_for_rejected_examples() {
	C.synthesis_reset()
	mut host := TestHost{}
	commit := fixture_commit('12345678')
	add_commit(mut host, &commit)
	host.git['/repo|log|--no-merges|--skip=0|-2|--format=%H|%P|%s'] = '12345678|parent|subject\n'
	mut llm := TestLlm{ responses: [response_text()] }
	client := predictionanthropic.new_plain(mut llm) or { panic(err) }
	config := SynthesizeConfig{ count: 1, max_commits: 2, output_dir: '/output' }
	url := 'https://example/repo.git'
	paths := fixture_paths()
	state := synthesize_repo(&client, RepoState{}, &config, &url, &paths, mut host, mut llm) or { panic(err) }
	assert state.examples_generated == 1 && state.processed_commits.len == 1
	assert '/output/repo--2026-12-08--12-13-14.md' in host.files
	assert C.synthesis_updates() >= 4 && C.synthesis_count(3) == 1
	mut rejected_host := TestHost{}
	add_commit(mut rejected_host, &commit)
	rejected_host.git['/repo|log|--no-merges|--skip=0|-2|--format=%H|%P|%s'] = '12345678|parent|subject\n'
	rejected_host.git['/repo|show|12345678^:a.py'] = 'different context\n'
	mut rejected_llm := TestLlm{ responses: [response_text()] }
	rejected_client := predictionanthropic.new_plain(mut rejected_llm) or { panic(err) }
	rejected := synthesize_repo(&rejected_client, RepoState{}, &config, &url, &paths, mut rejected_host, mut rejected_llm) or { panic(err) }
	assert rejected.examples_generated == 1 && rejected.processed_commits.len == 1
	assert '/failed/repo--2026-12-08--12-13-14.123.md' in rejected_host.files
}

fn test_parallel_readiness_all_results_save_error_order_and_final_release() {
	C.synthesis_reset()
	mut host := TestHost{ symlink: true, clone_failures: {
		'a': 'clone A failed'
		'b': 'clone B failed'
	} }
	mut llm := TestLlm{}
	mut scheduler := TestScheduler{}
	paths := fixture_paths()
	config := SynthesizeConfig{ repo_urls: ['a', 'b', 'c'], count: 1, max_commits: 2, output_dir: '/output' }
	run_synthesize(config, &paths, mut host, mut llm, mut scheduler) or { assert err.msg() == 'clone B failed' }
	assert scheduler.completion_order == ['c', 'b', 'a'] && scheduler.tasks.len == 0
	assert host.total == 3 && host.finalized && 'remove /latest_failed' in host.operations
	state := load(&paths, mut host)
	assert state.repositories.len == 1 && 'c' in state.repositories
	for weak in scheduler.config_weak {
		assert weak.upgrade() == none
	}
	for weak in scheduler.client_weak {
		assert weak.upgrade() == none
	}
	assert C.synthesis_count(1) == 1
	for id in u64(10) .. 13 {
		assert C.synthesis_count(id) == 1
	}
}

fn test_save_failure_overrides_repository_error_before_finalize() {
	mut host := TestHost{ clone_failures: {
		'a': 'clone failed'
	}, write_failures: {
		'/state.json': true
	} }
	mut llm := TestLlm{}
	mut scheduler := TestScheduler{}
	paths := fixture_paths()
	config := SynthesizeConfig{ repo_urls: ['a'], count: 1, max_commits: 2, output_dir: '/output', fresh: true }
	run_synthesize(config, &paths, mut host, mut llm, mut scheduler) or {
		assert err.msg() == 'write failed: /state.json'
		assert !host.finalized
		return
	}
	assert false
}
