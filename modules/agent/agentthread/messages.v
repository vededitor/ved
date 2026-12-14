// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

import modules.agent.acp.acpv1
import json2
import os
import rand

pub fn provider_compatible_tool_name(name string) string {
	mut out := ''
	for ch in name.runes() {
		if out.len >= max_tool_name_length { break }
		if (ch >= `a` && ch <= `z`) || (ch >= `A` && ch <= `Z`) || (ch >= `0` && ch <= `9`) || ch == `_` || ch == `-` {
			out += ch.str()
		} else {
			out += '_'
		}
	}
	return if out.len == 0 { 'tool' } else { out }
}

pub fn new_prompt_id() PromptId { return PromptId{ value: rand.uuid_v4() } }

pub fn (id PromptId) str() string { return id.value.clone() }

pub fn (uri &MentionUri) as_link() string {
	if uri.link != '' { return uri.link.clone() }
	return '[${if uri.name != '' { uri.name } else { uri.abs_path }}](${uri.uri})'
}

pub fn codeblock_tag(path string, line_range ?LineRange) string {
	ext := os.file_ext(path)
	mut result := if ext.len > 1 { '${ext[1..]} ${path}' } else { path.clone() }
	if range := line_range {
		result += if range.start == range.end {
			':${range.start + 1}'
		} else {
			':${range.start + 1}-${range.end + 1}'
		}
	}
	return result.clone()
}

fn code_block(tag string, text string) string {
	// MarkdownCodeBlock is a sibling formatter; choose a fence longer than any
	// backtick run in the content, retaining its required trailing newline.
	mut longest := 0
	mut run := 0
	for c in text {
		if c == `\`` {
			run++
			longest = max(longest, run)
		} else {
			run = 0
		}
	}
	fence := '`'.repeat(max(3, longest + 1))
	return '${fence}${tag}\n${text}${if text.ends_with('\n') { '' } else { '\n' }}${fence}\n'
}

pub fn (info &CompactionInfo) to_request() []RequestMessage {
	if info.kind == .provider_native { return []RequestMessage{} }
	return [RequestMessage{ role: .user, content: [RequestContent{ kind: .text, text: 'The previous conversation was compacted. Use this summary as context:\n\n${info.summary}' }] }]
}

pub fn (message &Message) as_agent_message() ?AgentMessage {
	if message.kind != .agent { return none }
	return message.agent.clone()
}

pub fn (message &Message) to_request() []RequestMessage {
	return match message.kind {
		.user {
			if message.user.content.len == 0 {
				[]RequestMessage{}
			} else {
				[message.user.to_request()]
			}
		}
		.agent { message.agent.to_request() }
		.compaction { message.compaction.to_request() }
		.resume {
			[RequestMessage{ role: .user, content: [RequestContent{ kind: .text, text: 'Continue where you left off' }] }]
		}
	}
}

pub fn (message &Message) to_markdown() string {
	return match message.kind {
		.user { message.user.to_markdown() }
		.agent { message.agent.to_markdown() }
		.resume { '[resume]\n' }
		.compaction {
			if message.compaction.kind == .summary {
				'## Context Compaction (Completed)\n\n${message.compaction.summary}\n\n'
			} else {
				'## Context Compaction (Completed)\n\n'
			}
		}
	}
}

pub fn (message &Message) role() Role {
	return if message.kind == .agent { .assistant } else { .user }
}

pub fn (message &UserMessage) to_markdown() string {
	mut out := ''
	for part in message.content {
		match part.kind {
			.text { out += part.text + '\n' }
			.image { out += '<image />\n' }
			.mention {
				out += part.uri.as_link() + if part.text == '' {
					'\n'
				} else {
					'\n\n' + part.text + '\n'
				}
			}
			else {}
		}
	}
	return out
}

pub fn (message &UserMessage) to_request() RequestMessage {
	mut result := RequestMessage{ role: .user }
	tags := ['files', 'directories', 'symbols', 'selections', 'diffs', 'threads', 'fetched_urls',
		'rules', 'diagnostics', 'skills', 'merge_conflicts']
	mut contexts := []string{len: tags.len}
	for part in message.content {
		if part.kind == .text {
			result.content << RequestContent{ kind: .text, text: part.text.clone() }
			continue
		}
		if part.kind == .image {
			result.content << RequestContent{ kind: .image, image: part.image.clone() }
			continue
		}
		if part.kind != .mention { continue }
		uri := &part.uri
		match uri.kind {
			.file { contexts[0] += '\n' + code_block(codeblock_tag(uri.abs_path, none), part.text) }
			.pasted_image {
				assert false, 'pasted image URI should not be used in mention content'
			}
			.directory { contexts[1] += '\n${part.text}\n' }
			.symbol {
				contexts[2] += '\n' + code_block(codeblock_tag(uri.abs_path, uri.line_range), part.text)
			}
			.selection {
				contexts[3] += '\n' + code_block(codeblock_tag(if uri.abs_path == '' {
					'Untitled'
				} else {
					uri.abs_path
				}, uri.line_range), part.text)
			}
			.thread { contexts[5] += '\n${part.text}\n' }
			.rule { contexts[7] += '\n' + code_block('', part.text) }
			.fetch { contexts[6] += '\nFetch: ${uri.url}\n\n${part.text}' }
			.diagnostics { contexts[8] += '\n${part.text}\n' }
			.terminal_selection { contexts[3] += '\n' + code_block('console', part.text) }
			.git_diff {
				contexts[4] += '\nBranch diff against ${uri.base_ref}:\n' + code_block('diff', part.text)
			}
			.merge_conflict {
				contexts[10] += '\nMerge conflict in ${uri.file_path}:\n' + code_block('diff', part.text)
			}
			.skill { contexts[9] += '\nSkill: ${uri.name} (${uri.source})\n${part.text}\n' }
		}
		result.content << RequestContent{ kind: .text, text: uri.as_link() }
	}
	mut any_context := false
	for ix, body in contexts {
		if body == '' { continue }
		if !any_context {
			result.content << RequestContent{ kind: .text, text: "<context>\nThe following items were attached by the user. They are up-to-date and don't need to be re-read.\n\n" }
			any_context = true
		}
		preamble := if tags[ix] == 'rules' {
			'\nThe user has specified the following rules that should be applied:\n'
		} else if tags[ix] == 'skills' {
			'\nThe user has attached the following agent skills:\n'
		} else {
			''
		}
		close := if tags[ix] == 'rules' { 'user_rules' } else { tags[ix].clone() }
		result.content << RequestContent{ kind: .text, text: '<${tags[ix]}>${preamble}${body}</${close}>\n' }
	}
	if any_context { result.content << RequestContent{ kind: .text, text: '</context>' } }
	return result.clone()
}

