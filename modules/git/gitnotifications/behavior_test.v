// SPDX-License-Identifier: GPL-3.0-or-later
module gitnotifications

import modules.network.protoerror

fn test_non_fast_forward_variants() {
	for message in [
		'error: failed to push some refs to origin\n ! [rejected] main -> main (non-fast-forward)',
		'! [rejected] main -> main (fetch first)',
		'Updates were rejected because the tip of your current branch is behind',
		'Updates were rejected because the remote contains work that you do not have locally.',
		'To origin\n ! [rejected] feature -> feature (non-fast-forward)\nhint: Updates were rejected because the remote contains work',
	] {
		assert is_non_fast_forward_error(&message)
		push := 'push'
		pull := 'pull'
		assert git_error_toast_title(&push, &message) == 'Push rejected: fetch and integrate remote changes before pushing again'
		assert git_error_toast_title(&pull, &message) == 'git pull failed'
	}
}

fn test_unrelated_failures() {
	for message in ['', '  ', '\n\n', 'error: failed to push', 'fatal: Authentication failed',
		'error: RPC failed; curl 56 OpenSSL', '[rejected]', 'Updates were rejected',
		'(non-fast-forward)', '(fetch first)', 'fatal: could not read Username',
		'! [REJECTED] main -> main (NON-FAST-FORWARD)', 'random error message'] {
		assert !is_non_fast_forward_error(&message)
		push := 'push'
		assert git_error_toast_title(&push, &message) == 'git push failed'
	}
}

fn test_rpc_message_survives_wrapping() {
	wire := protoerror.ProtoError{message: 'Your local changes would be overwritten by merge\n', tags: ['scope=project']}
	request := 'Pull'
	failure := protoerror.from_proto(&wire, &request)
	assert format_git_error_toast_message(&failure) == 'Your local changes would be overwritten by merge'
	wrapped := failure.context('sending pull request').context('outer')
	toast := show_error_toast('pull', &wrapped)?
	assert toast.message == 'Your local changes would be overwritten by merge'
	assert toast.title == 'git pull failed'
	assert toast.operation == 'pull'
}

fn test_plain_message_and_cancellation() {
	failure := protoerror.untyped('\u2003fatal: local error\nsecond line\u00a0', [])
	assert format_git_error_toast_message(&failure) == 'fatal: local error\nsecond line'
	cancelled := protoerror.ErrorCode.internal.message('remote: Operation cancelled by user\n').anyhow().context('push')
	assert show_error_toast('push', &cancelled) == none
}

fn test_plain_text_output() {
	operation := 'fetch'
	output := '\x1b[31mprogress 5%\rprogress 100%\x1b[0m\ncafé'
	log := open_output(&operation, &output)
	assert log.title == 'Output from git fetch'
	assert log.text == 'progress 100%\ncafé'
}
