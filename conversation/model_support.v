// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

// The error-chain/downcast adapters supply these typed projections. Retaining
// both the projections and formatted chain preserves the source's precedence.
pub struct ExternalError implements IClone {
pub mut:
	message             string
	protocol_code       ?string
	protocol_message    ?string
	max_output_tokens   bool
	no_model_configured bool
	auth_required       bool
	auth_description    ?string
	auth_display        string = 'Authentication required'
	language_model      ?LanguageModelError
}

pub fn (err &ExternalError) msg() string { return err.message.clone() }

pub fn (_ &ExternalError) code() int { return 0 }

pub enum LanguageModelErrorKind {
	provider_rejection
	no_api_key
	stream_ended_unexpectedly
	api_read_response_error
	deserialize_response
	http_send
	data_retention_consent_required
	other
}

pub enum ProviderErrorCategory {
	rate_limit
	overloaded
	prompt_too_large
	payment_required
	authentication
	permission
	endpoint_not_found
	invalid_encrypted_content
	content_policy
	invalid_request
	conflict
	timeout
	internal_server
	other
}

pub struct LanguageModelError implements IClone {
pub mut:
	kind     LanguageModelErrorKind
	category ProviderErrorCategory
	provider string
	message  string
}

// thread_view::PermissionSelection is outside the selected source file.
pub enum PermissionSelectionKind {
	choice
	selected_patterns
}

pub struct PermissionSelection implements IClone {
pub mut:
	kind    PermissionSelectionKind
	index   int
	checked []int
}

pub fn (selection &PermissionSelection) choice_index() ?int {
	if selection.kind == .choice { return selection.index }
	return none
}

pub fn (selection &PermissionSelection) has_any_checked_patterns() bool {
	return selection.kind == .selected_patterns && selection.checked.len > 0
}

pub fn (selection &PermissionSelection) is_pattern_checked(index int) bool {
	return selection.kind == .selected_patterns && index in selection.checked
}

pub fn (mut selection PermissionSelection) toggle_pattern(index int) {
	if selection.kind != .selected_patterns { return }
	position := selection.checked.index(index)
	if position >= 0 {
		selection.checked[position] = selection.checked[selection.checked.len - 1]
		selection.checked.delete_last()
	} else {
		selection.checked << index
	}
}

pub struct ThreadSubscription implements IClone {
pub mut:
	session_id string
}
