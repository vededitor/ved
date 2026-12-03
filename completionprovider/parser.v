// SPDX-License-Identifier: GPL-3.0-or-later
module completionprovider

pub fn (entry &PromptContextEntry) keyword() string {
	return if entry.kind == .mode { entry.mode.keyword() } else { entry.action.keyword() }
}

pub fn (_ PromptContextAction) keyword() string { return 'selection' }

pub fn (_ PromptContextAction) label() string { return 'Selection' }

pub fn (_ PromptContextAction) icon() string { return 'reader' }

// BEGIN completion_provider adapted L193
// A slash command that runs a local UI action against the conversation
// END completion_provider adapted
// BEGIN completion_provider adapted L194
// (sending feedback) instead of being sent to the agent as part of a prompt.
// END completion_provider adapted
// BEGIN completion_provider adapted L195
// Each variant maps to a method on `ThreadView`; the completion provider only
// END completion_provider adapted
// BEGIN completion_provider adapted L196
// surfaces them and emits an event, while `ThreadView` performs the actual
// END completion_provider adapted
// BEGIN completion_provider adapted L197
// work (see `handle_message_editor_event`).
// END completion_provider adapted
pub fn (command PromptLocalCommand) keyword() string {
	return if command == .thumbs_up { 'helpful' } else { 'not-helpful' }
}

pub fn (command PromptLocalCommand) label() string {
	return if command == .thumbs_up { 'Positive Feedback' } else { 'Negative Feedback' }
}

pub fn (command PromptLocalCommand) description() string {
	return if command == .thumbs_up {
		'Rate this response as helpful. Sends the current conversation to the Zed team.'
	} else {
		'Rate this response as not helpful. Sends the current conversation to the Zed team.'
	}
}

pub fn (command PromptLocalCommand) icon() string {
	return if command == .thumbs_up { 'thumbs-up' } else { 'thumbs-down' }
}

pub fn parse_context_type(value &string) !PromptContextType {
	return match *value {
		'file' { .file }
		'symbol' { .symbol }
		'fetch' { .fetch }
		'thread' { .thread }
		'skill' { .skill }
		'diagnostics' { .diagnostics }
		'diff' { .branch_diff }
		else { return error('Invalid context picker mode: ${*value}') }
	}
}

pub fn (mode PromptContextType) keyword() string {
	return match mode {
		.file { 'file' }
		.symbol { 'symbol' }
		.fetch { 'fetch' }
		.thread { 'thread' }
		.skill { 'skill' }
		.diagnostics { 'diagnostics' }
		.branch_diff { 'branch diff' }
	}
}

pub fn (mode PromptContextType) label() string {
	return match mode {
		.file { 'Files & Directories' }
		.symbol { 'Symbols' }
		.fetch { 'Fetch' }
		.thread { 'Threads' }
		.skill { 'Skills' }
		.diagnostics { 'Diagnostics' }
		.branch_diff { 'Branch Diff' }
	}
}

pub fn (mode PromptContextType) icon() string {
	return match mode {
		.file { 'file' }
		.symbol { 'code' }
		.fetch { 'tool-web' }
		.thread { 'thread' }
		.skill { 'sparkle' }
		.diagnostics { 'warning' }
		.branch_diff { 'git-branch' }
	}
}

pub fn (value &Match) score() f64 {
	if value.kind == .file { return value.file.mat.score }
	if value.kind == .entry {
		if mat := value.entry.mat { return mat.score }
	}
	return 1.0
}

pub fn session_title(title &OptionalText) string {
	return if title.present && title.value.len > 0 {
		title.value.clone()
	} else {
		'New Agent Thread'.to_owned()
	}
}

// BEGIN completion_provider adapted L382
// Source category used to group the command in the slash popup. the ACP category
// END completion_provider adapted
// BEGIN completion_provider adapted L383
// means the command came from an external ACP agent.
// END completion_provider adapted
pub fn (command &AvailableCommand) category_order() u32 {
	return match command.category {
		.native { 0 }
		.mcp { 1 }
		.acp { 2 }
	}
}

// Category controls stable section identity; relevance decides section order.
// BEGIN completion_provider adapted L396
// Completion group key and header label for this command's category.
// END completion_provider adapted
pub fn (command &AvailableCommand) group() CompletionGroup {
	return match command.category {
		.native { CompletionGroup{ key: 'commands', label: some_text('Commands') } }
		.mcp { CompletionGroup{ key: 'mcp-commands', label: some_text('MCP Server Commands') } }
		.acp { CompletionGroup{ key: 'acp-commands', label: some_text('Commands') } }
	}
}

pub fn (candidate &SlashCompletionCandidate) name() string {
	return match candidate.kind {
		.skill { candidate.skill.name.clone() }
		.command { candidate.command.name.clone() }
		.local_command { candidate.local_command.keyword() }
	}
}

