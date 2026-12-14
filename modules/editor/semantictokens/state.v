// SPDX-License-Identifier: GPL-3.0-or-later
module semantictokens

pub fn new_state(host &Host, enabled bool) TokenState {
	reply := call(host, Request{ op: .global_rules })
	return TokenState{ rules: reply.rules.clone(), enabled: enabled }
}

pub fn state_enabled(state &TokenState) bool { return state.enabled }

pub fn toggle_enabled(mut state TokenState) { state.enabled = !state.enabled }

pub fn invalidate_buffer(mut state TokenState, buffer_id u64) {
	for i := 0; i < state.fetched.len; i++ {
		if state.fetched[i].buffer_id == buffer_id {
			state.fetched.delete(i)
			break
		}
	}
	state.fetched_ids << buffer_id
	state.fetched_operations << 1
}

pub fn clear_fetched(mut state TokenState) {
	state.fetched.clear()
	state.fetched_ids << u64(0)
	state.fetched_operations << 2
}

pub fn update_rules(mut state TokenState, rules Rules) bool {
	if rules_equal(&rules, &state.rules) { return false }
	state.rules = rules.clone()
	return true
}

pub fn cached_version(state &TokenState, buffer_id u64) Versions {
	for entry in state.fetched {
		if entry.buffer_id == buffer_id { return Versions{ values: [entry.version.clone()] } }
	}
	return Versions{}
}

pub fn cache_version(mut state TokenState, buffer_id u64, version Version) {
	mut replaced := false
	for i := 0; i < state.fetched.len; i++ {
		if state.fetched[i].buffer_id == buffer_id {
			state.fetched[i] = Fetched{ buffer_id: buffer_id, version: version.clone() }
			replaced = true
			break
		}
	}
	if !replaced { state.fetched << Fetched{ buffer_id: buffer_id, version: version.clone() } }
	state.fetched_ids << buffer_id
	state.fetched_operations << 0
}

pub fn new_editor(config EditorConfig, host Host) Editor {
	if host.owner.kind != .service {
		panic('semantic-token Host requires an owned service context')
	}
	if config.owner.kind != .editor {
		panic('semantic-token editor requires an editor entity owner')
	}
	state := new_state(&host, config.enabled)
	mut providers := []Native{}
	for value in config.providers { providers << retain_native(clone_native(&value), &host.owner) }
	mut projects := []Native{}
	for value in config.projects { projects << retain_native(clone_native(&value), &host.owner) }
	return Editor{ owner: retain_native(clone_native(&config.owner), &host.owner), host: host.clone(), state: state, providers: providers, projects: projects, lsp_data_enabled: config.lsp_data_enabled, highlights: new_highlight_map() }
}

pub fn supports_semantic_tokens(editor &Editor) bool {
	if editor.providers.len == 0 { return false }
	buffers := call(&editor.host, Request{ op: .all_buffers, handles: [clone_native(&editor.owner)] })
	mut supports := false
	for buffer in buffers.buffers {
		reply := call(&editor.host, Request{
			op:        .supports_tokens
			handles:   [
				clone_native(&editor.providers[0]),
				clone_native(&buffer.owner),
			]
			buffer_id: buffer.id
		})
		supports = supports || reply.bool_value
	}
	return supports
}

pub fn semantic_highlights_enabled(editor &Editor) bool { return state_enabled(&editor.state) }

pub fn toggle_semantic_highlights(mut editor Editor) {
	toggle_enabled(mut editor.state)
	invalidate_semantic_tokens(mut editor, none)
	refresh_semantic_tokens(mut editor, none, false)
}

pub fn invalidate_semantic_tokens(mut editor Editor, buffer_id ?u64) {
	if id := buffer_id {
		invalidate_buffer(mut editor.state, id)
	} else {
		clear_fetched(mut editor.state)
	}
}

pub fn update_pending(editor &Editor) bool { return editor.state.tasks.len > 0 }

pub fn example_summary() string {
	older := Version{ values: [u32(4), 1] }
	newer := Version{ values: [u32(3), 2] }
	assert version_changed_since(&newer, &older)
	return 'Semantic tokens: owned refresh continuations, vector-clock caching, server precedence and rule-based highlights'
}
