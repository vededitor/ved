// vtest vflags: -ownership -enable-globals
module predictionloadproject

import sync.arc

__global load_releases []u64
__global load_calls []string
__global load_lock_held bool
fn fixture_release(id u64) { load_releases << id }
fn fixture_unlock(id u64) { assert id == 99 && load_lock_held; load_lock_held = false; load_calls << "unlock" }
fn fixture_reset() { load_releases = []; load_calls = []; load_lock_held = false }
struct FixtureHost {
mut:
	store arc.Arc[Resource]
	project arc.Arc[Resource]
	buffer arc.Arc[Resource]
	subscriptions []BufferAddedSubscription
	starts int
	registered int
	repo_exists bool
	worktree_valid bool
	remote string
	fail_command string
	patch_success bool = true
	missing_stdin bool
	text string
	opened_path string
	language_missing bool
	language_error string
	path_found bool = true
	unsaved bool
	recent []string
	statuses []string
	language_info string
}
fn fixture_host() FixtureHost { return FixtureHost{store: resource(11, fixture_release), project: resource(12, fixture_release), buffer: resource(13, fixture_release), remote: "https://example.test/zed", text: "before\nlet x = 1\nend", opened_path: "src/main.v"} }
fn fixture_example(diff string) Example { return Example{spec: Spec{repository_url: "https://example.test/zed", revision: "requested", cursor_path: "zed/src/main.v", cursor_excerpt: "let x = 1", cursor_offset_within_excerpt: 4, uncommitted_diff: diff, edit_history: "history", filename: "example-1"}} }
fn (mut host FixtureHost) start_load_project() !arc.Arc[Resource] { host.starts++; return resource(10, fixture_release) }
fn (mut host FixtureHost) set_substatus(_ &Resource, text &string) ! { host.statuses << text.clone() }
fn (mut host FixtureHost) clear_substatus(_ &Resource) ! { host.statuses << "clear" }
fn (mut host FixtureHost) set_language_info(_ &Resource, language &string) ! { host.language_info = language.clone() }
fn (mut host FixtureHost) try_store() ?arc.Arc[Resource] { return host.store.clone() }
fn (mut host FixtureHost) repo_name(_ &Example) !RepoName { return RepoName{name: "zed", worktree_path: "/worktree"} }
fn (mut host FixtureHost) repo_path_for_url(_ &string) !string { return "/repo".to_owned() }
fn (mut host FixtureHost) lock_repo(_ &string) !RepoLock { assert !load_lock_held; load_lock_held = true; load_calls << "lock"; return RepoLock{id: 99, release: fixture_unlock} }
fn (mut host FixtureHost) remove_file(path &string) ! { assert load_lock_held; load_calls << "remove-file ${*path}"; return error("stale lock absent") }
fn (mut host FixtureHost) remove_dir_all(path &string) ! { load_calls << "remove-dir ${*path}" }
fn (mut host FixtureHost) create_dir_all(path &string) ! { load_calls << "mkdir ${*path}" }
fn (mut host FixtureHost) is_dir(path &string) bool { return if *path == "/repo" { host.repo_exists } else { host.worktree_valid } }
fn (mut host FixtureHost) run_git(path &string, arguments &[]string) !string {
	command := arguments.join(" ")
	load_calls << "git ${*path} ${command}"
	if host.fail_command != "" && command.starts_with(host.fail_command) { return error("git failed") }
	if command == "remote get-url origin" { return host.remote.clone() }
	if command == "rev-parse --git-dir" && !host.worktree_valid { return error("invalid worktree") }
	return "".to_owned()
}
fn (mut host FixtureHost) fetch_if_needed(_ &string, revision &string) !string { assert *revision == "requested"; load_calls << "fetch"; return "resolved".to_owned() }
fn (mut host FixtureHost) strip_diff_path_prefix(diff &string, prefix &string) !string { assert *prefix == "zed"; return diff.replace("zed/", "") }
fn (mut host FixtureHost) spawn_git_apply(_ &string) !arc.Arc[Resource] { assert !load_lock_held; load_calls << "spawn-apply"; return resource(16, fixture_release) }
fn (mut host FixtureHost) take_stdin(_ &Resource) ?arc.Arc[Resource] { if host.missing_stdin { return none }; return resource(17, fixture_release) }
fn (mut host FixtureHost) write_all(_ &Resource, bytes &string) ! { load_calls << "write ${*bytes}" }
fn (mut host FixtureHost) close_stdin(_ &Resource) ! { load_calls << "close-stdin" }
fn (mut host FixtureHost) process_output(_ &Resource) !ProcessOutput { assert u64(17) in load_releases; load_calls << "output"; return ProcessOutput{success: host.patch_success, status: "exit status: 1", stderr: "patch error", stdout: "details"} }
fn (mut host FixtureHost) new_local_project(_ &Resource, flags LocalProjectFlags) !arc.Arc[Resource] { assert !flags.init_worktree_trust && !flags.watch_global_configs; return host.project.clone() }
fn (mut host FixtureHost) disable_worktree_scanner(_ &Resource) ! { load_calls << "disable-scanner" }
fn (mut host FixtureHost) create_worktree(_ &Resource, path &string, visible bool) ! { assert *path == "/worktree" && visible; load_calls << "create-worktree" }
fn (mut host FixtureHost) subscribe_buffer_added(_ &Resource, subscription BufferAddedSubscription) !arc.Arc[Resource] { host.subscriptions << subscription; return resource(20, fixture_release) }
fn (mut host FixtureHost) detach_subscription(_ &Resource) ! { load_calls << "detach-subscription" }
fn (mut host FixtureHost) register_buffer(_ &Resource, _ &Resource, _ &Resource) ! { host.registered++; return error("ignored registration error") }
fn (mut host FixtureHost) apply_diff(diff &string, _ &Resource) !OpenedBuffers { assert *diff == "history"; return OpenedBuffers{buffers: [OpenBuffer{path: host.opened_path.clone(), buffer: host.buffer.clone()}]} }
fn (mut host FixtureHost) buffer_file_path(_ &Resource) ?ProjectPath { if host.unsaved { return none }; return ProjectPath{worktree_id: 1, path: "src/main.v"} }
fn (mut host FixtureHost) set_recent_paths(_ &Resource, _ &Resource, paths &[]ProjectPath) ! { for path in paths { host.recent << path.path.clone() } }
fn (mut host FixtureHost) load_language_for_file_path(_ &Resource, _ &string) ! { if host.language_missing { return LanguageNotFound{} }; if host.language_error != "" { return error(host.language_error.clone()) } }
fn (mut host FixtureHost) path_without_first_component(path &string) !string { return without_first_component(path) }
fn (mut host FixtureHost) first_worktree(_ &Resource) ?arc.Arc[Resource] { return resource(21, fixture_release) }
fn (mut host FixtureHost) refresh_worktree_entries(_ &Resource, path &string) ! { load_calls << "refresh ${*path}" }
fn (mut host FixtureHost) find_project_path(_ &Resource, path &string) ?ProjectPath { if host.path_found && *path == "src/main.v" { return ProjectPath{worktree_id: 1, path: path.clone()} }; return none }
fn (mut host FixtureHost) open_buffer(_ &Resource, path &ProjectPath) !arc.Arc[Resource] { assert path.path == "src/main.v"; load_calls << "open-buffer"; return host.buffer.clone() }
fn (mut host FixtureHost) cursor_excerpt(spec &Spec) !CursorExcerpt { return CursorExcerpt{text: spec.cursor_excerpt.clone(), offset: spec.cursor_offset_within_excerpt} }
fn (mut host FixtureHost) buffer_text(_ &Resource) !string { return host.text.clone() }
fn (mut host FixtureHost) anchor_after(_ &Resource, offset int) !Anchor { return Anchor{token: 1, offset: offset} }
fn (mut host FixtureHost) parsing_idle(_ &Resource) ! { load_calls << "parsing-idle" }
fn (mut host FixtureHost) edit_history(_ &Resource, _ &Resource) ![]arc.Arc[Resource] { return [resource(31, fixture_release)] }
fn (mut host FixtureHost) snapshot(_ &Resource) !Snapshot { return Snapshot{owner: resource(30, fixture_release), text: host.text.clone(), language: "V"} }
fn (mut host FixtureHost) cursor_offset(_ &Snapshot, anchor Anchor) !int { return anchor.offset }
fn (mut host FixtureHost) compute_cursor_excerpt(_ &Snapshot, offset int) !Excerpt { assert offset == 11; return Excerpt{offsets: ByteRange{start: 7, end: 16}, start_row: 1, cursor_offset: 4} }
fn (mut host FixtureHost) compute_syntax_ranges(_ &Snapshot, offset int, range ByteRange) !SyntaxRanges { assert offset == 11 && range.start == 7; return SyntaxRanges{ranges: [SyntaxRange{range: range, kind: "statement"}]} }
fn (mut host FixtureHost) compute_legacy_excerpt_ranges(text &string, offset int, syntax &SyntaxRanges) ![]ByteRange { assert *text == "let x = 1" && offset == 4 && syntax.ranges.len == 1; return [ByteRange{end: text.len}] }