// Skills form one group; commands split by native/MCP/ACP category, and local
// actions form a final identity. The number is not a priority or sort weight.
// BEGIN completion_provider adapted L427
// Stable group identity for a slash completion: skills are one group, commands
// END completion_provider adapted
// BEGIN completion_provider adapted L428
// are grouped by category. This identifies which section header an entry sits
// END completion_provider adapted
// BEGIN completion_provider adapted L429
// under; the order the groups appear in is decided by relevance (see
// END completion_provider adapted
// BEGIN completion_provider adapted L430
// `group_by_relevance`).
// END completion_provider adapted
pub fn slash_completion_group_key(candidate &SlashCompletionCandidate) u32 {
	return match candidate.kind {
		.skill { 0 }
		.command { 1 + candidate.command.category_order() }
		.local_command { 4 }
	}
}

// Input is already relevance-ranked. Emit each first-seen group once, preserving
// the original order inside it: the best member moves its entire group forward.
// BEGIN completion_provider adapted L439
// Return an owned reordered list of items (already relevance-ranked, best
// END completion_provider adapted
// BEGIN completion_provider adapted L440
// first) so that each group's entries stay contiguous while the groups
// END completion_provider adapted
// BEGIN completion_provider adapted L441
// themselves are ordered by their best-ranked member. The sort is stable, so
// END completion_provider adapted
// BEGIN completion_provider adapted L442
// within a group the original order is preserved.
// END completion_provider adapted
pub fn group_by_relevance(items &[]SlashCompletionCandidate) []SlashCompletionCandidate {
	mut groups := []u32{}
	for item in *items {
		key := slash_completion_group_key(&item)
		if key !in groups { groups << key }
	}
	mut result := []SlashCompletionCandidate{}
	for key in groups {
		for item in *items {
			if slash_completion_group_key(&item) == key { result << item.clone() }
		}
	}
	return result
}

pub fn (value &PromptCompletion) source_range() OffsetRange {
	return if value.kind == .mention {
		value.mention.source_range
	} else {
		value.slash.source_range
	}
}

pub fn parse_prompt(line &string, offset int, modes &[]PromptContextType) ?PromptCompletion {
	if line.contains('@') {
		if mention := parse_mention(line, offset, modes) {
			return PromptCompletion{ kind: .mention, mention: mention }
		}
	}
	slash := parse_slash_command(line, offset) or { return none }
	return PromptCompletion{ kind: .slash_command, slash: slash }
}

// Rust char::is_whitespace is Unicode White_Space, not merely ASCII spaces.
pub fn is_whitespace(c rune) bool {
	return (c >= 9 && c <= 13) || c == 32 || c == 0x85 || c == 0xa0 || c == 0x1680 || (c >= 0x2000 && c <= 0x200a) || c == 0x2028 || c == 0x2029 || c == 0x202f || c == 0x205f || c == 0x3000
}

struct Character {
	value  rune
	offset int
	len    int
}

fn characters(text &string) []Character {
	mut chars := []Character{}
	mut offset := 0
	for value in text.runes() {
		length := value.str().len
		chars << Character{ value: value, offset: offset, len: length }
		offset += length
	}
	return chars
}

fn trim_end(text &string) string {
	chars := characters(text)
	mut end := text.len
	for i := chars.len - 1; i >= 0; i-- {
		if !is_whitespace(chars[i].value) { break }
		end = chars[i].offset
	}
	return (*text)[..end].clone()
}

pub fn parse_slash_command(line &string, offset int) ?SlashCommandCompletion {
	chars := characters(line)
	mut start := -1
	for i := chars.len - 1; i >= 0; i-- {
		if chars[i].value != `/` { continue }
		if i + 1 < chars.len && is_whitespace(chars[i + 1].value) { continue }
		if i > 0 && !is_whitespace(chars[i - 1].value) { continue }
		start = chars[i].offset
		break
	}
	if start < 0 { return none }
	rest := (*line)[start + 1..]
	mut command := OptionalText{}
	mut argument := OptionalText{}
	mut split := -1
	mut space_len := 0
	for c in characters(&rest) {
		if is_whitespace(c.value) {
			split = c.offset
			space_len = c.len
			break
		}
	}
	if split >= 0 {
		command = some_text(rest[..split].clone())
		args := rest[split + space_len..]
		if args.len > 0 { argument = some_text(trim_end(&args)) }
	} else if rest.len > 0 {
		command = some_text(rest.clone())
	}
	// Preserve upstream rfind(char predicate) + 1 byte end semantics exactly,
	// including a final non-ASCII scalar; the native anchor adapter resolves it.
	mut last := line.len
	for i := chars.len - 1; i >= 0; i-- {
		if !is_whitespace(chars[i].value) {
			last = chars[i].offset
			break
		}
	}
	return SlashCommandCompletion{ source_range: OffsetRange{ start: start + offset, end: last + 1 + offset }, command: command, argument: argument }
}

