// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/notifications/src/status_toast.rs.
module statustoast

pub struct Handles {
pub:
	entity u64
	focus  u64
}

pub interface Host {
mut:
	new_handles() Handles
	dismiss(entity u64)
	open_url(url string)
}

pub type Callback = fn (window u64, mut host Host)

fn noop(_ u64, mut _ Host) {}

pub struct ToastAction implements IClone {
pub:
	label string
	entity u64
	callback Callback = noop
}

// Both the rendered button and toast::RunAction use the same event order.
pub fn (action &ToastAction) invoke(window u64, mut host Host) {
	host.dismiss(action.entity)
	action.callback(window, mut host)
}

pub struct Icon implements IClone {
pub:
	name string
	size string = 'small'
	color string = 'muted'
}

pub struct StatusToast implements Owned {
	text string
	handles Handles
mut:
	leading ?Icon
	primary ?ToastAction
	show_dismiss bool
	automatic bool = true
}

pub fn new(text string, handles Handles) StatusToast {
	return StatusToast{ text: text, handles: handles }
}

pub fn (mut toast StatusToast) icon(value Icon) {
	toast.leading = value
}

pub fn (mut toast StatusToast) set_auto_dismiss(enabled bool) {
	toast.automatic = enabled
}

pub fn (mut toast StatusToast) set_action(label string, callback Callback) {
	toast.primary = ToastAction{ label: label, entity: toast.handles.entity, callback: callback }
}

pub fn (mut toast StatusToast) dismiss_button(show bool) {
	toast.show_dismiss = show
}

pub fn (toast &StatusToast) action() ?ToastAction {
	if primary := toast.primary { return primary.clone() }
	return none
}

pub fn (toast &StatusToast) auto_dismiss() bool {
	return toast.automatic
}

pub fn (toast &StatusToast) focus_handle() u64 {
	return toast.handles.focus
}

pub struct Element {
pub:
	kind string
	id string
	label string
	icon string
	styles []string
	tooltip string
	tooltip_action string
	click ?ToastAction
	children []Element
}

pub fn (toast &StatusToast) render() Element {
	mut children := []Element{}
	if icon := toast.leading {
		children << Element{ kind: 'icon', icon: icon.name.clone(), styles: [icon.size.clone(), icon.color.clone()] }
	}
	children << Element{ kind: 'label', label: toast.text.clone(), styles: ['default'] }
	if action := toast.action() {
		children << Element{
			kind: 'button'
			id: action.label.clone()
			label: action.label.clone()
			styles: ['muted']
			tooltip: action.label.clone()
			tooltip_action: 'toast::RunAction'
			click: action
		}
	}
	if toast.show_dismiss {
		children << Element{
			kind: 'icon_button'
			id: 'dismiss'
			icon: 'close'
			styles: ['square', 'small', 'muted']
			tooltip: 'Dismiss'
			click: ToastAction{ entity: toast.handles.entity }
		}
	}
	right := if toast.primary != none || toast.show_dismiss { 'pr_1p5' } else { 'pr_2p5' }
	return Element{
		kind: 'h_flex'
		id: 'status-toast'
		styles: ['elevation_3', 'gap_2', 'py_1p5', 'pl_2p5', right, 'flex_none', 'surface_background', 'shadow_lg']
		children: children
	}
}

pub fn scope() string {
	return 'Notification'
}

pub fn description() string {
	return 'A compact, transient toast used to surface status updates such as completed operations or pending updates, with optional icon, action, and dismiss affordances.'
}

fn open_github(_ u64, mut host Host) {
	host.open_url('https://github.com/')
}

fn example(title string, toast StatusToast) Element {
	return Element{ kind: 'single_example', label: title, children: [toast.render()] }
}

pub fn preview(mut host Host) Element {
	text := new('Operation completed', host.new_handles())
	mut restart := new('Update ready to install', host.new_handles())
	restart.set_action('Restart', noop)
	mut dismiss := new('Dismiss Button', host.new_handles())
	dismiss.dismiss_button(true)
	mut contact := new('Nathan Sobo accepted your contact request', host.new_handles())
	contact.icon(Icon{ name: 'check' })
	mut success := new('Pushed 4 changes to `zed/main`', host.new_handles())
	success.icon(Icon{ name: 'check', color: 'success' })
	mut failure := new("git push: Couldn't find remote origin `iamnbutler/zed`", host.new_handles())
	failure.icon(Icon{ name: 'x_circle', color: 'error' })
	failure.set_action('More Info', noop)
	mut warning := new('You have outdated settings', host.new_handles())
	warning.icon(Icon{ name: 'warning', color: 'warning' })
	warning.set_action('More Info', noop)
	mut pr := new('`zed/new-notification-system` created!', host.new_handles())
	pr.icon(Icon{ name: 'git_branch' })
	pr.set_action('Open Pull Request', open_github)
	return Element{
		kind: 'v_flex'
		styles: ['gap_6', 'p_4']
		children: [
			Element{ kind: 'example_group', label: 'Basic Toast', children: [
				example('Text', text), example('Action', restart), example('Icon', contact),
				example('Dismiss Button', dismiss),
			] },
			Element{ kind: 'example_group', label: 'Examples', children: [
				example('Success', success), example('Error', failure), example('Warning', warning),
				example('Create PR', pr),
			] },
		]
	}
}
