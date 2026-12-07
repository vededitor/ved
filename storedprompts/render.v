// SPDX-License-Identifier: GPL-3.0-or-later
module storedprompts

import sync.arc

struct PromptParts {
	truncated   bool
	document    string
	section     string
	diagnostics []ContentPromptDiagnosticContext
}

fn language_context(language ?&string) (string, ?string) {
	if name := language {
		kind := if *name in ['Markdown', 'Plain Text'] { 'text' } else { 'code' }
		return kind, name.clone()
	}
	return 'text', none
}

fn prompt_parts(buffer &arc.Arc[SnapshotData], range ByteRange, insert bool, tools bool) PromptParts {
	storage := buffer.get()
	data := &storage.data
	assert range.start >= 0 && range.start <= range.end && range.end <= data.text.len
	max_ctx := 50000
	mut truncated := false
	mut before := ByteRange{0, range.start}
	if range.start > max_ctx {
		truncated = true
		before = ByteRange{storage.access.clip(data, range.start - max_ctx, .right), range.start}
	}
	mut after := ByteRange{range.end, data.text.len}
	if data.text.len - range.end > max_ctx {
		truncated = true
		after = ByteRange{range.end, storage.access.clip(data, range.end + max_ctx, .left)}
	}
	mut document := snapshot_text(data, &storage.access, before)
	if insert && !tools {
		document += '<insert_here></insert_here>'
	} else {
		document += '<rewrite_this>\n'
		document += snapshot_text(data, &storage.access, range)
		document += '\n</rewrite_this>'
	}
	document += snapshot_text(data, &storage.access, after)
	section := if insert && !tools { '' } else { snapshot_text(data, &storage.access, range) }
	mut diagnostics := []ContentPromptDiagnosticContext{}
	incoming_diagnostics := storage.access.diagnostics(data, range, false)
	for entry in incoming_diagnostics.clone() {
		diagnostics << ContentPromptDiagnosticContext{
			line_number:   u64(entry.start_row + u32(1))
			error_message: entry.message.clone()
			code_content:  snapshot_text(data, &storage.access, entry.range)
		}
	}
	return PromptParts{ truncated: truncated, document: document, section: section, diagnostics: diagnostics }
}

pub fn (builder &PromptBuilder) generate_inline_transformation_prompt_tools(language ?&string, buffer arc.Arc[SnapshotData], range ByteRange) !string {
	mut snapshot_owner := buffer
	defer { snapshot_owner.drop() }
	kind, name := language_context(language)
	parts := prompt_parts(&snapshot_owner, range, false, true)
	context := ContentPromptContextV2{
		content_type:      kind
		language_name:     name
		is_truncated:      parts.truncated
		document_content:  parts.document
		rewrite_section:   parts.section
		diagnostic_errors: parts.diagnostics
	}
	engine := builder.engine.get()
	mut guard := engine.lock(engine.native.id)
	defer { guard.drop() }
	id := 'content_prompt_v2'
	rendered := engine.content_v2(engine.native.id, &id, &context)!
	return rendered.clone()
}

pub fn (builder &PromptBuilder) generate_inline_transformation_prompt(user_prompt string, language ?&string, buffer arc.Arc[SnapshotData], range ByteRange) !string {
	mut snapshot_owner := buffer
	defer { snapshot_owner.drop() }
	kind, name := language_context(language)
	insert := range.start == range.end
	parts := prompt_parts(&snapshot_owner, range, insert, false)
	section := if insert { ?string(none) } else { ?string(parts.section.clone()) }
	context := ContentPromptContext{
		content_type:      kind
		language_name:     name
		is_insert:         insert
		is_truncated:      parts.truncated
		document_content:  parts.document
		user_prompt:       user_prompt
		rewrite_section:   section
		diagnostic_errors: parts.diagnostics
	}
	engine := builder.engine.get()
	mut guard := engine.lock(engine.native.id)
	defer { guard.drop() }
	id := 'content_prompt'
	rendered := engine.content(engine.native.id, &id, &context)!
	return rendered.clone()
}

pub fn (builder &PromptBuilder) generate_terminal_assistant_prompt(user_prompt &string, shell ?&string, working_directory ?&string, latest_output &[]string) !string {
	shell_name := if value := shell { ?string(value.clone()) } else { ?string(none) }
	directory := if value := working_directory { ?string(value.clone()) } else { ?string(none) }
	context := TerminalAssistantPromptContext{
		os:                native_os()
		arch:              native_arch()
		shell:             shell_name
		working_directory: directory
		latest_output:     latest_output.clone()
		user_prompt:       user_prompt.clone()
	}
	engine := builder.engine.get()
	mut guard := engine.lock(engine.native.id)
	defer { guard.drop() }
	id := 'terminal_assistant_prompt'
	rendered := engine.terminal(engine.native.id, &id, &context)!
	return rendered.clone()
}

fn snapshot_text(data &BufferData, access &SnapshotAccess, range ByteRange) string {
	chunks := access.chunks(data, range)
	return chunks.clone().join('')
}
