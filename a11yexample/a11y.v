// SPDX-License-Identifier: Apache-2.0
// Source: crates/gpui/examples/a11y.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module a11yexample

import sync.arc

struct DemoState {
	focus_handle u64
	count arc.Atomic[int]
	enabled arc.Atomic[bool]
}
pub struct A11yDemo {
	state arc.Arc[DemoState]
}

pub interface FocusHost {
mut:
	new_focus_handle() u64
	focus(handle u64)
}
pub fn new_demo(mut host FocusHost) A11yDemo {
	focus_handle := host.new_focus_handle()
	host.focus(focus_handle)
	return A11yDemo{state: arc.new(DemoState{focus_handle: focus_handle,
		count: arc.new_atomic(0), enabled: arc.new_atomic(false)})}
}
pub fn (demo &A11yDemo) count() int { return demo.state.get().count.load() }
pub fn (demo &A11yDemo) enabled() bool { return demo.state.get().enabled.load() }

pub enum Event { tab tab_prev increment decrement click_counter click_reset click_toggle }
pub interface EventHost {
mut:
	notify()
	focus_next()
	focus_prev()
}
pub struct Callback {
	state arc.Weak[DemoState]
pub:
	event Event
}
pub fn (demo &A11yDemo) callback(event Event) Callback {
	return Callback{state: demo.state.downgrade(), event: event}
}

// Every event handler holds a Weak entity. Detached element trees therefore
// do not keep the view alive, and late events safely become no-ops.
pub fn (callback &Callback) dispatch(mut host EventHost) bool {
	owner := callback.state.upgrade() or { return false }
	state := owner.get()
	match callback.event {
		.tab { host.focus_next() }
		.tab_prev { host.focus_prev() }
		.increment, .click_counter { state.count.add(1); host.notify() }
		.decrement {
			for {
				count := state.count.load()
				next := if count > 0 { count - 1 } else { 0 }
				if state.count.compare_and_swap(count, next) { break }
			}
			host.notify()
		}
		.click_reset { state.count.store(0); host.notify() }
		.click_toggle {
			for {
				enabled := state.enabled.load()
				if state.enabled.compare_and_swap(enabled, !enabled) { break }
			}
			host.notify()
		}
	}
	return true
}

pub enum Role { generic application heading spin_button button switch_role list list_item }
pub struct Element {
pub:
	id string
	role Role
	aria_label string
	aria_level ?int
	aria_numeric_value ?f64
	aria_min_numeric_value ?f64
	aria_toggled ?bool
	aria_position_in_set ?int
	aria_size_of_set ?int
	focus_handle ?u64
	focusable bool
	tab_stop bool
	text string
	styles []string
	callbacks []Callback
	children []Element
}

