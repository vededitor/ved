// SPDX-License-Identifier: GPL-3.0-or-later
// Production translation of acp_thread.rs:3195-3556.
module acpthread

pub enum ToolCallContentKind {
	text
	content_block
	diff
	legacy_diff
	terminal
	diff_patch
	session_reference
	other
}

pub struct ToolCallContent implements IClone {
pub mut:
	kind ToolCallContentKind
	// Adjacent ACP text items form a single Markdown document, but each item's
	// annotations and metadata still belong to that item.
	fragments       []ToolCallText
	markdown_handle &Markdown = &Markdown{}
	block           ContentBlock
	meta            ?Metadata
	diff            &Diff = &Diff{}
	legacy_source   AcpLegacyDiff
	terminal        &Terminal = &Terminal{}
	patch_source    AcpDiff
	render          DiffPatch
	reference       AcpSessionReference
	source          AcpToolCallContent
}

pub struct ToolCallText implements IClone {
pub mut:
	content AcpTextContent
	meta    ?Metadata
}

// Rust:3233 ToolCallText::join.
pub fn join_tool_call_text(fragments &[]ToolCallText) string {
	mut result := ''
	for fragment in fragments { result += fragment.content.text }
	return result
}

pub struct PreparedToolCallContent implements IClone {
pub mut:
	kind          ToolCallContentKind
	fragments     []ToolCallText
	content       AcpContent
	legacy_source AcpLegacyDiff
	terminal      &Terminal = &Terminal{}
	meta          ?Metadata
	patch_source  AcpDiff
	reference     AcpSessionReference
	other         AcpToolCallContent
}

// Rust:3255 PreparedToolCallContent::prepare.
pub fn prepare_tool_content_v1(content &[]AcpToolCallContent, terminals &ToolTerminalResolver, cx &App) ![]PreparedToolCallContent {
	mut prepared := []PreparedToolCallContent{cap: content.len}
	for item in content {
		match item.kind {
			.content {
				converted := acp_content_from_v1(&item.content.content)!
				prepared << PreparedToolCallContent{ kind: .content_block, content: AcpContent{ content: converted, meta: metadata_clone(item.content.meta) } }
			}
			.diff {
				prepared << PreparedToolCallContent{ kind: .legacy_diff, legacy_source: item.legacy_diff.clone() }
			}
			.terminal {
				terminal := terminals.resolve(item.terminal_id.clone(), cx)!
				prepared << PreparedToolCallContent{ kind: .terminal, terminal: terminal, meta: metadata_clone(item.meta) }
			}
			.session {
				prepared << PreparedToolCallContent{ kind: .session_reference, reference: item.session.clone() }
			}
			.unknown { continue }
		}
	}
	return prepared
}

// Rust:3290 PreparedToolCallContent::prepare_v2.
pub fn prepare_tool_content_v2(content &[]AcpToolCallContent, origin ToolCallOrigin, terminals &ToolTerminalResolver, cx &App) ![]PreparedToolCallContent {
	mut prepared := []PreparedToolCallContent{}
	for item in content {
		next := prepared_tool_content_from_v2(item, origin, terminals, cx)!
		last := prepared.len - 1
		if last >= 0 && prepared[last].kind == .text && next.kind == .text {
			prepared[last].fragments << next.fragments.clone()
		} else {
			prepared << next
		}
	}
	return prepared
}

