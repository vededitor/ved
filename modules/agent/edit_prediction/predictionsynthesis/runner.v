// SPDX-License-Identifier: GPL-3.0-or-later
module predictionsynthesis

import modules.llm.providers.anthropicclient as wire
import os
import modules.agent.edit_prediction.predictionanthropic
import modules.agent.edit_prediction.reorderpatch
import sync.arc

pub fn run_synthesize(config SynthesizeConfig, paths &Paths, mut host Host, mut llm predictionanthropic.Host, mut scheduler Scheduler) ! {
	mut state := if config.fresh { SynthesizeState{} } else { load(paths, mut host) }
	host.create_directory(&config.output_dir)!
	host.create_directory(&paths.failed_directory)!
	// Create "latest_failed" symlink pointing to this run's failed directory
	if host.is_symlink(&paths.latest_failed_directory) {
		host.remove_file(&paths.latest_failed_directory)!
	}
	host.symlink_directory(&paths.failed_directory, &paths.latest_failed_directory)!
	host.set_total_examples(config.count * u64(config.repo_urls.len))
	client := arc.new(predictionanthropic.new_plain(mut llm)!)
	shared_config := arc.new(config)
	mut futures := []RepoFuture{}
	for url in shared_config.get().repo_urls {
		task := RepoTask{ client: client.clone(), config: shared_config.clone(), paths: paths.clone(), repo_url: url.clone(), state: state.take_repo_state(&url) }
		futures << scheduler.spawn(task)
	}
	mut errors := []string{}
	for futures.len > 0 {
		completed := scheduler.next_completed(&futures, mut host, mut llm)
		mut found := false
		for index in 0 .. futures.len {
			if futures[index].owner.get().id == completed.future_id {
				futures.delete(index)
				found = true
				break
			}
		}
		assert found, 'scheduler completed an unknown synthesis future'
		if failure := completed.failure {
			errors << failure.clone()
		} else {
			assert completed.states.len == 1, 'successful synthesis future has exactly one repository state'
			state.merge_repo_state(completed.repo_url.clone(), completed.states[0].clone())
		}
	}
	state.save(paths, mut host)!
	host.finalize_progress()
	if errors.len > 0 { return error(errors[0]) }
}

pub fn execute_repo_task(task RepoTask, future_id u64, mut host Host, mut llm predictionanthropic.Host) RepoCompletion {
	result := synthesize_repo(task.client.get(), task.state.clone(), task.config.get(), &task.repo_url, &task.paths, mut host, mut llm) or {
		return RepoCompletion{ future_id: future_id, repo_url: task.repo_url.clone(), failure: err.msg() }
	}
	return RepoCompletion{ future_id: future_id, repo_url: task.repo_url.clone(), states: [result] }
}

fn clone_repository(url &string, mut host Host) !string {
	label := 'clone ${*url}'
	progress := host.start_progress(&label)
	_ = progress.owner.get().id
	return host.ensure_repo_cloned(url)!
}

fn list_with_progress(path &string, url &string, count u64, skip u64, mut host Host) ![]CommitInfo {
	label := '${repo_name_from_url(url)}: list-commits'
	progress := host.start_progress(&label)
	_ = progress.owner.get().id
	return list_commits(path, count, skip, mut host)!
}