fn test_checkout_creation_reuse_and_lock_before_patch() {
	fixture_reset()
	mut host := fixture_host()
	example := fixture_example("zed/file")
	progress := resource(9, fixture_release)
	assert setup_worktree(&example, progress.get(), mut host) or { panic(err) } == "/worktree"
	unlock_index := load_calls.index("unlock"); spawn_index := load_calls.index("spawn-apply")
	close_index := load_calls.index("close-stdin"); output_index := load_calls.index("output")
	assert !load_lock_held && unlock_index < spawn_index
	assert close_index < output_index
	assert "git /repo init" in load_calls && "git /repo branch -f example-1 resolved" in load_calls
	assert "git /repo worktree add -f /worktree example-1" in load_calls && "write file" in load_calls
	assert host.statuses == ["cloning zed", "fetching", "preparing worktree", "applying diff", "clear"]
	fixture_reset()
	host.repo_exists = true; host.worktree_valid = true
	setup_worktree(&example, progress.get(), mut host) or { panic(err) }
	assert "git /worktree clean --force -d" in load_calls && "git /worktree reset --hard HEAD" in load_calls && "git /worktree checkout resolved" in load_calls
	assert "git /repo init" !in load_calls
}
fn test_checkout_failure_releases_guard_and_patch_errors_retain_details() {
	fixture_reset()
	mut host := fixture_host(); host.repo_exists = true; host.remote = "wrong"; host.fail_command = "branch"
	example := fixture_example("patch")
	progress := resource(9, fixture_release)
	setup_worktree(&example, progress.get(), mut host) or { assert err.msg() == "git failed" }
	assert !load_lock_held && "remove-dir /repo" in load_calls && "spawn-apply" !in load_calls
	host.fail_command = ""; host.patch_success = false
	setup_worktree(&example, progress.get(), mut host) or { assert err.msg() == "Failed to apply uncommitted diff patch with status: exit status: 1\nstderr:\npatch error\nstdout:\ndetails" }
	assert !load_lock_held
	host.missing_stdin = true
	setup_worktree(&example, progress.get(), mut host) or { assert err.msg() == "Failed to get stdin" }
	assert !load_lock_held
}
fn test_cursor_unique_matches_old_prefix_unsaved_and_refresh_fallback() {
	fixture_reset()
	mut host := fixture_host(); host.language_missing = true
	example := fixture_example("")
	opened := host.apply_diff(&example.spec.edit_history, host.project.get()) or { panic(err) }
	project := host.project.clone()
	cursor := cursor_position(&example, project.get(), &opened, mut host) or { panic(err) }
	assert cursor.anchor.offset == 11 && "open-buffer" !in load_calls
	empty := OpenedBuffers{}
	loaded := cursor_position(&example, project.get(), &empty, mut host) or { panic(err) }
	assert loaded.anchor.offset == 11 && "refresh zed/src/main.v" in load_calls && "open-buffer" in load_calls
	host.language_error = "parser broken"; host.language_missing = false
	cursor_position(&example, project.get(), &opened, mut host) or { assert err.msg() == "parser broken" }
	text := "aaa"; excerpt := "aa"; assert unique_excerpt_offset(&text, &excerpt) or { panic(err) } == 0
	duplicate := "aaaa"; unique_excerpt_offset(&duplicate, &excerpt) or { assert err.msg() == "More than one cursor position match found" }
	absent := "bb"; unique_excerpt_offset(&text, &absent) or { assert err.msg() == "Cursor excerpt did not exist in buffer:\n\nbb\n" }
	path := "zed//src/./main.v"; assert without_first_component(&path) == "src/main.v"
}
fn test_load_retains_buffers_related_files_and_is_idempotent() {
	fixture_reset()
	mut host := fixture_host(); host.unsaved = true
	mut example := fixture_example("")
	example.prompt_inputs = [PromptInput{related_files: [RelatedFiles{files: [resource(50, fixture_release)]}]}]
	run_load_project(mut example, resource(40, fixture_release), mut host) or { panic(err) }
	assert example.state.len == 1 && example.state[0].open_buffers.buffers.len == 1
	assert example.prompt_inputs[0].cursor_excerpt == "let x = 1" && example.prompt_inputs[0].cursor_offset_in_excerpt == 4
	assert example.prompt_inputs[0].excerpt_start_row or { 999 } == 1
	assert example.prompt_inputs[0].related_files[0].files[0].get().id == 50
	assert example.prompt_inputs[0].events[0].get().id == 31 && example.prompt_inputs[0].syntax_ranges.len == 1
	assert !example.prompt_inputs[0].in_open_source_repo && !example.prompt_inputs[0].can_collect_data && example.prompt_inputs[0].repo_url == none
	assert host.language_info == "V" && host.recent.len == 0
	assert host.project.strong_count() == 2 && host.buffer.strong_count() == 3 && host.store.strong_count() == 1
	assert u64(10) in load_releases && u64(30) in load_releases && u64(40) in load_releases
	run_load_project(mut example, resource(41, fixture_release), mut host) or { panic(err) }
	assert host.starts == 1 && u64(41) in load_releases
	subscription := host.subscriptions.pop()
	buffer := host.buffer.clone()
	on_buffer_added(&subscription, buffer.get(), mut host)
	assert host.registered == 1
}
fn expired_subscription() BufferAddedSubscription {
	project := resource(60, fixture_release); store := resource(61, fixture_release)
	return BufferAddedSubscription{project: project.downgrade(), store: store.downgrade()}
}
fn test_subscription_weak_owners_do_not_retain_closed_project() {
	fixture_reset()
	mut host := fixture_host()
	subscription := expired_subscription()
	buffer := host.buffer.clone()
	on_buffer_added(&subscription, buffer.get(), mut host)
	assert host.registered == 0 && u64(60) in load_releases && u64(61) in load_releases
}
