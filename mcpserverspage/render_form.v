module mcpserverspage

import sync.arc

fn label(text string, attrs []string) Element {
	return Element{ kind: 'label', text: text, attrs: attrs }
}

fn icon(name string, color string) Element {
	return Element{ kind: 'icon', text: name, attrs: ['size:x-small', 'color:' + color] }
}

fn layout(title string, description string, control Element) Element {
	return Element{
		kind:        'settings-item-layout'
		text:        title
		description: description
		attrs:       [
			'metadata:none',
			'reset:none',
			'files:none',
			'disabled:false',
		]
		children:    [control]
	}
}

// All form inputs share tab index 0, so tab order follows render (insertion)
// order. Tracking the editor's focus handle makes the field a tab stop and
// routes keyboard focus into the editor when tabbed to.
pub fn input_box(editor &arc.Arc[Resource]) Element {
	return Element{
		kind:     'h-flex'
		attrs:    ['min-w:64', 'py:1', 'px:2', 'h:8', 'rounded:md', 'border:1', 'border-color:border',
			'bg:editor_background', 'tab-index:0', 'tab-stop:true', 'track-editor-focus',
			'focus-border:border_focused']
		owners:   [editor.clone()]
		children: [Element{ kind: 'editor', owners: [editor.clone()] }]
	}
}

pub fn render_form_field(title string, description string, editor &arc.Arc[Resource]) Element {
	return layout(title, description, input_box(editor))
}

pub fn render_kv_section(title string, description string, rows &[]KeyValueRow, kind McpKvKind) Element {
	mut children := []Element{}
	for i in 0 .. rows.len {
		children << Element{
			kind:     'v-flex'
			attrs:    ['gap:1']
			children: [
				Element{
					kind:     'h-flex'
					attrs:    ['gap:1', 'items-center']
					children: [input_box(rows[i].key), Element{
						kind:      'icon-button'
						id:        '${kind.remove_id()}:${i}'
						text:      'Close'
						attrs:     [
							'icon-size:small',
							'icon-color:muted',
							'tooltip:Remove',
						]
						action:    'remove-kv'
						kv_kind:   kind
						row_index: i
					}]
				},
				input_box(rows[i].value),
			]
		}
	}
	children << Element{
		kind:    'button'
		id:      kind.add_id()
		text:    'Add'
		attrs:   [
			'style:outlined',
			'label-size:small',
			'start-icon:Plus',
			'icon-size:small',
			'icon-color:muted',
		]
		action:  'add-kv'
		kv_kind: kind
	}
	return layout(title, description, Element{ kind: 'v-flex', attrs: ['min-w:64', 'gap:2'], children: children })
}

pub fn render_form_error(message string) Element {
	return Element{
		kind:     'h-flex'
		attrs:    ['w-full', 'gap:2', 'items-start']
		children: [
			icon('XCircle', 'error'),
			label(message, ['size:small', 'color:error']),
		]
	}
}

pub fn render_form_actions() Element {
	return Element{
		kind:     'h-flex'
		attrs:    ['w-full', 'gap:2', 'justify-end', 'pt:2']
		children: [
			Element{ kind: 'button', id: 'mcp-form-cancel', text: 'Cancel', attrs: ['style:subtle'], action: 'cancel-form' },
			Element{ kind: 'button', id: 'mcp-form-save', text: 'Save', attrs: ['style:filled'], action: 'save-form' },
		]
	}
}

pub fn render_mcp_server_form_page(window &SettingsWindow, scroll &arc.Arc[Resource]) Element {
	if window.forms.len == 0 { return Element{ kind: 'div' } }
	form := &window.forms[0]
	mut fields := [render_form_field('Server Name', 'Required. A unique name used to identify this MCP server.', &form.name)]
	match form.transport {
		.stdio {
			fields << render_form_field('Command', 'Required. Path to the executable that launches the server.', &form.command)
			fields << render_form_field('Arguments', 'Space-separated arguments passed to the command.', &form.args)
			fields << render_kv_section('Environment Variables', 'Environment variables provided to the server process.', &form.env, .env)
			fields << render_form_field('Timeout (seconds)', 'How long to wait for the server to respond before timing out.', &form.timeout)
		}
		.http {
			fields << render_form_field('URL', 'Required. The base URL of the remote MCP server.', &form.url)
			fields << render_kv_section('Headers', 'HTTP headers sent with each request to the server.', &form.headers, .header)
			fields << render_form_field('Timeout (seconds)', 'How long to wait for the server to respond before timing out.', &form.timeout)
			fields << render_form_field('OAuth Client ID', 'Optional OAuth client ID used to authenticate with the server.', &form.oauth_client_id)
		}
	}
	if message := form.error_message { fields << render_form_error(message.clone()) }
	fields << render_form_actions()
	return Element{
		kind:     'v-flex'
		id:       'mcp-server-form-page'
		attrs:    ['size-full', 'pt:2.5', 'px:8', 'pb:16', 'track-scroll', 'overflow-y-scroll']
		owners:   [scroll.clone()]
		children: [Element{
			kind:     'v-flex'
			attrs:    [
				'w-full',
				'gap:4',
			]
			children: fields
		}]
	}
}
