// SPDX-License-Identifier: GPL-3.0-or-later
module gitrepository

pub struct GraphSender implements Drop {
	host Host
	id u64
mut:
	closed bool
}
pub struct OidSender implements Drop {
	host Host
	id u64
mut:
	closed bool
}

pub fn graph_sender(host Host, id u64) GraphSender { return GraphSender{host: host, id: id} }
pub fn oid_sender(host Host, id u64) OidSender { return OidSender{host: host, id: id} }
@[markused]
pub fn (mut sender GraphSender) drop() {
	if sender.closed { return }
	sender.closed = true
	core := sender.host.core.get(); core.api.close_channel(core.id, sender.id); sender.host.drop()
}
@[markused]
pub fn (mut sender OidSender) drop() {
	if sender.closed { return }
	sender.closed = true
	core := sender.host.core.get(); core.api.close_channel(core.id, sender.id); sender.host.drop()
}
fn (sender &GraphSender) send(commits []GraphCommit) ! { core := sender.host.core.get(); core.api.send_graph(core.id, sender.id, commits)! }
fn (sender &OidSender) send(oid Oid) ! { core := sender.host.core.get(); core.api.send_oid(core.id, sender.id, oid)! }

// repository.rs adapted L1085-L1086
// Runs `git rev-list --parents` to get the commit graph structure.
// Returns commit SHAs and their parent SHAs for building the graph visualization.
// end repository.rs adapted L1085-L1086
pub fn (repo &RealGitRepository) initial_graph_data(source LogSource, order LogOrder, sender GraphSender) ! {
	defer { drop_owned(sender) }
	git := repo.git_binary()
	defer { drop_owned(git) }
	mut args := ['log', graph_commit_format, order.as_arg()]
	for arg in source.get_args() { args << arg.clone() }
	command := git.build_command(&args)
	process := spawn_process(&repo.host, &command)!
	defer { drop_owned(process) }
	mut lines := []string{cap: graph_chunk_size}
	for {
		line := process.read_line()!
		if line == '' {
			if lines.len > 0 {
				commits := parse_initial_graph_output(&lines)
				sender.send(commits) or { repo.host.log('initial_graph_data: receiver dropped while sending commits') }
			}
			break
		}
		lines << line.trim_right('\n').clone()
		if lines.len >= graph_chunk_size {
			commits := parse_initial_graph_output(&lines)
			sender.send(commits) or { repo.host.log('initial_graph_data: receiver dropped while streaming commits'); break }
			lines.clear()
		}
	}
	output := process.wait()!
	if output.status != 0 {
		stderr := lossy_utf8(&output.stderr)
		if stderr == '' { return error('git log command failed with ${output.status}') }
		return error('git log command failed with ${output.status}: ${stderr}')
	}
}

pub fn (repo &RealGitRepository) search_commits(source LogSource, search SearchCommitArgs, sender OidSender) ! {
	defer { drop_owned(sender) }
	git := repo.git_binary()
	defer { drop_owned(git) }
	mut args := ['log', search_commit_format]
	hash_query := commit_hash_search_query(&search.query)
	if !hash_query.present {
		args << '--fixed-strings'
		if !search.case_sensitive { args << '--regexp-ignore-case' }
		args << ['--grep', search.query.clone()]
	}
	for arg in source.get_args() { args << arg.clone() }
	mut command := git.build_command(&args)
	command.stderr = .null_stream
	process := spawn_process(&repo.host, &command)!
	defer { drop_owned(process) }
	for {
		line := process.read_line()!
		if line == '' { break }
		sha := line.trim_right('\n')
		if hash_query.present && !sha.to_lower().starts_with(hash_query.value.to_lower()) { continue }
		if oid := Oid.from_str(&sha) { sender.send(oid) or { break } }
	}
	// A nonzero exit status is deliberately ignored by the Rust search path.
	process.wait()!
}

