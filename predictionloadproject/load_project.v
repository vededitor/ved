// SPDX-License-Identifier: GPL-3.0-or-later
// crates/edit_prediction_cli/src/load_project.rs at 1ee5d079e0c70319134f3579db345be210b808bb, rank 822.
module predictionloadproject

import sync.arc

@[noinit]
pub struct Resource implements Drop { pub: id u64 release fn (u64) @[required] }
pub fn (mut value Resource) drop() { value.release(value.id) }
pub fn resource(id u64, release fn (u64)) arc.Arc[Resource] { return arc.new(Resource{id: id, release: release}) }
pub struct RepoLock implements Drop { pub: id u64 release fn (u64) @[required] }
pub fn (mut value RepoLock) drop() { value.release(value.id) }
pub struct Spec { pub: repository_url string revision string cursor_path string uncommitted_diff string edit_history string cursor_excerpt string cursor_offset_within_excerpt int filename string }
pub struct RepoName { pub: name string worktree_path string }
pub struct ProjectPath { pub: worktree_id u64 path string }
pub struct OpenBuffer { pub: path string buffer arc.Arc[Resource] }
pub struct OpenedBuffers { pub: buffers []OpenBuffer }
pub struct Anchor { pub: token u64 offset int }
pub struct CursorExcerpt { pub: text string offset int }
pub struct ResolvedCursor { pub: buffer arc.Arc[Resource] anchor Anchor }
pub struct ByteRange implements IClone { pub: start int end int }
pub struct SyntaxRange implements IClone { pub: range ByteRange kind string }
pub struct SyntaxRanges { pub: ranges []SyntaxRange }
pub struct Excerpt { pub: offsets ByteRange start_row u32 cursor_offset int }
pub struct Snapshot { pub: owner arc.Arc[Resource] text string language ?string }
pub struct RelatedFiles { pub: files []arc.Arc[Resource] }
pub struct PromptInput {
pub:
	cursor_path string
	cursor_excerpt string
	cursor_offset_in_excerpt int
	excerpt_start_row ?u32
	events []arc.Arc[Resource]
	related_files []RelatedFiles
	active_buffer_diagnostics []arc.Arc[Resource]
	excerpt_ranges []ByteRange
	syntax_ranges []SyntaxRanges
	in_open_source_repo bool
	can_collect_data bool
	repo_url ?string
}
pub struct ExampleState { pub: buffer arc.Arc[Resource] project arc.Arc[Resource] cursor_position Anchor open_buffers OpenedBuffers }
pub struct Example implements Owned { pub: spec Spec pub mut: state []ExampleState prompt_inputs []PromptInput }
pub struct ProcessOutput { pub: success bool status string stderr string stdout string }
pub struct LocalProjectFlags { pub: init_worktree_trust bool watch_global_configs bool }
pub struct LanguageNotFound {}
pub fn (_ LanguageNotFound) msg() string { return 'language not found' }
pub fn (_ LanguageNotFound) code() int { return 404 }
pub struct BufferAddedSubscription implements Owned { pub: project arc.Weak[Resource] store arc.Weak[Resource] }

