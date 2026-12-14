// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

import modules.network.protoerror

fn test_git_error_toast_and_view_log() {
	panel := GitPanel{workspace: Workspace{id: 42}}
	mut cx := PanelContext{}
	panel.show_error_toast('pull', 'fatal: Operation cancelled by user', mut cx)
	assert cx.effects.len == 0
	failure := protoerror.ErrorCode.internal.message('  \x1b[31m[rejected]\x1b[0m main (fetch first)\n').anyhow().context('sending request')
	panel.show_git_error('push', &failure, mut cx)
	assert cx.effects.len == 1
	toast := cx.effects[0].clone()
	assert toast.kind == 'workspace.defer_toast' && toast.workspace_id == 42
	assert toast.message == 'Push rejected: fetch and integrate remote changes before pushing again'
	assert toast.metadata['icon'] == 'x_circle' && toast.metadata['icon_size'] == 'small'
	assert toast.metadata['icon_color'] == 'error'
	assert toast.metadata['label'] == 'View Log'
	assert toast.metadata['action'] == 'remote_output.open_log'
	panel.open_remote_output_log(toast.metadata['operation'].clone(), toast.metadata['output'].clone(), mut cx)
	assert cx.effects.len == 2
	assert cx.effects[1].kind == 'workspace.open_generated_buffer'
	assert cx.effects[1].workspace_id == 42
	assert cx.effects[1].message == 'Output from git push'
	assert cx.effects[1].text == '[rejected] main (fetch first)'
	assert cx.effects[1].metadata['capability'] == 'read_only'
	assert cx.effects[1].metadata['read_only'] == 'true'
	assert cx.effects[1].metadata['pane'] == 'center'
	cx.workspace_alive = false
	panel.open_remote_output_log('push', 'stale', mut cx)
	panel.show_error_toast('pull', 'offline', mut cx)
	assert cx.effects.len == 2
}
