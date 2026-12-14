module mcpserverspage

import sync.arc

pub fn (kind McpKvKind) rows_mut['a](mut form McpServerForm) &'a []KeyValueRow {
	return match kind {
		.env { &form.env }
		.header { &form.headers }
	}
}

pub fn (kind McpKvKind) remove_id() string {
	return if kind == .env { 'mcp-env-remove' } else { 'mcp-header-remove' }
}

pub fn (kind McpKvKind) add_id() string {
	return if kind == .env { 'mcp-env-add' } else { 'mcp-header-add' }
}

pub fn new_input(placeholder string, initial ?string, mut host Host) arc.Arc[Resource] {
	return host.new_editor(placeholder, initial)
}

pub fn new_kv_row(key ?string, value ?string, mut host Host) KeyValueRow {
	return KeyValueRow{ key: new_input('Key', key, mut host), value: new_input('Value', value, mut host) }
}

pub fn sorted_pairs(values &map[string]string) []Pair {
	mut keys := values.keys()
	keys.sort()
	mut pairs := []Pair{}
	for key in keys { pairs << Pair{ key: key.clone(), value: values[key].clone() } }
	return pairs
}

// Pre-fill from the raw settings so invalid values (e.g. a malformed URL
// the user typed directly into settings.json) still load into the form
// for correction, rather than being dropped during resolution.
pub fn new_form(transport McpTransport, existing ?ExistingSettings, mut host Host) McpServerForm {
	mut original_id := ?string(none)
	mut name_initial := ?string(none)
	mut command_initial := ?string(none)
	mut args_initial := ?string(none)
	mut url_initial := ?string(none)
	mut timeout_initial := ?string(none)
	mut oauth_initial := ?string(none)
	mut env := []KeyValueRow{}
	mut headers := []KeyValueRow{}
	if value := existing {
		original_id = value.id.clone()
		name_initial = value.id.clone()
		settings := value.settings
		match settings.kind {
			.stdio {
				command_initial = settings.command.path.clone()
				if settings.command.args.len > 0 {
					args_initial = settings.command.args.clone().join(' ')
				}
				if timeout := settings.command.timeout { timeout_initial = timeout.str() }
				if entries := settings.command.env {
					for pair in sorted_pairs(&entries) {
						env << new_kv_row(pair.key.clone(), pair.value.clone(), mut host)
					}
				}
			}
			.http {
				url_initial = settings.url.clone()
				if timeout := settings.timeout { timeout_initial = timeout.str() }
				for pair in sorted_pairs(&settings.headers) {
					headers << new_kv_row(pair.key.clone(), pair.value.clone(), mut host)
				}
				if oauth := settings.oauth { oauth_initial = oauth.client_id.clone() }
			}
			.extension {}
		}
	}
	return McpServerForm{ transport: transport, original_id: original_id, name: new_input('my-mcp-server', name_initial, mut host), command: new_input('/path/to/server', command_initial, mut host), args: new_input('--flag value', args_initial, mut host), url: new_input('https://example.com/mcp', url_initial, mut host), timeout: new_input('60', timeout_initial, mut host), oauth_client_id: new_input('Optional OAuth client ID', oauth_initial, mut host), env: env, headers: headers }
}

/// Creates the form state and pushes the form sub-page onto the stack.
pub fn open_mcp_server_form(mut window SettingsWindow, transport McpTransport, existing ?ExistingSettings, mut host Host) {
	is_edit := existing != none
	window.forms = [new_form(transport, existing, mut host)]
	title := if is_edit {
		'Configure MCP Server'
	} else if transport == .stdio {
		'Add Local MCP Server'
	} else {
		'Add Remote MCP Server'
	}
	host.push_subpage(window.identity.get(), title, 'Agent Configuration', 'context_servers', false, 'render_mcp_server_form_page')
}

pub struct ParsedTimeout {
pub:
	value ?u64
}

pub fn parse_timeout(text &string) !ParsedTimeout {
	value := trim_ws(text)
	if value.len == 0 { return ParsedTimeout{} }
	mut start := 0
	if value[0] == `+` { start = 1 }
	if start == value.len { return error('Timeout must be a positive whole number of seconds.') }
	mut parsed := u64(0)
	for byte in value[start..].bytes() {
		if byte < `0` || byte > `9` {
			return error('Timeout must be a positive whole number of seconds.')
		}
		digit := u64(byte - `0`)
		if parsed > (~u64(0) - digit) / 10 {
			return error('Timeout must be a positive whole number of seconds.')
		}
		parsed = parsed * 10 + digit
	}
	return ParsedTimeout{ value: parsed }
}

pub fn collect_kv(rows &[]Pair, label string) !map[string]string {
	mut values := map[string]string{}
	for pair in rows {
		key := trim_ws(&pair.key)
		if key.len == 0 { continue }
		if key in values { return error('Duplicate ${label} "${key}".') }
		values[key] = pair.value.clone()
	}
	return values
}

// Validate the URL on save (a deliberate action) rather than on every
// render, so a clearly invalid URL is reported to the user instead of
// being silently written and failing later when the server starts.
pub fn build_settings_from_values(values &McpServerFormValues, mut host Host) !BuiltSettings {
	name := trim_ws(&values.name)
	if name.len == 0 { return error('Server name is required.') }
	parsed_timeout := parse_timeout(&values.timeout)!
	timeout := parsed_timeout.value
	mut content := ServerSettings{}
	match values.transport {
		.stdio {
			command := trim_ws(&values.command)
			if command.len == 0 { return error('Command is required.') }
			args := split_ws(&values.args)
			env := collect_kv(&values.env, 'environment variable')!
			content = ServerSettings{
				kind:    .stdio
				enabled: true
				remote:  false
				command: ServerCommand{
					path:    command
					args:    args
					env:     if env.len > 0 {
						?map[string]string(env)
					} else {
						none
					}
					timeout: timeout
				}
			}
		}
		.http {
			url := trim_ws(&values.url)
			if url.len == 0 { return error('URL is required.') }
			host.validate_url(&url) or { return error('Invalid URL: ${err.msg()}') }
			headers := collect_kv(&values.headers, 'header')!
			client_id := trim_ws(&values.oauth_client_id)
			content = ServerSettings{
				kind:    .http
				enabled: true
				url:     url
				headers: headers
				timeout: timeout
				oauth:   if client_id.len > 0 {
					?OAuthSettings(OAuthSettings{ client_id: client_id })
				} else {
					none
				}
			}
		}
	}
	original := if id := values.original_id { ?string(id.clone()) } else { none }
	return BuiltSettings{ id: name, original_id: original, content: content }
}

pub fn read_kv(rows &[]KeyValueRow, mut host Host) []Pair {
	mut pairs := []Pair{}
	for i in 0 .. rows.len {
		pairs << Pair{ key: host.editor_text(rows[i].key.get()), value: host.editor_text(rows[i].value.get()) }
	}
	return pairs
}

pub fn build_settings_from_form(form &McpServerForm, mut host Host) !BuiltSettings {
	values := McpServerFormValues{
		transport:       form.transport
		original_id:     if id := form.original_id {
			?string(id.clone())
		} else {
			none
		}
		name:            host.editor_text(form.name.get())
		command:         host.editor_text(form.command.get())
		args:            host.editor_text(form.args.get())
		url:             host.editor_text(form.url.get())
		timeout:         host.editor_text(form.timeout.get())
		oauth_client_id: host.editor_text(form.oauth_client_id.get())
		env:             read_kv(&form.env, mut host)
		headers:         read_kv(&form.headers, mut host)
	}
	return build_settings_from_values(&values, mut host)
}

/// Returns a human-readable error when a server's configured settings are
/// invalid in a way that prevents it from starting (currently: an HTTP server
/// whose URL cannot be parsed). Used to surface misconfiguration in the list.
pub fn settings_validation_error(settings ?ServerSettings, mut host Host) ?string {
	if value := settings {
		if value.kind == .http {
			host.validate_url(&value.url) or { return 'Invalid URL in settings.'.to_owned() }
		}
	}
	return none
}

/// Returns whether saving under `id` would overwrite a *different* existing
/// server. Editing a server in place (`id == original_id`) is allowed.
pub fn name_collides_with_other_server(id &string, original_id ?string, existing_ids &[]string) bool {
	if original := original_id {
		if original == *id { return false }
	}
	return *id in existing_ids
}

// Reject names that would collide with a *different* existing server. This
// covers both adding a new server and renaming an existing one (where the new
// name must not clobber another server's configuration).
pub fn save_mcp_server_form(mut window SettingsWindow, mut host Host) {
	if window.forms.len == 0 { return }
	built := build_settings_from_form(&window.forms[0], mut host) or {
		window.forms[0].error_message = err.msg()
		host.notify(window.identity.get().id)
		return
	}
	stores := get_context_server_store(&window, mut host)
	if stores.len > 0 {
		ids := host.server_ids(stores[0].get())
		built_ref := &built
		original := if id := built_ref.original_id { ?string(id.clone()) } else { none }
		if name_collides_with_other_server(&built.id, original, &ids) {
			window.forms[0].error_message = 'A server named "${built.id}" already exists.'
			host.notify(window.identity.get().id)
			return
		}
	}
	host.schedule_settings_write(SettingsWrite{ fs: host.fs(), kind: .save, id: built.id, original_id: built.original_id, content: [built.content] })
	window.forms = []McpServerForm{}
	host.pop_subpage(window.identity.get())
}

fn rust_whitespace(ch rune) bool {
	return ch in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (ch >= 0x2000 && ch <= 0x200a)
}

fn trim_ws(text &string) string {
	runes := text.runes()
	mut start := 0
	mut end := runes.len
	for start < end && rust_whitespace(runes[start]) { start++ }
	for end > start && rust_whitespace(runes[end - 1]) { end-- }
	return runes[start..end].string()
}

fn split_ws(text &string) []string {
	mut words := []string{}
	mut word := []rune{}
	for ch in text.runes() {
		if rust_whitespace(ch) {
			if word.len > 0 {
				words << word.string()
				word = []rune{}
			}
		} else {
			word << ch
		}
	}
	if word.len > 0 { words << word.string() }
	return words
}
