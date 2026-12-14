// SPDX-License-Identifier: GPL-3.0-or-later
module predictionsynthesis

import modules.agent.edit_prediction.predictionanthropic
import modules.agent.edit_prediction.predictionudiff
import sync.arc

pub struct SynthesizeConfig implements Owned, IClone {
pub:
	repo_urls []string
	/// Number of examples to generate per repository
	count       u64
	max_commits u64
	output_dir  string
	fresh       bool
}

pub struct Paths implements IClone {
pub:
	state_file              string
	failed_directory        string
	latest_failed_directory string
}

pub struct SynthesizeState implements IClone {
pub mut:
	repositories map[string]RepoState
}

pub struct RepoState implements Owned, IClone {
pub mut:
	processed_commits  map[string]bool
	examples_generated u64
}

struct StoredState {
	repositories map[string]StoredRepoState @[required]
}

struct StoredRepoState {
	processed_commits  []string @[required]
	examples_generated u64      @[required]
}

pub struct CommitInfo implements IClone {
pub:
	sha           string
	parent_sha    string
	message       string
	diff          string
	expanded_diff string
}

/// Claude's response parsed into structured form
pub struct ClaudeResponse implements Owned, IClone {
pub:
	name                 string
	reasoning            string
	edit_history_hunks   []string
	expected_patch_hunks []string
}

pub struct OptionalClaudeResponse {
pub:
	values []ClaudeResponse
}

pub enum InfoStyle {
	normal
	warning
}

pub struct SynthesisResource implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

pub fn (mut resource SynthesisResource) drop() { resource.release(resource.id) }

pub fn resource(id u64, release fn (u64)) arc.Arc[SynthesisResource] {
	return arc.new(SynthesisResource{ id: id, release: release })
}

pub struct StepProgress implements Owned {
pub:
	owner         arc.Arc[SynthesisResource]
	set_substatus fn (&SynthesisResource, &string)            @[required]
	set_info      fn (&SynthesisResource, &string, InfoStyle) @[required]
}

pub fn (step &StepProgress) clone() StepProgress {
	return StepProgress{ owner: step.owner.clone(), set_substatus: step.set_substatus, set_info: step.set_info }
}

pub fn (step &StepProgress) substatus(text &string) { step.set_substatus(step.owner.get(), text) }

pub fn (step &StepProgress) info(text &string, style InfoStyle) {
	step.set_info(step.owner.get(), text, style)
}

struct AnalysisProgress implements Owned {
	step StepProgress
}

fn (mut progress AnalysisProgress) on_progress(bytes u64, text &string) {
	_ = text.len
	status := 'analyzing: ${f64(bytes) / 1000.0:.1f}K'
	progress.step.substatus(&status)
}

pub struct RepoTask implements Owned {
pub:
	client   arc.Arc[predictionanthropic.PlainLlmClient]
	config   arc.Arc[SynthesizeConfig]
	paths    Paths
	repo_url string
	state    RepoState
}

pub struct RepoFuture implements Owned {
pub:
	owner arc.Arc[SynthesisResource]
}

pub struct RepoCompletion {
pub:
	future_id u64
	repo_url  string
	states    []RepoState
	failure   ?string
}

// The native scheduler owns each concrete task until execute_repo_task finishes
// or its future is canceled. Completed futures are yielded in readiness order.
pub interface Scheduler {
mut:
	spawn(task RepoTask) RepoFuture
	next_completed(futures &[]RepoFuture, mut host Host, mut llm predictionanthropic.Host) RepoCompletion
}

pub interface Host {
	differ() predictionudiff.Differ
mut:
	read_text(path &string) !string
	write_text(path &string, text &string) !
	create_directory(path &string) !
	is_symlink(path &string) bool
	remove_file(path &string) !
	symlink_directory(target &string, link &string) !
	ensure_repo_cloned(url &string) !string
	run_git(path &string, arguments &[]string) !string
	local_timestamp(milliseconds bool) string
	set_total_examples(total u64)
	start_progress(label &string) StepProgress
	finalize_progress()
	log(level &string, text &string)
}
