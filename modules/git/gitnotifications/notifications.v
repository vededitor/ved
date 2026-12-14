// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/git_ui_core/src/notifications.rs at 1ee5d079.
module gitnotifications

import modules.git.gitrepository
import modules.network.protoerror
import modules.terminal.terminalcore

pub struct Output implements Owned {
pub:
	title string
	text string
}

pub fn open_output(operation &string, output &string) Output {
	bytes := output.bytes()
	return Output{
		title: 'Output from git ${*operation}'
		text: terminalcore.strip_ansi_text(&bytes)
	}
}

fn is_non_fast_forward_error(message &string) bool {
	return (message.contains('[rejected]')
		&& (message.contains('(non-fast-forward)') || message.contains('(fetch first)')))
		|| (message.contains('Updates were rejected')
		&& (message.contains('behind') || message.contains('remote')))
}

fn git_error_toast_title(action &string, message &string) string {
	if *action == 'push' && is_non_fast_forward_error(message) {
		return 'Push rejected: fetch and integrate remote changes before pushing again'
	}
	return 'git ${*action} failed'
}

// The deferred toast owns its log until View Log is invoked. The host resolves
// the workspace at click time, so the toast need not retain a workspace entity.
pub struct ErrorToast implements Owned {
pub:
	title string
	operation string
	message string
}

pub fn show_error_toast(action string, failure &protoerror.AnyError) ?ErrorToast {
	message := format_git_error_toast_message(failure)
	// Hide the cancelled by user message
	if message.contains(gitrepository.remote_cancelled_by_user) { return none }
	return ErrorToast{
		title: git_error_toast_title(&action, &message)
		operation: action
		message: message
	}
}

fn rpc_error_raw_message_from_chain(failure &protoerror.AnyError) ?string {
	return failure.raw_rpc_message()
}

fn format_git_error_toast_message(failure &protoerror.AnyError) string {
	message := rpc_error_raw_message_from_chain(failure) or { failure.msg() }
	return message.trim(gitrepository.rust_whitespace)
}