// BEGIN completion_provider adapted L2083
// Find the rightmost '@' that has a boundary before it and no whitespace immediately after.
// END completion_provider adapted
// BEGIN completion_provider adapted L2084
// A boundary is the start of the line, whitespace, or an opening bracket.
// END completion_provider adapted
// BEGIN completion_provider adapted L2087
// No whitespace immediately after '@'.
// END completion_provider adapted
// BEGIN completion_provider adapted L2120
// Safe since we check no leading whitespace above
// END completion_provider adapted
// BEGIN completion_provider adapted L2133
// If mode wasn't recognized but we have an argument, don't suggest completions
// END completion_provider adapted
// BEGIN completion_provider adapted L2134
// (e.g. '@something word')
// END completion_provider adapted
// BEGIN completion_provider adapted L2144
// Rest of line is entirely whitespace
// END completion_provider adapted
pub fn parse_mention(line &string, offset int, modes &[]PromptContextType) ?MentionCompletion {
	// Select the rightmost @ with a line/whitespace/opening-bracket boundary
	// before it and no whitespace immediately afterwards.
	chars := characters(line)
	mut start := -1
	for i := chars.len - 1; i >= 0; i-- {
		if chars[i].value != `@` { continue }
		if i + 1 < chars.len && is_whitespace(chars[i + 1].value) { continue }
		if i > 0 && !is_whitespace(chars[i - 1].value) && chars[i - 1].value !in [`(`, `[`, `{`] {
			continue
		}
		start = chars[i].offset
		break
	}
	if start < 0 { return none }
	rest := (*line)[start + 1..]
	mut parts := []OffsetRange{}
	mut word := -1
	for c in characters(&rest) {
		if is_whitespace(c.value) {
			if word >= 0 {
				parts << OffsetRange{ start: word, end: c.offset }
				word = -1
			}
		} else if word < 0 {
			word = c.offset
		}
	}
	if word >= 0 { parts << OffsetRange{ start: word, end: rest.len } }
	mut end := start + 1
	mut mode := OptionalMode{}
	mut argument := OptionalText{}
	if parts.len > 0 {
		// The boundary check guarantees that the first word starts at byte zero.
		mode_text := rest[parts[0].start..parts[0].end]
		end += mode_text.len
		if parsed := parse_context_type(&mode_text) {
			if parsed in *modes { mode = OptionalMode{ present: true, value: parsed } }
		}
		if !mode.present { argument = some_text(mode_text.clone()) }
		if parts.len > 1 {
			// An unrecognized first word followed by another word is ordinary text.
			if !mode.present { return none }
			argument = some_text(rest[parts[1].start..parts[1].end].clone())
			end = start + 1 + parts[1].end
		} else {
			// Include trailing whitespace when no argument has begun.
			end = start + 1 + rest.len
		}
	}
	return MentionCompletion{ source_range: OffsetRange{ start: start + offset, end: end + offset }, mode: mode, argument: argument }
}

pub fn pluralize(noun &string, count int) string {
	return if count == 1 { noun.clone() } else { '${*noun}s' }
}

pub fn diagnostics_label(summary DiagnosticSummary, errors bool, warnings bool) string {
	error_noun := 'error'
	warning_noun := 'warning'
	mut parts := []string{}
	if errors && summary.error_count > 0 {
		parts << '${summary.error_count} ${pluralize(&error_noun, summary.error_count)}'
	}
	if warnings && summary.warning_count > 0 {
		parts << '${summary.warning_count} ${pluralize(&warning_noun, summary.warning_count)}'
	}
	if parts.len == 0 { return 'Diagnostics'.to_owned() }
	return 'Diagnostics: ${parts.join(' and ')}'
}

pub fn diagnostics_submenu_label(summary DiagnosticSummary, errors bool, warnings bool) string {
	error_noun := 'error'
	warning_noun := 'warning'
	if errors && warnings {
		return '${summary.error_count} ${pluralize(&error_noun, summary.error_count)} & ${summary.warning_count} ${pluralize(&warning_noun, summary.warning_count)}'
	}
	if errors { return '${summary.error_count} ${pluralize(&error_noun, summary.error_count)}' }
	if warnings {
		return '${summary.warning_count} ${pluralize(&warning_noun, summary.warning_count)}'
	}
	return 'Diagnostics'.to_owned()
}

pub fn diagnostics_crease_label(summary DiagnosticSummary, errors bool, warnings bool) string {
	return diagnostics_label(summary, errors, warnings)
}

fn min(a int, b int) int { return if a < b { a } else { b } }

fn max(a int, b int) int { return if a > b { a } else { b } }