pub fn (repo &RealGitRepository) file_history_changed_files(paths []RepoPath, limit int) ![]FileHistoryChangedFileSets {
	git := repo.git_binary()
	defer { drop_owned(git) }
	if paths.len == 0 { return []FileHistoryChangedFileSets{} }
	if limit == 0 { return []FileHistoryChangedFileSets{len: paths.len} }
	mut args := ['log', '--max-count=${limit}', '--full-diff', '--no-renames', '--name-only', '-z', '--format=%x1e%H', '--']
	for path in paths { args << path.as_unix_str() }
	command := git.build_command(&args)
	output := repo.host.execute(&command)!
	ensure_output(&output, 'git log failed')!
	shallow_path := join_path(&repo.common_dir, 'shallow')
	shallow := read_shallow_file(&repo.host, &shallow_path)!
	mut boundaries := map[string]bool{}
	if shallow.present { for line in shallow.value.split_into_lines() { boundaries[line.trim(rust_whitespace)] = true } }
	stdout := lossy_utf8(&output.stdout)
	return parse_file_history_changed_files_output(&stdout, &paths, &boundaries)
}

pub struct CommitDataReader implements Drop {
	host Host
	request_sender u64
	task u64
}

@[markused]
pub fn (mut reader CommitDataReader) drop() {
	core := reader.host.core.get()
	core.api.close_channel(core.id, reader.request_sender)
	core.api.cancel_task(core.id, reader.task)
	reader.host.drop()
}

pub fn (reader &CommitDataReader) read(sha Oid) !CommitData {
	core := reader.host.core.get()
	reply := core.api.new_reply(core.id)!
	defer { core.api.close_channel(core.id, reply) }
	request := CommitDataRequest{sha: sha, response_id: reply}
	core.api.send_request(core.id, reader.request_sender, request) or { return error('commit data reader task closed') }
	response := core.api.receive_reply(core.id, reply) or { return error('commit data reader task dropped response') }
	if response.failure.present { return error(response.failure.value.clone()) }
	return response.data.clone()
}

pub fn (repo &RealGitRepository) commit_data_reader() !CommitDataReader {
	git := repo.git_binary()
	core := repo.host.core.get()
	queue := core.api.new_commit_queue(core.id, 64)!
	task := core.api.spawn_reader(core.id, git, queue.receiver, run_commit_data_reader) or {
		core.api.close_channel(core.id, queue.sender)
		core.api.close_channel(core.id, queue.receiver)
		return err
	}
	return CommitDataReader{host: repo.host.clone(), request_sender: queue.sender, task: task}
}

pub fn run_commit_data_reader(git GitBinary, receiver u64) ! {
	defer { drop_owned(git) }
	core := git.host.core.get()
	defer { core.api.close_channel(core.id, receiver) }
	mut command := git.build_command(&['cat-file', '--batch'])
	command.stdin = .pipe
	mut process := spawn_process(&git.host, &command) or { return error('starting git cat-file --batch process: ${err.msg()}') }
	defer { drop_owned(process) }
	for {
		first := core.api.receive_request(core.id, receiver, true) or { break }
		if !first.present { break }
		mut pending := [first.request]
		for pending.len < 64 {
			next := core.api.receive_request(core.id, receiver, false) or { break }
			if !next.present { break }
			pending << next.request
		}
		for request in pending {
			sha := request.sha.str()
			process.write_line(&sha)!
		}
		process.flush()!
		for request in pending {
			data := read_single_commit_response(&process, request.sha) or {
				failure := CommitResponse{failure: some_text(err.msg())}
				core.api.send_reply(core.id, request.response_id, failure) or {}
				continue
			}
			core.api.send_reply(core.id, request.response_id, CommitResponse{data: data}) or {}
		}
	}
	process.close_input()
	process.kill() or {}
}

pub fn read_single_commit_response(process &Process, sha Oid) !CommitData {
	header := process.read_line()!
	parts := header.trim(rust_whitespace).split(' ')
	if parts.len < 3 { return error('invalid cat-file header: ${header}') }
	if parts[1] == 'missing' { return error('object not found: ${sha.str()}') }
	if parts[1] != 'commit' { return error('expected commit object, got ${parts[1]}') }
	size := parse_size(&parts[2])!
	content := process.read_exact(size)!
	process.read_exact(1)!
	text := lossy_utf8(&content)
	return parse_cat_file_commit(sha, &text)
}