// Rust:3309 PreparedToolCallContent::from_v2.
pub fn prepared_tool_content_from_v2(content &AcpToolCallContent, origin ToolCallOrigin, terminals &ToolTerminalResolver, cx &App) !PreparedToolCallContent {
	match content.kind {
		.content {
			if content.content.content.kind == .text && origin == .acp_v2 {
				return PreparedToolCallContent{ kind: .text, fragments: [ToolCallText{ content: content.content.content.text.clone(), meta: metadata_clone(content.content.meta) }] }
			}
			return PreparedToolCallContent{ kind: .content_block, content: content.content.clone() }
		}
		.diff {
			return PreparedToolCallContent{ kind: .diff_patch, patch_source: content.diff.clone() }
		}
		.terminal {
			terminal := terminals.resolve(content.terminal_id.clone(), cx)!
			return PreparedToolCallContent{ kind: .terminal, terminal: terminal, meta: metadata_clone(content.meta) }
		}
		.session {
			return PreparedToolCallContent{ kind: .session_reference, reference: content.session.clone() }
		}
		.unknown { return PreparedToolCallContent{ kind: .other, other: content.clone() } }
	}
}

// Rust:3335 ToolCallContent::patch_preview.
pub fn tool_patch_preview(diff &AcpDiff) string {
	if patch := diff.patch {
		tag := if patch.format == .git_patch { 'diff' } else { '' }
		return markdown_code_block(tag, patch.text)
	}
	return 'Diff patch preview unavailable.'
}

// Rust:3350 ToolCallContent::from_prepared.
pub fn tool_content_from_prepared(content &PreparedToolCallContent, registry &LanguageRegistry, mut cx App) ToolCallContent {
	match content.kind {
		.text {
			return ToolCallContent{ kind: .text, markdown_handle: ContentBlock.create_markdown(join_tool_call_text(&content.fragments), registry, mut cx), fragments: content.fragments.clone() }
		}
		.content_block {
			return ToolCallContent{ kind: .content_block, block: new_tool_content(content.content.content.clone(), registry, mut cx), meta: metadata_clone(content.content.meta) }
		}
		.legacy_diff {
			source := content.legacy_source.clone()
			diff := new_finalized_diff(source.path.clone(), optional_string_clone(source.old_text), source.new_text.clone(), registry)
			return ToolCallContent{ kind: .legacy_diff, legacy_source: source, diff: diff }
		}
		.terminal {
			return ToolCallContent{ kind: .terminal, terminal: content.terminal, meta: metadata_clone(content.meta) }
		}
		.diff_patch {
			return ToolCallContent{ kind: .diff_patch, patch_source: content.patch_source.clone(), render: new_diff_patch(&content.patch_source, registry, mut cx) }
		}
		.session_reference {
			return ToolCallContent{ kind: .session_reference, reference: content.reference.clone() }
		}
		.other {
			return ToolCallContent{ kind: .other, source: content.other.clone(), markdown_handle: ContentBlock.create_markdown('Unsupported tool call content.', registry, mut cx) }
		}
		.diff { panic('Diff is a rendered native variant, not PreparedToolCallContent') }
	}
}

// Rust:3400 ToolCallContent::update_from_prepared.
pub fn (mut old ToolCallContent) update_from_prepared(next &PreparedToolCallContent, registry &LanguageRegistry, mut cx App) {
	if old.kind == .text && next.kind == .text {
		text := join_tool_call_text(&next.fragments)
		mut markdown := old.markdown_handle
		update_markdown_in_place(mut markdown, text, mut cx)
		old.fragments = next.fragments.clone()
		return
	}
	if old.kind == .content_block && next.kind == .content_block {
		old.block.update_tool_content(next.content.content.clone(), registry, mut cx)
		old.meta = metadata_clone(next.content.meta)
		return
	}
	if old.kind == .legacy_diff && next.kind == .legacy_diff && old.legacy_source.path == next.legacy_source.path && old.legacy_source.old_text == next.legacy_source.old_text && old.legacy_source.new_text == next.legacy_source.new_text {
		old.legacy_source = next.legacy_source.clone()
		return
	}
	if old.kind == .terminal && next.kind == .terminal && old.terminal == next.terminal {
		old.meta = metadata_clone(next.meta)
		return
	}
	if old.kind == .diff_patch && next.kind == .diff_patch {
		mut render_changed := old.patch_source.patch != next.patch_source.patch || old.patch_source.changes.len != next.patch_source.changes.len
		if !render_changed {
			for i, change in old.patch_source.changes {
				new_change := next.patch_source.changes[i]
				if change.operation != new_change.operation || change.file_type != new_change.file_type {
					render_changed = true
					break
				}
			}
		}
		if render_changed { old.render = new_diff_patch(&next.patch_source, registry, mut cx) }
		old.patch_source = next.patch_source.clone()
		return
	}
	if old.kind == .session_reference && next.kind == .session_reference {
		old.reference = next.reference.clone()
		return
	}
	if old.kind == .other && next.kind == .other {
		old.source = next.other.clone()
		return
	}
	old = tool_content_from_prepared(next, registry, mut cx)
}

