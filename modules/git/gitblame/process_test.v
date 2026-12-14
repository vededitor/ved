module gitblame

#include "@VMODROOT/modules/git/gitblame/lease_probe.h"
fn C.gitblame_reset()
fn C.gitblame_release(u64)
fn C.gitblame_release_count(int) int
fn release_test(id u64) { C.gitblame_release(id) }

struct MockWriter {
mut:
	bytes []u8
	fail bool
	flushed bool
}
fn (mut writer MockWriter) write_all(bytes &[]u8) ! {
	if writer.fail { return error('closed pipe') }
	writer.bytes << bytes
}
fn (mut writer MockWriter) flush() ! { writer.flushed = true }
struct MockReader { mut: lines []string index int fail bool }
fn (mut reader MockReader) read_line() !ReadLine {
	if reader.fail { return error('bad stdout') }
	if reader.index == reader.lines.len { return ReadLine{eof: true} }
	text := reader.lines[reader.index].clone()
	reader.index++
	return ReadLine{text: text}
}
struct MockErrors { text string fail bool }
fn (mut reader MockErrors) read_to_string() !string {
	if reader.fail { return error('bad stderr') }
	return reader.text.clone()
}
struct MockStatus { success bool fail bool }
fn (mut waiter MockStatus) wait() !bool {
	if waiter.fail { return error('bad wait') }
	return waiter.success
}
struct MockScheduler { mut: yields int }
fn (mut scheduler MockScheduler) yield_now() { scheduler.yields++ }
struct MockChunker {}
fn (_ &MockChunker) chunks_with_line_ending(content &Rope, ending LineEnding) []string {
	mut chunks := []string{}
	for chunk in content.chunks {
		chunks << if ending == .windows { chunk.replace('\n', '\r\n') } else { chunk.clone() }
	}
	return chunks
}
struct MockCommits {
mut:
	messages_fail bool
	tags_fail bool
	warnings []string
	seen []Oid
}
fn (mut service MockCommits) get_messages(shas &[]Oid) !map[string]string {
	service.seen = shas.clone()
	if service.messages_fail { return error('message failure') }
	mut result := map[string]string{}
	for sha in *shas { result[sha.str()] = 'commit message' }
	return result
}
fn (mut service MockCommits) get_tag_names(shas &[]Oid) !map[string][]string {
	if service.tags_fail { return error('tag failure') }
	mut result := map[string][]string{}
	for sha in *shas { result[sha.str()] = ['tag'] }
	return result
}
fn (mut service MockCommits) warn(message string) { service.warnings << message }

struct MockHost {
mut:
	lines []string
	stderr string
	success bool = true
	write_fail bool
	read_fail bool
	stderr_fail bool
	status_fail bool
	spawn_fail bool
	has_stdout bool = true
	has_stderr bool = true
	has_stdin bool = true
	commands []GitCommand
	written []u8
	flushed bool
	yields int
	commits MockCommits
}
fn (mut host MockHost) trace_spawn(path &string) TraceSpan {
	assert path.len > 0
	return TraceSpan{id: 1, release: release_test}
}
fn (mut host MockHost) spawn(command &GitCommand) !Child {
	host.commands << command.clone()
	assert command.kill_on_drop && command.stdout_piped && command.stderr_piped
	if host.spawn_fail { return error('spawn failure') }
	return Child{id: 2, has_stdin: host.has_stdin, has_stdout: host.has_stdout, has_stderr: host.has_stderr, release: release_test}
}
fn (mut host MockHost) join_io(child &Child, source &BlameSource, callbacks &IoCallbacks) !IoCompletion {
	assert C.gitblame_release_count(1) == 1
	assert C.gitblame_release_count(2) == 0
	mut writer := MockWriter{fail: host.write_fail}
	chunker := Chunker(MockChunker{})
	mut writer_iface := WritePipe(&writer)
	mut write_error := ?string(none)
	callbacks.write(child, source, &chunker, mut writer_iface) or { write_error = err.msg() }
	host.written = writer.bytes.clone()
	host.flushed = writer.flushed
	mut reader := MockReader{lines: host.lines.clone(), fail: host.read_fail}
	mut scheduler := MockScheduler{}
	mut reader_iface := ReadPipe(&reader)
	mut scheduler_iface := Scheduler(&scheduler)
	entries := callbacks.stdout(mut reader_iface, mut scheduler_iface)!
	host.yields = scheduler.yields
	mut error_reader := MockErrors{text: host.stderr.clone(), fail: host.stderr_fail}
	stderr := callbacks.stderr(mut error_reader)!
	mut waiter := MockStatus{success: host.success, fail: host.status_fail}
	success := callbacks.status(mut waiter)!
	return IoCompletion{write_error: write_error, entries: entries, stderr: stderr, success: success}
}
fn (mut host MockHost) join_commit_details(shas &[]Oid, callbacks &CommitCallbacks) !CommitDetails {
	mut services := CommitServices(&host.commits)
	messages := callbacks.messages(mut services, shas)!
	tags := callbacks.tags(mut services, shas)
	return CommitDetails{messages: messages, tags: tags}
}