pub fn (message &AgentMessage) result_for(id string) ?ToolResult {
	for item in message.tool_results { if item.tool_use_id == id { return item.clone() } }
	return none
}

pub fn (mut message AgentMessage) set_result(result ToolResult) {
	for ix, item in message.tool_results {
		if item.tool_use_id == result.tool_use_id {
			message.tool_results[ix] = result
			return
		}
	}
	message.tool_results << result
}

pub fn (message &AgentMessage) to_markdown() string {
	mut out := ''
	for item in message.content {
		match item.kind {
			.text { out += item.text + '\n' }
			.thinking { out += '<think>${item.text}</think>\n' }
			.redacted_thinking { out += '<redacted_thinking />\n' }
			.tool_use {
				out += '**Tool Use**: ${item.tool_use.name} (ID: ${item.tool_use.id})\n' + code_block('json', item.tool_use.display_json()) + '\n'
			}
			else {}
		}
	}
	for result in message.tool_results {
		out += '**Tool Result**: ${result.tool_name} (ID: ${result.tool_use_id})\n\n'
		if result.is_error { out += '**ERROR:**\n' }
		for item in result.content {
			out += if item.kind == .image { '<image />\n\n' } else { item.text + '\n\n' }
		}
		if json := result.output_json {
			out += '**Debug Output**:\n\n```json\n${pretty_json(json)}\n```\n\n'
		}
	}
	return out
}

pub fn (message &AgentMessage) to_request() []RequestMessage {
	mut assistant := RequestMessage{ role: .assistant, reasoning_details: message.reasoning_details }
	for item in message.content {
		match item.kind {
			.text, .thinking, .redacted_thinking {
				assistant.content << RequestContent{ kind: item.kind, text: item.text.clone(), signature: item.signature }
			}
			.tool_use {
				if _ := message.result_for(item.tool_use.id) {
					assistant.content << RequestContent{ kind: .tool_use, tool_use: item.tool_use.clone() }
				}
			}
			else {}
		}
	}
	mut user := RequestMessage{ role: .user }
	for result in message.tool_results {
		mut copied := result.clone()
		if copied.is_content_empty() {
			copied.content = [ToolResultPart{ kind: .text, text: '<Tool returned an empty string>' }]
		}
		user.content << RequestContent{ kind: .tool_result, tool_result: copied }
	}
	mut messages := []RequestMessage{}
	if assistant.content.len > 0 { messages << assistant }
	if user.content.len > 0 { messages << user }
	return messages.clone()
}

pub fn (result &ToolResult) is_content_empty() bool {
	for part in result.content { if part.kind == .image || part.text != '' { return false } }
	return true
}

pub fn (use &ToolUse) display_json() string {
	if use.invalid_json { return json2.encode(use.input_json.clone()) }
	return pretty_json(use.input_json)
}

pub fn (use &ToolUse) into_json() !string {
	if use.invalid_json { return error('Invalid tool input JSON: ${use.input_json}') }
	_ = acpv1.decode_protocol(use.input_json)!
	return use.input_json.clone()
}

fn pretty_json(raw string) string {
	value := acpv1.decode_protocol(raw.clone()) or { return raw.clone() }
	return json2.encode(value, prettify: true)
}

pub fn messages_to_markdown(messages &[]Message) string {
	mut out := ''
	for ix, message in messages {
		if ix > 0 { out += '\n' }
		if message.kind == .user {
			out += '## User\n\n'
		} else if message.kind == .agent {
			out += '## Assistant\n\n'
		}
		out += message.to_markdown()
	}
	return out
}

pub fn user_message_content_from_str(text string) UserMessageContent {
	return UserMessageContent{ kind: .text, text: text }
}

pub fn user_message_content_from_string(text string) UserMessageContent {
	return user_message_content_from_str(text)
}
