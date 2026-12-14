// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

pub struct Collaborator {
pub mut:
	peer_id    u64
	user_id    u64
	replica_id u64
}

pub struct CollaborationData implements IClone {
pub mut:
	collaborators       map[u64]Collaborator
	participant_indices map[u64]int
	names               map[u64]string
	shared              bool
}

pub struct ProjectSemantics implements IClone {
pub mut:
	available            bool = true
	active_debug_session bool
	stopped_thread       bool
	inlay_support        map[u64]bool
	semantic_support     map[u64]bool
	applicable_chunks    map[u64][]RowRange
	inlay_chunks         map[u64][]RowRange
}

pub struct LanguageScope {
pub mut:
	range                    OffsetRange
	prefers_completion_label bool
}

pub struct SurroundingWord {
pub mut:
	range   OffsetRange
	is_word bool
}

pub struct FoundationHost implements IClone {
pub mut:
	collaboration           map[u64]CollaborationData
	projects                map[u64]ProjectSemantics
	agent_player            PlayerColor
	absent_player           PlayerColor
	blame_max_author_length int = 20
	short_sha_length        int = 7
	blame_timestamp_width   int
	blame_non_text_width    f32
	language_scopes         map[u64][]LanguageScope
	parsed_snippets         map[string]Snippet
	snippet_errors          map[string]string
	surrounding_words       map[string]SurroundingWord
	semantic_requests       []SemanticRequest
	erased_subscriptions    []ErasedSubscription
}

pub struct CollaborationHub implements IClone {
pub mut:
	project_id ?u64
	data       CollaborationData
}

pub fn (hub &CollaborationHub) collaborators(cx &EditorContext) map[u64]Collaborator {
	if id := hub.project_id {
		if data := cx.foundation_host.collaboration[id] { return data.collaborators.clone() }
		return map[u64]Collaborator{}
	}
	return hub.data.collaborators.clone()
}

pub fn (hub &CollaborationHub) user_participant_indices(cx &EditorContext) map[u64]int {
	if id := hub.project_id {
		if data := cx.foundation_host.collaboration[id] { return data.participant_indices.clone() }
		return map[u64]int{}
	}
	return hub.data.participant_indices.clone()
}

pub fn (hub &CollaborationHub) user_names(cx &EditorContext) map[u64]string {
	if id := hub.project_id {
		if data := cx.foundation_host.collaboration[id] {
			mut result := map[u64]string{}
			for _, c in data.collaborators {
				if name := data.names[c.user_id] { result[c.user_id] = name.clone() }
			}
			return result
		}
		return map[u64]string{}
	}
	return hub.data.names.clone()
}

pub fn (hub &CollaborationHub) should_broadcast_selections(cx &EditorContext) bool {
	if id := hub.project_id {
		if data := cx.foundation_host.collaboration[id] { return data.shared }
		return false
	}
	return true
}

pub enum SemanticOperation {
	hover
	debugger_hover
	document_highlights
	definitions
	declarations
	type_definitions
	implementations
	inline_values
	applicable_inlay_chunks
	invalidate_inlay_hints
	inlay_hints
	semantic_tokens
	prepare_rename
	perform_rename
}

pub struct SemanticRequest implements IClone {
pub mut:
	id                 u64
	project_id         u64
	buffer_id          u64
	operation          SemanticOperation
	position           Anchor
	range              AnchorRange
	ranges             []AnchorRange
	buffer_ids         []u64
	invalidation       string
	known_version      ?u64
	known_chunks       []RowRange
	new_name           string
	language_server_id ?u64
}

pub struct RenameTarget implements IClone {
pub mut:
	range              AnchorRange
	language_server_id ?u64
}

pub struct SemanticTask implements IClone {
pub mut:
	id            u64
	ready         bool
	buffer_id     u64
	position      Anchor
	rename_target ?RenameTarget
	error_message ?string
}

pub struct InlayHintTasks implements IClone {
pub mut:
	request_id u64
	tasks      map[string]SemanticTask
}

pub struct SemanticsProvider {
pub mut:
	project_id u64
}

fn (provider SemanticsProvider) project(cx &EditorContext) ?ProjectSemantics {
	if project := cx.foundation_host.projects[provider.project_id] {
		if project.available { return project.clone() }
	}
	return none
}

fn (provider SemanticsProvider) submit(input SemanticRequest, mut cx EditorContext) SemanticTask {
	mut request := input.clone()
	request.project_id = provider.project_id
	request.id = cx.allocate_id()
	id := request.id
	cx.foundation_host.semantic_requests << request.clone()
	return SemanticTask{ id: id, buffer_id: request.buffer_id, position: request.position }
}

pub fn (provider SemanticsProvider) hover(buffer &BufferSnapshot, position Anchor, mut cx EditorContext) ?SemanticTask {
	provider.project(cx) or { return none }
	return provider.submit(SemanticRequest{ operation: .hover, buffer_id: buffer.id, position: position }, mut cx)
}

pub fn default_debugger_hover() ?SemanticTask { return none }

pub fn (provider SemanticsProvider) debugger_hover(buffer &BufferSnapshot, position Anchor, mut cx EditorContext) ?SemanticTask {
	provider.project(cx) or { return none }
	return provider.submit(SemanticRequest{ operation: .debugger_hover, buffer_id: buffer.id, position: position }, mut cx)
}

pub fn (provider SemanticsProvider) document_highlights(buffer &BufferSnapshot, position Anchor, mut cx EditorContext) ?SemanticTask {
	provider.project(cx) or { return none }
	return provider.submit(SemanticRequest{ operation: .document_highlights, buffer_id: buffer.id, position: position }, mut cx)
}

