// SPDX-License-Identifier: GPL-3.0-or-later
module elicitation

pub fn component_scope() string { return 'Agent' }

pub fn component_description() string {
	return 'ACP elicitation request cards as rendered in the agent panel.'
}

// The GPUI component registry and example-group constructors are represented
// by named layout nodes, preserving the catalogue's five real preview cards.
pub fn component_preview(factory &EditorFactory, validator &PatternValidator, services &UrlServices) !Element {
	mut result := Element{ kind: .v_flex, styles: ['gap:6'] }
	result.children << Element{
		kind:     .v_flex
		text:     'Form Requests'
		styles:   ['example-group']
		children: [
			example('Pending Form', render_form_preview(0, pending_status(), map[string]string{}, factory, validator, services)!),
			example('Validation Errors', render_form_preview(1, pending_status(), {
				'account_name': 'Account name is required'
				'environment':  'Choose an environment'
				'scopes':       'Choose at least one access scope'
			}, factory, validator, services)!),
		]
	}
	result.children << Element{
		kind:     .v_flex
		text:     'URL Requests'
		styles:   ['example-group']
		children: [
			example('URL Consent', render_url_preview(3, pending_status(), services)),
		]
	}
	result.children << Element{
		kind:     .v_flex
		text:     'Terminal States'
		styles:   ['example-group']
		children: [
			example('Declined', render_form_preview(6, PreviewStatus{ tag: .declined }, map[string]string{}, factory, validator, services)!),
			example('Canceled', render_form_preview(7, PreviewStatus{ tag: .canceled }, map[string]string{}, factory, validator, services)!),
		]
	}
	return result
}

fn example(title string, card Element) Element {
	return Element{ kind: .div, text: title, styles: ['single-example', 'width:640px'], children: [card] }
}

pub fn render_form_preview(entry_ix int, status PreviewStatus, field_errors map[string]string, factory &EditorFactory,
	validator &PatternValidator, services &UrlServices) !Element {
	request := Elicitation{
		id:            'preview-elicitation-${entry_ix}'
		mode:          .form
		status:        status.tag
		request_scope: preview_request_scope(entry_ix)
		schema:        preview_form_schema()
		message:       'Choose how Zed should connect to this account.'
	}
	if status.tag != .pending { return render_preview_card(entry_ix, &request, none, services) }
	return render_pending_form_preview(entry_ix, &request, field_errors, factory, validator, services)
}

// Keep the owning state in a function scope, avoiding duplicate generated
// cleanup for a heap-promoted local returned from an ownership-mode branch.
fn render_pending_form_preview(entry_ix int, request &Elicitation, field_errors map[string]string,
	factory &EditorFactory, validator &PatternValidator, services &UrlServices) !Element {
	mut state := new_form(&request.schema, factory, validator)!
	for name, message in field_errors { state.set_field_error(name.clone(), message.clone()) }
	return render_preview_card(entry_ix, request, &state, services)
}

pub fn preview_url() string {
	return 'https://auth.example.com/oauth/authorize?client_id=zed-desktop&redirect_uri=zed%3A%2F%2Fagent%2Facp%2Fcallback&scope=profile%20repository%20terminal&state=9b8b0a873a1e4b57b7f9f7b6d2d3d0f4'
}

pub fn render_url_preview(entry_ix int, status PreviewStatus, services &UrlServices) Element {
	request := Elicitation{
		id:            'preview-elicitation-${entry_ix}'
		mode:          .url
		status:        status.tag
		request_scope: preview_request_scope(entry_ix)
		url_id:        'preview-url-${entry_ix}'
		url:           preview_url()
		message:       'Authorize Zed in your browser to finish signing in.'
	}
	return render_preview_card(entry_ix, &request, none, services)
}

pub fn render_preview_card(entry_ix int, request &Elicitation, state ?&ElicitationFormState, services &UrlServices) Element {
	card := new_card(entry_ix, request, 'Example Agent', state, noop_handlers())
	return Element{ kind: .div, styles: ['width:full', 'max-width:640px'], children: [card.render(services)] }
}

// A preview's oneshot receiver is discarded immediately in the source. Its
// sender therefore only has the disconnected state: no queue allocation or
// executor is needed, but the sender remains a unique, consuming owner.
pub struct DisconnectedResponseSender implements Owned {}

pub fn (sender DisconnectedResponseSender) send() ! {
	return send_disconnected(sender)
}

fn send_disconnected(_ DisconnectedResponseSender) ! { return error('oneshot receiver dropped') }

pub struct PreviewStatus implements Owned {
pub:
	tag     Status
	senders []DisconnectedResponseSender
}

pub fn pending_status() PreviewStatus {
	return PreviewStatus{ tag: .pending, senders: [DisconnectedResponseSender{}] }
}

pub fn preview_request_scope(index int) i64 { return i64(index) }

pub fn preview_form_schema() ElicitationSchema {
	return ElicitationSchema{
		required:   ['account_name', 'environment', 'scopes']
		properties: [
			Property{
				name:   'account_name'
				schema: PropertySchema{
					kind:           .string
					title:          'Account Name'
					description:    'Used to label this connection in the agent panel.'
					string_default: 'Work'
				}
			},
			Property{
				name:   'environment'
				schema: PropertySchema{
					kind:           .string
					title:          'Environment'
					description:    'Select the environment this credential should target.'
					string_default: 'staging'
					one_of:         [
						ElicitationOption{ value: 'production', label: 'Production', description: 'Use the live account and production resources.' },
						ElicitationOption{ value: 'staging', label: 'Staging', description: 'Validate changes against staging data first.' },
						ElicitationOption{ value: 'development', label: 'Development' },
					]
				}
			},
			Property{
				name:   'scopes'
				schema: PropertySchema{
					kind:          .array
					title:         'Access'
					description:   'Choose what the agent can use for this authorization.'
					items_kind:    .titled
					min_items:     u64(1)
					array_default: [
						'profile',
						'repository',
					]
					items:         [
						ElicitationOption{ value: 'profile', label: 'Profile', description: 'Read account identity and basic profile details.' },
						ElicitationOption{ value: 'repository', label: 'Repository Access', description: 'Read and update repositories connected to this account.' },
						ElicitationOption{ value: 'terminal', label: 'Terminal Commands' },
					]
				}
			},
			Property{
				name:   'remember'
				schema: PropertySchema{
					kind:            .boolean
					title:           'Remember Authorization'
					description:     'Store this authorization for future sessions.'
					boolean_default: true
				}
			},
		]
	}
}