// The ui2 host supplies only dependencies outside this Rust source. Its entity
// reads and updates run on the ui2 foreground context; async operations await.
pub interface Host {
mut:
	start_load_project() !arc.Arc[Resource]
	set_substatus(progress &Resource, text &string) !
	clear_substatus(progress &Resource) !
	set_language_info(progress &Resource, language &string) !
	try_store() ?arc.Arc[Resource]
	repo_name(example &Example) !RepoName
	repo_path_for_url(url &string) !string
	lock_repo(path &string) !RepoLock
	remove_file(path &string) !
	remove_dir_all(path &string) !
	create_dir_all(path &string) !
	is_dir(path &string) bool
	run_git(path &string, arguments &[]string) !string
	fetch_if_needed(path &string, revision &string) !string
	strip_diff_path_prefix(diff &string, prefix &string) !string
	spawn_git_apply(path &string) !arc.Arc[Resource]
	take_stdin(process &Resource) ?arc.Arc[Resource]
	write_all(stdin &Resource, bytes &string) !
	close_stdin(stdin &Resource) !
	process_output(process &Resource) !ProcessOutput
	new_local_project(app_state &Resource, flags LocalProjectFlags) !arc.Arc[Resource]
	disable_worktree_scanner(project &Resource) !
	create_worktree(project &Resource, path &string, visible bool) !
	subscribe_buffer_added(project &Resource, subscription BufferAddedSubscription) !arc.Arc[Resource]
	detach_subscription(subscription &Resource) !
	register_buffer(store &Resource, buffer &Resource, project &Resource) !
	apply_diff(diff &string, project &Resource) !OpenedBuffers
	buffer_file_path(buffer &Resource) ?ProjectPath
	set_recent_paths(store &Resource, project &Resource, paths &[]ProjectPath) !
	load_language_for_file_path(project &Resource, path &string) !
	path_without_first_component(path &string) !string
	first_worktree(project &Resource) ?arc.Arc[Resource]
	refresh_worktree_entries(worktree &Resource, path &string) !
	find_project_path(project &Resource, path &string) ?ProjectPath
	open_buffer(project &Resource, path &ProjectPath) !arc.Arc[Resource]
	cursor_excerpt(spec &Spec) !CursorExcerpt
	buffer_text(buffer &Resource) !string
	anchor_after(buffer &Resource, offset int) !Anchor
	parsing_idle(buffer &Resource) !
	edit_history(store &Resource, project &Resource) ![]arc.Arc[Resource]
	snapshot(buffer &Resource) !Snapshot
	cursor_offset(snapshot &Snapshot, anchor Anchor) !int
	compute_cursor_excerpt(snapshot &Snapshot, offset int) !Excerpt
	compute_syntax_ranges(snapshot &Snapshot, offset int, range ByteRange) !SyntaxRanges
	compute_legacy_excerpt_ranges(text &string, offset int, syntax &SyntaxRanges) ![]ByteRange
}

