// SPDX-License-Identifier: Apache-2.0
// Translated from crates/gpui/examples/testing.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuitestingexample

import sync.arc

//! Example demonstrating GPUI's testing infrastructure.
//!
//! When run normally, this displays an interactive counter window.
//! The tests below demonstrate various GPUI testing patterns.
//!
//! Run the app: cargo run -p gpui --example testing
//! Run tests:   cargo test -p gpui --example testing --features test-support

pub enum Action {
	increment
	decrement
	load
	reload
}

/// Event emitted by Counter
pub struct CounterEvent {}

pub struct FocusToken {
pub:
	id u64
}

pub struct FocusHandle {
	token arc.Arc[FocusToken]
}

pub fn (handle &FocusHandle) clone() FocusHandle {
	return FocusHandle{handle.token.clone()}
}

pub fn (handle &FocusHandle) id() u64 {
	return handle.token.get().id
}

pub struct ModelContext {
pub mut:
	next_focus_id u64 = 1
}

struct CounterState {
	count         arc.Atomic[int]
	notifications arc.Atomic[int]
}

// Subscription retains a registration token and unregisters it at scope exit,
// matching gpui::Subscription's ownership rather than a leaked callback.
struct Subscription implements Drop {
	active arc.Atomic[bool]
}

fn (mut subscription Subscription) drop() {
	subscription.active.store(false)
}

pub struct Counter {
	state        arc.Arc[CounterState]
	focus        FocusHandle
	subscription Subscription
}

pub fn new_counter(mut cx ModelContext) Counter {
	id := cx.next_focus_id
	cx.next_focus_id++
	return Counter{
		state:        arc.new(CounterState{arc.new_atomic(0), arc.new_atomic(0)})
		focus:        FocusHandle{arc.new(FocusToken{id})}
		subscription: Subscription{arc.new_atomic(true)}
	}
}

pub fn (counter &Counter) count() int {
	return counter.state.get().count.load()
}

pub fn (counter &Counter) notifications() int {
	return counter.state.get().notifications.load()
}

pub fn (counter &Counter) emit_event(_ CounterEvent) {
	if counter.subscription.active.load() {
		counter.state.get().count.store(999)
	}
}

pub fn (counter &Counter) increment() {
	counter.state.get().count.add(1)
	counter.state.get().notifications.add(1)
}

pub fn (counter &Counter) decrement() {
	counter.state.get().count.sub(1)
	counter.state.get().notifications.add(1)
}

enum TaskKind {
	load
	reload
}

struct PendingTask {
	owner     arc.Weak[CounterState]
	cancelled arc.Atomic[bool]
	kind      TaskKind
}

pub struct Task implements Drop {
	cancelled arc.Atomic[bool]
mut:
	detached bool
}

fn (mut task Task) drop() {
	if !task.detached {
		task.cancelled.store(true)
	}
}

// detach transfers responsibility to the executor; dropping this handle later
// no longer cancels the scheduled operation.
pub fn (mut task Task) detach() {
	task.detached = true
}

pub struct TaskQueue {
mut:
	pending []PendingTask
}

fn (counter &Counter) spawn_task(kind TaskKind, mut queue TaskQueue) Task {
	cancelled := arc.new_atomic(false)
	queue.pending << PendingTask{counter.state.downgrade(), cancelled.clone(), kind}
	return Task{ cancelled: cancelled }
}

pub fn (counter &Counter) load(mut queue TaskQueue) Task {
	return counter.spawn_task(.load, mut queue)
}

pub fn (counter &Counter) reload(mut queue TaskQueue) {
	mut task := counter.spawn_task(.reload, mut queue)
	task.detach()
}

// run_until_parked is the typed executor adapter. Weak ownership makes updates
// after the Counter has been dropped silently fail, as this.update(...).ok().
pub fn (mut queue TaskQueue) run_until_parked() {
	for queue.pending.len > 0 {
		task := queue.pending.pop_left()
		if task.cancelled.load() {
			continue
		}
		if owner := task.owner.upgrade() {
			match task.kind {
				.load {
					// Simulate loading data (e.g., from disk or network)
					owner.get().count.store(100)
				}
				.reload {
					// Simulate reloading data in the background
					owner.get().count.add(50)
				}
			}
			owner.get().notifications.add(1)
		}
	}
}

pub fn (counter &Counter) focus_handle() FocusHandle {
	return counter.focus.clone()
}

pub struct Element implements IClone {
pub:
	id           string
	key_context  string
	text         string
	focus_id     u64
	styles       []string
	hover_styles []string
	actions      []Action
	children     []Element
}

fn button(id string, label string, action Action) Element {
	return Element{
		id:           id
		text:         label
		styles:       ['px_4', 'py_2', 'bg:313244', 'rounded_md', 'cursor_pointer', 'text_color:cdd6f4']
		hover_styles: ['bg:45475a']
		actions:      [action]
	}
}

pub fn (counter &Counter) render() Element {
	return Element{
		id:          'counter'
		key_context: 'Counter'
		focus_id:    counter.focus.id()
		actions:     [.increment, .decrement]
		styles:      ['flex', 'flex_col', 'gap_4', 'bg:1e1e2e', 'size_full', 'justify_center',
			'items_center']
		children:    [Element{
			styles: ['text_3xl', 'text_color:cdd6f4']
			text:   counter.count().str()
		}, Element{
			styles:   ['flex', 'gap_2']
			children: [button('decrement', '−', .decrement), button('increment', '+', .increment)]
		}, Element{
			styles:   ['flex', 'gap_2']
			children: [button('load', 'Load', .load), button('reload', 'Reload', .reload)]
		}, Element{
			styles: ['text_sm', 'text_color:6c7086']
			text:   'Press ↑/↓ or click buttons'
		}]
	}
}

pub fn (counter &Counter) dispatch(action Action, mut queue TaskQueue) {
	match action {
		.increment { counter.increment() }
		.decrement { counter.decrement() }
		.load {
			mut task := counter.load(mut queue)
			task.detach()
		}
		.reload { counter.reload(mut queue) }
	}
}

pub struct KeyBinding implements IClone {
pub:
	key     string
	context string
	action  Action
}

pub struct WindowOptions {
pub:
	width    int  = 300
	height   int  = 200
	centered bool = true
}

// The window adapter owns the Counter and its focus handle, installing focus
// while constructing its window content, exactly as the source factory does.
pub interface ApplicationHost {
mut:
	load_fonts() bool
	bind_keys(keys []KeyBinding)
	open_window(options WindowOptions, counter Counter, focus FocusHandle) !
	web_init()
}

pub fn run_example(mut app ApplicationHost) ! {
	if !app.load_fonts() {
		return
	}
	app.bind_keys([KeyBinding{'up', 'Counter', .increment}, KeyBinding{'down', 'Counter', .decrement}])
	mut cx := ModelContext{}
	counter := new_counter(mut cx)
	focus := counter.focus_handle()
	app.open_window(WindowOptions{}, counter, focus)!
}

pub fn main_example(mut app ApplicationHost) ! {
	run_example(mut app)!
}

pub fn start(mut app ApplicationHost) ! {
	app.web_init()
	run_example(mut app)!
}
