// SPDX-License-Identifier: GPL-3.0-or-later
module worktreepicker

fn git_output(host &Host, binary &string, directory &string, args []string) !TaskLease {
	return host.start(&Request{ operation: .git_command, binary: text(binary.clone()), path: directory.clone(), arguments: args })
}

pub fn last_output_field(output &string) string { return output.trim_string_right('\n') }

fn configured_worktree(host &Host, binary &string, directory &string) !TaskLease {
	return git_output(host, binary, directory, ['--git-dir', '.', 'config', '-z', '--default=',
		'--get', 'core.worktree'])
}

fn current_branch_name(host &Host, path &string, binary &string) !TaskLease {
	return git_output(host, binary, path, ['symbolic-ref', '--quiet', 'HEAD'])
}

fn checkout_branch_name(host &Host, checkout DeltaCheckout, name string, style PathStyle) !BranchTask {
	path := checkout.checkout_path.value.clone()
	head_name := 'HEAD'
	head := join_path(&checkout.repository_dir, &head_name, style)
	task := host.start(&Request{ operation: .is_file, path: head })!
	return BranchTask{ checkout: checkout, name: name, path: path, style: style, task: task }
}

fn poll_branch(host &Host, mut job BranchTask, binary &Text) (bool, Text) {
	r := job.task.poll()
	if !r.ready { return false, Text{} }
	job.task.drop()
	if r.failed || r.cancelled { return true, Text{} }
	if job.phase == 0 {
		if !r.boolean { return true, Text{} }
		head_name := 'HEAD'
		head := join_path(&job.checkout.repository_dir, &head_name, job.style)
		job.task = host.start(&Request{ operation: .load_file, path: head }) or { return true, Text{} }
		job.phase = 1
		return false, Text{}
	}
	if job.phase == 1 {
		if !invalid_head(&r.text) { return true, parsed_head_branch(&r.text) }
		if !binary.present { return true, Text{} }
		job.task = current_branch_name(host, &job.path, &binary.value) or { return true, Text{} }
		job.phase = 2
		return false, Text{}
	}
	return true, parsed_symbolic_branch(&r.text)
}

// Keep owned parse temporaries in their own return scope. The pinned compiler
// emits duplicate cleanup for a moved-or-retained string inside the nested
// tuple-return continuation branch; these pure helpers preserve the same parsing.
fn invalid_head(value &Text) bool {
	return value.present && value.value.trim_space() == 'ref: refs/heads/.invalid'
}

fn parsed_head_branch(value &Text) Text {
	if !value.present { return Text{} }
	normalized := value.value.trim_space()
	if !normalized.starts_with('ref: refs/heads/') { return Text{} }
	return text(normalized[16..])
}

fn parsed_symbolic_branch(value &Text) Text {
	if !value.present { return Text{} }
	normalized := value.value.trim_right('\n\r')
	if !normalized.starts_with('refs/heads/') || normalized.len == 11 { return Text{} }
	return text(normalized[11..])
}

fn verified_source_checkout(host &Host, candidate &string, common &string, binary &string, tried_config bool, style PathStyle) !SourceTask {
	task := host.start(&Request{ operation: .canonicalize, path: candidate.clone() })!
	return SourceTask{ common_dir: common.clone(), binary: binary.clone(), candidate: candidate.clone(), tried_config: tried_config, style: style, task: task }
}

fn source_checkout_path(host &Host, common &string, binary &string, style PathStyle) !SourceTask {
	identity := host.identity_path(common, style)
	if identity != *common {
		return verified_source_checkout(host, &identity, common, binary, false, style)
	}
	task := configured_worktree(host, binary, common)!
	return SourceTask{ common_dir: common.clone(), binary: binary.clone(), phase: 8, tried_config: true, style: style, task: task }
}

fn load_source_checkout(host &Host, common &string, binary &string, style PathStyle) !SourceTask {
	return source_checkout_path(host, common, binary, style)
}

fn source_fallback(host &Host, mut job SourceTask) bool {
	if job.tried_config { return true }
	job.tried_config = true
	job.phase = 8
	job.task = configured_worktree(host, &job.binary, &job.common_dir) or { return true }
	return false
}

