// SPDX-License-Identifier: GPL-3.0-or-later
module gitblame

pub const git_blame_no_commit_error = 'fatal: no such ref: HEAD'
pub const git_blame_no_path = 'fatal: no such path'
pub const blame_parse_yield_interval = 512
pub enum LineEnding { unix windows }
pub enum SourceKind { contents revision }
// Typed Rope boundary; the text sibling supplies line-ending-aware chunks.
pub struct Rope implements IClone { pub: chunks []string }
pub struct BlameSource['a] {
pub:
	kind SourceKind
	contents ?&'a Rope
	line_ending LineEnding
	revision Oid
}
pub struct GitCommand implements IClone {
pub:
	args []string
	stdin_piped bool
	stdout_piped bool = true
	stderr_piped bool = true
	kill_on_drop bool = true
}
pub struct Child implements Drop {
pub:
	id u64
	has_stdin bool
	has_stdout bool
	has_stderr bool
	// Native destructor kills a live child and releases all retained pipes.
	release fn (u64) = no_release
}
pub fn (mut child Child) drop() { child.release(child.id) }
pub struct TraceSpan implements Drop { pub: id u64 release fn (u64) = no_release }
pub fn (mut span TraceSpan) drop() { span.release(span.id) }
fn no_release(_ u64) {}
pub interface Chunker { chunks_with_line_ending(content &Rope, ending LineEnding) []string }
pub interface WritePipe {
mut:
	write_all(bytes &[]u8) !
	flush() !
}
pub struct ReadLine { pub: text string eof bool }
pub interface ReadPipe { mut: read_line() !ReadLine }
pub interface ErrorPipe { mut: read_to_string() !string }
pub interface StatusWaiter { mut: wait() !bool }
pub interface Scheduler { mut: yield_now() }
pub struct IoCompletion {
pub:
	write_error ?string
	entries []BlameEntry
	stderr string
	success bool
}
// Translated four async closures. The native scheduler starts all four
// together, drains both pipes, and cancels on a read/status error. A write
// error is captured as a value until status has been checked.
pub struct IoCallbacks {
pub:
	write fn (&Child, &BlameSource, &Chunker, mut WritePipe) ! = write_stdin
	stdout fn (mut ReadPipe, mut Scheduler) ![]BlameEntry = read_stdout
	stderr fn (mut ErrorPipe) !string = read_stderr
	status fn (mut StatusWaiter) !bool = wait_for_status
}
pub interface CommitServices {
mut:
	get_messages(shas &[]Oid) !map[string]string
	get_tag_names(shas &[]Oid) !map[string][]string
	warn(message string)
}
pub struct CommitDetails { pub: messages map[string]string tags map[string][]string }
pub struct CommitCallbacks {
pub:
	messages fn (mut CommitServices, &[]Oid) !map[string]string = commit_messages
	tags fn (mut CommitServices, &[]Oid) map[string][]string = commit_tags
}
// Missing GitBinary, smol/futures scheduling, and commit services. Native
// implementations invoke these callbacks in concurrent joins; parsing,
// error precedence and result sorting remain executable in this module.
pub interface Host {
mut:
	trace_spawn(path &string) TraceSpan
	spawn(command &GitCommand) !Child
	join_io(child &Child, source &BlameSource, callbacks &IoCallbacks) !IoCompletion
	join_commit_details(shas &[]Oid, callbacks &CommitCallbacks) !CommitDetails
}

pub fn for_path(mut host Host, path &RepoPath, contents &Rope, ending LineEnding) !Blame {
	source := BlameSource{kind: .contents, contents: contents, line_ending: ending}
	entries := run_git_blame(mut host, path, &source)!
	return with_commit_details(mut host, entries)
}
pub fn for_path_at_revision(mut host Host, path &RepoPath, revision Oid) !Blame {
	source := BlameSource{kind: .revision, revision: revision}
	entries := run_git_blame(mut host, path, &source)!
	return with_commit_details(mut host, entries)
}
pub fn with_commit_details(mut host Host, entries []BlameEntry) !Blame {
	mut unique := map[string]bool{}
	mut shas := []Oid{}
	for entry in entries {
		key := entry.sha.str()
		if key !in unique { unique[key] = true; shas << entry.sha }
	}
	callbacks := CommitCallbacks{}
	details := host.join_commit_details(&shas, &callbacks)!
	mut sorted := entries.clone()
	sorted.sort(a.range.start < b.range.start)
	return Blame{entries: sorted, messages: details.messages, tag_names: details.tags}
}
pub fn commit_messages(mut services CommitServices, shas &[]Oid) !map[string]string {
	return services.get_messages(shas) or { return error('failed to get commit messages: ${err.msg()}') }
}
pub fn commit_tags(mut services CommitServices, shas &[]Oid) map[string][]string {
	return services.get_tag_names(shas) or {
		services.warn('failed to get commit tag names: ${err.msg()}')
		return map[string][]string{}
	}
}

fn spawn_blame(mut host Host, path &RepoPath, command &GitCommand) !Child {
	span := host.trace_spawn(&path.value)
	_ = span.id
	return host.spawn(command) or { return error('starting git blame process: ${err.msg()}') }
}
pub fn run_git_blame(mut host Host, path &RepoPath, source &BlameSource) ![]BlameEntry {
	mut args := ['blame', '--incremental']
	if source.kind == .contents { args << ['--contents', '-'] }
	else { args << source.revision.str() }
	args << '--'
	args << path.value.clone()
	command := GitCommand{args: args, stdin_piped: source.kind == .contents}
	child := spawn_blame(mut host, path, &command)!
	if !child.has_stdout { return error('failed to get stdout from git blame command') }
	if !child.has_stderr { return error('failed to get stderr from git blame command') }
	callbacks := IoCallbacks{}
	result := host.join_io(&child, source, &callbacks)!
	// Git closes stdin when it exits early, so its status is checked before the write error.
	if !result.success {
		trimmed := unicode_trim(&result.stderr)
		if trimmed == git_blame_no_commit_error || trimmed.contains(git_blame_no_path) { return []BlameEntry{} }
		return error('git blame process failed: ${result.stderr}')
	}
	if message := result.write_error { return error('writing contents to git blame: ${message}') }
	return result.entries
}

pub fn write_stdin(child &Child, source &BlameSource, chunker &Chunker, mut pipe WritePipe) ! {
	if source.kind == .contents {
		if !child.has_stdin { return error('failed to get pipe to stdin of git blame command') }
		contents := source.contents or { return error('missing contents source') }
		for chunk in chunker.chunks_with_line_ending(contents, source.line_ending) {
			bytes := chunk.bytes()
			pipe.write_all(&bytes)!
		}
		pipe.flush()!
	}
}
pub fn read_stdout(mut pipe ReadPipe, mut scheduler Scheduler) ![]BlameEntry {
	mut parser := new_parser()
	mut lines_read := u64(0)
	for {
		next := pipe.read_line() or { return error('reading git blame stdout: ${err.msg()}') }
		if next.eof { break }
		line := next.text
		mut end := line.len
		for end > 0 && line[end - 1] in [`\r`, `\n`] { end-- }
		parser.push_line(&line[..end])!
		lines_read++
		if lines_read % blame_parse_yield_interval == 0 { scheduler.yield_now() }
	}
	return parser.entries
}
pub fn read_stderr(mut pipe ErrorPipe) !string {
	return pipe.read_to_string() or { return error('reading git blame stderr: ${err.msg()}') }
}
pub fn wait_for_status(mut waiter StatusWaiter) !bool {
	return waiter.wait() or { return error('waiting for git blame process: ${err.msg()}') }
}