fn test_contents_command_sort_unique_details_and_child_cleanup() {
	C.gitblame_reset()
	mut host := MockHost{lines: ['a 1 8 1\r\n','author Name\n','filename file\n','a 2 1 1\n','filename file\n']}
	path := RepoPath{value: 'path with spaces'}
	content := Rope{chunks: ['one\n', 'two\n']}
	blame := for_path(mut host, &path, &content, .windows) or { panic(err) }
	assert host.commands[0].args == ['blame','--incremental','--contents','-','--','path with spaces']
	assert host.commands[0].stdin_piped && host.flushed
	assert host.written.bytestr() == 'one\r\ntwo\r\n'
	assert blame.entries.len == 2 && blame.entries[0].range.start == 0 && blame.entries[1].range.start == 7
	assert host.commits.seen.len == 1 && blame.messages.len == 1 && blame.tag_names.len == 1
	assert C.gitblame_release_count(1) == 1 && C.gitblame_release_count(2) == 1
	assert content.chunks.len == 2 && path.value == 'path with spaces'
}
fn test_revision_command_and_parse_yield_interval() {
	C.gitblame_reset()
	mut host := MockHost{}
	for i in 0..256 { host.lines << 'a 1 ${i + 1} 1\n'; host.lines << 'filename f\n' }
	hex := 'abc'
	revision := parse_oid(&hex) or { panic(err) }
	path := RepoPath{value: 'f'}
	blame := for_path_at_revision(mut host, &path, revision) or { panic(err) }
	assert host.commands[0].args == ['blame','--incremental',revision.str(),'--','f']
	assert !host.commands[0].stdin_piped && !host.flushed && host.written.len == 0
	assert host.yields == 1 && blame.entries.len == 256
	assert C.gitblame_release_count(2) == 1
}
fn test_process_status_precedes_write_error() {
	path := RepoPath{value: 'f'}
	content := Rope{chunks: ['contents']}
	for message in ['\u2003fatal: no such ref: HEAD\n', 'fatal: no such path f in HEAD'] {
		C.gitblame_reset()
		mut host := MockHost{write_fail: true, success: false, stderr: message.clone()}
		blame := for_path(mut host, &path, &content, .unix) or { panic(err) }
		assert blame.entries.len == 0 && C.gitblame_release_count(2) == 1
	}
	C.gitblame_reset()
	mut failed := MockHost{write_fail: true, success: false, stderr: 'fatal: different\n'}
	for_path(mut failed, &path, &content, .unix) or {
		assert err.msg() == 'git blame process failed: fatal: different\n'
		assert C.gitblame_release_count(2) == 1
		return
	}
	assert false
}
fn test_io_errors_and_missing_pipes_release_owner() {
	path := RepoPath{value: 'f'}
	content := Rope{chunks: ['contents']}
	mut hosts := [MockHost{write_fail: true}, MockHost{read_fail: true}, MockHost{stderr_fail: true}, MockHost{status_fail: true}, MockHost{has_stdout: false}, MockHost{has_stderr: false}, MockHost{has_stdin: false}, MockHost{spawn_fail: true}]
	errors := ['writing contents to git blame: closed pipe','reading git blame stdout: bad stdout','reading git blame stderr: bad stderr','waiting for git blame process: bad wait','failed to get stdout from git blame command','failed to get stderr from git blame command','writing contents to git blame: failed to get pipe to stdin of git blame command','starting git blame process: spawn failure']
	for i in 0..hosts.len {
		C.gitblame_reset()
		for_path(mut hosts[i], &path, &content, .unix) or {
			assert err.msg() == errors[i]
			assert C.gitblame_release_count(1) == 1
			assert C.gitblame_release_count(2) == if i == 7 { 0 } else { 1 }
			continue
		}
		assert false
	}
}
fn test_commit_tag_failure_is_logged_and_message_failure_propagates() {
	C.gitblame_reset()
	mut host := MockHost{lines: ['a 1 1 1','filename f'], commits: MockCommits{tags_fail: true}}
	path := RepoPath{value: 'f'}
	blame := for_path_at_revision(mut host, &path, Oid{}) or { panic(err) }
	assert blame.entries.len == 1 && blame.tag_names.len == 0
	assert host.commits.warnings == ['failed to get commit tag names: tag failure']
	C.gitblame_reset()
	mut failed := MockHost{commits: MockCommits{messages_fail: true}}
	for_path_at_revision(mut failed, &path, Oid{}) or {
		assert err.msg() == 'failed to get commit messages: message failure'
		assert C.gitblame_release_count(2) == 1
		return
	}
	assert false
}