fn source_head(host &Host, mut job SourceTask) bool {
	if job.git_dir != job.common_dir { return source_fallback(host, mut job) }
	head_name := 'HEAD'
	head := join_path(&job.git_dir, &head_name, job.style)
	job.task = host.start(&Request{ operation: .is_file, path: head }) or { return true }
	job.phase = 5
	return false
}

fn poll_source(host &Host, mut job SourceTask) (bool, ?GroupCheckout) {
	r := job.task.poll()
	if !r.ready { return false, none }
	job.task.drop()
	if r.failed || r.cancelled {
		if job.phase >= 5 && job.phase <= 7 {
			return true, GroupCheckout{ path: job.candidate.clone(), name: 'main worktree', is_source: true }
		}
		return source_fallback(host, mut job), none
	}
	match job.phase {
		0 {
			if !r.text.present { return source_fallback(host, mut job), none }
			job.candidate = r.text.value.clone()
			job.task = git_output(host, &job.binary, &job.candidate, ['rev-parse',
				'--is-inside-work-tree', '--show-prefix', '--git-common-dir']) or { return source_fallback(host, mut job), none }
			job.phase = 1
		}
		1 {
			if !r.text.present || !r.text.value.starts_with('true\n\n') {
				return source_fallback(host, mut job), none
			}
			field := last_output_field(&r.text.value[6..])
			path := join_path(&job.candidate, &field, job.style)
			job.task = host.start(&Request{ operation: .canonicalize, path: path }) or { return source_fallback(host, mut job), none }
			job.phase = 2
		}
		2 {
			if !r.text.present || r.text.value != job.common_dir {
				return source_fallback(host, mut job), none
			}
			git_name := '.git'
			if join_path(&job.candidate, &git_name, job.style) == job.common_dir {
				job.git_dir = r.text.value.clone()
				return source_head(host, mut job), none
			}
			job.task = git_output(host, &job.binary, &job.candidate, ['rev-parse', '--absolute-git-dir']) or { return source_fallback(host, mut job), none }
			job.phase = 3
		}
		3 {
			if !r.text.present { return source_fallback(host, mut job), none }
			job.task = host.start(&Request{ operation: .canonicalize, path: last_output_field(&r.text.value) }) or { return source_fallback(host, mut job), none }
			job.phase = 4
		}
		4 {
			if !r.text.present { return source_fallback(host, mut job), none }
			job.git_dir = r.text.value.clone()
			return source_head(host, mut job), none
		}
		5 {
			if !r.boolean {
				return true, GroupCheckout{ path: job.candidate.clone(), name: 'main worktree', is_source: true }
			}
			head_name := 'HEAD'
			head := join_path(&job.git_dir, &head_name, job.style)
			job.task = host.start(&Request{ operation: .load_file, path: head }) or { return true, GroupCheckout{ path: job.candidate.clone(), name: 'main worktree', is_source: true } }
			job.phase = 6
		}
		6 {
			if invalid_head(&r.text) {
				job.task = current_branch_name(host, &job.candidate, &job.binary) or { return true, GroupCheckout{ path: job.candidate.clone(), name: 'main worktree', is_source: true } }
				job.phase = 7
				return false, none
			}
			return true, GroupCheckout{ path: job.candidate.clone(), name: 'main worktree', branch: parsed_head_branch(&r.text), is_source: true }
		}
		7 {
			return true, GroupCheckout{ path: job.candidate.clone(), name: 'main worktree', branch: parsed_symbolic_branch(&r.text), is_source: true }
		}
		8 {
			value := r.text.value.trim_string_right('\x00')
			if !r.text.present || value.len == 0 { return true, none }
			job.candidate = join_path(&job.common_dir, &value, job.style)
			job.task = host.start(&Request{ operation: .canonicalize, path: job.candidate.clone() }) or { return true, none }
			job.phase = 0
		}
		else { return true, none }
	}
	return false, none
}

fn load_delta_checkouts(host &Host, common &string, listed &string, include_source bool, repository_id u64) !GroupLoad {
	task := host.start(&Request{ operation: .git_binary, entity_id: repository_id })!
	return GroupLoad{ common_dir: common.clone(), listed_common_dir: listed.clone(), include_source: include_source, tasks: [task] }
}

