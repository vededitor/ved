// vtest vflags: -ownership
module statustoast

struct Fixture {
mut:
	next u64
	events []string
}

fn (mut host Fixture) new_handles() Handles {
	host.next++
	return Handles{host.next, host.next + 100}
}

fn (mut host Fixture) dismiss(entity u64) {
	host.events << 'dismiss ${entity}'
}

fn (mut host Fixture) open_url(url string) {
	host.events << url
}

fn visit(window u64, mut host Host) {
	host.open_url('window ${window}')
}

fn test_defaults_and_focus() {
	mut toast := new('Done', Handles{3, 91})
	assert toast.auto_dismiss()
	assert toast.action() == none
	assert toast.focus_handle() == 91
	root := toast.render()
	assert root.id == 'status-toast' && root.kind == 'h_flex'
	assert 'pr_2p5' in root.styles
	assert root.children.len == 1
	assert root.children[0].label == 'Done'
	toast.set_auto_dismiss(false)
	assert !toast.auto_dismiss()
	assert toast.focus_handle() == 91
	assert toast.render().children.len == 1
}

fn test_action_and_dismiss_are_independent() {
	mut host := Fixture{}
	mut toast := new('Retry operation', Handles{7, 8})
	toast.icon(Icon{ name: 'warning', color: 'warning' })
	toast.set_action('Retry', visit)
	toast.dismiss_button(true)
	root := toast.render()
	assert 'pr_1p5' in root.styles
	assert root.children.len == 4
	assert root.children[0].icon == 'warning'
	assert root.children[1].label == 'Retry operation'
	assert root.children[2].id == 'Retry'
	assert root.children[2].tooltip == 'Retry'
	assert root.children[2].tooltip_action == 'toast::RunAction'
	assert root.children[3].id == 'dismiss'
	assert root.children[3].tooltip == 'Dismiss'
	keyboard := toast.action()?
	button := root.children[2].click?
	close := root.children[3].click?
	toast.set_action('Replace', noop)
	toast.dismiss_button(false)
	assert toast.render().children.len == 3
	assert toast.action()?.label == 'Replace'
	keyboard.invoke(42, mut host)
	button.invoke(16, mut host)
	close.invoke(1, mut host)
	assert host.events == ['dismiss 7', 'window 42', 'dismiss 7', 'window 16', 'dismiss 7']
}

fn test_preview_groups_and_actions() {
	mut host := Fixture{}
	root := preview(mut host)
	assert scope() == 'Notification'
	assert description().contains('status updates')
	assert root.children.len == 2
	assert root.children[0].label == 'Basic Toast'
	assert root.children[1].label == 'Examples'
	assert host.next == 8 && host.events.len == 0
	for group in root.children {
		assert group.children.len == 4
		for item in group.children {
			assert item.children[0].id == 'status-toast'
		}
	}
	assert 'pr_1p5' in root.children[0].children[1].children[0].styles
	assert 'pr_2p5' in root.children[0].children[2].children[0].styles
	assert 'pr_1p5' in root.children[0].children[3].children[0].styles
	for i, color in ['success', 'error', 'warning', 'muted'] {
		assert color in root.children[1].children[i].children[0].children[0].styles
	}
	action := root.children[1].children[3].children[0].children[2].click?
	assert action.label == 'Open Pull Request'
	action.invoke(4, mut host)
	assert host.events == ['dismiss 8', 'https://github.com/']
}
