// SPDX-License-Identifier: GPL-3.0-or-later
module predictionsynthesis

import json2

pub fn load(paths &Paths, mut host Host) SynthesizeState {
	text := host.read_text(&paths.state_file) or { return SynthesizeState{} }
	stored := json2.decode[StoredState](text) or { return SynthesizeState{} }
	mut repositories := map[string]RepoState{}
	for url, value in stored.repositories {
		mut processed := map[string]bool{}
		for sha in value.processed_commits { processed[sha] = true }
		repositories[url] = RepoState{ processed_commits: processed, examples_generated: value.examples_generated }
	}
	return SynthesizeState{ repositories: repositories }
}

pub fn (state &SynthesizeState) save(paths &Paths, mut host Host) ! {
	mut repositories := map[string]StoredRepoState{}
	for url, value in state.repositories {
		repositories[url] = StoredRepoState{ processed_commits: value.processed_commits.keys(), examples_generated: value.examples_generated }
	}
	text := json2.encode(StoredState{ repositories: repositories }, prettify: true, indent_string: '  ')
	host.write_text(&paths.state_file, &text)!
}

pub fn (mut state SynthesizeState) take_repo_state(url &string) RepoState {
	value := state.repositories[*url] or { return RepoState{} }
	result := value.clone()
	state.repositories.delete(*url)
	return result
}

pub fn (mut state SynthesizeState) merge_repo_state(url string, value RepoState) {
	state.repositories[url] = value
}

pub fn (state &RepoState) is_processed(sha &string) bool { return *sha in state.processed_commits }

pub fn (mut state RepoState) mark_processed(sha &string, count u64) {
	state.processed_commits[*sha] = true
	state.examples_generated += count
}
