// SPDX-License-Identifier: GPL-3.0-or-later
module projectpanel

// This smoke example creates no real files and reports no native operation as
// successful. The deferred native request remains pending until owner release.
pub fn example_summary() string {
	mut cx := PanelContext{ next_id: 1000 }
	cx.projects[100] = ProjectSnapshot{ id: 100, fs_id: 300 }
	cx.workspaces[200] = WorkspaceSnapshot{ id: 200 }
	init(mut cx)
	mut panel := project_panel_new(100, 200, mut cx) or { return err.msg() }
	panel.set_active(true, mut cx)
	pending := cx.live_requests.len
	subscriptions := panel.subscriptions.len
	panel.release(mut cx)
	return 'project_panel: ${subscriptions} subscriptions; ${pending} native task pending before release; ${cx.live_requests.len} pending after cleanup'
}