pub fn run_load_project(mut example Example, app_state arc.Arc[Resource], mut host Host) ! {
	if example.state.len > 0 { return }
	progress := host.start_load_project()!
	project := setup_project(&example, app_state.get(), progress.get(), mut host)!
	set_status(progress.get(), 'applying edit history', mut host)!
	opened := apply_edit_history(&example, project.get(), mut host)!
	store := host.try_store() or { return error('EditPredictionStore not initialized') }
	mut recent := []ProjectPath{}
	for item in opened.buffers { if path := host.buffer_file_path(item.buffer.get()) { recent << path } }
	host.set_recent_paths(store.get(), project.get(), &recent)!
	set_status(progress.get(), 'resolving cursor', mut host)!
	cursor := cursor_position(&example, project.get(), &opened, mut host)!
	host.parsing_idle(cursor.buffer.get())!
	events := host.edit_history(store.get(), project.get())!
	related := take_related_files(mut example)
	snapshot := host.snapshot(cursor.buffer.get())!
	offset := host.cursor_offset(&snapshot, cursor.anchor)!
	language := if value := snapshot.language { value.clone() } else { 'Unknown'.to_owned() }
	excerpt := host.compute_cursor_excerpt(&snapshot, offset)!
	if excerpt.offsets.start < 0 || excerpt.offsets.end < excerpt.offsets.start || excerpt.offsets.end > snapshot.text.len { return error('cursor excerpt range is outside the buffer snapshot') }
	text := snapshot.text[excerpt.offsets.start..excerpt.offsets.end]
	syntax := host.compute_syntax_ranges(&snapshot, offset, excerpt.offsets)!
	ranges := host.compute_legacy_excerpt_ranges(&text, excerpt.cursor_offset, &syntax)!
	inputs := PromptInput{cursor_path: example.spec.cursor_path.clone(), cursor_excerpt: text, cursor_offset_in_excerpt: excerpt.cursor_offset, excerpt_start_row: excerpt.start_row, events: events, related_files: related, excerpt_ranges: ranges, syntax_ranges: [syntax]}
	host.set_language_info(progress.get(), &language)!
	example.prompt_inputs = [inputs]
	example.state = [ExampleState{buffer: cursor.buffer.clone(), project: project.clone(), cursor_position: cursor.anchor, open_buffers: opened}]
}
fn take_related_files(mut example Example) []RelatedFiles {
	mut related := []RelatedFiles{}
	if example.prompt_inputs.len > 0 {
		for item in example.prompt_inputs[0].related_files {
			mut files := []arc.Arc[Resource]{}
			for file in item.files { files << file.clone() }
			related << RelatedFiles{files: files}
		}
	}
	example.prompt_inputs = []
	return related
}
fn opened_buffer(opened &OpenedBuffers, path &string) ?arc.Arc[Resource] {
	for item in opened.buffers { if item.path == *path { return item.buffer.clone() } }
	return none
}
// Rust Path::components normalizes repeated separators and interior dots. This
// helper operates on the slash-separated example paths used by the CLI corpus.
pub fn without_first_component(path &string) string {
	mut parts := []string{}
	for index, part in path.split('/') { if part == '' || (part == '.' && index > 0) { continue }; parts << part.clone() }
	if !path.starts_with('/') && parts.len > 0 { parts.delete(0) }
	return parts.join('/')
}
pub fn cursor_position(example &Example, project &Resource, opened &OpenedBuffers, mut host Host) !ResolvedCursor {
	host.load_language_for_file_path(project, &example.spec.cursor_path) or { if err !is LanguageNotFound { return err } }
	// Also try cursor path with first component stripped - old examples may have
	// paths like "zed/crates/foo.rs" instead of "crates/foo.rs".
	stripped := host.path_without_first_component(&example.spec.cursor_path)!
	// We try open_buffers first because the file might be new and not saved to disk
	buffer := if existing := opened_buffer(opened, &example.spec.cursor_path) { existing.clone() } else if existing := opened_buffer(opened, &stripped) { existing.clone() } else { load_cursor_buffer(project, &example.spec.cursor_path, &stripped, mut host)! }
	excerpt := host.cursor_excerpt(&example.spec)!
	text := host.buffer_text(buffer.get())!
	excerpt_offset := unique_excerpt_offset(&text, &excerpt.text)!
	offset := excerpt_offset + excerpt.offset
	anchor := host.anchor_after(buffer.get(), offset)!
	return ResolvedCursor{buffer: buffer, anchor: anchor}
}
fn load_cursor_buffer(project &Resource, original &string, stripped &string, mut host Host) !arc.Arc[Resource] {
	// Since the worktree scanner is disabled, manually refresh entries for the cursor path.
	if worktree := host.first_worktree(project) { host.refresh_worktree_entries(worktree.get(), original)! }
	path := host.find_project_path(project, original) or { host.find_project_path(project, stripped) or { return error('failed to find cursor path ${*original}') } }
	return host.open_buffer(project, &path)!
}
pub fn unique_excerpt_offset(text &string, excerpt &string) !int {
	if excerpt.len == 0 {
		if text.len > 0 { return error('More than one cursor position match found') }
		return 0
	}
	first := text.index(*excerpt) or { return error('Cursor excerpt did not exist in buffer:\n\n${*excerpt}\n') }
	remaining := (*text)[first + excerpt.len..]
	if remaining.contains(*excerpt) { return error('More than one cursor position match found') }
	return first
}
pub fn on_buffer_added(subscription &BufferAddedSubscription, buffer &Resource, mut host Host) {
	if project := subscription.project.upgrade() {
		if store := subscription.store.upgrade() { host.register_buffer(store.get(), buffer, project.get()) or {} }
	}
}
pub fn setup_project(example &Example, app_state &Resource, progress &Resource, mut host Host) !arc.Arc[Resource] {
	store := host.try_store() or { return error('Store should be initialized at init') }
	path := setup_worktree(example, progress, mut host)!
	project := host.new_local_project(app_state, LocalProjectFlags{})!
	host.disable_worktree_scanner(project.get())!
	host.create_worktree(project.get(), &path, true)!
	subscription := host.subscribe_buffer_added(project.get(), BufferAddedSubscription{project: project.downgrade(), store: store.downgrade()})!
	host.detach_subscription(subscription.get())!
	return project
}
pub fn setup_worktree(example &Example, progress &Resource, mut host Host) !string {
	repo := host.repo_name(example) or { return error('failed to get repo name') }
	directory := host.repo_path_for_url(&example.spec.repository_url)!
	prepare_worktree(&example.spec, &repo, &directory, progress, mut host)!
	// The checkout helper owns the repo guard, so its return releases the lock
	// before the subprocess receives uncommitted patch bytes.
	if example.spec.uncommitted_diff != '' {
		set_status(progress, 'applying diff', mut host)!
		// old examples had full paths in the uncommitted diff.
		diff := host.strip_diff_path_prefix(&example.spec.uncommitted_diff, &repo.name)!
		process := host.spawn_git_apply(&repo.worktree_path)!
		write_apply_stdin(process.get(), &diff, mut host)!
		output := host.process_output(process.get())!
		if !output.success { return error('Failed to apply uncommitted diff patch with status: ${output.status}\nstderr:\n${output.stderr}\nstdout:\n${output.stdout}') }
	}
	host.clear_substatus(progress)!
	return repo.worktree_path.clone()
}
fn write_apply_stdin(process &Resource, diff &string, mut host Host) ! {
	stdin := host.take_stdin(process) or { return error('Failed to get stdin') }
	host.write_all(stdin.get(), diff)!
	host.close_stdin(stdin.get())!
}
fn prepare_worktree(spec &Spec, repo &RepoName, directory &string, progress &Resource, mut host Host) ! {
	guard := host.lock_repo(directory)!
	_ = &guard
	// Clean up any stale git lock files from previous crashed runs.
	// Safe-ish since we have our own lock.
	// WARNING: Can corrupt worktrees if multiple processes of the CLI are running.
	for lock_file in ['index.lock', 'HEAD.lock', 'config.lock'] {
		worktree_lock_path := '${*directory}/.git/worktrees/${repo.name}/${lock_file}'
		repo_lock_path := '${*directory}/.git/${lock_file}'
		host.remove_file(&worktree_lock_path) or {}
		host.remove_file(&repo_lock_path) or {}
	}
	mut exists := false
	if host.is_dir(directory) {
		if origin := host.run_git(directory, &['remote', 'get-url', 'origin']) { exists = origin.trim_space() == spec.repository_url }
		if !exists { host.remove_dir_all(directory) or {} }
	}
	if !exists {
		set_status(progress, 'cloning ${repo.name}', mut host)!
		host.create_dir_all(directory)!
		host.run_git(directory, &['init'])!
		host.run_git(directory, &['remote', 'add', 'origin', spec.repository_url.clone()])!
	}
	// Resolve the example to a revision, fetching it if needed.
	set_status(progress, 'fetching', mut host)!
	revision := host.fetch_if_needed(directory, &spec.revision)!
	// Clean up any stale worktree registrations from previous crashed runs.
	host.run_git(directory, &['worktree', 'prune']) or {}
	// Create the worktree for this example if needed.
	set_status(progress, 'preparing worktree', mut host)!
	// Check if worktree exists and is valid (not just a directory from a crashed run).
	mut valid := false
	if host.is_dir(&repo.worktree_path) { if _ := host.run_git(&repo.worktree_path, &['rev-parse', '--git-dir']) { valid = true } }
	if valid {
		host.run_git(&repo.worktree_path, &['clean', '--force', '-d'])!
		host.run_git(&repo.worktree_path, &['reset', '--hard', 'HEAD'])!
		host.run_git(&repo.worktree_path, &['checkout', revision.clone()])!
	} else {
		// Clean up invalid worktree directory and registration if they exist.
		host.remove_dir_all(&repo.worktree_path) or {}
		host.run_git(directory, &['worktree', 'remove', '--force', repo.worktree_path.clone()]) or {}
		host.run_git(directory, &['branch', '-f', spec.filename.clone(), revision.clone()])!
		host.run_git(directory, &['worktree', 'add', '-f', repo.worktree_path.clone(), spec.filename.clone()])!
	}
}
pub fn apply_edit_history(example &Example, project &Resource, mut host Host) !OpenedBuffers { return host.apply_diff(&example.spec.edit_history, project)! }

fn set_status(progress &Resource, text string, mut host Host) ! { host.set_substatus(progress, &text)! }
