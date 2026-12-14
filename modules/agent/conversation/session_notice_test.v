// vtest vflags: -ownership -enable-globals
// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

fn test_session_notice_button_dispatches_only_its_event() {
	mut cx := ViewContext{}
	mut window := Window{}
	mut view := ThreadView{thread: &acpthread.AcpThread{}, parent_session_id: 'parent', focus_handle: 'composer'}
	assert view.render_session_notices(&cx) == none
	view.thread.notices << acpthread.NoticeEntry{id: 4, notice: acpthread.AcpNotice{message: 'Legacy'}}
	view.thread.notices << acpthread.NoticeEntry{id: 9, notice: acpthread.AcpNotice{
		title: 'Offline', severity: 'warning', description: 'Retry later'
	}}
	list := view.render_session_notices(&cx)?
	assert list.children.len == 2 && list.style['overflow_y_scroll'] == 'true'
	assert list.children[0].children[0].children[1].children[0].children[0].children[0].text == 'Legacy'
	body := &list.children[1].children[0].children[1]
	assert body.children[1].children[0].text == 'Retry later'
	button := &body.children[0].children[1].children[0].children[0]
	assert button.style['aria_label'] == 'Dismiss notice: Offline'
	mut action := button.actions[0].clone()
	assert action.payload['id'] == '9' && action.payload['focus_handle'] == 'composer'
	action.boolean = true
	handled := view.dispatch_thread_control_action(&action, mut window, mut cx)
	assert window.focus_handle == 'composer'
	assert handled && view.thread.notices.len == 1 && view.thread.notices[0].id == 4
}
