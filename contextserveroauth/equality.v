// SPDX-License-Identifier: GPL-3.0-or-later
module contextserveroauth

fn text_equal(left &Text, right &Text) bool {
	return left.present == right.present && (!left.present || left.value == right.value)
}

fn string_list_equal(left &StringList, right &StringList) bool {
	return left.present == right.present && (!left.present || left.values == right.values)
}

fn url_option_equal(left &UrlOption, right &UrlOption) bool {
	return left.present == right.present && (!left.present || left.value.serialized == right.value.serialized)
}

// Rust Option/enum equality ignores storage outside the active payload.
pub fn www_authenticate_equal(left &WwwAuthenticate, right &WwwAuthenticate) bool {
	return url_option_equal(&left.resource_metadata, &right.resource_metadata)
		&& string_list_equal(&left.scope, &right.scope)
		&& left.error.present == right.error.present
		&& (!left.error.present || left.error.value == right.error.value)
		&& text_equal(&left.error_description, &right.error_description)
}

pub fn registration_strategy_equal(left &ClientRegistrationStrategy, right &ClientRegistrationStrategy) bool {
	if left.kind != right.kind { return false }
	return match left.kind {
		.cimd { left.client_id == right.client_id }
		.dcr { left.registration_endpoint.serialized == right.registration_endpoint.serialized }
		.unavailable { true }
	}
}

pub fn token_error_equal(left &OAuthTokenError, right &OAuthTokenError) bool {
	return left.error == right.error && text_equal(&left.error_description, &right.error_description)
}
