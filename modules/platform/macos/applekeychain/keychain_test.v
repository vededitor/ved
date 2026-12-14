// vtest vflags: -ownership
module applekeychain

struct ScriptedSecurity {
mut:
	update_status int
	add_status int
	copy_status int
	delete_status int
	true_available bool = true
	response ?KeychainResponse
	calls []string
}

fn (s &ScriptedSecurity) true_value_available() bool { return s.true_available }
fn (mut s ScriptedSecurity) update(server &string, credentials &Credentials) int {
	s.calls << 'update:${*server}:${credentials.account}'
	return s.update_status
}
fn (mut s ScriptedSecurity) add(server &string, credentials &Credentials) int {
	s.calls << 'add:${*server}:${credentials.account}'
	return s.add_status
}
fn (mut s ScriptedSecurity) copy_matching(server &string) ReadResponse {
	s.calls << 'read:${*server}'
	if item := s.response { return ReadResponse{ status: s.copy_status, item: item.clone() } }
	return ReadResponse{ status: s.copy_status }
}
fn (mut s ScriptedSecurity) delete(server &string) int {
	s.calls << 'delete:${*server}'
	return s.delete_status
}

fn test_statuses_preserve_absence_duplicate_cancellation_and_native_error() {
	assert read_status(err_sec_success)!
	assert !read_status(err_sec_item_not_found)!
	assert create_status(err_sec_success)!
	assert !create_status(err_sec_duplicate_item)!
	mut rejected := false
	check_status(.update, err_sec_auth_failed) or {
		rejected = true
		assert err.code() == err_sec_auth_failed
		assert err.msg() == 'keychain Update failed with OSStatus -25293'
		assert err is KeychainError
		if err is KeychainError { assert err.operation == .update && err.kind == .security }
	}
	assert rejected
	for operation in [KeychainOperation.read, .update, .create, .delete] {
		mut canceled := false
		check_status(operation, err_sec_user_canceled) or {
			canceled = true
			assert err.msg() == 'Keychain access was cancelled.'
			if err is KeychainError { assert err.operation == operation && err.kind == .user_canceled }
		}
		assert canceled
	}
	mut missing_delete := false
	check_status(.delete, err_sec_item_not_found) or { missing_delete = true; assert err.code() == err_sec_item_not_found }
	assert missing_delete
}

fn test_write_updates_then_creates_only_on_missing_item_and_borrows_inputs() {
	server := 'example.org'.to_owned()
	account := 'alice'.to_owned()
	password := [u8(0), 255, 42]
	mut security := ScriptedSecurity{ update_status: err_sec_item_not_found }
	write_credentials(mut security, &server, &account, &password)!
	assert security.calls == ['update:example.org:alice', 'add:example.org:alice']
	assert server == 'example.org' && account == 'alice' && password[1] == 255
	mut denied := ScriptedSecurity{ update_status: err_sec_user_canceled }
	mut failed := false
	write_credentials(mut denied, &server, &account, &password) or { failed = true }
	assert failed
	assert denied.calls.len == 1
	mut duplicate := ScriptedSecurity{ add_status: err_sec_duplicate_item }
	assert !write_credentials_if_not_exists(mut duplicate, &server, &account, &password)!
	assert duplicate.calls == ['add:example.org:alice']
}

fn test_read_copies_credentials_and_distinguishes_no_item() {
	server := 'example.org'
	mut security := ScriptedSecurity{ response: KeychainResponse{ account: 'alice', password: [u8(0), 255] } }
	result := read_credentials(mut security, &server)!
	assert result.found && result.credentials.account == 'alice'
	assert result.credentials.password == [u8(0), 255]
	security.response = none
	assert result.credentials.password[1] == 255
	mut absent := ScriptedSecurity{ copy_status: err_sec_item_not_found }
	assert !read_credentials(mut absent, &server)!.found
	delete_credentials(mut security, &server)!
	assert security.calls == ['read:example.org', 'delete:example.org']
}

fn assert_bad_response(mut security ScriptedSecurity, expected string) {
	server := 'server'
	mut rejected := false
	read_credentials(mut security, &server) or {
		rejected = true
		assert err.msg() == 'invalid keychain response: ${expected}'
		assert err is KeychainError
		return
	}
	assert rejected
}

fn test_read_validates_every_native_response_downcast() {
	mut no_true := ScriptedSecurity{ true_available: false }
	assert_bad_response(mut no_true, 'Core Foundation true value unavailable')
	assert no_true.calls.len == 0
	mut no_item := ScriptedSecurity{}
	assert_bad_response(mut no_item, 'keychain returned no item')
	mut wrong_item := ScriptedSecurity{ response: KeychainResponse{ is_dictionary: false } }
	assert_bad_response(mut wrong_item, 'keychain item was not a dictionary')
	mut no_account := ScriptedSecurity{ response: KeychainResponse{} }
	assert_bad_response(mut no_account, 'account was missing from keychain item')
	mut wrong_account := ScriptedSecurity{ response: KeychainResponse{ account: '', account_is_text: false } }
	assert_bad_response(mut wrong_account, 'account was not a string')
	mut no_password := ScriptedSecurity{ response: KeychainResponse{ account: 'alice' } }
	assert_bad_response(mut no_password, 'password was missing from keychain item')
	mut wrong_password := ScriptedSecurity{ response: KeychainResponse{ account: 'alice', password: []u8{}, password_is_data: false } }
	assert_bad_response(mut wrong_password, 'password was not data')
}
