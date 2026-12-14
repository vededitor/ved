// SPDX-License-Identifier: GPL-3.0-or-later
module contextservermodal

fn editor_style(theme &Theme) string {
	return 'background:${theme.editor_background};local_player:${theme.local_player};color:${theme.text_color};font_family:${theme.buffer_font_family};font_fallbacks:${theme.buffer_font_fallbacks};font_size:${theme.buffer_font_size};font_weight:${theme.buffer_font_weight};line_height:${theme.buffer_line_height};syntax:${theme.syntax}'
}
pub fn default_markdown_style(theme &Theme) MarkdownStyle {
	return MarkdownStyle{
		font_family: theme.ui_font_family.clone(), font_fallbacks: theme.ui_font_fallbacks.clone()
		font_features: theme.ui_font_features.clone(), font_size: theme.xsmall_rems
		color: theme.text_muted.clone(), selection_background: theme.selection_background.clone()
		link_background: theme.editor_foreground.clone(), link_background_opacity: 0.025
		link_underline_color: theme.text_accent.clone(), link_underline_opacity: 0.5, link_underline_thickness: 1.0
	}
}
pub fn (modal &ConfigureContextServerModal) render_modal_header() Element {
	return Element{ kind: 'modal_header', text: if modal.source.kind == .extension { 'Configure ${modal.source.id}' } else { 'Configure MCP Server' } }
}
pub fn (modal &ConfigureContextServerModal) render_modal_description(theme &Theme) Element {
	if modal.source.kind == .extension {
		if instructions := modal.source.installation_instructions {
			style := default_markdown_style(theme)
			return Element{ kind: 'div', style: 'pb_2;text_sm', children: [Element{ kind: 'markdown', text: instructions.clone(), style: '${style}' }] }
		}
	}
	return Element{ kind: 'label', text: 'Check the server docs for required arguments and environment variables.', style: 'muted' }
}
pub fn (modal &ConfigureContextServerModal) render_modal_content(theme &Theme) Element {
	if modal.source.editor.len == 0 { return Element{ kind: 'div' } }
	return Element{ kind: 'div', style: 'p_2;rounded_md;border_1;border:${theme.border_variant};background:${theme.editor_background}', children: [Element{ kind: 'editor', resource_id: modal.source.editor[0].get().id, style: editor_style(theme) }] }
}
pub fn (modal &ConfigureContextServerModal) render_modal_footer(mut host Host) Element {
	focus := modal.focus_handle(mut host)
	busy := modal.state.kind in [.waiting, .authenticating]
	mut start := []Element{}
	if modal.source.kind == .extension {
		if url := modal.source.repository_url {
			start << Element{ kind: 'button', id: 'open-repository', text: 'Open Repository', action: 'open_repository', argument: url.clone(), style: 'end_icon:ArrowUpRight:small:muted;tooltip:Open Repository;meta:${url}' }
		}
	}
	mut end := [Element{ kind: 'button', id: 'cancel', text: if modal.source.has_configuration_options() { 'Cancel' } else { 'Dismiss' }, action: 'cancel', style: 'key_binding:menu::Cancel;focus:${focus};key_size:12px' }]
	if modal.source.has_configuration_options() {
		end << Element{ kind: 'button', id: 'configure-server', text: 'Configure Server', disabled: busy, action: 'confirm', style: 'key_binding:menu::Confirm;focus:${focus};key_size:12px' }
	}
	return Element{ kind: 'modal_footer', children: [Element{ kind: 'start_slot', children: start }, Element{ kind: 'h_flex', style: 'gap_2', children: end }] }
}
pub fn render_loading(label string) Element {
	return Element{ kind: 'h_flex', style: 'h_8;gap_1p5;justify_center', children: [Element{ kind: 'icon', text: 'LoadCircle', style: 'xsmall;muted;rotate:3' }, Element{ kind: 'label', text: label, style: 'small;muted' }] }
}
pub fn render_auth_required(server_id &string) Element {
	return Element{ kind: 'h_flex', style: 'h_8;min_w_0;w_full;gap_2;justify_center', children: [
		Element{ kind: 'h_flex', style: 'gap_1p5', children: [Element{ kind: 'icon', text: 'Info', style: 'small;muted' }, Element{ kind: 'label', text: 'Authenticate to connect this server', style: 'small;muted' }] },
		Element{ kind: 'button', id: 'authenticate-server', text: 'Authenticate', style: 'outlined;label_small', action: 'authenticate', argument: server_id.clone() },
	] }
}
pub fn (modal &ConfigureContextServerModal) render_client_secret_required(server_id &string, message ?string, theme &Theme) Element {
	mut children := []Element{}
	if text := message { children << render_modal_error(text) }
	children << Element{ kind: 'h_flex', style: 'gap_1p5', children: [Element{ kind: 'icon', text: 'Info', style: 'small;muted' }, Element{ kind: 'label', text: 'Enter your OAuth client secret, or leave empty for public clients', style: 'small;muted' }] }
	children << Element{ kind: 'h_flex', style: 'w_full;gap_2;capture:editor::actions::Newline', action: 'submit_client_secret', argument: server_id.clone(), children: [
		Element{ kind: 'div', style: 'flex_1', children: [Element{ kind: 'editor', resource_id: modal.secret_editor.get().id, style: editor_style(theme) }] },
		Element{ kind: 'button', id: 'submit-client-secret', text: 'Submit', style: 'outlined;label_small', action: 'submit_client_secret', argument: server_id.clone() },
	] }
	return Element{ kind: 'v_flex', style: 'w_full;gap_2', children: children }
}
pub fn render_authenticating(server_id &string) Element {
	return Element{ kind: 'h_flex', style: 'h_8;gap_2;justify_center', children: [render_loading('Authenticating…'), Element{ kind: 'button', id: 'cancel-authentication', text: 'Cancel', style: 'outlined;label_small', action: 'cancel_authentication', argument: server_id.clone() }] }
}
pub fn render_modal_error(message string) Element {
	return Element{ kind: 'h_flex', style: 'h_8;gap_1p5;justify_center', children: [Element{ kind: 'icon', text: 'Warning', style: 'small;warning' }, Element{ kind: 'div', style: 'w_full', children: [Element{ kind: 'label', text: message, style: 'small;muted' }] }] }
}
pub fn (modal &ConfigureContextServerModal) render(theme &Theme, mut host Host) Element {
	status := match modal.state.kind {
		.idle { Element{ kind: 'div' } }
		.waiting { render_loading('Connecting Server…') }
		.auth_required { render_auth_required(&modal.state.server_id) }
		.client_secret_required { modal.render_client_secret_required(&modal.state.server_id, if text := modal.state.error_message { ?string(text.clone()) } else { none }, theme) }
		.authenticating { render_authenticating(&modal.state.server_id) }
		.error { render_modal_error(modal.state.error_message or { '' }) }
	}
	content := Element{ kind: 'div', style: 'size_full;vertical_scrollbar', children: [Element{ kind: 'div', id: 'modal-content', style: 'max_height:70vh;overflow_y_scroll;track_scroll', children: [modal.render_modal_description(theme), modal.render_modal_content(theme), status] }] }
	return Element{ kind: 'div', style: 'elevation_3;width:40rem;key_context:ConfigureContextServerModal;menu::Cancel:cancel;menu::Confirm:confirm;capture_mouse_down:focus', children: [Element{ kind: 'modal', id: 'configure-context-server', children: [modal.render_modal_header(), Element{ kind: 'section', children: [content] }, modal.render_modal_footer(mut host)] }] }
}
pub fn (mut modal ConfigureContextServerModal) dispatch_action(action &string, argument &string, mut host Host) ! {
	match *action {
		'cancel' { modal.cancel(mut host) }
		'confirm' { modal.confirm(mut host) }
		'authenticate' { modal.authenticate(argument.clone(), mut host) }
		'submit_client_secret' { modal.submit_client_secret(argument.clone(), mut host) }
		'cancel_authentication' { modal.cancel_authentication(argument, mut host) }
		'open_repository' { host.open_url(argument) }
		'focus' { host.focus(modal.focus_handle(mut host)) }
		else { return error('Unknown context-server action: ${*action}') }
	}
}