pub fn synthesize_repo(client &predictionanthropic.PlainLlmClient, state RepoState, config &SynthesizeConfig, url &string, paths &Paths, mut host Host, mut llm predictionanthropic.Host) !RepoState {
	mut state_slot := [state]
	repo_path := clone_repository(url, mut host)!
	mut generated := u64(0)
	mut skipped := u64(0)
	mut complete := false
	for !complete {
		commits := list_with_progress(&repo_path, url, config.max_commits, skipped, mut host)!
		if commits.len == 0 { break }
		skipped += u64(commits.len)
		for commit in commits {
			if generated >= config.count {
				complete = true
				break
			}
			if !config.fresh && state_slot[0].is_processed(&commit.sha) { continue }
			if should_skip_commit(&commit) { continue }
			repo_name := repo_name_from_url(url)
			assert commit.sha.len >= 8
			label := '${repo_name}: ${commit.sha[..8]} ${truncate_message(&commit.message, 40)}'
			progress := host.start_progress(&label)
			// Single Claude call to identify and copy hunks
			analyzing := 'analyzing...'
			progress.substatus(&analyzing)
			response := analyze_commit(client, url, &commit, progress.clone(), mut llm) or {
				info := 'error: ${err.msg()}'
				progress.info(&info, .warning)
				state_slot[0].mark_processed(&commit.sha, 0)
				continue
			}
			if response.values.len == 0 {
				info := 'no pattern'
				progress.info(&info, .normal)
				state_slot[0].mark_processed(&commit.sha, 0)
				continue
			}
			// Validate and build the example
			validating := 'validating...'
			progress.substatus(&validating)
			if spec := build_example(url, &commit, &repo_path, &response.values[0], mut host) {
				filename := '${repo_name}--${host.local_timestamp(false)}.md'
				path := os.join_path(config.output_dir, filename)
				markdown := spec.to_markdown()
				host.write_text(&path, &markdown)!
				generated++
				progress.info(&filename, .normal)
			} else {
				reason := err.msg()
				level := 'debug'
				message := 'Example rejected: ${reason}'
				host.log(&level, &message)
				filename := '${repo_name}--${host.local_timestamp(true)}.md'
				path := os.join_path(paths.failed_directory, filename)
				content := format_rejected_example(&response.values[0], &reason)
				host.write_text(&path, &content) or {
					warning := 'warn'
					message_text := 'Failed to write rejected example: ${err.msg()}'
					host.log(&warning, &message_text)
				}
				info := 'rejected: ${filename}'
				progress.info(&info, .warning)
			}
			state_slot[0].mark_processed(&commit.sha, 1)
		}
	}
	return state_slot.pop()
}

pub fn list_commits(path &string, count u64, skip u64, mut host Host) ![]CommitInfo {
	args := ['log', '--no-merges', '--skip=${skip}', '-${count}', '--format=%H|%P|%s']
	output := host.run_git(path, &args)!
	mut commits := []CommitInfo{}
	for line in reorderpatch.source_lines(&output) {
		first := line.index('|') or { continue }
		rest := &line[first + 1..]
		second := rest.index('|') or { continue }
		sha := line[..first].clone()
		parents := (*rest)[..second].fields()
		if parents.len == 0 { continue }
		parent := parents[0].clone()
		// Get standard diff (for skip checks)
		diff_args := ['show', '--format=', sha.clone()]
		diff := host.run_git(path, &diff_args) or { ''.to_owned() }
		// Get expanded diff with 30 lines of context
		expanded_args := ['show', '-U30', '--format=', sha.clone()]
		expanded := host.run_git(path, &expanded_args) or { ''.to_owned() }
		commits << CommitInfo{ sha: sha, parent_sha: parent, message: (*rest)[second + 1..].clone(), diff: diff, expanded_diff: expanded }
	}
	return commits
}

pub fn analyze_commit(client &predictionanthropic.PlainLlmClient, url &string, commit &CommitInfo, progress StepProgress, mut llm predictionanthropic.Host) !OptionalClaudeResponse {
	prompt := build_prompt(url, commit)
	messages := [wire.Message{ role: .user, content: [wire.RequestContent{ kind: .text, text: prompt }] }]
	mut sink := AnalysisProgress{ step: progress }
	model := 'claude-sonnet-4-5'
	response := client.generate_streaming(&model, 8192, messages, mut sink, mut llm)!
	// Extract text content from response
	mut parts := []string{}
	for block in response.content { if block.kind == .text { parts << block.text.clone() } }
	text := parts.join('\n')
	return parse_claude_response(&text)!
}
