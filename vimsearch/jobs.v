// SPDX-License-Identifier: GPL-3.0-or-later
module vimsearch

import sync.arc

pub enum JobKind {
	cursor
	find
	replace
}

// These owners are the exact captures of the source async closures. Cursor
// movement keeps a strong Vim entity; replacement uses cx.spawn's weak Vim and
// keeps its editor strong; every search-bar capture is weak.
pub struct Job implements Owned, Drop {
pub:
	kind      JobKind
	host      Host
	direction Direction
	count     u64
	confirm   bool
	options   SearchOptions
mut:
	futures          []Resource
	bar              []arc.Weak[vimsearch.Entity]
	strong_vim       []arc.Arc[vimsearch.VimCell]
	weak_vim         []arc.Weak[vimsearch.VimCell]
	editors          []arc.Arc[vimsearch.Entity]
	prior_selections []AnchorRange
	done             bool
}

pub fn poll_job(mut job Job) bool {
	if job.done { return true }
	ready := job.host.poll_search(&job.futures[0]) or {
		job.fail_native(err)
		return true
	}
	if !ready { return false }
	// `search.await` consumes the completed future before updating the entity.
	for job.futures.len > 0 {
		mut future := job.futures.pop()
		future.drop()
	}
	bar := job.bar[0].upgrade() or {
		job.fail('search bar entity was released before search completion')
		return true
	}
	match job.kind {
		.cursor {
			job.host.bar_select(bar.get(), job.direction, job.count)
			vim := &job.strong_vim[0]
			new_selections := job.host.selections(&vim.get().native)
			mut prior := []AnchorRange{}
			take_ranges(mut job.prior_selections, mut prior)
			job.host.search_motion(&vim.get().native, SearchMotion{ prior_selections: prior, new_selections: new_selections })
		}
		.find { job.host.bar_select(bar.get(), job.direction, 1) }
		.replace {
			if job.confirm {
				job.host.bar_command(bar.get(), .select_first_match)
			} else {
				job.host.bar_command(bar.get(), .select_last_match)
				job.host.bar_command(bar.get(), .replace_all)
				job.host.clear_search_ranges(job.editors[0].get())
				query := job.host.bar_query(bar.get())
				future := job.host.bar_search(bar.get(), &query, none, false)
				drop_owned(future)
				if vim := job.weak_vim[0].upgrade() {
					job.host.vim_command(&vim.get().native, .move_start_of_line)
					drop_owned(vim)
				}
				// Disable the `ONE_MATCH_PER_LINE` search option when finished, as
				// this is not properly supported outside of vim mode, and
				// not disabling it makes the "Replace All Matches" button
				// actually replace only the first match on each line.
				mut options := job.options
				options.clear(.one_match_per_line)
				job.host.bar_options(bar.get(), options)
			}
		}
	}
	drop_owned(bar)
	job.finish()
	return true
}

fn (mut job Job) fail_native(failure IError) {
	message := failure.msg().clone()
	job.fail(message)
	drop_owned(failure)
}

fn (mut job Job) fail(message string) {
	job.finish()
	job.host.log_error(&message)
	drop_owned(message)
}

fn (mut job Job) finish() {
	job.done = true
	for job.futures.len > 0 {
		mut value := job.futures.pop()
		value.drop()
	}
	for job.bar.len > 0 {
		mut value := job.bar.pop()
		value.drop()
	}
	for job.strong_vim.len > 0 {
		mut value := job.strong_vim.pop()
		value.drop()
	}
	for job.weak_vim.len > 0 {
		mut value := job.weak_vim.pop()
		value.drop()
	}
	for job.editors.len > 0 {
		mut value := job.editors.pop()
		value.drop()
	}
	job.prior_selections.clear()
}

@[markused]
fn (mut job Job) drop() {
	job.finish()
	release_resources(mut job.futures)
	release_entity_weaks(mut job.bar)
	release_vim_owners(mut job.strong_vim)
	release_vim_weaks(mut job.weak_vim)
	release_entity_owners(mut job.editors)
	release_ranges(mut job.prior_selections)
}

fn release_resources(mut values []Resource) { drop_owned(values) }

fn release_entity_weaks(mut values []arc.Weak[vimsearch.Entity]) { drop_owned(values) }

fn release_entity_owners(mut values []arc.Arc[vimsearch.Entity]) { drop_owned(values) }

fn release_vim_owners(mut values []arc.Arc[vimsearch.VimCell]) { drop_owned(values) }

fn release_vim_weaks(mut values []arc.Weak[vimsearch.VimCell]) { drop_owned(values) }

fn release_ranges(mut values []AnchorRange) { drop_owned(values) }
