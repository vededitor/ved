module replcell

import sync.arc

// The GPUI executor and LanguageRegistry are other-module adapters. They expose
// real retained futures and subscriptions here; the host drives poll_tasks when
// their wake source fires. A pending poll preserves the source async captures.
struct RegistryState {
mut:
	generation  u64
	closed      bool
	subscribers int
	requests    []LanguageRequest
}

struct LanguageRequest {
	name string
	task SharedLanguageTask
}

pub enum RegistryPoll {
	pending
	changed
	closed
}

pub struct RegistrySubscription implements Drop {
mut:
	registry arc.Arc[LanguageRegistry]
	cursor   u64
	active   bool
}

fn subscribe_registry(registry &arc.Arc[LanguageRegistry]) RegistrySubscription {
	value := registry.get()
	mut generation := u64(0)
	lock value.state {
		value.state.subscribers++
		generation = value.state.generation
	}
	return RegistrySubscription{ registry: registry.clone(), cursor: generation, active: true }
}

pub fn (registry &LanguageRegistry) publish_change() {
	lock registry.state {
		if !registry.state.closed { registry.state.generation++ }
	}
}

pub fn (registry &LanguageRegistry) close_changes() {
	lock registry.state {
		registry.state.closed = true
	}
}

pub fn (registry &LanguageRegistry) subscriber_count() int {
	rlock registry.state {
		return registry.state.subscribers
	}
}

pub fn (mut subscription RegistrySubscription) poll_next() RegistryPoll {
	if !subscription.active { return .closed }
	registry := subscription.registry.get()
	rlock registry.state {
		if subscription.cursor < registry.state.generation {
			subscription.cursor++
			return .changed
		}
		if registry.state.closed { return .closed }
	}
	return .pending
}

@[markused]
pub fn (mut subscription RegistrySubscription) drop() {
	if !subscription.active { return }
	subscription.active = false
	registry := subscription.registry.get()
	lock registry.state {
		registry.state.subscribers--
	}
	subscription.registry.drop()
}

pub struct ReparseTask implements Drop {
mut:
	buffer       arc.Weak[Editor]
	subscription RegistrySubscription
	active       bool
}

pub fn (mut task ReparseTask) poll() bool {
	if !task.active { return false }
	for {
		match task.subscription.poll_next() {
			.pending { return true }
			.closed {
				task.drop()
				return false
			}
			.changed {
				if !task.registry_changed() {
					task.drop()
					return false
				}
			}
		}
	}
	return false
}

@[markused]
pub fn (mut task ReparseTask) drop() {
	if !task.active { return }
	task.active = false
	task.buffer.drop()
	task.subscription.drop()
}

struct LanguageFutureState {
mut:
	ready         bool
	language      []arc.Arc[Language]
	error_message string
}

pub struct LanguageFuture implements Drop {
mut:
	state shared LanguageFutureState
}

pub struct SharedLanguageTask implements Drop {
mut:
	future arc.Arc[LanguageFuture]
	active bool
}

pub struct LanguageResult implements Drop {
pub mut:
	ready         bool
	language      []arc.Arc[Language]
	error_message string
}

pub fn new_language_task() SharedLanguageTask {
	return SharedLanguageTask{ future: arc.new(LanguageFuture{}), active: true }
}

pub fn ready_language_task(language ?&arc.Arc[Language]) SharedLanguageTask {
	task := new_language_task()
	task.complete(language)
	return task
}

pub fn (task &SharedLanguageTask) clone() SharedLanguageTask {
	assert task.active
	return SharedLanguageTask{ future: task.future.clone(), active: true }
}

pub fn (task &SharedLanguageTask) downgrade() arc.Weak[LanguageFuture] {
	return task.future.downgrade()
}

pub fn (task &SharedLanguageTask) complete(language ?&arc.Arc[Language]) {
	if !task.active { return }
	value := task.future.get()
	lock value.state {
		if value.state.ready { return }
		if item := language { value.state.language = [item.clone()] }
		value.state.ready = true
	}
}

pub fn (task &SharedLanguageTask) reject(message string) {
	if !task.active { return }
	value := task.future.get()
	lock value.state {
		if value.state.ready { return }
		value.state.error_message = message
		value.state.ready = true
	}
}

pub fn (task &SharedLanguageTask) poll() LanguageResult {
	if !task.active { return LanguageResult{} }
	value := task.future.get()
	rlock value.state {
		mut language := []arc.Arc[Language]{}
		for i in 0 .. value.state.language.len { language << value.state.language[i].clone() }
		return LanguageResult{ ready: value.state.ready, language: language, error_message: value.state.error_message.clone() }
	}
}