fn (mut picker WorktreePicker) poll_group(now u64) {
	if picker.group_load.len == 0 { return }
	mut g := picker.group_load.pop()
	host := picker.delegate.host.clone()
	if g.phase == 0 {
		mut task := g.tasks.pop()
		r := task.poll()
		if !r.ready {
			g.tasks << task
			picker.group_load << g
			return
		}
		task.drop()
		g.binary = r.text.clone()
		if g.include_source && g.binary.present {
			if source := load_source_checkout(&host, &g.common_dir, &g.binary.value, picker.delegate.path_style) {
				g.source << source
			} else {
				host.log(err.msg())
			}
		}
		if discovery := host.start(&Request{ operation: .discover_checkouts, path: g.common_dir.clone(), other_path: text(g.listed_common_dir.clone()) }) {
			g.tasks << discovery
		} else {
			host.log(err.msg())
			g.discovery_done = true
		}
		g.phase = 1
	}
	if g.tasks.len > 0 {
		mut discovery := g.tasks.pop()
		r := discovery.poll()
		if r.ready {
			discovery.drop()
			g.discovery_done = true
			if !r.failed && !r.cancelled { g.pending = r.checkouts.clone() }
		} else {
			g.tasks << discovery
		}
	}
	fill_branch_jobs(&host, mut g, picker.delegate.path_style)
	mut branches := []BranchTask{}
	for g.branches.len > 0 {
		mut job := g.branches.pop_left()
		done, branch := poll_branch(&host, mut job, &g.binary)
		if done {
			g.results << GroupCheckout{ path: job.path.clone(), name: job.name.clone(), branch: branch }
		} else {
			branches << job
		}
	}
	g.branches = branches
	// Refill completed slots in this wakeup so pending checkouts always have
	// an active native future capable of waking the foreground executor.
	fill_branch_jobs(&host, mut g, picker.delegate.path_style)
	if g.source.len > 0 {
		mut source := g.source.pop()
		done, result := poll_source(&host, mut source)
		if done {
			if value := result {
				if g.applied {
					apply_group_checkouts(mut picker, [value])
				} else {
					g.results << value
				}
			}
		} else {
			g.source << source
		}
	}
	if g.discovery_done && g.pending.len == 0 && g.branches.len == 0 && !g.applied {
		if g.deadline == 0 { g.deadline = now + source_checkout_wait_ms }
		if g.source.len == 0 || now >= g.deadline {
			g.results.sort(a.name < b.name)
			apply_group_checkouts(mut picker, g.results.clone())
			g.results.clear()
			g.applied = true
		}
	}
	if !g.applied || g.source.len > 0 { picker.group_load << g }
}

fn ensure_checkout_available(host &Host, path &string) !TaskLease {
	return host.start(&Request{ operation: .canonicalize, path: path.clone() })
}

fn report_checkout_open_error(d &WorktreePickerDelegate, message &string) {
	if d.workspace_id() != 0 {
		d.host.action(&Action{ kind: .show_error, workspace_id: d.workspace_id(), command: 'worktree switch', message: message.clone() })
	}
}

fn fill_branch_jobs(host &Host, mut g GroupLoad, style PathStyle) {
	for g.pending.len > 0 && g.branches.len < max_concurrent_branch_lookups {
		checkout := g.pending.pop_left()
		if !checkout.checkout_path.present { continue }
		mut name := ''
		if checkout.is_delta_clone {
			r := host.query(&Query{ kind: .delta_short_name, path: checkout.checkout_path.value.clone(), checkout: checkout.clone(), path_style: style })
			name = if r.text.present {
				r.text.value.clone()
			} else {
				host.compact_path(&checkout.checkout_path.value)
			}
		} else {
			anchor := text(host.identity_path(&g.common_dir, style))
			name = worktree_row_name(host, &GitWorktree{ path: checkout.checkout_path.value.clone() }, &anchor, &Text{}, style)
		}
		if branch := checkout_branch_name(host, checkout, name, style) {
			g.branches << branch
		} else {
			host.log(err.msg())
		}
	}
}
