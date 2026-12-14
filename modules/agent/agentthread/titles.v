// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

pub fn (self &Thread) title() ?string { return self.title_value }

pub fn (self &Thread) is_generating_title() bool { return self.pending_title_generation != none }

pub fn (self &Thread) has_failed_title_generation() bool {
	return self.title_generation_error_value != none
}

pub fn (self &Thread) title_generation_error() ?string { return self.title_generation_error_value }

pub fn (self &Thread) can_generate_title() bool {
	return self.pending_title_generation == none && self.summarization_model_value != none
}

pub fn (mut self Thread) summary(mut cx ThreadRuntime) TitleTask {
	if summary := self.summary_snapshot() {
		return TitleTask{ done: true, has_value: true, title: summary.clone(), summary: true }
	}
	if pending := self.summary_task_snapshot() {
		return cx.title_task(pending.id) or { pending.clone() }
	}
	model := self.summarization_model() or {
		cx.errors << 'No summarization model available'
		return TitleTask{ done: true, summary: true }
	}
	mut request := CompletionRequest{ thread_id: self.thread_id.clone(), intent: .thread_context_summarization, temperature: temperature_for_model(&model, cx) }
	self.extend_request_history_until(mut request.messages, self.messages.len)
	request.messages << RequestMessage{ role: .user, content: [RequestContent{ kind: .text, text: cx.detailed_summary_prompt.clone() }] }
	id := cx.effect(HostEffect{ kind: .generate_summary, thread_id: self.thread_id.clone(), generation: self.generation, model: model, request: request })
	task := TitleTask{ id: id, generation: self.generation, summary: true }
	cx.title_tasks[id] = task.clone()
	self.pending_summary_generation = task.clone()
	return task
}

pub fn (mut self Thread) generate_title(mut cx ThreadRuntime) {
	if !self.can_generate_title() { return }
	model := self.summarization_model() or { return }
	self.spawn_title_generation(model, 0, mut cx)
}

pub fn (mut self Thread) regenerate_title(mut cx ThreadRuntime) bool {
	return self.regenerate_title_with_callback(0, mut cx)
}

pub fn (mut self Thread) regenerate_title_with_callback(callback_id u64, mut cx ThreadRuntime) bool {
	if self.pending_title_generation != none || self.summarization_model_value == none {
		// The source drops an unused FnOnce on either early-return path.
		if callback_id != 0 {
			cx.effect(HostEffect{ kind: .release_callback, input_channel: callback_id, target: 'on_generated_title' })
		}
		return false
	}
	model := self.summarization_model() or { return false }
	self.spawn_title_generation(model, callback_id, mut cx)
	return true
}

pub fn (mut self Thread) spawn_title_generation(model LanguageModel, callback_id u64, mut cx ThreadRuntime) {
	self.title_generation_error_value = none
	request := build_thread_title_request(self.thread_id.clone(), self.messages, temperature_for_model(&model, cx), cx.title_prompt.clone())
	mut task := stream_thread_title(model, request, mut cx)
	task.generation = self.generation
	task.callback_id = callback_id
	cx.title_tasks[task.id] = task.clone()
	self.pending_title_generation = task
	self.notify(mut cx)
}

pub fn stream_thread_title(model LanguageModel, request CompletionRequest, mut cx ThreadRuntime) TitleTask {
	id := cx.effect(HostEffect{ kind: .generate_title, thread_id: request.thread_id or { '' }, model: model, request: request })
	task := TitleTask{ id: id }
	cx.title_tasks[id] = task.clone()
	return task
}

pub fn (cx &ThreadRuntime) title_task(id u64) ?TitleTask {
	if task := cx.title_tasks[id] { return task.clone() }
	return none
}

fn (mut cx ThreadRuntime) release_title_stream(id u64) {
	if cx.completed_tasks[id] { return }
	cx.completed_tasks[id] = true
	// Do not start a request dropped before the native host polls it. Requests
	// already drained by that host receive the stream-drop effect below.
	cx.effects = cx.effects.filter(!(it.id == id && it.kind in [.generate_title, .generate_summary]))
	cx.effect(HostEffect{ kind: .cancel_stream, stream_id: id, target: 'drop title or summary completion stream' })
}

fn (mut cx ThreadRuntime) finish_title_callback(id u64, title ?string, owner_id string) {
	mut task := cx.title_task(id) or { return }
	callback := task.callback_id
	if callback == 0 { return }
	task.callback_id = 0
	cx.title_tasks[id] = task
	if value := title {
		cx.effect(HostEffect{ kind: .title_updated, thread_id: owner_id, target: 'on_generated_title', input_channel: callback, text: value })
	} else {
		cx.effect(HostEffect{ kind: .release_callback, input_channel: callback, target: 'on_generated_title' })
	}
}