pub fn (provider SemanticsProvider) definitions(buffer &BufferSnapshot, position Anchor, kind GotoDefinitionKind, mut cx EditorContext) ?SemanticTask {
	provider.project(cx) or { return none }
	operation := match kind {
		.symbol { SemanticOperation.definitions }
		.declaration { SemanticOperation.declarations }
		.type_definition { SemanticOperation.type_definitions }
		.implementation { SemanticOperation.implementations }
	}
	return provider.submit(SemanticRequest{ operation: operation, buffer_id: buffer.id, position: position }, mut cx)
}

pub fn (provider SemanticsProvider) supports_inlay_hints(buffer &BufferSnapshot, cx &EditorContext) bool {
	project := provider.project(cx) or { return false }
	if project.active_debug_session && project.stopped_thread { return true }
	return project.inlay_support[buffer.id]
}

pub fn (provider SemanticsProvider) supports_semantic_tokens(buffer &BufferSnapshot, cx &EditorContext) bool {
	project := provider.project(cx) or { return false }
	return project.semantic_support[buffer.id]
}

pub fn (provider SemanticsProvider) inline_values(buffer &BufferSnapshot, range AnchorRange, mut cx EditorContext) ?SemanticTask {
	project := provider.project(cx) or { return none }
	if !project.active_debug_session { return none }
	return provider.submit(SemanticRequest{ operation: .inline_values, buffer_id: buffer.id, range: range }, mut cx)
}

pub fn (provider SemanticsProvider) applicable_inlay_chunks(buffer &BufferSnapshot, ranges []AnchorRange, mut cx EditorContext) []RowRange {
	project := provider.project(cx) or { return []RowRange{} }
	provider.submit(SemanticRequest{ operation: .applicable_inlay_chunks, buffer_id: buffer.id, ranges: ranges.clone() }, mut cx)
	return project.applicable_chunks[buffer.id].clone()
}

pub fn (provider SemanticsProvider) invalidate_inlay_hints(buffer_ids []u64, mut cx EditorContext) {
	provider.project(cx) or { return }
	provider.submit(SemanticRequest{ operation: .invalidate_inlay_hints, buffer_ids: buffer_ids.clone() }, mut cx)
}

pub fn (provider SemanticsProvider) inlay_hints(invalidation string, buffer &BufferSnapshot, ranges []AnchorRange, known_version ?u64, known_chunks []RowRange, mut cx EditorContext) ?InlayHintTasks {
	project := provider.project(cx) or { return none }
	task := provider.submit(SemanticRequest{ operation: .inlay_hints, buffer_id: buffer.id, invalidation: invalidation.clone(), ranges: ranges.clone(), known_version: known_version, known_chunks: known_chunks.clone() }, mut cx)
	mut tasks := map[string]SemanticTask{}
	for chunk in project.inlay_chunks[buffer.id] {
		tasks['${chunk.start}:${chunk.end}'] = SemanticTask{ id: cx.allocate_id(), buffer_id: buffer.id }
	}
	return InlayHintTasks{ request_id: task.id, tasks: tasks.clone() }
}

pub fn (provider SemanticsProvider) semantic_tokens(buffer &BufferSnapshot, mut cx EditorContext) ?SemanticTask {
	provider.project(cx) or { return none }
	return provider.submit(SemanticRequest{ operation: .semantic_tokens, buffer_id: buffer.id }, mut cx)
}

pub fn (provider SemanticsProvider) range_for_rename(buffer &BufferSnapshot, position Anchor, mut cx EditorContext) SemanticTask {
	provider.project(cx) or { return SemanticTask{ ready: true, buffer_id: buffer.id, position: position } }
	return provider.submit(SemanticRequest{ operation: .prepare_rename, buffer_id: buffer.id, position: position }, mut cx)
}

pub enum PrepareRenameKind {
	success
	invalid_position
	only_unprepared_supported
	failed
}

pub struct PrepareRenameResponse implements IClone {
pub mut:
	kind               PrepareRenameKind
	range              AnchorRange
	language_server_id ?u64
	error_message      string
}

pub fn (mut task SemanticTask) complete_range_for_rename(response PrepareRenameResponse, buffer &BufferSnapshot, cx &EditorContext) {
	if task.ready { return }
	task.ready = true
	match response.kind {
		.success {
			task.rename_target = RenameTarget{ range: response.range, language_server_id: response.language_server_id }
		}
		.invalid_position { task.rename_target = none }
		.failed { task.error_message = response.error_message.clone() }
		.only_unprepared_supported {
			// Fallback on using TreeSitter info to determine identifier range.
			key := '${buffer.id}:${buffer.resolve_anchor(task.position)}'
			if word := cx.foundation_host.surrounding_words[key] {
				if word.is_word {
					task.rename_target = RenameTarget{ range: AnchorRange{ start: buffer.anchor_before(word.range.start), end: buffer.anchor_after(word.range.end) }, language_server_id: none }
				}
			}
		}
	}
}

pub fn (provider SemanticsProvider) perform_rename(buffer &BufferSnapshot, position Anchor, new_name string, language_server_id ?u64, mut cx EditorContext) ?SemanticTask {
	provider.project(cx) or { return none }
	return provider.submit(SemanticRequest{ operation: .perform_rename, buffer_id: buffer.id, position: position, new_name: new_name.clone(), language_server_id: language_server_id }, mut cx)
}
