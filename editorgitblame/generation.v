// SPDX-License-Identifier: GPL-3.0-or-later
module editorgitblame

import sync.arc

struct PendingBlame {
	snapshot     BufferSnapshot
	subscription arc.Arc[NativeEntity]
	remote       RemoteUrl
	request      ?arc.Arc[NativeEntity]
mut:
	ready    bool
	response ?BlameResponse
}

struct GenerationTask {
	project arc.Weak[NativeEntity]
	buffers []arc.Weak[NativeEntity]
	worker  arc.Arc[NativeEntity]
mut:
	next_buffer int
	pending     []PendingBlame
	results     []GitBlameBuffer
	errors      []string
	registry    ?arc.Arc[NativeEntity]
}

pub fn (mut blame GitBlame) generate(mut host Host) {
	if blame.is_static() { return }
	if !blame.focused {
		blame.changed_while_blurred = true
		return
	}
	mut buffers := []arc.Weak[NativeEntity]{}
	if mut multi := blame.multi_buffer.upgrade() {
		defer { multi.drop() }
		for id in host.all_buffer_ids(multi.get().id) {
			if mut buffer := host.buffer(multi.get().id, id) {
				defer { buffer.drop() }
				buffers << buffer.downgrade()
			}
		}
	}
	worker := host.schedule_generation(blame.identity.downgrade())
	replacement := GenerationTask{ project: blame.project.downgrade(), buffers: buffers, worker: worker }
	blame.jobs.clear()
	blame.jobs << replacement
}

// Foreground scheduler entry point. Every group starts at most four requests,
// waits for all four, then parses results before starting the next group.
pub fn (mut blame GitBlame) poll_generation(mut host Host) !bool {
	if blame.jobs.len == 0 { return true }
	mut job := blame.jobs.pop()
	ready := job.poll(mut host)!
	if !ready {
		blame.jobs << job
		return false
	}
	blame.buffers.clear()
	for job.results.len > 0 {
		record := job.results.pop_left()
		replace_buffer(mut blame.buffers, record)
	}
	host.notify()
	if job.errors.len > 0 {
		mut unique := []string{}
		for index in 0 .. job.errors.len {
			if index == 0 || job.errors[index] != job.errors[index - 1] {
				unique << job.errors[index].clone()
			}
		}
		message := unique.join(', ')
		id := 'git-blame'
		// If we weren't triggered by a user, we just log errors in the background, instead of sending
		// notifications.
		host.report_errors(blame.project.get().id, &message, blame.user_triggered, &id)
	}
	return true
}

fn (mut job GenerationTask) poll(mut host Host) !bool {
	for {
		if job.pending.len == 0 {
			if job.next_buffer >= job.buffers.len { return true }
			end := if job.next_buffer + 4 < job.buffers.len {
				job.next_buffer + 4
			} else {
				job.buffers.len
			}
			for job.next_buffer < end {
				mut buffer := job.buffers[job.next_buffer].upgrade() or { return error('buffer was dropped') }
				defer { buffer.drop() }
				mut project := job.project.upgrade() or { return error('project was dropped') }
				defer { project.drop() }
				snapshot := host.snapshot(buffer.get().id)
				subscription := host.subscribe_buffer(buffer.get().id)
				if mut repository := host.repository(project.get().id, snapshot.remote_id) {
					defer { repository.drop() }
					remote := RemoteUrl{ value: host.default_remote_url(repository.get().id) }
					request := host.begin_blame(project.get().id, buffer.get().id)
					job.pending << PendingBlame{ snapshot: snapshot, subscription: subscription, remote: remote, request: request }
				} else {
					job.pending << PendingBlame{ snapshot: snapshot, subscription: subscription, ready: true, response: BlameResponse{ kind: .empty } }
				}
				job.next_buffer++
			}
			job.registry = host.provider_registry()
		}
		mut waiting := false
		for index in 0 .. job.pending.len {
			if !job.pending[index].ready {
				if request_id := job.pending[index].request_id() {
					if response := host.poll_blame(request_id) {
						job.pending[index].response = response
						job.pending[index].ready = true
					}
				}
			}
			if !job.pending[index].ready { waiting = true }
		}
		if waiting { return false }
		for job.pending.len > 0 {
			pending := job.pending.pop_left()
			response := pending.response or { return error('missing completed blame response') }
			match response.kind {
				.blame {
					entries := build_blame_entry_sum_tree(response.blame.entries.clone(), pending.snapshot.max_row())
					registry := job.registry_clone() or { return error('missing provider registry') }
					details := parse_commit_details(response.blame.messages.clone(), response.blame.tag_names.clone(), &pending.remote, registry.clone(), mut host)
					job.results << GitBlameBuffer{ id: pending.snapshot.remote_id, snapshot: pending.snapshot, subscription: pending.subscription, entries: entries, details: details.messages, tags: details.tags }
				}
				.empty {}
				.failure { job.errors << response.error_message.clone() }
			}
		}
		job.registry = none
	}
	return false
}

pub fn (mut blame GitBlame) regenerate_on_edit(mut host Host) {
	// todo(lw): hot foreground spawn
	timer := host.schedule_timer(regenerate_on_edit_debounce_interval_ms, blame.identity.downgrade())
	blame.timers.clear()
	blame.timers << timer
}

pub fn (mut blame GitBlame) edit_timer_fired(id u64, mut host Host) {
	if blame.timers.len == 0 || blame.timers[0].get().id != id { return }
	blame.timers.clear()
	blame.generate(mut host)
}

fn (pending &PendingBlame) request_id() ?u64 {
	if request := pending.request { return request.get().id }
	return none
}

fn (job &GenerationTask) registry_clone() ?arc.Arc[NativeEntity] {
	if registry := job.registry { return registry.clone() }
	return none
}
