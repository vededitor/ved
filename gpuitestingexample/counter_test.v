// vtest vflags: -ownership
module gpuitestingexample

import sync.arc

fn test_actions_event_subscription_and_render() {
	mut cx := ModelContext{}
	counter := new_counter(mut cx)
	mut queue := TaskQueue{}
	counter.dispatch(.increment, mut queue)
	counter.dispatch(.increment, mut queue)
	counter.dispatch(.decrement, mut queue)
	assert counter.count() == 1
	assert counter.notifications() == 3
	tree := counter.render()
	assert tree.id == 'counter' && tree.key_context == 'Counter'
	assert tree.children[0].text == '1'
	assert tree.children[1].children[0].actions == [Action.decrement]
	assert tree.children[2].children[1].text == 'Reload'
	assert tree.children[1].children[0].hover_styles == ['bg:45475a']
	counter.emit_event(CounterEvent{})
	assert counter.count() == 999
	assert counter.notifications() == 3
}

fn schedule_cancelled(counter &Counter, mut queue TaskQueue) {
	task := counter.load(mut queue)
	assert !task.cancelled.load()
}

fn schedule_then_drop(mut queue TaskQueue) arc.Atomic[bool] {
	mut cx := ModelContext{}
	counter := new_counter(mut cx)
	counter.reload(mut queue)
	return counter.subscription.active.clone()
}

fn test_task_completion_cancellation_detach_and_dead_weak_owner() {
	mut cx := ModelContext{}
	counter := new_counter(mut cx)
	mut queue := TaskQueue{}
	schedule_cancelled(&counter, mut queue)
	queue.run_until_parked()
	assert counter.count() == 0 && counter.notifications() == 0
	mut load_task := counter.load(mut queue)
	load_task.detach()
	queue.run_until_parked()
	assert counter.count() == 100 && counter.notifications() == 1
	counter.reload(mut queue)
	counter.dispatch(.load, mut queue)
	counter.reload(mut queue)
	queue.run_until_parked()
	assert counter.count() == 150 && counter.notifications() == 4
	active := schedule_then_drop(mut queue)
	assert !active.load()
	queue.run_until_parked()
	assert queue.pending.len == 0
}

fn retained_focus() FocusHandle {
	mut cx := ModelContext{ next_focus_id: 42 }
	counter := new_counter(mut cx)
	return counter.focus_handle()
}

fn test_focus_handle_is_shared_and_survives_counter() {
	first := retained_focus()
	second := first.clone()
	assert first.id() == 42 && second.id() == 42
	assert arc.ptr_eq(&first.token, &second.token)
}

struct Host {
mut:
	fonts   bool = true
	web     bool
	keys    []KeyBinding
	counter ?Counter
	focus   ?FocusHandle
}

fn (mut host Host) load_fonts() bool { return host.fonts }

fn (mut host Host) web_init() { host.web = true }

fn (mut host Host) bind_keys(keys []KeyBinding) { host.keys = keys }

fn (mut host Host) open_window(options WindowOptions, counter Counter, focus FocusHandle) ! {
	assert options.width == 300 && options.height == 200 && options.centered
	assert counter.focus.id() == focus.id()
	host.counter = counter
	host.focus = focus
}

fn test_application_key_bindings_focus_and_font_failure() {
	mut host := Host{}
	start(mut host) or { panic(err) }
	assert host.web
	assert host.keys.len == 2
	assert host.keys[0].key == 'up' && host.keys[0].action == .increment
	assert host.keys[1].key == 'down' && host.keys[1].context == 'Counter'
	assert host.counter != none && host.focus != none
	mut unavailable := Host{ fonts: false }
	main_example(mut unavailable) or { panic(err) }
	assert unavailable.keys.len == 0 && unavailable.counter == none
}