pub fn (demo &A11yDemo) render() Element {
	count := demo.count()
	enabled := demo.enabled()
	mut tasks := []Element{}
	for i, label in ['Write code', 'Run tests', 'Ship it'] {
		// Note: even though this `text!` macro
		// produces multiple elements, it doesn't
		// need its own unique ID because the parent
		// div has different IDs for each string.
		tasks << Element{id: 'task:${i}', role: .list_item, aria_label: label.clone(),
			aria_position_in_set: i + 1, aria_size_of_set: 3, styles: ['py_1', 'px_2'],
			text: '${i + 1}. ${label}'}
	}
	return Element{
		id: 'root', role: .application, aria_label: 'Accessibility Demo',
		focus_handle: demo.state.get().focus_handle,
		callbacks: [demo.callback(.tab), demo.callback(.tab_prev)],
		styles: ['size_full', 'flex', 'flex_col', 'gap_4', 'p_4', 'bg:1e1e2e', 'text:cdd6f4'],
		children: [
			// Heading
			Element{id: 'heading', role: .heading, aria_level: 1, aria_label: 'Accessibility Demo',
				styles: ['text_xl', 'font_weight:bold'], text: 'Accessibility Demo'},
			// Counter — uses a SpinButton role with Increment/Decrement
			// actions so screen readers can adjust the value directly.
			// Click also works via the built-in handler.
			Element{styles: ['flex', 'items_center', 'gap_3'], children: [
				Element{id: 'counter', focusable: true, tab_stop: true, role: .spin_button,
					aria_label: 'Counter: ${count}', aria_numeric_value: f64(count), aria_min_numeric_value: f64(0),
					callbacks: [demo.callback(.increment), demo.callback(.decrement), demo.callback(.click_counter)],
					styles: ['px_3', 'py_1', 'rounded_md', 'bg:89b4fa', 'text:1e1e2e', 'cursor_pointer'], text: 'Count: ${count}'},
				Element{id: 'reset', focusable: true, tab_stop: true, role: .button, aria_label: 'Reset counter',
					styles: ['px_3', 'py_1', 'rounded_md', 'bg:585b70', 'cursor_pointer'],
					callbacks: [demo.callback(.click_reset)], text: 'Reset'}
			]},
			// A toggle switch
			Element{styles: ['flex', 'items_center', 'gap_2'], children: [
				Element{id: 'toggle', focusable: true, tab_stop: true, role: .switch_role, aria_label: 'Enable feature',
					aria_toggled: enabled,
					styles: ['w:44px', 'h:24px', 'rounded_full', 'cursor_pointer', if enabled { 'bg:89b4fa' } else { 'bg:585b70' }],
					children: [Element{styles: ['size:20px', 'rounded_full', 'bg:white', 'mt:2px', if enabled { 'ml:22px' } else { 'ml:2px' }]}],
					callbacks: [demo.callback(.click_toggle)]},
				Element{text: 'Enable feature'}
			]},
			// A short list
			Element{id: 'task-list', role: .list, aria_label: 'Tasks', styles: ['flex', 'flex_col', 'gap_1'], children: tasks}
		]
	}
}

pub enum KeyAction { tab tab_prev }
pub struct KeyBinding { pub: keystroke string action KeyAction }
pub struct WindowOptions {
pub:
	width f32 = 500
	height f32 = 400
	centered bool = true
	title string = 'GPUI Accessibility Demo'
}
pub struct WindowFactory {}
pub fn (_ WindowFactory) build(mut host FocusHost) A11yDemo { return new_demo(mut host) }

// GPUI allocates windows, installs fonts/keys, and delivers focus/paint events.
// The typed factory constructs the actual translated state when a host opens it.
pub interface ApplicationHost {
mut:
	begin_application() !
	load_fonts() bool
	bind_keys(bindings []KeyBinding)
	open_window(options WindowOptions, factory WindowFactory) !
	activate(ignore_other_apps bool)
	configure_logging(default_level &string, module_name &string, module_level &string)
	web_init()
}

pub fn run_example(mut host ApplicationHost) !bool {
	host.begin_application()!
	if !host.load_fonts() { return false }
	host.bind_keys([KeyBinding{keystroke: 'tab', action: .tab}, KeyBinding{keystroke: 'shift-tab', action: .tab_prev}])
	host.open_window(WindowOptions{}, WindowFactory{})!
	host.activate(true)
	return true
}
pub fn main_example(mut host ApplicationHost) !bool {
	default_level, module_name, module_level := 'warn', 'gpui', 'info'
	host.configure_logging(&default_level, &module_name, &module_level)
	return run_example(mut host)!
}
pub fn start(mut host ApplicationHost) !bool {
	host.web_init()
	return run_example(mut host)!
}

pub struct MissingApplicationHost {}
pub fn (_ MissingApplicationHost) begin_application() ! { return error('GPUI accessibility application host is not connected') }
pub fn (_ MissingApplicationHost) load_fonts() bool { return false }
pub fn (_ MissingApplicationHost) bind_keys(_ []KeyBinding) { panic('GPUI key binding host is not connected') }
pub fn (_ MissingApplicationHost) open_window(_ WindowOptions, _ WindowFactory) ! { return error('GPUI window host is not connected') }
pub fn (_ MissingApplicationHost) activate(_ bool) { panic('GPUI application activation is not connected') }
pub fn (_ MissingApplicationHost) configure_logging(_ &string, _ &string, _ &string) { panic('logging adapter is not connected') }
pub fn (_ MissingApplicationHost) web_init() { panic('GPUI web initialization is not connected') }