// Rust:3467 ToolCallContent::to_markdown.
pub fn (content &ToolCallContent) to_markdown(cx &App) string {
	match content.kind {
		.text, .other { return content.markdown_handle.source() }
		.content_block { return content.block.to_markdown(cx) }
		.diff, .legacy_diff { return content.diff.to_markdown(cx) }
		.terminal { return content.terminal.to_markdown(cx) }
		.diff_patch {
			mut labels := []string{}
			for change in content.patch_source.changes { labels << diff_change_label(&change) }
			return labels.join('\n') + '\n\n' + tool_patch_preview(&content.patch_source)
		}
		.session_reference { return 'Session ${content.reference.session_id}' }
	}
}

// Rust:3483 ToolCallContent::markdown.
pub fn (content &ToolCallContent) markdown() ?&Markdown {
	return match content.kind {
		.text, .other { content.markdown_handle }
		.content_block { content.block.markdown() }
		.diff_patch { content.render.fallback }
		else { none }
	}
}

// Rust:3496 ToolCallContent::text_content.
pub fn (content &ToolCallContent) text_content(cx &App) ?string {
	return match content.kind {
		.text { content.markdown_handle.source() }
		.content_block { content.block.text_content(cx) }
		else { none }
	}
}

// Rust:3504 ToolCallContent::image.
pub fn (content &ToolCallContent) image() ?ImageView {
	if content.kind == .content_block { return content.block.image() }
	return none
}

pub enum ToolCallUpdateKind {
	v2
	v1
	update_diff
	update_terminal
}

pub struct ToolCallUpdate implements IClone {
pub mut:
	kind     ToolCallUpdateKind
	v2       AcpToolCallUpdate
	v1       AcpToolCallUpdateV1
	diff     ToolCallUpdateDiff
	terminal ToolCallUpdateTerminal
}

// Rust:3520 From<acp_v2::ToolCallUpdate> for ToolCallUpdate.
pub fn tool_call_update_v2(update AcpToolCallUpdate) ToolCallUpdate {
	return ToolCallUpdate{ kind: .v2, v2: update }
}

// Rust:3526 From<acp_v1::ToolCallUpdate> for ToolCallUpdate.
pub fn tool_call_update_v1(update AcpToolCallUpdateV1) ToolCallUpdate {
	return ToolCallUpdate{ kind: .v1, v1: update }
}

// Rust:3532 From<ToolCallUpdateDiff> for ToolCallUpdate.
pub fn tool_call_update_diff(diff ToolCallUpdateDiff) ToolCallUpdate {
	return ToolCallUpdate{ kind: .update_diff, diff: diff }
}

pub struct ToolCallUpdateDiff implements IClone {
pub mut:
	id   string
	diff &Diff = &Diff{}
}

// Rust:3544 From<ToolCallUpdateTerminal> for ToolCallUpdate.
pub fn tool_call_update_terminal(terminal ToolCallUpdateTerminal) ToolCallUpdate {
	return ToolCallUpdate{ kind: .update_terminal, terminal: terminal }
}

pub struct ToolCallUpdateTerminal implements IClone {
pub mut:
	id       string
	terminal &Terminal = &Terminal{}
}
