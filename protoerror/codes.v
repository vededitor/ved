// SPDX-License-Identifier: GPL-3.0-or-later
// Wire values and Rust debug names from crates/proto/proto/zed.proto
// at 1ee5d079e0c70319134f3579db345be210b808bb.
module protoerror

pub enum ErrorCode {
	internal = 0
	no_such_channel = 1
	disconnected = 2
	signed_out = 3
	upgrade_required = 4
	forbidden = 5
	needs_cla = 7
	not_a_root_channel = 8
	bad_public_nesting = 9
	circular_nesting = 10
	wrong_move_target = 11
	unshared_item = 12
	no_such_project = 13
	dev_server_project_path_does_not_exist = 16
	remote_upgrade_required = 17
	rate_limit_exceeded = 18
	commit_failed = 19
	already_exists = 20
}

fn (code ErrorCode) debug_name() string {
	return match code {
		.internal { 'Internal' }
		.no_such_channel { 'NoSuchChannel' }
		.disconnected { 'Disconnected' }
		.signed_out { 'SignedOut' }
		.upgrade_required { 'UpgradeRequired' }
		.forbidden { 'Forbidden' }
		.needs_cla { 'NeedsCla' }
		.not_a_root_channel { 'NotARootChannel' }
		.bad_public_nesting { 'BadPublicNesting' }
		.circular_nesting { 'CircularNesting' }
		.wrong_move_target { 'WrongMoveTarget' }
		.unshared_item { 'UnsharedItem' }
		.no_such_project { 'NoSuchProject' }
		.dev_server_project_path_does_not_exist { 'DevServerProjectPathDoesNotExist' }
		.remote_upgrade_required { 'RemoteUpgradeRequired' }
		.rate_limit_exceeded { 'RateLimitExceeded' }
		.commit_failed { 'CommitFailed' }
		.already_exists { 'AlreadyExists' }
	}
}

pub struct ProtoError {
pub:
	code int
	message string
	tags []string
}

pub fn (wire &ProtoError) error_code() ErrorCode {
	return ErrorCode.from(wire.code) or { ErrorCode.internal }
}