@[markused]
pub fn (mut task SharedLanguageTask) drop() {
	if !task.active { return }
	task.active = false
	task.future.drop()
}

@[markused]
pub fn (mut result LanguageResult) drop() {
	result.language = []arc.Arc[Language]{}
	result.error_message = ''.to_owned()
}

@[markused]
pub fn (mut future LanguageFuture) drop() {
	lock future.state {
		future.state.language = []arc.Arc[Language]{}
		future.state.error_message = ''.to_owned()
	}
}

pub fn (registry &LanguageRegistry) language_for_name(name string) SharedLanguageTask {
	task := new_language_task()
	lock registry.state {
		registry.state.requests << LanguageRequest{ name: name, task: task.clone() }
	}
	return task
}

pub fn (registry &LanguageRegistry) resolve_language(name &string, language ?&arc.Arc[Language]) {
	lock registry.state {
		mut i := registry.state.requests.len - 1
		for i >= 0 {
			if registry.state.requests[i].name == *name {
				registry.state.requests[i].task.complete(language)
				registry.state.requests.delete(i)
			}
			i--
		}
	}
}

pub fn (registry &LanguageRegistry) reject_language(name &string, message &string) {
	lock registry.state {
		mut i := registry.state.requests.len - 1
		for i >= 0 {
			if registry.state.requests[i].name == *name {
				registry.state.requests[i].task.reject(message.clone())
				registry.state.requests.delete(i)
			}
			i--
		}
	}
}

@[markused]
pub fn (mut registry LanguageRegistry) drop() {
	lock registry.state {
		registry.state.requests = []LanguageRequest{}
	}
}

pub struct TaskProgress implements Drop {
pub mut:
	done          bool
	error_message string
}

@[markused]
pub fn (mut progress TaskProgress) drop() {
	progress.error_message = ''.to_owned()
}

// Both Rust closures capture a strong buffer. CodeCell owns its cancellable
// continuation; App owns Markdown's detached continuation until it completes.
pub struct LanguageContinuation implements Drop {
mut:
	buffer    arc.Arc[Editor]
	language  SharedLanguageTask
	only_some bool
	active    bool
}

fn new_language_continuation(buffer arc.Arc[Editor], language SharedLanguageTask, only_some bool) LanguageContinuation {
	return LanguageContinuation{ buffer: buffer, language: language, only_some: only_some, active: true }
}

pub fn (mut task LanguageContinuation) poll() TaskProgress {
	if !task.active { return TaskProgress{ done: true } }
	mut result := task.language.poll()
	defer { result.drop() }
	if !result.ready { return TaskProgress{} }
	if result.error_message.len == 0 {
		if result.language.len > 0 {
			task.buffer.get().set_language(&result.language[0])
		} else if !task.only_some {
			task.buffer.get().set_language(none)
		}
	}
	progress := TaskProgress{ done: true, error_message: result.error_message.clone() }
	task.drop()
	return progress
}

@[markused]
pub fn (mut task LanguageContinuation) drop() {
	if !task.active { return }
	task.active = false
	task.buffer.drop()
	task.language.drop()
}

pub fn (mut app App) poll_tasks() int {
	mut completed := 0
	mut i := app.language_tasks.len - 1
	for i >= 0 {
		mut progress := app.language_tasks[i].poll()
		if progress.done {
			completed++
			if progress.error_message.len > 0 {
				app.emit('language-load-error', &progress.error_message)
			}
			app.language_tasks.delete(i)
		}
		progress.drop()
		i--
	}
	return completed
}

@[markused]
pub fn (mut app App) drop() {
	app.language_tasks = []LanguageContinuation{}
	app.events = []Event{}
}

pub struct EditorSubscription implements Drop {
mut:
	editor arc.Weak[Editor]
	cursor u64
	active bool
}

fn subscribe_editor(editor &arc.Arc[Editor]) EditorSubscription {
	value := editor.get()
	mut generation := u64(0)
	rlock value.state {
		generation = value.state.blur_generation
	}
	return EditorSubscription{ editor: editor.downgrade(), cursor: generation, active: true }
}

fn (mut subscription EditorSubscription) poll_blurred() bool {
	if !subscription.active { return false }
	mut editor := subscription.editor.upgrade() or {
		subscription.drop()
		return false
	}
	defer { editor.drop() }
	value := editor.get()
	rlock value.state {
		if subscription.cursor < value.state.blur_generation {
			subscription.cursor++
			return true
		}
	}
	return false
}

@[markused]
pub fn (mut subscription EditorSubscription) drop() {
	if !subscription.active { return }
	subscription.active = false
	subscription.editor.drop()
}
