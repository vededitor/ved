// SPDX-License-Identifier: Apache-2.0
// Translated from crates/gpui_apple/src/keychain.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module applekeychain

pub const err_sec_success = 0
pub const err_sec_duplicate_item = -25299
pub const err_sec_item_not_found = -25300
pub const err_sec_user_canceled = -128
pub const err_sec_auth_failed = -25293
pub const err_sec_unimplemented = -4

pub enum KeychainOperation { read update create delete }
pub enum KeychainErrorKind { user_canceled security invalid_response }

pub fn (operation KeychainOperation) str() string {
	return match operation { .read { 'Read' } .update { 'Update' } .create { 'Create' } .delete { 'Delete' } }
}

pub struct KeychainError {
pub:
	kind      KeychainErrorKind
	operation KeychainOperation
	status    int
	reason    string
}

pub fn (err &KeychainError) msg() string {
	return match err.kind {
		.user_canceled { 'Keychain access was cancelled.' }
		.security { 'keychain ${err.operation} failed with OSStatus ${err.status}' }
		.invalid_response { 'invalid keychain response: ${err.reason}' }
	}
}

pub fn (err &KeychainError) code() int { return err.status }

pub struct Credentials implements IClone {
pub:
	account  string
	password []u8
}

// A typed Core Foundation result preserves missing and wrongly typed values.
// Its owned fields replace retained CF objects; extraction copies the data so
// credentials outlive the native response, as Rust's to_string/to_vec do.
pub struct KeychainResponse implements IClone {
pub:
	is_dictionary   bool = true
	account         ?string
	account_is_text bool = true
	password        ?[]u8
	password_is_data bool = true
}

pub struct ReadResponse {
pub:
	status int
	item   ?KeychainResponse
}

pub struct CredentialRead {
pub:
	found       bool
	credentials Credentials
}

// The Apple UI2 host implements this Security.framework boundary. Queries
// always select internet passwords by server. Only add also matches account.
pub interface SecurityAdapter {
	true_value_available() bool
mut:
	update(server &string, attributes &Credentials) int
	add(server &string, attributes &Credentials) int
	copy_matching(server &string) ReadResponse
	delete(server &string) int
}

// Explicit compile-time placeholder for the missing native Security binding.
// It reports unimplemented instead of claiming credentials were persisted.
pub struct UnavailableSecurity {}
pub fn (_ &UnavailableSecurity) true_value_available() bool { return true }
pub fn (mut _ UnavailableSecurity) update(_server &string, _attributes &Credentials) int { return err_sec_unimplemented }
pub fn (mut _ UnavailableSecurity) add(_server &string, _attributes &Credentials) int { return err_sec_unimplemented }
pub fn (mut _ UnavailableSecurity) copy_matching(_server &string) ReadResponse { return ReadResponse{ status: err_sec_unimplemented } }
pub fn (mut _ UnavailableSecurity) delete(_server &string) int { return err_sec_unimplemented }

pub fn write_credentials(mut security SecurityAdapter, server &string, account &string, password &[]u8) ! {
	attributes := Credentials{ account: account.clone(), password: password.clone() }
	mut operation := KeychainOperation.update
	mut status := security.update(server, &attributes)
	if status == err_sec_item_not_found {
		operation = .create
		status = add_credentials(mut security, server, &attributes)
	}
	check_status(operation, status)!
}

pub fn write_credentials_if_not_exists(mut security SecurityAdapter, server &string, account &string, password &[]u8) !bool {
	attributes := Credentials{ account: account.clone(), password: password.clone() }
	return create_status(add_credentials(mut security, server, &attributes))
}

fn add_credentials(mut security SecurityAdapter, server &string, attributes &Credentials) int {
	return security.add(server, attributes)
}

pub fn read_credentials(mut security SecurityAdapter, server &string) !CredentialRead {
	if !security.true_value_available() {
		return invalid_response('Core Foundation true value unavailable')
	}
	response := security.copy_matching(server)
	if !read_status(response.status)! { return CredentialRead{} }
	item := response.item or { return invalid_response('keychain returned no item') }
	if !item.is_dictionary { return invalid_response('keychain item was not a dictionary') }
	account := item.account or { return invalid_response('account was missing from keychain item') }
	if !item.account_is_text { return invalid_response('account was not a string') }
	password := item.password or { return invalid_response('password was missing from keychain item') }
	if !item.password_is_data { return invalid_response('password was not data') }
	return CredentialRead{
		found: true
		credentials: Credentials{ account: account.clone(), password: password.clone() }
	}
}

pub fn delete_credentials(mut security SecurityAdapter, server &string) ! {
	check_status(.delete, security.delete(server))!
}

pub fn read_status(status int) !bool {
	if status == err_sec_item_not_found { return false }
	check_status(.read, status)!
	return true
}

pub fn create_status(status int) !bool {
	if status == err_sec_duplicate_item { return false }
	check_status(.create, status)!
	return true
}

pub fn check_status(operation KeychainOperation, status int) ! {
	if status == err_sec_success { return }
	if status == err_sec_user_canceled {
		return KeychainError{ kind: .user_canceled, operation: operation, status: status }
	}
	return KeychainError{ kind: .security, operation: operation, status: status }
}

fn invalid_response(reason string) KeychainError {
	return KeychainError{ kind: .invalid_response, reason: reason }
}