pub fn (mut cx ThreadRuntime) cancel_title_task(id u64) {
	mut task := cx.title_task(id) or { return }
	if !task.done {
		task.done = true
		task.has_value = false
		task.title = ''
		task.failure = none
		cx.title_tasks[id] = task
	}
	cx.release_title_stream(id)
	cx.finish_title_callback(id, none, '')
}

pub fn (mut cx ThreadRuntime) cancel_title_tasks_for_generation(generation u64) {
	mut ids := []u64{}
	for id, task in cx.title_tasks { if task.generation == generation { ids << id } }
	for id in ids { cx.cancel_title_task(id) }
}

// Native streams/callbacks have already been released when a task is terminal.
// This removes the separately retained polling result after its owner is done.
pub fn (mut cx ThreadRuntime) release_title_task(id u64) {
	cx.cancel_title_task(id)
	cx.title_tasks.delete(id)
	cx.completed_tasks.delete(id)
}

pub fn (mut cx ThreadRuntime) feed_title_task(id u64, events []CompletionEvent, finished bool, failure ?string) !TitleTask {
	mut task := cx.title_task(id) or { return error('unknown title/summary task') }
	if task.done { return task }
	if message := failure {
		task.done = true
		task.failure = message.clone()
		cx.title_tasks[id] = task.clone()
		cx.release_title_stream(id)
		return task
	}
	for event in events {
		if error_event := event.error {
			task.done = true
			task.failure = error_event.message.clone()
			break
		}
		if event.kind != .text { continue }
		if task.summary {
			// Take the first line of each streamed chunk, just like str::lines().next().
			// Strip CR only as part of CRLF; a trailing bare CR remains in a summary.
			mut end := event.text.len
			if ix := event.text.index('\n') {
				end = ix
				if end > 0 && event.text[end - 1] == `\r` { end-- }
			}
			task.title += event.text[..end]
		} else {
			mut end := event.text.len
			for ix, ch in event.text {
				if ch == `\r` || ch == `\n` {
					end = ix
					break
				}
			}
			task.title += event.text[..end]
			if end < event.text.len {
				task.done = true
				task.has_value = true
				break
			}
		}
	}
	if finished && task.failure == none {
		task.done = true
		task.has_value = true
	}
	cx.title_tasks[id] = task.clone()
	if task.done { cx.release_title_stream(id) }
	return task
}

pub fn (mut self Thread) feed_title(id u64, events []CompletionEvent, finished bool, failure ?string, mut cx ThreadRuntime) ! {
	previous := cx.title_task(id) or { return error('unknown title/summary task') }
	if previous.done { return }
	mut task := cx.feed_title_task(id, events.clone(), finished, failure)!
	if !task.done { return }
	if !cx.thread_alive(self.thread_id, task.generation) {
		// The summary future returns None if its weak entity update fails.
		if task.summary {
			task.has_value = false
			task.title = ''
			cx.title_tasks[id] = task
		}
		cx.finish_title_callback(id, none, '')
		return
	}
	if task.summary {
		pending := self.summary_task_snapshot() or { return }
		if pending.id != id { return }
		if task.has_value {
			self.summary_value = task.title.clone()
			self.pending_summary_generation = none
			self.notify(mut cx)
		} else if message := task.failure {
			cx.errors << message.clone()
		}
		return
	}
	pending := self.title_task_snapshot() or {
		cx.finish_title_callback(id, none, '')
		return
	}
	if pending.id != id {
		cx.finish_title_callback(id, none, '')
		return
	}
	self.pending_title_generation = none
	if task.has_value {
		self.set_title(task.title.clone(), mut cx)
		cx.finish_title_callback(id, task.title.clone(), self.thread_id.clone())
	} else if message := task.failure {
		self.title_generation_error_value = 'failed to generate thread title: ${message}'
		cx.errors << 'failed to generate thread title: ${message}'
		cx.effect(HostEffect{ kind: .title_updated, thread_id: self.thread_id.clone() })
		self.notify(mut cx)
		cx.finish_title_callback(id, none, '')
	}
}

pub fn (mut self Thread) set_title(title string, mut cx ThreadRuntime) {
	if pending := self.title_task_snapshot() { cx.cancel_title_task(pending.id) }
	self.pending_title_generation = none
	self.title_generation_error_value = none
	if previous := self.title() {
		if previous == title { return }
	}
	self.title_value = title
	cx.effect(HostEffect{ kind: .title_updated, thread_id: self.thread_id.clone() })
	self.notify(mut cx)
}

pub fn (self &Thread) summary_snapshot() ?string { return self.summary_value }

pub fn (self &Thread) summary_task_snapshot() ?TitleTask {
	if task := self.pending_summary_generation { return task.clone() }
	return none
}

pub fn (self &Thread) title_task_snapshot() ?TitleTask {
	if task := self.pending_title_generation { return task.clone() }
	return none
}
